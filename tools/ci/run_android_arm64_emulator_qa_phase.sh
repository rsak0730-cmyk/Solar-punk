#!/usr/bin/env bash
# Execute one functional phase; the caller owns the stage deadline and evidence record.
set -Eeuo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
source "$ROOT/tools/versions.env"
: "${ANDROID_HOME:?ANDROID_HOME must be configured by setup-android}"
RUNNER_TEMP="${RUNNER_TEMP:-/tmp}"
EVIDENCE_DIR="${SOLARWORLD_ANDROID_QA_EVIDENCE_DIR:-$RUNNER_TEMP/solarworld-arm64-emulator-evidence}"
SERIAL="${ANDROID_SERIAL:-emulator-5554}"
API_LEVEL=35
SYSTEM_IMAGE="system-images;android-${API_LEVEL};google_apis;arm64-v8a"
AVD_NAME="solarworld-api${API_LEVEL}-arm64"
ANDROID_AVD_HOME="${ANDROID_AVD_HOME:-$RUNNER_TEMP/android-avd}"
SDKMANAGER_BIN="$(command -v sdkmanager || true)"
AVDMANAGER_BIN="$(command -v avdmanager || true)"
EMULATOR_BIN="$ANDROID_HOME/emulator/emulator"
ADB_BIN="$ANDROID_HOME/platform-tools/adb"
ADB_TIMEOUT_SECONDS="${SOLARWORLD_ANDROID_ADB_TIMEOUT_SECONDS:-20}"
STAGE="${1:-}"

mkdir -p "$EVIDENCE_DIR"
export ANDROID_AVD_HOME ANDROID_SERIAL="$SERIAL"

record_failure() {
  local failure_class="$1"
  local message="$2"
  python3 - "$EVIDENCE_DIR/failure.json" "$STAGE" "$failure_class" "$message" <<'PY'
import json
import sys
from datetime import datetime, timezone
from pathlib import Path

path = Path(sys.argv[1])
if path.exists():
    raise SystemExit(0)  # Keep the earliest, original failure as the primary record.
record = {
    "stage": sys.argv[2],
    "failure_class": sys.argv[3],
    "message": sys.argv[4],
    "recorded_at_utc": datetime.now(timezone.utc).isoformat(timespec="seconds"),
}
path.write_text(json.dumps(record, indent=2) + "\n", encoding="utf-8")
PY
}

fail_infrastructure() {
  local message="$1"
  local failure_class=infrastructure_failure
  if [[ "$message" == *'INFRASTRUCTURE_COMMAND_TIMEOUT:'* ]]; then
    failure_class=infrastructure_command_timeout
  else
    failure_class=infrastructure_failure
  fi
  record_failure "$failure_class" "$message"
  if [[ "$failure_class" == infrastructure_command_timeout ]]; then
    printf '%s\n' "$message" >&2
    exit 124
  fi
  printf 'INFRASTRUCTURE_FAILURE: %s\n' "$message" >&2
  exit 1
}

adb_host() {
  local status=0
  if timeout --foreground --signal=TERM --kill-after=5s \
    "${ADB_TIMEOUT_SECONDS}s" "$ADB_BIN" "$@"; then
    return 0
  else
    status=$?
  fi
  if [[ "$status" -eq 124 || "$status" -eq 137 ]]; then
    printf 'INFRASTRUCTURE_COMMAND_TIMEOUT: adb %q exceeded %ss.\n' \
      "$1" "$ADB_TIMEOUT_SECONDS" >&2
  fi
  return "$status"
}

adb_guest() {
  local status=0
  if timeout --foreground --signal=TERM --kill-after=5s \
    "${ADB_TIMEOUT_SECONDS}s" "$ADB_BIN" -s "$SERIAL" "$@"; then
    return 0
  else
    status=$?
  fi
  if [[ "$status" -eq 124 || "$status" -eq 137 ]]; then
    printf 'INFRASTRUCTURE_COMMAND_TIMEOUT: adb -s %s %q exceeded %ss.\n' \
      "$SERIAL" "$1" "$ADB_TIMEOUT_SECONDS" >&2
  fi
  return "$status"
}

