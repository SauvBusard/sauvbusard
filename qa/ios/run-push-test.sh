#!/usr/bin/env bash
set -uo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
out="$root/qa/artifacts/ios"
dir=/tmp/pushsim
bundle=org.sauvbusard.app
udid="${UDID:?UDID}"
server_bin="${SERVER_BIN:?SERVER_BIN}"
derived="${DRIVER_DERIVED:?DRIVER_DERIVED}"
work="$(mktemp -d)"
rm -rf "$dir" "$out"
mkdir -p "$dir" "$out/shots"
pids=()
failed=()

summary() { echo "$*" | tee -a "$out/summary.md" >>"${GITHUB_STEP_SUMMARY:-/dev/null}"; }
fail() { failed+=("$1"); echo "::error::$1"; }

cleanup() {
  touch "$dir/stop"
  [ -f "$work/server.pid" ] && kill "$(cat "$work/server.pid")" 2>/dev/null
  local pid
  for pid in "${pids[@]}"; do kill "$pid" 2>/dev/null || true; done
  rm -rf "$work"
}
trap cleanup EXIT

port="$(python3 -c 'import socket; s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])')"
api="http://127.0.0.1:$port"
db="$work/db/busard.db"
mkdir -p "$work/db"

export DATABASE_URL="sqlite://$db?mode=rwc"
export BIND_ADDR="127.0.0.1:$port"
export JWT_SECRET="ios-push-fake-jwt-secret-0123456789abcdef"
export PHOTO_STORE=fs
export PHOTO_DIR="$work/db/photos"
export MEDIA_UPLOAD_DIR="$work/db/uploads"
export SNAPSHOT_DIR="$work/db/snapshot"
export SNAPSHOT_SALT="ios-push-fake-salt"
export ACCOUNT_SECRETS_KEY="cWEtb25seS1mYWtlLWFjY291bnQta2V5LTAxMjM0NTY="
export AUTH_RATE_LIMIT_PER_MIN=1000
export PRIVACY_CONTACT_EMAIL=privacy@example.test
export SUPPORT_CONTACT=support@example.test
export CORS_ORIGINS="http://127.0.0.1:1"
export GEO_API_URL="http://127.0.0.1:1"
export RUST_LOG="info,tower_http::trace::on_response=debug"

apns=false
if [ -n "${APNS_KEY_P8_BASE64:-}" ] && [ -n "${APNS_KEY_ID:-}" ] && [ -n "${APNS_TEAM_ID:-}" ]; then
  apns=true
  export APNS_KEY_P8="$APNS_KEY_P8_BASE64"
  export APNS_ENV=sandbox
else
  echo "::notice::APNS_KEY_P8_BASE64, APNS_KEY_ID and APNS_TEAM_ID are not set: real APNs delivery (C) skipped"
fi
unset APNS_KEY_P8_BASE64

bring_up_server() {
  env -u DATABASE_URL cargo build --locked --manifest-path "$root/server/Cargo.toml" >"$out/cargo.log" 2>&1 || return 1
  node "$root/qa/seed/build.mjs" --now "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --out "$work/seed" >/dev/null || return 1
  ln -s "$root/qa/seed/images" "$work/seed/images"
  "$server_bin" migrate >"$out/server.log" 2>&1 || return 1
  "$server_bin" seed "$work/seed/dataset.json" >>"$out/server.log" 2>&1 || return 1
  "$server_bin" serve >>"$out/server.log" 2>&1 &
  echo $! >"$work/server.pid"
  for _ in $(seq 1 60); do
    curl -fsS "$api/api/v1/health" >/dev/null 2>&1 && { touch "$dir/server-ready"; return 0; }
    sleep 0.5
  done
  return 1
}

