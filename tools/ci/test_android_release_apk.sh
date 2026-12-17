#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
source "$ROOT/tools/versions.env"
PACKAGE_ID="com.solarworld.game"
SERIAL="${ANDROID_SERIAL:-emulator-5554}"
RELEASE_APK="${1:-$ROOT/build/android/solarworld-mobile-x86_64-release.apk}"
RUNNER_TEMP="${RUNNER_TEMP:-/tmp}"
SOAK_SECONDS="${SOLARWORLD_ANDROID_RELEASE_SOAK_SECONDS:-60}"
PERFORMANCE_OUTPUT_DIR="${SOLARWORLD_ANDROID_PERFORMANCE_OUTPUT_DIR:-$RUNNER_TEMP/solarworld-android-performance-evidence}"
ADB_BIN="$ANDROID_HOME/platform-tools/adb"
AAPT_BIN="$ANDROID_HOME/build-tools/$ANDROID_BUILD_TOOLS/aapt"
APKSIGNER_BIN="$ANDROID_HOME/build-tools/$ANDROID_BUILD_TOOLS/apksigner"
ADB=("$ADB_BIN" -s "$SERIAL")
mkdir -p "$RUNNER_TEMP" "$PERFORMANCE_OUTPUT_DIR"
if [[ ! "$SOAK_SECONDS" =~ ^[1-9][0-9]*$ ]]; then
  echo "SOLARWORLD_ANDROID_RELEASE_SOAK_SECONDS must be a positive integer." >&2
  exit 2
fi

if [[ ! -s "$RELEASE_APK" ]]; then
  echo "Expected installable Android release QA APK was not created: $RELEASE_APK" >&2
  exit 1
fi
for tool in "$ADB_BIN" "$AAPT_BIN" "$APKSIGNER_BIN"; do
  if [[ ! -x "$tool" ]]; then
    echo "Required Android release-install verification tool is missing: $tool" >&2
    exit 1
  fi
done

sdk="$("${ADB[@]}" shell getprop ro.build.version.sdk | tr -d '\r')"
abi_list="$("${ADB[@]}" shell getprop ro.product.cpu.abilist | tr -d '\r')"
printf 'Release APK emulator API: %s\nRelease APK emulator ABIs: %s\n' "$sdk" "$abi_list"
if [[ "$sdk" != "35" ]]; then
  echo "Release install verification requires the existing Android API 35 emulator; found API $sdk." >&2
  exit 1
fi
if [[ ",$abi_list," != *",x86_64,"* ]]; then
  echo "The release-install emulator does not advertise x86_64: $abi_list" >&2
  exit 1
fi
if [[ "$("${ADB[@]}" shell settings get global airplane_mode_on | tr -d '\r')" != "1" ]]; then
  echo "The release QA launch must remain offline in airplane mode." >&2
  exit 1
fi

unzip -tq "$RELEASE_APK"
"$APKSIGNER_BIN" verify --verbose --print-certs "$RELEASE_APK"
badging="$("$AAPT_BIN" dump badging "$RELEASE_APK")"
printf '%s\n' "$badging" | sed -n '1,8p'
package_id="$(printf '%s\n' "$badging" | awk -F"'" '/^package: name=/ { print $2; exit }')"
if [[ "$package_id" != "$PACKAGE_ID" ]]; then
  echo "Release QA APK package ID '$package_id' does not match '$PACKAGE_ID'." >&2
  exit 1
fi
if ! grep -Fq "targetSdkVersion:'$ANDROID_TARGET_SDK'" <<<"$badging"; then
  echo "Release QA APK target SDK does not match the pinned API $ANDROID_TARGET_SDK." >&2
  exit 1
fi
if ! unzip -Z1 "$RELEASE_APK" | grep -Eq '^lib/x86_64/'; then
  echo "Release QA APK does not contain x86_64 native libraries." >&2
  exit 1
fi
apk_permissions="$("$AAPT_BIN" dump permissions "$RELEASE_APK")"
if grep -Fq "android.permission.INTERNET" <<<"$apk_permissions"; then
  echo "The offline-first release QA APK unexpectedly requests Internet permission." >&2
  exit 1
fi

# Debug and Compatibility builds use a different CI key; remove them before installing the release QA key.
"${ADB[@]}" shell am force-stop "$PACKAGE_ID" >/dev/null 2>&1 || true
"${ADB[@]}" shell pm uninstall "$PACKAGE_ID" >/dev/null 2>&1 || true
"${ADB[@]}" install -r "$RELEASE_APK"
installed_path="$("${ADB[@]}" shell pm path "$PACKAGE_ID" | tr -d '\r')"
if [[ "$installed_path" != *"package:"* ]]; then
  echo "Android package manager did not report an installed path for $PACKAGE_ID." >&2
  exit 1
fi