configure_avd() {
  local config="$ANDROID_AVD_HOME/$AVD_NAME.avd/config.ini"
  local key value status=0
  if [[ -z "$AVDMANAGER_BIN" ]]; then
    fail_infrastructure 'Android avdmanager is not installed or not on PATH.'
  fi
  mkdir -p "$ANDROID_AVD_HOME"
  if printf 'no\n' | timeout --foreground --signal=TERM --kill-after=10s 90s \
    "$AVDMANAGER_BIN" create avd --force --name "$AVD_NAME" \
      --package "$SYSTEM_IMAGE" --device pixel_6 \
      > "$EVIDENCE_DIR/avd-create.log" 2>&1; then
    :
  else
    status=$?
    cat "$EVIDENCE_DIR/avd-create.log" >&2 || true
    if [[ "$status" -eq 124 || "$status" -eq 137 ]]; then
      fail_infrastructure 'INFRASTRUCTURE_COMMAND_TIMEOUT: avdmanager create avd exceeded its 90-second deadline.'
    fi
    fail_infrastructure 'avdmanager could not create the API 35 ARM64 virtual device.'
  fi
  if [[ ! -s "$config" ]]; then
    fail_infrastructure "AVD config was not created at $config."
  fi
  for pair in 'hw.keyboard yes' 'hw.cpu.ncore 2' 'PlayStore.enabled no'; do
    read -r key value <<< "$pair"
    python3 - "$config" "$key" "$value" <<'PY'
import sys
from pathlib import Path

path = Path(sys.argv[1])
key, value = sys.argv[2:]
lines = path.read_text(encoding="utf-8").splitlines()
replacement = f"{key}={value}"
for index, line in enumerate(lines):
    if line.startswith(f"{key}="):
        lines[index] = replacement
        break
else:
    lines.append(replacement)
path.write_text("\n".join(lines) + "\n", encoding="utf-8")
PY
  done
  cp "$config" "$EVIDENCE_DIR/avd-config.ini"
  printf 'Created AVD %s with API %s ARM64 image.\n' "$AVD_NAME" "$API_LEVEL"
}