xcrun simctl spawn "$udid" log stream --level debug --style compact \
  --predicate '(process IN {"Runner", "apsd"} AND (eventMessage CONTAINS[c] "token" OR eventMessage CONTAINS[c] "didRegister" OR eventMessage CONTAINS[c] "entitlement" OR eventMessage CONTAINS[c] "presence" OR eventMessage CONTAINS[c] "cert" OR eventMessage CONTAINS[c] "notification")) OR (process IN {"SpringBoard", "usernoted"} AND eventMessage CONTAINS[c] "sauvbusard")' \
  2>&1 | head -c 30000000 >"$out/simulator.log" &
pids+=("$!")

TEST_RUNNER_PUSHSIM_DIR="$dir" xcodebuild test-without-building \
  -project "$root/qa/ios/driver/PushDriver.xcodeproj" -scheme PushDriver \
  -destination "id=$udid" -derivedDataPath "$derived" \
  -only-testing:PushDriverUITests/PushDriverUITests/testDrive \
  -test-timeouts-enabled NO CODE_SIGNING_ALLOWED=NO >"$out/watcher-xcodebuild.log" 2>&1 &
watcher=$!
pids+=("$watcher")
for _ in $(seq 1 180); do
  [ -f "$dir/watcher-ready" ] && break
  kill -0 "$watcher" 2>/dev/null || break
  sleep 1
done
if [ ! -f "$dir/watcher-ready" ]; then
  tail -60 "$out/watcher-xcodebuild.log"
  fail "UI watcher did not start"
  exit 1
fi

(
  cd "$root/app" || exit 1
  exec flutter test integration_test/ios_push_device_test.dart -d "$udid" --no-pub \
    --dart-define="BUSARD_API_URL=$api" \
    --dart-define="PUSHSIM_DIR=$dir" \
    --dart-define="PUSHSIM_APNS=$apns" \
    --dart-define="QA_ARTIFACTS_DIR=$out/qa"
) >"$out/flutter-test.log" 2>&1 &
flutter_pid=$!
pids+=("$flutter_pid")
( bring_up_server || touch "$dir/server-failed" ) &
pids+=("$!")

(
  n=0
  while [ ! -f "$dir/stop" ]; do
    xcrun simctl io "$udid" screenshot --type=jpeg "$out/shots/periodic-$(printf %03d "$n").jpg" >/dev/null 2>&1
    n=$((n + 1))
    sleep 60
  done
) &
pids+=("$!")

for _ in $(seq 1 1500); do
  grep -q "Xcode build done" "$out/flutter-test.log" 2>/dev/null && break
  kill -0 "$flutter_pid" 2>/dev/null || break
  [ -f "$dir/server-failed" ] && break
  sleep 1
done
if [ -f "$dir/server-failed" ]; then
  tail -30 "$out/cargo.log" "$out/server.log" 2>/dev/null
  fail "local server did not come up"
  exit 1
fi
touch "$dir/watch-go"

wait_for() {
  local file="$1" end=$((SECONDS + $2))
  while [ "$SECONDS" -lt "$end" ]; do
    [ -f "$file" ] && return 0
    [ -f "$dir/server-failed" ] && return 1
    kill -0 "$flutter_pid" 2>/dev/null || { [ -f "$file" ] && return 0; return 1; }
    sleep 1
  done
  return 1
}

payload_registration() {
  jq -n '{aps: {alert: {title: "SauvBusard", body: "Nouvelle demande d'"'"'inscription : 3 en attente"}, sound: "default", "thread-id": "registrations"}, route: "/admin/accounts?status=pending", type: "registration_pending", pending: 3}'
}
payload_message() {
  jq '{aps: {alert: {title: .title, body: .body}, sound: "default", "thread-id": "messages"}, type: "admin_message", route: ("/messages/" + .id), notification_id: .id}' "$dir/ready-message"
}
payload_test() {
  jq -n '{aps: {alert: {title: "SauvBusard", body: "Notification de test : ce téléphone reçoit bien les notifications SauvBusard."}, sound: "default", "thread-id": "test"}, type: "test", route: "/settings"}'
}

