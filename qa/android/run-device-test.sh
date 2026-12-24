#!/usr/bin/env bash
set -uo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
out="$root/qa/artifacts/android"
mkdir -p "$out"
adb logcat -c
(cd "$root/app" && flutter drive \
  --driver=test_driver/integration_test.dart \
  --target=integration_test/android_device_test.dart \
  --release -d emulator-5554) 2>&1 | tee "$out/drive.log"
status=${PIPESTATUS[0]}
adb logcat -d -v threadtime > "$out/logcat.txt"
grep -E "PROBE|flutter|AndroidRuntime|FATAL|busard" "$out/logcat.txt" | tail -300 > "$out/logcat-filtered.txt" || true
exit "$status"
