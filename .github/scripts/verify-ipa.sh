#!/usr/bin/env bash
set -euo pipefail

ipa="$1"
version="$2"
build="$3"

fail() { echo "FAIL: $*" >&2; exit 1; }
out() { echo "$*"; [ -z "${GITHUB_STEP_SUMMARY:-}" ] || echo "$*" >> "$GITHUB_STEP_SUMMARY"; }
plist() { /usr/libexec/PlistBuddy -c "Print :$2" "$1" 2>/dev/null; }

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
unzip -q "$ipa" -d "$work"
app="$(ls -d "$work"/Payload/*.app)"
info="$app/Info.plist"

[ "$(plist "$info" CFBundleIdentifier)" = "org.sauvbusard.app" ] || fail "bundle identifier"
[ "$(plist "$info" CFBundleShortVersionString)" = "$version" ] || fail "CFBundleShortVersionString"
[ "$(plist "$info" CFBundleVersion)" = "$build" ] || fail "CFBundleVersion"
[ "$(plist "$info" ITSAppUsesNonExemptEncryption)" = "false" ] || fail "ITSAppUsesNonExemptEncryption must be false"
for key in NSCameraUsageDescription NSMicrophoneUsageDescription NSPhotoLibraryUsageDescription NSLocationWhenInUseUsageDescription NSLocationAlwaysAndWhenInUseUsageDescription; do
  [ -n "$(plist "$info" "$key")" ] || fail "$key missing or empty"
done

codesign --verify --strict --deep "$app" || fail "codesign verification"
cs="$(codesign -dvv "$app" 2>&1)"
entitlements="$(codesign -d --entitlements - --xml "$app" 2>/dev/null > "$work/ent.plist"; plutil -p "$work/ent.plist")"
grep -q '"get-task-allow" => false' <<<"$entitlements" || fail "get-task-allow must be false"
grep -q '"aps-environment" => "production"' <<<"$entitlements" || fail "aps-environment must be production (push notifications)"
domains="$(plutil -extract com.apple.developer.associated-domains json -o - "$work/ent.plist" 2>/dev/null || true)"
grep -q '"webcredentials:bird.bb-bbb.com"' <<<"$domains" || fail "associated domains must include webcredentials:bird.bb-bbb.com (got: ${domains:-none})"
grep -q 'mode=developer' <<<"$domains" && fail "associated domains must not use mode=developer in a release"

profile="$app/embedded.mobileprovision"
[ -f "$profile" ] || fail "embedded.mobileprovision missing"
security cms -D -i "$profile" > "$work/profile.plist"
profile_name="$(plist "$work/profile.plist" Name)"
profile_expiry="$(plutil -extract ExpirationDate raw -o - "$work/profile.plist")"
profile_team="$(plist "$work/profile.plist" TeamIdentifier:0)"
profile_app_id="$(plist "$work/profile.plist" Entitlements:application-identifier)"
[ "$(plist "$work/profile.plist" Entitlements:get-task-allow)" = "false" ] || fail "profile allows debugging"
[ "$(plist "$work/profile.plist" Entitlements:aps-environment)" = "production" ] || fail "profile lacks the Push Notifications capability (aps-environment production)"
[ -z "$(plist "$work/profile.plist" ProvisionedDevices || true)" ] || fail "profile is not an App Store profile"
expiry_epoch="$(date -j -u -f '%Y-%m-%dT%H:%M:%SZ' "$profile_expiry" +%s)"
[ "$expiry_epoch" -gt "$(date +%s)" ] || fail "provisioning profile expired on $profile_expiry"
min_os="$(plist "$info" MinimumOSVersion)"

out "- file: $(basename "$ipa"), $(stat -f %z "$ipa") bytes, sha256 $(shasum -a 256 "$ipa" | cut -d' ' -f1)"
out "- bundle id org.sauvbusard.app, CFBundleShortVersionString $version, CFBundleVersion $build, MinimumOSVersion $min_os"
out "- ITSAppUsesNonExemptEncryption false; camera, microphone, photo library and location usage descriptions present"
out "- associated domains: $domains"
out "- code signature: $(sed -n 's/^Authority=//p' <<<"$cs" | head -1), team $(sed -n 's/^TeamIdentifier=//p' <<<"$cs")"
out "- entitlements: $(tr -s ' \n' ' ' <<<"$entitlements")"
out "- provisioning profile: $profile_name, team $profile_team, app id $profile_app_id, expires $profile_expiry"