boot_guest() {
  local host_arch state boot_completed device_list pid elapsed last_heartbeat
  host_arch="$(uname -m)"
  if [[ "$host_arch" != 'arm64' && "$host_arch" != 'aarch64' ]]; then
    fail_infrastructure "The ARM64 Android guest requires a native ARM64 emulator host; found $host_arch."
  fi
  if [[ -z "$SDKMANAGER_BIN" || ! -x "$EMULATOR_BIN" || ! -x "$ADB_BIN" ]]; then
    fail_infrastructure "Android SDK incomplete: sdkmanager='$SDKMANAGER_BIN', emulator='$EMULATOR_BIN', adb='$ADB_BIN'."
  fi
  if [[ ! -d "$ANDROID_HOME/system-images/android-${API_LEVEL}/google_apis/arm64-v8a" ]]; then
    fail_infrastructure "Required system image is absent: $SYSTEM_IMAGE."
  fi
  for apk in "${SOLARWORLD_ANDROID_DEBUG_APK:-build/android/solarworld-mobile-debug.apk}" \
    "${SOLARWORLD_ANDROID_COMPATIBILITY_APK:-build/android/solarworld-compatibility-debug.apk}"; do
    [[ -s "$ROOT/$apk" ]] || fail_infrastructure "Required ARM64 APK is missing before guest boot: $apk."
  done
  uname -a > "$EVIDENCE_DIR/host-uname.txt"
  if command -v lscpu >/dev/null 2>&1; then
    lscpu > "$EVIDENCE_DIR/host-cpu.txt"
  fi
  configure_avd
  if adb_host start-server; then
    :
  else
    local status=$?
    if [[ "$status" -eq 124 || "$status" -eq 137 ]]; then
      fail_infrastructure 'INFRASTRUCTURE_COMMAND_TIMEOUT: ADB server startup exceeded its command deadline.'
    fi
    fail_infrastructure 'ADB server did not start on the native ARM64 host.'
  fi

  : > "$EVIDENCE_DIR/emulator-startup.log"
  pid="$(python3 - "$EMULATOR_BIN" "$AVD_NAME" "$EVIDENCE_DIR/emulator-startup.log" <<'PY'
import subprocess
import sys
from pathlib import Path

executable, avd_name, log_path = sys.argv[1:]
arguments = [
    executable,
    "-avd", avd_name,
    "-port", "5554",
    "-no-window",
    "-gpu", "swiftshader_indirect",
    "-no-snapshot",
    "-wipe-data",
    "-noaudio",
    "-no-boot-anim",
    "-show-kernel",
    "-verbose",
    "-accel", "auto",
]
with Path(log_path).open("ab", buffering=0) as log:
    process = subprocess.Popen(
        arguments,
        stdin=subprocess.DEVNULL,
        stdout=log,
        stderr=subprocess.STDOUT,
        start_new_session=True,
    )
print(process.pid)
PY
)"
  printf '%s\n' "$pid" > "$EVIDENCE_DIR/emulator.pid"
  printf 'Started native ARM64 Android guest PID %s; boot deadline is 450 seconds.\n' "$pid"

  SECONDS=0 # The guest-readiness deadline starts after AVD setup and emulator launch.
  last_heartbeat=0
  while (( SECONDS < 450 )); do
    if ! kill -0 "$pid" 2>/dev/null; then
      tail -n 80 "$EVIDENCE_DIR/emulator-startup.log" >&2 || true
      fail_infrastructure 'The emulator process exited before the ARM64 guest reported boot completion.'
    fi
    if ! device_list="$(adb_host devices -l 2>&1)"; then
      fail_infrastructure "ADB host transport query failed during guest boot: $device_list"
    fi
    state="$(awk -v serial="$SERIAL" '$1 == serial { print $2; exit }' <<< "$device_list")"
    case "$state" in
      device)
        if boot_completed="$(adb_guest shell getprop sys.boot_completed 2>&1)"; then
          boot_completed="$(tr -d '\r' <<< "$boot_completed")"
          if [[ "$boot_completed" == '1' ]]; then
            printf 'ARM64 guest boot completed at %s (ADB state=device).\n' \
              "$(date -u +'%Y-%m-%dT%H:%M:%SZ')"
            return 0
          fi
        else
          local status=$?
          if [[ "$status" -eq 124 || "$status" -eq 137 ]]; then
            fail_infrastructure 'INFRASTRUCTURE_COMMAND_TIMEOUT: ADB getprop exceeded its command deadline while waiting for guest boot.'
          fi
          if ! grep -Eiq 'device offline|device not found|error: closed' \
            <<< "$boot_completed"; then
            fail_infrastructure "Unexpected ADB failure during boot readiness: $boot_completed"
          fi
          printf 'Expected transient ADB startup state while the Android guest boots: %s\n' \
            "${boot_completed//$'\n'/ }"
        fi
        ;;
      ''|offline)
        # Missing/offline ADB transport is transient only during the bounded emulator boot window.
        ;;
      unauthorized)
        fail_infrastructure 'The emulator reported an unauthorized ADB transport; the workflow does not retry authorization failures.'
        ;;
      *)
        fail_infrastructure "Unexpected ADB device state during guest boot: '${state:-missing}'."
        ;;
    esac
    elapsed=$SECONDS
    if (( elapsed - last_heartbeat >= 30 )); then
      printf 'Guest boot in progress at %ss; adb_state=%s.\n' "$elapsed" "${state:-missing}"
      last_heartbeat=$elapsed
    fi
    sleep 5
  done
  record_failure infrastructure_timeout 'The ARM64 guest did not report sys.boot_completed=1 within the 450-second boot deadline.'
  echo 'INFRASTRUCTURE_TIMEOUT: ARM64 guest boot exceeded 450 seconds; no app tests were started.' >&2
  exit 86
}

