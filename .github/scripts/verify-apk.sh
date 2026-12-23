#!/usr/bin/env bash
set -euo pipefail

apk="$1"
version="$2"
build="$3"
api_url="$4"
allowed_permissions="${ALLOWED_PERMISSIONS:-android.permission.INTERNET android.permission.ACCESS_NETWORK_STATE android.permission.ACCESS_FINE_LOCATION android.permission.ACCESS_COARSE_LOCATION android.permission.POST_NOTIFICATIONS android.permission.WAKE_LOCK com.google.android.c2dm.permission.RECEIVE}"
sdk_root="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Android}}"
build_tools="$(ls -d "$sdk_root"/build-tools/*/ | sort -V | tail -1)"
apksigner="${build_tools}apksigner"
aapt2="${build_tools}aapt2"

fail() { echo "FAIL: $*" >&2; exit 1; }
out() { echo "$*"; [ -z "${GITHUB_STEP_SUMMARY:-}" ] || echo "$*" >> "$GITHUB_STEP_SUMMARY"; }

badging="$("$aapt2" dump badging "$apk")"
pkg_line="$(grep '^package:' <<<"$badging")"
[[ "$pkg_line" == *"name='org.sauvbusard.app'"* ]] || fail "applicationId: $pkg_line"
[[ "$pkg_line" == *"versionName='$version'"* ]] || fail "versionName: $pkg_line"
[[ "$pkg_line" == *"versionCode='$build'"* ]] || fail "versionCode: $pkg_line"
! grep -q '^application-debuggable' <<<"$badging" || fail "debuggable application"

min_sdk="$(sed -n "s/^minSdkVersion:'\([0-9]*\)'.*/\1/p" <<<"$badging")"
target_sdk="$(sed -n "s/^targetSdkVersion:'\([0-9]*\)'.*/\1/p" <<<"$badging")"
permissions="$(sed -n "s/^uses-permission: name='\([^']*\)'.*/\1/p" <<<"$badging" | sort)"
abis="$(sed -n "s/^native-code: //p" <<<"$badging" | tr -d "'")"

unexpected=""
while read -r permission; do
  [ -n "$permission" ] || continue
  [[ "$permission" == org.sauvbusard.app.* ]] && continue
  [[ " $allowed_permissions " == *" $permission "* ]] || unexpected+="$permission "
done <<<"$permissions"

certs="$("$apksigner" verify --verbose --print-certs "$apk" 2>&1 | tr -d '\r')"
grep -q 'Verified using v2 scheme (APK Signature Scheme v2): true' <<<"$certs" || fail "v2 signature missing"
subject="$(grep -m1 'certificate DN:' <<<"$certs" | sed 's/^.*certificate DN: //')"
digest="$(grep -m1 'certificate SHA-256 digest:' <<<"$certs" | sed 's/^.*digest: //')"
[ -n "$subject" ] && [ -n "$digest" ] || { echo "$certs" | grep -i 'certificate\|warn\|error' >&2; fail "signer certificate not readable"; }
[[ "$subject" != *"Android Debug"* ]] || fail "signed with the debug key"
if [ -n "${EXPECTED_CERT_SHA256:-}" ]; then
  expected="$(tr -d ':' <<<"$EXPECTED_CERT_SHA256" | tr 'A-F' 'a-f')"
  [ "$digest" = "$expected" ] || fail "certificate digest differs from the expected one"
fi

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
unzip -q -o "$apk" 'lib/*' -d "$work" || true
url_hits=0
for lib in "$work"/lib/*/libapp.so; do
  [ -f "$lib" ] || continue
  strings -a "$lib" > "$work/strings.txt"
  if grep -qF "$api_url" "$work/strings.txt"; then url_hits=$((url_hits + 1)); fi
done
[ "$url_hits" -ge 1 ] || fail "API base URL not found in libapp.so"

out "- file: $(basename "$apk"), $(stat -c %s "$apk") bytes, sha256 $(sha256sum "$apk" | cut -d' ' -f1)"
out "- applicationId org.sauvbusard.app, versionName $version, versionCode $build, minSdk $min_sdk, targetSdk $target_sdk"
out "- native ABIs: $abis"
out "- permissions: $(tr '\n' ' ' <<<"$permissions")"
out "- signer subject: $subject"
out "- signer certificate SHA-256: $digest"
out "- API base URL present in $url_hits libapp.so"
[ -z "$unexpected" ] || fail "unexpected permissions: $unexpected"
