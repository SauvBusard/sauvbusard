#!/usr/bin/env bash
set -uo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
out="$root/qa/artifacts/android"
mkdir -p "$out"
cd "$root/app"
flutter build apk --release --target-platform android-x64 --target tool/android_probe.dart 2>&1 | tee "$out/build.log"
[ "${PIPESTATUS[0]}" -eq 0 ] || exit 1
apk="build/app/outputs/flutter-apk/app-x86_64-release.apk"
[ -f "$apk" ] || apk="build/app/outputs/flutter-apk/app-release.apk"
adb install -r "$apk" || exit 1
adb logcat -c
adb shell am start -n org.sauvbusard.app/org.sauvbusard.app.MainActivity
deadline=$((SECONDS + 600))
status=1
while [ "$SECONDS" -lt "$deadline" ]; do
  adb logcat -d -v threadtime > "$out/logcat.txt"
  if grep -q "PROBE RESULT" "$out/logcat.txt"; then break; fi
  if grep -q "FATAL EXCEPTION" "$out/logcat.txt"; then break; fi
  sleep 5
done
grep -E "PROBE|AndroidRuntime|FATAL|libc|DEBUG|busard" "$out/logcat.txt" > "$out/probe.txt" || true
cat "$out/probe.txt"
grep -q "PROBE RESULT pass" "$out/logcat.txt" && status=0
exit "$status"