verify_guest() {
  local state device_list boot_completed api primary_abi abi_list model stable_boot status
  if ! device_list="$(adb_host devices -l 2>&1)"; then
    fail_infrastructure "ADB could not enumerate the booted guest: $device_list"
  fi
  state="$(awk -v serial="$SERIAL" '$1 == serial { print $2; exit }' <<< "$device_list")"
  if [[ "$state" != 'device' ]]; then
    fail_infrastructure "Guest-ready gate failed: ADB state is '${state:-missing}', expected device. No test retry is attempted."
  fi
  if ! boot_completed="$(adb_guest shell getprop sys.boot_completed 2>&1)"; then
    fail_infrastructure "Guest-ready gate could not read sys.boot_completed: $boot_completed"
  fi
  if ! api="$(adb_guest shell getprop ro.build.version.sdk 2>&1)"; then
    fail_infrastructure "Guest-ready gate could not read API level: $api"
  fi
  if ! primary_abi="$(adb_guest shell getprop ro.product.cpu.abi 2>&1)"; then
    fail_infrastructure "Guest-ready gate could not read primary ABI: $primary_abi"
  fi
  if ! abi_list="$(adb_guest shell getprop ro.product.cpu.abilist 2>&1)"; then
    fail_infrastructure "Guest-ready gate could not read ABI list: $abi_list"
  fi
  if ! model="$(adb_guest shell getprop ro.product.model 2>&1)"; then
    fail_infrastructure "Guest-ready gate could not read device model: $model"
  fi
  sleep 5
  if ! stable_boot="$(adb_guest shell getprop sys.boot_completed 2>&1)"; then
    fail_infrastructure "Guest-ready stability check failed: $stable_boot"
  fi
  stable_boot="$(tr -d '\r' <<< "$stable_boot")"
  boot_completed="$(tr -d '\r' <<< "$boot_completed")"
  api="$(tr -d '\r' <<< "$api")"
  primary_abi="$(tr -d '\r' <<< "$primary_abi")"
  abi_list="$(tr -d '\r' <<< "$abi_list")"
  model="$(tr -d '\r' <<< "$model")"
  if [[ "$boot_completed" != '1' || "$stable_boot" != '1' ]]; then
    fail_infrastructure "Guest-ready gate requires two boot_completed=1 observations; got '$boot_completed' and '$stable_boot'."
  fi
  if [[ "$api" != "$API_LEVEL" ]]; then
    fail_infrastructure "Guest API mismatch: expected $API_LEVEL, got '$api'."
  fi
  if [[ "$primary_abi" != 'arm64-v8a' || ",$abi_list," != *',arm64-v8a,'* ]]; then
    fail_infrastructure "Guest is not native ARM64: primary='$primary_abi', abi_list='$abi_list'."
  fi
  {
    printf 'host_arch=%s\napi=%s\nprimary_guest_abi=%s\nguest_abi_list=%s\nmodel=%s\n' \
      "$(uname -m)" "$api" "$primary_abi" "$abi_list" "$model"
    printf 'verified_at_utc=%s\n' "$(date -u +'%Y-%m-%dT%H:%M:%SZ')"
    printf '\nADB devices:\n%s\n' "$device_list"
  } | tee "$EVIDENCE_DIR/guest-ready.txt"
  for setting in 'window_animation_scale 0.0' 'transition_animation_scale 0.0' 'animator_duration_scale 0.0'; do
    read -r key value <<< "$setting"
    if adb_guest shell settings put global "$key" "$value"; then
      :
    else
      status=$?
      if [[ "$status" -eq 124 || "$status" -eq 137 ]]; then
        fail_infrastructure "INFRASTRUCTURE_COMMAND_TIMEOUT: setting guest animation property '$key' exceeded its command deadline."
      fi
      fail_infrastructure "Guest-ready animation property '$key' could not be configured."
    fi
  done
  echo 'Explicit guest-ready verification passed: API 35, stable boot, native arm64-v8a primary/list ABI.'
}

run_app_phase() {
  local phase="$1"
  export SOLARWORLD_ANDROID_EXPECTED_ABI=arm64-v8a
  export SOLARWORLD_ANDROID_QA_EVIDENCE_DIR="$EVIDENCE_DIR"
  export SOLARWORLD_ANDROID_PERFORMANCE_OUTPUT_DIR="$EVIDENCE_DIR/performance"
  export SOLARWORLD_ANDROID_ADB_TIMEOUT_SECONDS="$ADB_TIMEOUT_SECONDS"
  bash "$ROOT/tools/ci/test_android_emulator.sh" "$phase"
}

case "$STAGE" in
  boot_guest) boot_guest ;;
  verify_guest) verify_guest ;;
  install_mobile) run_app_phase install ;;
  launch_mobile) run_app_phase launch ;;
  offline_lifecycle) run_app_phase offline ;;
  compatibility_smoke) run_app_phase compatibility ;;
  *)
    echo "Unknown ARM64 QA phase '$STAGE'." >&2
    exit 2
    ;;
esac
