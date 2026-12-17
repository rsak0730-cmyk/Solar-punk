#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
source "$ROOT/tools/versions.env"
: "${ANDROID_HOME:?ANDROID_HOME must be configured by setup-android}"

API_LEVEL=35
SYSTEM_IMAGE="system-images;android-${API_LEVEL};google_apis;arm64-v8a"
AVD_NAME="solarworld-api${API_LEVEL}-arm64"
SERIAL="emulator-5554"
RUNNER_TEMP="${RUNNER_TEMP:-/tmp}"
EVIDENCE_DIR="$RUNNER_TEMP/solarworld-arm64-emulator-evidence"
SDKMANAGER_BIN="$(command -v sdkmanager || true)"
AVDMANAGER_BIN="$(command -v avdmanager || true)"
EMULATOR_BIN="$ANDROID_HOME/emulator/emulator"
ADB_BIN="$ANDROID_HOME/platform-tools/adb"
LOG="$EVIDENCE_DIR/runner.log"
EMULATOR_LOG="$EVIDENCE_DIR/emulator-startup.log"
EMULATOR_PID=""

mkdir -p "$EVIDENCE_DIR"
: > "$LOG"
: > "$EMULATOR_LOG"
exec > >(tee -a "$LOG") 2>&1

cleanup() {
  local status=$?
  trap - EXIT ERR
  if [[ -n "$EMULATOR_PID" ]]; then
    "$ADB_BIN" -s "$SERIAL" emu kill >/dev/null 2>&1 || true
    for _ in $(seq 1 15); do
      if ! kill -0 "$EMULATOR_PID" 2>/dev/null; then
        break
      fi
      sleep 1
    done
    if kill -0 "$EMULATOR_PID" 2>/dev/null; then
      kill "$EMULATOR_PID" 2>/dev/null || true
    fi
    wait "$EMULATOR_PID" 2>/dev/null || true
  fi
  if [[ "$status" -ne 0 ]]; then
    if [[ -x "$ADB_BIN" ]]; then
      "$ADB_BIN" devices -l > "$EVIDENCE_DIR/adb-devices-on-failure.txt" 2>&1 || true
      "$ADB_BIN" -s "$SERIAL" logcat -d -t 1200 \
        > "$EVIDENCE_DIR/logcat-on-failure.txt" 2>&1 || true
    fi
    printf 'ARM64 Android emulator probe failed with exit status %s. Evidence: %s\n' \
      "$status" "$EVIDENCE_DIR"
  fi
  exit "$status"
}

on_error() {
  local status="$1"
  local command="$2"
  printf 'ARM64 emulator QA command failed (exit %s): %s\n' "$status" "$command" >&2
  exit "$status"
}

trap cleanup EXIT
trap 'on_error "$?" "$BASH_COMMAND"' ERR

if [[ -z "$SDKMANAGER_BIN" || -z "$AVDMANAGER_BIN" || ! -x "$EMULATOR_BIN" || ! -x "$ADB_BIN" ]]; then
  echo "Android SDK tools are incomplete: sdkmanager='$SDKMANAGER_BIN', avdmanager='$AVDMANAGER_BIN', emulator='$EMULATOR_BIN', adb='$ADB_BIN'." >&2
  exit 1
fi
if [[ ! -s "$ROOT/${SOLARWORLD_ANDROID_DEBUG_APK:-build/android/solarworld-mobile-debug.apk}" \
  || ! -s "$ROOT/${SOLARWORLD_ANDROID_COMPATIBILITY_APK:-build/android/solarworld-compatibility-debug.apk}" ]]; then
  echo 'The Mobile or Compatibility ARM64 APK is missing; export both before emulator QA.' >&2
  exit 1
fi

printf 'Runner architecture: %s\n' "$(uname -m)"
printf 'Android system image: %s\n' "$SYSTEM_IMAGE"
printf 'Android SDK root: %s\n' "$ANDROID_HOME"
uname -a > "$EVIDENCE_DIR/host-uname.txt"
if command -v lscpu >/dev/null 2>&1; then
  lscpu > "$EVIDENCE_DIR/host-cpu.txt"
