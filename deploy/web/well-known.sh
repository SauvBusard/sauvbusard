#!/bin/sh
set -eu

dir="${WELL_KNOWN_DIR:-/srv/.well-known}"
package="org.sauvbusard.app"
upload_key="96:EB:CC:62:11:7B:63:2D:57:C1:0A:5A:03:76:88:86:51:59:7B:B8:FB:37:04:3E:DA:92:8B:A1:C9:F1:32:2E"

mkdir -p "$dir"

fingerprints="\"$upload_key\""
for fp in $(printf '%s' "${ANDROID_PLAY_SIGNING_SHA256:-}" | tr ',' ' '); do
  fp="$(printf '%s' "$fp" | tr 'a-f' 'A-F')"
  if printf '%s' "$fp" | grep -Eq '^([0-9A-F]{2}:){31}[0-9A-F]{2}$'; then
    [ "$fp" = "$upload_key" ] || fingerprints="$fingerprints,\"$fp\""
  else
    echo "well-known: ANDROID_PLAY_SIGNING_SHA256 ignored, not a SHA-256 fingerprint: $fp" >&2
  fi
done
printf '[{"relation":["delegate_permission/common.get_login_creds"],"target":{"namespace":"android_app","package_name":"%s","sha256_cert_fingerprints":[%s]}}]\n' \
  "$package" "$fingerprints" > "$dir/assetlinks.json"

team="${APPLE_TEAM_ID:-}"
if printf '%s' "$team" | grep -Eq '^[A-Z0-9]{10}$'; then
  printf '{"webcredentials":{"apps":["%s.%s"]}}\n' "$team" "$package" > "$dir/apple-app-site-association"
else
  rm -f "$dir/apple-app-site-association"
  [ -z "$team" ] || echo "well-known: APPLE_TEAM_ID ignored, expected 10 uppercase letters or digits" >&2
  echo "well-known: no apple-app-site-association without APPLE_TEAM_ID" >&2
fi

[ "$#" -eq 0 ] || exec "$@"