deliver() {
  local phase="$1" needle="$2" file="$out/payload-$1.json" attempt
  "payload_$phase" >"$file"
  for attempt in 1 2 3; do
    rm -f "$dir/banner-result" "$dir/banner-seen"
    printf '%s\n%s' "$needle" "$out/shots/banner-$phase-$attempt.png" >"$dir/banner-request"
    wait_for "$dir/banner-seen" 30 || echo "watcher did not acknowledge the banner request"
    xcrun simctl push "$udid" "$bundle" "$file"
    wait_for "$dir/banner-result" 40 || echo "watcher gave no banner result"
    echo "phase $phase attempt $attempt banner: $(cat "$dir/banner-result" 2>/dev/null || echo none)"
    wait_for "$dir/route-$phase" 25 && return 0
  done
  return 1
}

phase_timeout=1200
for phase in registration message test; do
  needle="Notification de test"
  [ "$phase" = registration ] && needle="Nouvelle demande"
  if ! wait_for "$dir/ready-$phase" "$phase_timeout"; then
    fail "phase $phase: the app never signalled readiness"
    break
  fi
  phase_timeout=240
  [ "$phase" = message ] && needle="$(jq -r .title "$dir/ready-message")"
  if deliver "$phase" "$needle"; then
    summary "- B $phase: banner and tap routed ($(cat "$dir/banner-result" 2>/dev/null))"
  else
    fail "phase $phase: route not reached after 3 pushes (banner: $(cat "$dir/banner-result" 2>/dev/null || echo none))"
  fi
done

wait_for "$dir/dart-done" 420 || true
touch "$dir/stop"
xcrun simctl io "$udid" screenshot --type=jpeg "$out/shots/final.jpg" >/dev/null 2>&1 || true
flutter_status=0
wait "$flutter_pid" || flutter_status=$?
echo "flutter test exit $flutter_status"
[ "$flutter_status" -eq 0 ] || fail "flutter test exit $flutter_status"

cp "$dir"/*.log "$out/" 2>/dev/null || true
cp "$dir"/ready-* "$dir"/route-* "$dir"/token-status "$dir"/apns-delivery "$out/" 2>/dev/null || true

token_status="$(cat "$dir/token-status" 2>/dev/null || echo "missing")"
rows="$(sqlite3 -readonly "$db" "SELECT platform, length(token), substr(token, 1, 8), token NOT GLOB '*[^0-9a-fA-F]*' FROM push_devices" 2>&1)"
echo "push_devices rows (platform|length|prefix|hex): $rows"
case "$token_status" in
  registered)
    if echo "$rows" | grep -qE '^apns\|[0-9]{2,3}\|[0-9a-fA-F]{8}\|1$' && [ "$(echo "$rows" | cut -d'|' -f2 | head -1)" -ge 64 ]; then
      summary "- A token path: VERIFIED, row $rows"
    else
      fail "A: the app reports a registered token but the server row is wrong: $rows"
    fi
    ;;
  token-error*|timeout*)
    summary "- A token path: NOT VERIFIABLE on this runner ($token_status); see simulator.log"
    echo "::notice::A not verifiable on hosted runners: $token_status"
    ;;
  *) fail "A: no verdict ($token_status)" ;;
esac
if [ "$apns" = true ]; then
  if [ "$(cat "$dir/apns-delivery" 2>/dev/null)" = delivered ]; then
    summary "- C real APNs delivery: VERIFIED (outcome delivered)"
  elif [ "$token_status" = registered ]; then
    fail "C: real APNs delivery did not report delivered"
  else
    summary "- C real APNs delivery: skipped, no token"
  fi
else
  summary "- C real APNs delivery: skipped, no APNs secrets"
fi

grep -E "PUSHSIM|PUSHDRV" "$out/flutter-test.log" "$out/watcher-xcodebuild.log" >"$out/markers.txt" || true
cat "$out/markers.txt"
if [ "${#failed[@]}" -gt 0 ]; then
  summary "Failed: ${failed[*]}"
  exit 1
fi
exit 0
