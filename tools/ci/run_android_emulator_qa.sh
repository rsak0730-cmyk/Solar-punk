#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
source "$ROOT/tools/versions.env"
: "${ANDROID_HOME:?ANDROID_HOME must be configured by setup-android}"

API_LEVEL=35
SYSTEM_IMAGE="system-images;android-${API_LEVEL};google_apis_playstore;x86_64"
AVD_NAME="solarworld-api${API_LEVEL}-x86_64"
SERIAL="emulator-5554"
RUNNER_TEMP="${RUNNER_TEMP:-/tmp}"
SDKMANAGER_BIN="$(command -v sdkmanager || true)"
AVDMANAGER_BIN="$(command -v avdmanager || true)"
EMULATOR_BIN="$ANDROID_HOME/emulator/emulator"
ADB_BIN="$ANDROID_HOME/platform-tools/adb"
LOG="$RUNNER_TEMP/solarworld-android-emulator-runtime.log"
EMULATOR_LOG="$RUNNER_TEMP/solarworld-android-emulator-startup.log"
EMULATOR_PID=""

mkdir -p "$RUNNER_TEMP"
: > "$LOG"
: > "$EMULATOR_LOG"
exec > >(tee -a "$LOG") 2>&1

cleanup() {
  local status=$?
  trap - EXIT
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
  if [[ "$status" -ne 0 && -s "$EMULATOR_LOG" ]]; then
    printf '\n--- Android emulator startup log (tail) ---\n'
    tail -n 160 "$EMULATOR_LOG"
  fi
  exit "$status"
}
trap cleanup EXIT

if [[ -z "$SDKMANAGER_BIN" || -z "$AVDMANAGER_BIN" || ! -x "$ADB_BIN" ]]; then
  echo "Android SDK tools are incomplete: sdkmanager='$SDKMANAGER_BIN', avdmanager='$AVDMANAGER_BIN', adb='$ADB_BIN'." >&2
  exit 1
fi
printf 'Preparing Android API %s emulator from system image %s.\n' "$API_LEVEL" "$SYSTEM_IMAGE"
printf 'ANDROID_HOME=%s\nANDROID_AVD_HOME=%s\nANDROID_SERIAL=%s\n' \
  "$ANDROID_HOME" "${ANDROID_AVD_HOME:-$HOME/.android/avd}" "$SERIAL"
printf 'sdkmanager: %s\navdmanager: %s\nadb: %s\n' \
  "$SDKMANAGER_BIN" "$AVDMANAGER_BIN" "$ADB_BIN"
"$SDKMANAGER_BIN" --version

export ANDROID_AVD_HOME="${ANDROID_AVD_HOME:-$HOME/.android/avd}"
export ANDROID_SERIAL="$SERIAL"
mkdir -p "$ANDROID_AVD_HOME"

# Install and log these packages explicitly instead of relying on an opaque action bootstrap.
"$SDKMANAGER_BIN" --install \
  "emulator" \
  "platform-tools" \
  "platforms;android-${API_LEVEL}" \
  "$SYSTEM_IMAGE"
test -x "$EMULATOR_BIN"
test -x "$ADB_BIN"
test -d "$ANDROID_HOME/system-images/android-${API_LEVEL}/google_apis_playstore/x86_64"

"$SDKMANAGER_BIN" --list_installed | grep -E \
  '(^|[[:space:]])(emulator|platform-tools|platforms;android-35|system-images;android-35;google_apis_playstore;x86_64)[[:space:]]*\|'

# Use the Pixel 6 profile (id 43 in the Android SDK's device catalog).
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
printf 'AVD configuration: %s\n' "$AVD_CONFIG"
grep -E '^(avd\.ini\.displayname|hw\.keyboard|hw\.cpu\.ncore|hw\.device\.name|hw\.device\.manufacturer)=' "$AVD_CONFIG" || true

EMULATOR_ARGS=(
  -avd "$AVD_NAME"
  -port 5554
  -no-window
  -gpu swiftshader_indirect
  -no-snapshot
  -noaudio
  -no-boot-anim
)
if [[ -r /dev/kvm && -w /dev/kvm ]]; then
  echo 'KVM is available; launching with hardware acceleration.'
else
  echo 'KVM is unavailable; launching with the emulator software-acceleration fallback.'
  EMULATOR_ARGS+=(-accel off)
fi
"$EMULATOR_BIN" "${EMULATOR_ARGS[@]}" > "$EMULATOR_LOG" 2>&1 &
EMULATOR_PID=$!
printf 'Started emulator process %s.\n' "$EMULATOR_PID"

booted=false
for _ in $(seq 1 300); do
  if [[ "$("$ADB_BIN" -s "$SERIAL" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r' || true)" == "1" ]]; then
    booted=true
    break
  fi
  if ! kill -0 "$EMULATOR_PID" 2>/dev/null; then
    echo 'The Android emulator process exited before boot completed.' >&2
    exit 1
  fi
  sleep 2
done
if [[ "$booted" != true ]]; then
  echo 'The Android API 35 emulator did not finish booting within 600 seconds.' >&2
  exit 1
fi

printf 'Android emulator booted: API %s; ABI list: %s\n' \
  "$API_LEVEL" \
  "$("$ADB_BIN" -s "$SERIAL" shell getprop ro.product.cpu.abilist | tr -d '\r')"
"$ADB_BIN" -s "$SERIAL" shell input keyevent 82
"$ADB_BIN" -s "$SERIAL" shell settings put global window_animation_scale 0.0
"$ADB_BIN" -s "$SERIAL" shell settings put global transition_animation_scale 0.0
"$ADB_BIN" -s "$SERIAL" shell settings put global animator_duration_scale 0.0

bash "$ROOT/tools/ci/test_android_emulator.sh"