"${ADB[@]}" logcat -c
"${ADB[@]}" shell monkey -p "$PACKAGE_ID" -c android.intent.category.LAUNCHER 1
app_pid=""
for _ in $(seq 1 90); do
  app_pid="$("${ADB[@]}" shell pidof "$PACKAGE_ID" | tr -d '\r' | awk '{ print $1 }' || true)"
  if [[ -n "$app_pid" ]]; then
    break
  fi
  sleep 1
done
if [[ -z "$app_pid" ]]; then
  "${ADB[@]}" logcat -d -t 800 > "$RUNNER_TEMP/solarworld-release-startup.log"
  cat "$RUNNER_TEMP/solarworld-release-startup.log" >&2
  echo "The Android release QA APK did not start on API 35." >&2
  exit 1
fi
elapsed_seconds=0
while (( elapsed_seconds < SOAK_SECONDS )); do
  remaining_seconds=$((SOAK_SECONDS - elapsed_seconds))
  interval_seconds=10
  if (( remaining_seconds < interval_seconds )); then
    interval_seconds=$remaining_seconds
  fi
  sleep "$interval_seconds"
  elapsed_seconds=$((elapsed_seconds + interval_seconds))
  if ! "${ADB[@]}" shell pidof "$PACKAGE_ID" >/dev/null 2>&1; then
    "${ADB[@]}" logcat -d -t 1000 > "$RUNNER_TEMP/solarworld-release-startup.log"
    cat "$RUNNER_TEMP/solarworld-release-startup.log" >&2
    echo "The Android release QA APK exited during its ${SOAK_SECONDS}-second foreground soak." >&2
    exit 1
  fi
  printf 'Release APK foreground soak: %s/%s seconds; PID remains present.\n' \
    "$elapsed_seconds" "$SOAK_SECONDS"
done
"${ADB[@]}" shell dumpsys activity activities > "$RUNNER_TEMP/solarworld-release-activities.txt"
active_activity="$(grep -E 'mResumedActivity|topResumedActivity' \
  "$RUNNER_TEMP/solarworld-release-activities.txt" | grep -F "$PACKAGE_ID" || true)"
if [[ -z "$active_activity" ]]; then
  echo "Android activity manager did not report the release app as the resumed activity." >&2
  cat "$RUNNER_TEMP/solarworld-release-activities.txt" >&2
  exit 1
fi
printf 'Resumed Android activity: %s\n' "$active_activity"
"${ADB[@]}" logcat -d -t 1200 > "$RUNNER_TEMP/solarworld-release-runtime.log"
if grep -Eiq 'FATAL EXCEPTION|Fatal signal|SIGSEGV' "$RUNNER_TEMP/solarworld-release-runtime.log"; then
  cat "$RUNNER_TEMP/solarworld-release-runtime.log" >&2
  echo "The Android release QA APK emitted a process-crash diagnostic." >&2
  exit 1
fi
{
  printf 'captured_at_utc=%s\n' "$(date -u +%FT%TZ)"
  printf 'api=%s\n' "$sdk"
  printf 'abi_list=%s\n' "$abi_list"
  printf 'device_model=%s\n' "$("${ADB[@]}" shell getprop ro.product.model | tr -d '\r')"
  printf 'package=%s\napp_pid=%s\nforeground_soak_seconds=%s\n' \
    "$PACKAGE_ID" "$app_pid" "$SOAK_SECONDS"
} > "$PERFORMANCE_OUTPUT_DIR/release-x86_64-device.txt"
"${ADB[@]}" shell dumpsys meminfo "$PACKAGE_ID" \
  > "$PERFORMANCE_OUTPUT_DIR/release-x86_64-meminfo.txt"
"${ADB[@]}" shell dumpsys gfxinfo "$PACKAGE_ID" \
  > "$PERFORMANCE_OUTPUT_DIR/release-x86_64-gfxinfo.txt" 2>&1 || true
"${ADB[@]}" shell dumpsys cpuinfo | grep -F "$PACKAGE_ID" \
  > "$PERFORMANCE_OUTPUT_DIR/release-x86_64-cpuinfo.txt" || true
echo 'Release APK Android-emulator performance snapshot (diagnostic only; not a device benchmark):'
grep -E 'TOTAL PSS|TOTAL RSS|Total frames rendered|Janky frames|50th percentile|90th percentile|95th percentile|99th percentile' \
  "$PERFORMANCE_OUTPUT_DIR/release-x86_64-meminfo.txt" \
  "$PERFORMANCE_OUTPUT_DIR/release-x86_64-gfxinfo.txt" || true
printf 'Installed and launched the signed x86_64 Android release QA APK offline on API 35; package %s remained running after a %s-second foreground soak (PID %s).\n' \
  "$PACKAGE_ID" "$SOAK_SECONDS" "$app_pid"