fi

export ANDROID_AVD_HOME="${ANDROID_AVD_HOME:-$HOME/.android/avd}"
export ANDROID_SERIAL="$SERIAL"
mkdir -p "$ANDROID_AVD_HOME"

"$SDKMANAGER_BIN" --install \
  'emulator' \
  'platform-tools' \
  "platforms;android-${API_LEVEL}" \
  "$SYSTEM_IMAGE"
test -d "$ANDROID_HOME/system-images/android-${API_LEVEL}/google_apis/arm64-v8a"

echo no | "$AVDMANAGER_BIN" create avd \
  --force \
  --name "$AVD_NAME" \
  --package "$SYSTEM_IMAGE" \
  --device pixel_6

AVD_CONFIG="$ANDROID_AVD_HOME/$AVD_NAME.avd/config.ini"
test -s "$AVD_CONFIG"
set_avd_property() {
  local key="$1"
  local value="$2"
  if grep -q "^${key}=" "$AVD_CONFIG"; then
    sed -i "s|^${key}=.*|${key}=${value}|" "$AVD_CONFIG"
  else
    printf '%s=%s\n' "$key" "$value" >> "$AVD_CONFIG"
  fi
}
set_avd_property hw.keyboard yes
set_avd_property hw.cpu.ncore 2
set_avd_property PlayStore.enabled no
cp "$AVD_CONFIG" "$EVIDENCE_DIR/avd-config.ini"

"$ADB_BIN" start-server
EMULATOR_ARGS=(
  -avd "$AVD_NAME"
  -port 5554
  -no-window
  -gpu swiftshader_indirect
  -no-snapshot
  -noaudio
  -no-boot-anim
)
case "$(uname -m)" in
  x86_64|amd64)
    echo 'The ARM64 guest cannot use x86 KVM; launching with software CPU emulation.'
    EMULATOR_ARGS+=(-accel off)
    ;;
  aarch64|arm64)
    if [[ -r /dev/kvm && -w /dev/kvm ]]; then
      echo 'ARM64 KVM is available; launching the ARM64 guest with hardware acceleration.'
    else
      echo 'ARM64 KVM is unavailable; launching the guest with software CPU emulation.'
      EMULATOR_ARGS+=(-accel off)
    fi
    ;;
  *)
    echo "Unsupported emulator host architecture for the ARM64 probe: $(uname -m)." >&2
    exit 1
    ;;
esac
"$EMULATOR_BIN" "${EMULATOR_ARGS[@]}" > "$EMULATOR_LOG" 2>&1 &
EMULATOR_PID=$!
printf 'Started ARM64 emulator process %s.\n' "$EMULATOR_PID"

booted=false
for attempt in $(seq 1 300); do
  device_state="$("$ADB_BIN" devices | awk -v serial="$SERIAL" '$1 == serial { print $2; exit }' || true)"
  boot_completed=""
  if [[ "$device_state" == 'device' ]]; then
    boot_completed="$("$ADB_BIN" -s "$SERIAL" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r' || true)"
  fi
  if [[ "$device_state" == 'device' && "$boot_completed" == '1' ]]; then
    sleep 5
    stable_state="$("$ADB_BIN" devices | awk -v serial="$SERIAL" '$1 == serial { print $2; exit }' || true)"
    stable_boot="$("$ADB_BIN" -s "$SERIAL" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r' || true)"
    if [[ "$stable_state" == 'device' && "$stable_boot" == '1' ]]; then
      booted=true
      break
    fi
    printf 'ARM64 emulator ADB did not remain stable after boot (state=%s, boot_completed=%s).\n' \
      "${stable_state:-missing}" "${stable_boot:-unavailable}"
  fi
  if ! kill -0 "$EMULATOR_PID" 2>/dev/null; then
    echo 'The ARM64 Android emulator process exited before boot completed.' >&2
    exit 1
  fi
  if (( attempt % 15 == 0 )); then
    printf 'Waiting for Android API %s ARM64 emulator boot; state=%s, boot_completed=%s.\n' \
      "$API_LEVEL" "${device_state:-missing}" "${boot_completed:-unavailable}"
  fi
  sleep 2
done
if [[ "$booted" != true ]]; then
  echo "The Android API ${API_LEVEL} ARM64 emulator did not remain online with boot_completed=1 within 600 seconds." >&2
  exit 1
fi

abi_list="$("$ADB_BIN" -s "$SERIAL" shell getprop ro.product.cpu.abilist | tr -d '\r')"
primary_abi="$("$ADB_BIN" -s "$SERIAL" shell getprop ro.product.cpu.abi | tr -d '\r')"
printf 'Android API: %s\nPrimary guest ABI: %s\nGuest ABI list: %s\n' \
  "$("$ADB_BIN" -s "$SERIAL" shell getprop ro.build.version.sdk | tr -d '\r')" \
  "$primary_abi" "$abi_list"
if [[ "$primary_abi" != 'arm64-v8a' || ",$abi_list," != *',arm64-v8a,'* ]]; then
  echo "The emulator guest did not boot as native arm64-v8a: primary='$primary_abi', list='$abi_list'." >&2
  exit 1
fi
{
  printf 'host_arch=%s\n' "$(uname -m)"
  printf 'api=%s\n' "$API_LEVEL"
  printf 'primary_guest_abi=%s\n' "$primary_abi"
  printf 'guest_abi_list=%s\n' "$abi_list"
  printf 'device_model=%s\n' "$("$ADB_BIN" -s "$SERIAL" shell getprop ro.product.model | tr -d '\r')"
} > "$EVIDENCE_DIR/device-properties.txt"
"$ADB_BIN" devices -l > "$EVIDENCE_DIR/adb-devices.txt"
"$ADB_BIN" -s "$SERIAL" shell settings put global window_animation_scale 0.0
"$ADB_BIN" -s "$SERIAL" shell settings put global transition_animation_scale 0.0
"$ADB_BIN" -s "$SERIAL" shell settings put global animator_duration_scale 0.0

export SOLARWORLD_ANDROID_DEBUG_APK="${SOLARWORLD_ANDROID_DEBUG_APK:-build/android/solarworld-mobile-debug.apk}"
export SOLARWORLD_ANDROID_COMPATIBILITY_APK="${SOLARWORLD_ANDROID_COMPATIBILITY_APK:-build/android/solarworld-compatibility-debug.apk}"
export SOLARWORLD_ANDROID_EXPECTED_ABI='arm64-v8a'
export SOLARWORLD_ANDROID_ENABLE_TALKBACK="${SOLARWORLD_ANDROID_ENABLE_TALKBACK:-false}"
export SOLARWORLD_ANDROID_PERFORMANCE_OUTPUT_DIR="$EVIDENCE_DIR/performance"
bash "$ROOT/tools/ci/test_android_emulator.sh"

if [[ -s "$RUNNER_TEMP/solarworld-compatibility-runtime.log" ]]; then
  cp "$RUNNER_TEMP/solarworld-compatibility-runtime.log" "$EVIDENCE_DIR/compatibility-runtime.log"
fi
if [[ -s "$RUNNER_TEMP/solarworld-accessibility-tree.xml" ]]; then
  cp "$RUNNER_TEMP/solarworld-accessibility-tree.xml" "$EVIDENCE_DIR/accessibility-tree.xml"
fi
"$ADB_BIN" -s "$SERIAL" logcat -d -t 1200 > "$EVIDENCE_DIR/logcat-after-qa.txt"
printf 'Offline ARM64 Mobile and Compatibility APK installation, UIAutomator-driven save/panel interaction, 15-second Android background/resume lifecycle, and cold-relaunch save restoration passed on API %s. Evidence: %s\n' \
  "$API_LEVEL" "$EVIDENCE_DIR"
