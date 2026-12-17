#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
source "$ROOT/tools/versions.env"
: "${ANDROID_HOME:?ANDROID_HOME must be configured by setup-android}"
PACKAGE_ID="com.solarworld.game"
TALKBACK_PACKAGE="com.google.android.marvin.talkback"
TALKBACK_COMPONENT="$TALKBACK_PACKAGE/com.google.android.marvin.talkback.TalkBackService"
DEBUG_APK="${SOLARWORLD_ANDROID_DEBUG_APK:-$ROOT/build/android/solarworld-mobile-x86_64-debug.apk}"
COMPATIBILITY_APK="${SOLARWORLD_ANDROID_COMPATIBILITY_APK:-$ROOT/build/android/solarworld-compatibility-x86_64-debug.apk}"
EXPECTED_ABI="${SOLARWORLD_ANDROID_EXPECTED_ABI:-x86_64}"
ENABLE_TALKBACK="${SOLARWORLD_ANDROID_ENABLE_TALKBACK:-true}"
SUSPEND_SECONDS="${SOLARWORLD_ANDROID_SUSPEND_SECONDS:-10}"
SERIAL="${ANDROID_SERIAL:-emulator-5554}"
ADB_BIN="$ANDROID_HOME/platform-tools/adb"
ADB_TIMEOUT_SECONDS="${SOLARWORLD_ANDROID_ADB_TIMEOUT_SECONDS:-20}"
ADB=(adb)
RUNNER_TEMP="${RUNNER_TEMP:-/tmp}"
QA_EVIDENCE_DIR="${SOLARWORLD_ANDROID_QA_EVIDENCE_DIR:-$RUNNER_TEMP/solarworld-android-qa-evidence}"
PERFORMANCE_OUTPUT_DIR="${SOLARWORLD_ANDROID_PERFORMANCE_OUTPUT_DIR:-$QA_EVIDENCE_DIR/performance}"
QA_PHASE="${1:-all}"

adb() {
  local status=0
  if timeout --foreground --signal=TERM --kill-after=5s \
    "${ADB_TIMEOUT_SECONDS}s" "$ADB_BIN" -s "$SERIAL" "$@"; then
    return 0
  else
    status=$?
  fi
  if [[ "$status" -eq 124 || "$status" -eq 137 ]]; then
    local timeout_message="INFRASTRUCTURE_COMMAND_TIMEOUT: adb -s $SERIAL $1 exceeded ${ADB_TIMEOUT_SECONDS}s."
    mkdir -p "$QA_EVIDENCE_DIR" 2>/dev/null || true
    printf '%s\n' "$timeout_message" >> "$QA_EVIDENCE_DIR/adb-timeouts-${QA_PHASE}.log" 2>/dev/null || true
    printf '%s\n' "$timeout_message" >&2
  fi
  return "$status"
}

capture_phase_diagnostics() {
  local original_status=$?
  trap - EXIT
  mkdir -p "$QA_EVIDENCE_DIR" || exit "$original_status"
  local label="${QA_PHASE//[^a-zA-Z0-9_-]/_}"
  local base="$QA_EVIDENCE_DIR/android-${label}"
  local pid_file="$QA_EVIDENCE_DIR/app.pid"
  local pid=''

  if timeout --foreground --signal=TERM --kill-after=5s "${ADB_TIMEOUT_SECONDS}s" \
    "$ADB_BIN" -s "$SERIAL" logcat -b all -d -v threadtime -t 5000 \
    > "$base-system.log" 2>&1; then
    :
  else
    printf 'Best-effort system logcat capture failed with status %s.\n' "$?" >> "$base-system.log"
  fi
  if timeout --foreground --signal=TERM --kill-after=5s "${ADB_TIMEOUT_SECONDS}s" \
    "$ADB_BIN" -s "$SERIAL" logcat -b crash -d -v threadtime -t 3000 \
    > "$base-crash.log" 2>&1; then
    :
  else
    printf 'Best-effort crash-buffer capture failed with status %s.\n' "$?" >> "$base-crash.log"
  fi
  if timeout --foreground --signal=TERM --kill-after=5s "${ADB_TIMEOUT_SECONDS}s" \
    "$ADB_BIN" -s "$SERIAL" shell pidof "$PACKAGE_ID" \
    > "$QA_EVIDENCE_DIR/${label}-current-pid.txt" 2>&1; then
    pid="$(tr -d '\r' < "$QA_EVIDENCE_DIR/${label}-current-pid.txt" | awk '{print $1}')"
  fi
  if [[ -z "$pid" && -s "$pid_file" ]]; then
    pid="$(head -n 1 "$pid_file")"
  fi
  if [[ "$pid" =~ ^[0-9]+$ ]]; then
    printf '%s\n' "$pid" > "$pid_file"
    if timeout --foreground --signal=TERM --kill-after=5s "${ADB_TIMEOUT_SECONDS}s" \
      "$ADB_BIN" -s "$SERIAL" logcat -b all -d -v threadtime --pid "$pid" -t 3000 \
      > "$base-application.log" 2>&1; then
      :
    else
      printf 'Best-effort PID-filtered application log capture failed with status %s.\n' \
        "$?" >> "$base-application.log"
    fi
  else
    printf 'No current or previously recorded application PID was available.\n' \
      > "$base-application.log"
  fi
  exit "$original_status"
}
trap capture_phase_diagnostics EXIT

if [[ "$EXPECTED_ABI" != "x86_64" && "$EXPECTED_ABI" != "arm64-v8a" ]]; then
  echo "Unsupported Android emulator ABI expectation: $EXPECTED_ABI" >&2
  exit 2
fi
if [[ "$ENABLE_TALKBACK" != "true" && "$ENABLE_TALKBACK" != "false" ]]; then
  echo "SOLARWORLD_ANDROID_ENABLE_TALKBACK must be true or false." >&2
  exit 2
fi
if [[ ! "$SUSPEND_SECONDS" =~ ^[1-9][0-9]*$ ]]; then
  echo "SOLARWORLD_ANDROID_SUSPEND_SECONDS must be a positive integer." >&2
  exit 2
fi
if [[ ! "$ADB_TIMEOUT_SECONDS" =~ ^[1-9][0-9]*$ ]]; then
  echo "SOLARWORLD_ANDROID_ADB_TIMEOUT_SECONDS must be a positive integer." >&2
  exit 2
fi

for artifact in "$DEBUG_APK" "$COMPATIBILITY_APK"; do
  if [[ ! -s "$artifact" ]]; then
    echo "Required emulator-test APK is missing: $artifact" >&2
    exit 1
  fi
done

verify_test_device() {
  local state boot_completed abi_list api_level
  state="$("${ADB[@]}" devices | awk -v serial="$SERIAL" '$1 == serial { print $2; exit }')"
  if [[ "$state" != "device" ]]; then
    echo "INFRASTRUCTURE_FAILURE: Android emulator ADB state is '${state:-missing}', expected device." >&2
    return 1
  fi
  boot_completed="$("${ADB[@]}" shell getprop sys.boot_completed | tr -d '\r')"
  if [[ "$boot_completed" != "1" ]]; then
    echo "INFRASTRUCTURE_FAILURE: Android emulator boot_completed='$boot_completed', expected 1." >&2
    return 1
  fi
  abi_list="$("${ADB[@]}" shell getprop ro.product.cpu.abilist | tr -d '\r')"
  api_level="$("${ADB[@]}" shell getprop ro.build.version.sdk | tr -d '\r')"
  printf 'Emulator API: %s\nEmulator ABI list: %s\n' "$api_level" "$abi_list"
  if [[ ",$abi_list," != *",$EXPECTED_ABI,"* ]]; then
    echo "INFRASTRUCTURE_FAILURE: emulator does not advertise expected guest ABI $EXPECTED_ABI." >&2
    return 1
  fi
}

wait_for_app() {
  for _ in $(seq 1 90); do
    if "${ADB[@]}" shell pidof "$PACKAGE_ID" >/dev/null 2>&1; then
      return 0
    fi
    sleep 1
  done
  mkdir -p "$QA_EVIDENCE_DIR"
  "${ADB[@]}" logcat -d -b all -v threadtime -t 2500 > "$QA_EVIDENCE_DIR/app-startup.log"
  cat "$QA_EVIDENCE_DIR/app-startup.log" >&2
  echo "APPLICATION_FAILURE: SolarWorld did not remain running on the Android emulator." >&2
  return 1
}

enable_talkback() {
  local installed_packages
  installed_packages="$("${ADB[@]}" shell pm list packages | tr -d '\r')"
  if ! grep -Fxq "package:$TALKBACK_PACKAGE" <<<"$installed_packages"; then
    "${ADB[@]}" shell pm install-existing --user 0 "$TALKBACK_PACKAGE" >/dev/null 2>&1 || true
    installed_packages="$("${ADB[@]}" shell pm list packages | tr -d '\r')"
  fi
  if ! grep -Fxq "package:$TALKBACK_PACKAGE" <<<"$installed_packages"; then
    printf '%s\n' "$installed_packages" | grep -i 'talkback\\|accessibility' || true
    echo "The Google Play emulator image does not provide the TalkBack package." >&2
    return 1
  fi
  if ! "${ADB[@]}" shell pm grant "$TALKBACK_PACKAGE" android.permission.POST_NOTIFICATIONS; then
    echo "Could not pre-grant TalkBack's notification permission before enabling the service." >&2
    return 1
  fi
  "${ADB[@]}" shell settings put secure enabled_accessibility_services "$TALKBACK_COMPONENT"
  "${ADB[@]}" shell settings put secure accessibility_enabled 1
  local enabled_services=""
  local accessibility_enabled=""
  for _ in $(seq 1 30); do
    enabled_services="$("${ADB[@]}" shell settings get secure enabled_accessibility_services | tr -d '\r')"
    accessibility_enabled="$("${ADB[@]}" shell settings get secure accessibility_enabled | tr -d '\r')"
    if [[ "$enabled_services" == *"$TALKBACK_PACKAGE"* && "$accessibility_enabled" == "1" ]]; then
      break
    fi
    sleep 1
  done
  local touch_exploration_enabled=""
  for _ in $(seq 1 30); do
    touch_exploration_enabled="$("${ADB[@]}" shell settings get secure touch_exploration_enabled | tr -d '\r')"
    if [[ "$enabled_services" == *"$TALKBACK_PACKAGE"* \
      && "$accessibility_enabled" == "1" \
      && "$touch_exploration_enabled" == "1" ]]; then
      break
    fi
    if [[ "$touch_exploration_enabled" != "1" ]]; then
      "${ADB[@]}" shell settings put secure touch_exploration_enabled 1
    fi
    sleep 1
  done
  if [[ "$accessibility_enabled" != "1" \
    || "$touch_exploration_enabled" != "1" \
    || "$enabled_services" != *"$TALKBACK_PACKAGE"* ]]; then
    "${ADB[@]}" shell dumpsys accessibility > "$QA_EVIDENCE_DIR/accessibility-service-failure.txt"
    cat "$QA_EVIDENCE_DIR/accessibility-service-failure.txt" >&2
    echo "TalkBack did not become an enabled Android accessibility service." >&2
    return 1
  fi
  for _ in $(seq 1 30); do
    "${ADB[@]}" shell dumpsys accessibility > "$QA_EVIDENCE_DIR/accessibility-service.txt"
    if grep -Fq "$TALKBACK_PACKAGE" "$QA_EVIDENCE_DIR/accessibility-service.txt"; then
      echo "TalkBack is enabled before app input and save verification."
      return 0
    fi
    sleep 1
  done
  cat "$QA_EVIDENCE_DIR/accessibility-service.txt" >&2
  echo "Android AccessibilityManager did not report the enabled TalkBack service." >&2
  return 1
}

tap_at_coordinates() {
  local x="$1"
  local y="$2"
  if [[ "$("${ADB[@]}" shell settings get secure touch_exploration_enabled | tr -d '\r')" == "1" ]]; then
    # Keep TalkBack's explore-and-activate taps in one adb shell call and within its double-tap window.
    "${ADB[@]}" shell "input tap $x $y; sleep 0.12; input tap $x $y"
  else
    "${ADB[@]}" shell input tap "$x" "$y"
  fi
}

dismiss_android_startup_prompts() {
  local device_tree="/sdcard/solarworld-system-ui.xml"
  local host_tree="$RUNNER_TEMP/solarworld-system-ui.xml"
  for _ in $(seq 1 4); do
    sleep 1
    if ! "${ADB[@]}" shell uiautomator dump --compressed "$device_tree" >/dev/null 2>&1 \
      || ! "${ADB[@]}" pull "$device_tree" "$host_tree" >/dev/null 2>&1; then
      echo "Could not inspect Android startup prompts."
      return 0
    fi
    local prompt
    if ! prompt="$(python3 - "$host_tree" <<'PY'
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

root = ET.parse(Path(sys.argv[1])).getroot()
nodes = list(root.iter("node"))
labels = [node.attrib.get("text", "").strip() for node in nodes]
joined_labels = " ".join(labels).lower()
if "accessibility suite" in joined_labels and "notification" in joined_labels:
    actions = {"don't allow", "don’t allow"}
    target = next((node for node in nodes if node.attrib.get("text", "").strip().lower() in actions), None)
    prompt_kind = "talkback-notifications"
else:
    target = next((node for node in nodes if node.attrib.get("text", "").strip() == "Got it"), None)
    prompt_kind = "fullscreen"
if target is None:
    raise SystemExit(0)
bounds = re.fullmatch(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", target.attrib.get("bounds", ""))
if bounds is None:
    print(f"System prompt action has no usable bounds: {target.attrib}", file=sys.stderr)
    raise SystemExit(1)
left, top, right, bottom = (int(value) for value in bounds.groups())
print(prompt_kind, (left + right) // 2, (top + bottom) // 2)
PY
)"; then
      return 1
    fi
    if [[ -z "$prompt" ]]; then
      echo "No Android startup prompt remains."
      return 0
    fi
    local prompt_kind x y
    read -r prompt_kind x y <<< "$prompt"
    if [[ "$prompt_kind" == "talkback-notifications" ]]; then
      printf 'Dismissing the optional TalkBack notification permission prompt at %s,%s.\n' "$x" "$y"
    else
      printf 'Dismissing the Android fullscreen confirmation at %s,%s.\n' "$x" "$y"
    fi
    tap_at_coordinates "$x" "$y"
  done
  echo "Android startup prompts did not clear after four dismissals." >&2
  return 1
}

launch_app() {
  "${ADB[@]}" shell monkey -p "$PACKAGE_ID" -c android.intent.category.LAUNCHER 1
  wait_for_app
  dismiss_android_startup_prompts
}

wait_for_accessible_game_hud() {
  local device_tree="/sdcard/solarworld-game-ready.xml"
  local host_tree="$RUNNER_TEMP/solarworld-game-ready.xml"
  for _ in $(seq 1 60); do
    if "${ADB[@]}" shell uiautomator dump --compressed "$device_tree" >/dev/null 2>&1 \
      && "${ADB[@]}" pull "$device_tree" "$host_tree" >/dev/null 2>&1 \
      && grep -Fq "Save game" "$host_tree"; then
      echo "The SolarWorld HUD and accessible Save action are ready for TalkBack input."
      return 0
    fi
    sleep 1
  done
  echo "The SolarWorld HUD did not expose its accessible Save action within 60 seconds." >&2
  if [[ -f "$host_tree" ]]; then
    grep -oE 'Godot Engine|SolarWorld[^<]*|Save game[^<]*' "$host_tree" | head -n 10 >&2 || true
  fi
  return 1
}

find_save_file() {
  local attempts="${1:-30}"
  for _ in $(seq 1 "$attempts"); do
    local path
    path="$("${ADB[@]}" shell run-as "$PACKAGE_ID" find . -type f -name slot_01.json -print 2>/dev/null \
      | tr -d '\r' | grep -m1 '/saves/slot_01.json$' || true)"
    if [[ -n "$path" ]]; then
      printf '%s\n' "$path"
      return 0
    fi
    sleep 1
  done
  return 1
}

tap_accessible_control() {
  local label="$1"
  local activation_mode="${2:-talkback}"
  if [[ "$activation_mode" != "talkback" && "$activation_mode" != "once" ]]; then
    echo "Unsupported accessible-control activation mode: $activation_mode" >&2
    return 2
  fi
  local device_tree="/sdcard/solarworld-accessible-controls.xml"
  local host_tree="$RUNNER_TEMP/solarworld-accessible-controls.xml"
  "${ADB[@]}" shell uiautomator dump --compressed "$device_tree"
  "${ADB[@]}" pull "$device_tree" "$host_tree" >/dev/null
  local coordinates
  coordinates="$(python3 - "$host_tree" "$label" <<'PY'
import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

target = sys.argv[2]
root = ET.parse(Path(sys.argv[1])).getroot()
for node in root.iter("node"):
    labels = (node.attrib.get("text", "").strip(), node.attrib.get("content-desc", "").strip())
    if not any(label == target or label.startswith(f"{target}:") for label in labels):
        continue
    bounds = re.fullmatch(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", node.attrib.get("bounds", ""))
    if bounds:
        left, top, right, bottom = (int(value) for value in bounds.groups())
        print((left + right) // 2, (top + bottom) // 2)
        break
else:
    visible = [
        (node.attrib.get("text", ""), node.attrib.get("content-desc", ""), node.attrib.get("bounds", ""))
        for node in root.iter("node")
        if node.attrib.get("text") or node.attrib.get("content-desc")
    ]
    print(f"Could not find accessible control {target!r}: {visible}", file=sys.stderr)
    raise SystemExit(1)
PY
)" || return 1
  local x y
  read -r x y <<< "$coordinates"
  printf 'Activating accessible control %s at %s,%s (mode=%s).\n' \
    "$label" "$x" "$y" "$activation_mode"
  if [[ "$activation_mode" == "once" ]]; then
    "${ADB[@]}" shell input tap "$x" "$y"
  else
    tap_at_coordinates "$x" "$y"
  fi
}

camera_mode_is_visible() {
  local expected_mode="$1"
  local device_tree="/sdcard/solarworld-camera-mode.xml"
  local host_tree="$RUNNER_TEMP/solarworld-camera-mode.xml"
  "${ADB[@]}" shell uiautomator dump --compressed "$device_tree" >/dev/null 2>&1 \
    && "${ADB[@]}" pull "$device_tree" "$host_tree" >/dev/null 2>&1 \
    && grep -Fq "Camera: $expected_mode" "$host_tree"
}

wait_for_camera_mode_briefly() {
  local expected_mode="$1"
  for _ in $(seq 1 8); do
    if camera_mode_is_visible "$expected_mode"; then
      return 0
    fi
    sleep 0.25
  done
  return 1
}

activate_camera_control() {
  local expected_mode="$1"
  # blindly sending a double tap can change mode twice, so ARM64 sends one.
  tap_accessible_control "Camera view" once
  if wait_for_camera_mode_briefly "$expected_mode"; then
    echo "One accessible camera tap reached $expected_mode."
    return 0
  fi
  if [[ "$ENABLE_TALKBACK" == "true" ]]; then
    # With touch exploration enabled, the first tap is focus and this second
    # event is the planned TalkBack activation—not a retry of the app assertion.
    echo 'TalkBack focused the camera control; sending its required activation tap.'
    tap_accessible_control "Camera view" once
  fi
  wait_for_camera_mode "$expected_mode"
}

wait_for_camera_mode() {
  local expected_mode="$1"
  local device_tree="/sdcard/solarworld-camera-mode.xml"
  local host_tree="$RUNNER_TEMP/solarworld-camera-mode.xml"
  for _ in $(seq 1 30); do
    if "${ADB[@]}" shell uiautomator dump --compressed "$device_tree" >/dev/null 2>&1 \
      && "${ADB[@]}" pull "$device_tree" "$host_tree" >/dev/null 2>&1 \
      && grep -Fq "Camera: $expected_mode" "$host_tree"; then
      printf 'Observed Android UI camera mode: %s.\n' "$expected_mode"
      return 0
    fi
    sleep 1
  done
  echo "The Android UI did not report camera mode '$expected_mode'." >&2
  if [[ -f "$host_tree" ]]; then
    echo "Accessibility node details for camera-related controls:" >&2
    python3 - "$host_tree" <<'PY' >&2
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

root = ET.parse(Path(sys.argv[1])).getroot()
for node in root.iter("node"):
    text = node.attrib.get("text", "").strip()
    description = node.attrib.get("content-desc", "").strip()
    if "camera" in text.lower() or "view" in text.lower() or "camera" in description.lower():
        print({key: node.attrib.get(key, "") for key in ("text", "content-desc", "bounds", "clickable", "focusable", "focused", "selected")})
PY
  fi
  return 1
}

wait_for_resumed_activity() {
  local activity_dump="$RUNNER_TEMP/solarworld-resumed-activity.txt"
  for _ in $(seq 1 30); do
    "${ADB[@]}" shell dumpsys activity activities > "$activity_dump"
    if grep -E 'mResumedActivity|topResumedActivity' "$activity_dump" | grep -Fq "$PACKAGE_ID"; then
      echo "Android reports SolarWorld as the resumed foreground activity."
      return 0
    fi
    sleep 1
  done
  cat "$activity_dump" >&2
  echo "SolarWorld did not return to the Android foreground after resume." >&2
  return 1
}

capture_performance_snapshot() {
  local label="$1"
  mkdir -p "$PERFORMANCE_OUTPUT_DIR"
  {
    printf 'label=%s\n' "$label"
    printf 'captured_at_utc=%s\n' "$(date -u +%FT%TZ)"
    printf 'api=%s\n' "$("${ADB[@]}" shell getprop ro.build.version.sdk | tr -d '\r')"
    printf 'abi_list=%s\n' "$("${ADB[@]}" shell getprop ro.product.cpu.abilist | tr -d '\r')"
    printf 'device_model=%s\n' "$("${ADB[@]}" shell getprop ro.product.model | tr -d '\r')"
    printf 'package=%s\n' "$PACKAGE_ID"
    printf 'app_pid=%s\n' "$("${ADB[@]}" shell pidof "$PACKAGE_ID" | tr -d '\r')"
  } > "$PERFORMANCE_OUTPUT_DIR/$label-device.txt"
  "${ADB[@]}" shell dumpsys meminfo "$PACKAGE_ID" \
    > "$PERFORMANCE_OUTPUT_DIR/$label-meminfo.txt"
  "${ADB[@]}" shell dumpsys gfxinfo "$PACKAGE_ID" \
    > "$PERFORMANCE_OUTPUT_DIR/$label-gfxinfo.txt" 2>&1 || true
  "${ADB[@]}" shell dumpsys cpuinfo | grep -F "$PACKAGE_ID" \
    > "$PERFORMANCE_OUTPUT_DIR/$label-cpuinfo.txt" || true
  {
    echo "Performance snapshot ($label; diagnostic emulator data, not a device benchmark):"
    grep -E 'TOTAL PSS|TOTAL RSS|Total frames rendered|Janky frames|50th percentile|90th percentile|95th percentile|99th percentile' \
      "$PERFORMANCE_OUTPUT_DIR/$label-meminfo.txt" \
      "$PERFORMANCE_OUTPUT_DIR/$label-gfxinfo.txt" || true
  }
}

wait_for_automation_panel() {
  local device_tree="/sdcard/solarworld-automation-panel.xml"
  local host_tree="$RUNNER_TEMP/solarworld-automation-panel.xml"
  for _ in $(seq 1 15); do
    if "${ADB[@]}" shell uiautomator dump --compressed "$device_tree" >/dev/null 2>&1 \
      && "${ADB[@]}" pull "$device_tree" "$host_tree" >/dev/null 2>&1 \
      && grep -Eq 'Close Automation and Fishing management|Close automation and fishing panel' "$host_tree"; then
      echo "Android's accessibility tree reports the Automation and Fishing panel as open."
      return 0
    fi
    sleep 1
  done
  echo "The Android accessibility tree did not report the Automation and Fishing panel as open." >&2
  if [[ -f "$host_tree" ]]; then
    grep -oE 'Automation[^<]*|Close[^<]*' "$host_tree" | head -n 10 >&2 || true
  fi
  return 1
}

report_missing_save() {
  local reason="$1"
  echo "Save QA failed: $reason" >&2
  echo "Slot 1 save-file search result:" >&2
  "${ADB[@]}" shell run-as "$PACKAGE_ID" find . -type f -name slot_01.json -print 2>&1 | head -n 10 >&2 || true
  local device_tree="/sdcard/solarworld-save-failure.xml"
  local host_tree="$RUNNER_TEMP/solarworld-save-failure.xml"
  if "${ADB[@]}" shell uiautomator dump --compressed "$device_tree" >/dev/null 2>&1 \
    && "${ADB[@]}" pull "$device_tree" "$host_tree" >/dev/null 2>&1; then
    echo "Visible Android accessibility labels after the save attempt:" >&2
    python3 - "$host_tree" <<'PY' >&2
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

root = ET.parse(Path(sys.argv[1])).getroot()
labels = [
    (node.attrib.get("text", ""), node.attrib.get("content-desc", ""))
    for node in root.iter("node")
    if node.attrib.get("text") or node.attrib.get("content-desc")
]
print(labels[:60])
PY
  else
    echo "Android UIAutomator could not dump the save-screen accessibility tree." >&2
  fi
  local app_pid
  app_pid="$("${ADB[@]}" shell pidof "$PACKAGE_ID" | tr -d '\r' | awk '{print $1}')"
  if [[ -n "$app_pid" ]]; then
    echo "Recent application warnings/errors for PID $app_pid:" >&2
    "${ADB[@]}" logcat -d --pid "$app_pid" -t 300 '*:W' 2>&1 | tail -n 30 >&2 || true
  fi
}

copy_save_file() {
  local path="$1"
  local destination="$2"
  "${ADB[@]}" exec-out run-as "$PACKAGE_ID" cat "$path" > "$destination"
  test -s "$destination"
}

verify_apk_metadata() {
  local apk="$1"
  local label="$2"
  local aapt_bin="$ANDROID_HOME/build-tools/$ANDROID_BUILD_TOOLS/aapt"
  local badging package_id permissions
  if [[ ! -x "$aapt_bin" ]]; then
    echo "INFRASTRUCTURE_FAILURE: Android aapt is missing at $aapt_bin." >&2
    return 1
  fi
  bash "$ROOT/tools/ci/verify_android_apk.sh" "$apk" "$EXPECTED_ABI"
  badging="$("$aapt_bin" dump badging "$apk")"
  package_id="$(sed -n "s/^package: name='\\([^']*\\)'.*/\\1/p" <<< "$badging" | head -n 1)"
  if [[ "$package_id" != "$PACKAGE_ID" ]]; then
    echo "APPLICATION_PACKAGE_FAILURE: $label APK package ID '$package_id' differs from '$PACKAGE_ID'." >&2
    return 1
  fi
  permissions="$("$aapt_bin" dump permissions "$apk")"
  printf '%s\n' "$badging" "$permissions" > "$QA_EVIDENCE_DIR/$label-apk-metadata.txt"
  if grep -Fq 'android.permission.INTERNET' <<< "$permissions"; then
    echo "APPLICATION_PACKAGE_FAILURE: offline-first $label APK unexpectedly requests Internet permission." >&2
    return 1
  fi
  printf 'Verified %s APK package ID=%s, ABI=%s, and no Internet permission.\n' \
    "$label" "$package_id" "$EXPECTED_ABI"
}

verify_installed_package() {
  local label="$1"
  local pm_paths info_path
  mkdir -p "$QA_EVIDENCE_DIR"
  pm_paths="$("${ADB[@]}" shell pm path "$PACKAGE_ID" | tr -d '\r')"
  if ! grep -Eq '^package:.+\.apk$' <<< "$pm_paths"; then
    echo "APPLICATION_PACKAGE_FAILURE: Android package manager did not report an installed APK for $PACKAGE_ID: $pm_paths" >&2
    return 1
  fi
  info_path="$QA_EVIDENCE_DIR/$label-installed-package.txt"
  "${ADB[@]}" shell dumpsys package "$PACKAGE_ID" > "$info_path"
  if ! grep -Fq "$PACKAGE_ID" "$info_path"; then
    echo "APPLICATION_PACKAGE_FAILURE: dumpsys package did not identify $PACKAGE_ID after install." >&2
    return 1
  fi
  printf '%s\n' "$pm_paths"
  grep -m 8 -E 'Package \[|versionCode=|versionName=|primaryCpuAbi=|codePath=' "$info_path" || true
}

run_install_phase() {
  mkdir -p "$QA_EVIDENCE_DIR"
  verify_apk_metadata "$DEBUG_APK" mobile
  verify_apk_metadata "$COMPATIBILITY_APK" compatibility
  "${ADB[@]}" install -r "$DEBUG_APK"
  verify_installed_package mobile
  echo 'Mobile ARM64 APK installation and package-manager verification passed.'
}

capture_app_process_log() {
  local label="$1"
  local pid=""
  pid="$("${ADB[@]}" shell pidof "$PACKAGE_ID" | tr -d '\r' | awk '{print $1}')"
  if [[ -n "$pid" ]]; then
    printf '%s\n' "$pid" > "$QA_EVIDENCE_DIR/app.pid"
    "${ADB[@]}" logcat -d -b all --pid "$pid" -v threadtime -t 2500 \
      > "$QA_EVIDENCE_DIR/$label-application.log"
    printf 'Captured application log for %s PID %s.\n' "$label" "$pid"
  else
    printf 'No live %s PID was available; the application log is in the system logcat dump.\n' \
      "$label" > "$QA_EVIDENCE_DIR/$label-application.log"
    return 1
  fi
}

assert_no_application_crash() {
  local log_file="$1"
  if grep -Eiq 'FATAL EXCEPTION|Fatal signal|SIGSEGV|Process .* has died' "$log_file"; then
    cat "$log_file" >&2
    echo "APPLICATION_FAILURE: Android application crash evidence appeared in $log_file." >&2
    return 1
  fi
}

run_launch_phase() {
  mkdir -p "$QA_EVIDENCE_DIR"
  if [[ "$ENABLE_TALKBACK" == "true" ]]; then
    enable_talkback
  else
    echo 'TalkBack is explicitly disabled for this API 35 google_apis image; UIAutomator accessibility labels and input remain tested.'
  fi
  "${ADB[@]}" logcat -c
  launch_app
  sleep 12
  dismiss_android_startup_prompts
  wait_for_accessible_game_hud
  wait_for_resumed_activity
  local pid
  pid="$("${ADB[@]}" shell pidof "$PACKAGE_ID" | tr -d '\r' | awk '{print $1}')"
  if [[ -z "$pid" ]]; then
    echo 'APPLICATION_FAILURE: the app process exited after its initial launch.' >&2
    return 1
  fi
  printf '%s\n' "$pid" > "$QA_EVIDENCE_DIR/app.pid"
  "${ADB[@]}" logcat -d -b all --pid "$pid" -v threadtime -t 2500 \
    > "$QA_EVIDENCE_DIR/mobile-launch-application.log"
  assert_no_application_crash "$QA_EVIDENCE_DIR/mobile-launch-application.log"
  echo "Mobile app launched, remained alive as PID $pid, and became the resumed foreground activity."
}

set_offline_mode() {
  local data_status=0
  # Android 15 denies shell broadcasts of AIRPLANE_MODE; set state and radios directly.
  if ! "${ADB[@]}" shell settings put global airplane_mode_on 1; then
    echo 'INFRASTRUCTURE_FAILURE: Android airplane mode could not be enabled.' >&2
    return 1
  fi
  if ! "${ADB[@]}" shell svc wifi disable >/dev/null; then
    echo 'INFRASTRUCTURE_FAILURE: Android Wi-Fi could not be disabled for the offline app test.' >&2
    return 1
  fi
  if "${ADB[@]}" shell svc data disable >/dev/null 2>&1; then
    :
  else
    data_status=$?
    if [[ "$data_status" -eq 124 || "$data_status" -eq 137 ]]; then
      echo 'INFRASTRUCTURE_COMMAND_TIMEOUT: disabling Android mobile data exceeded the ADB deadline.' >&2
      return 1
    fi
  fi
  if [[ "$("${ADB[@]}" shell settings get global airplane_mode_on | tr -d '\r')" != "1" ]]; then
    echo 'INFRASTRUCTURE_FAILURE: Android airplane mode could not be enabled for the offline app test.' >&2
    return 1
  fi
  echo 'Airplane mode is enabled; Wi-Fi and mobile data are disabled for offline app assertions.'
}

run_offline_phase() {
  mkdir -p "$QA_EVIDENCE_DIR"
  set_offline_mode
  "${ADB[@]}" logcat -c
  launch_app
  sleep 12
  dismiss_android_startup_prompts
  wait_for_accessible_game_hud
  if ! tap_accessible_control "Save game"; then
    report_missing_save 'The Android runtime UI tree did not expose the Save game control.'
    return 1
  fi
  local save_relative_path
  if ! save_relative_path="$(find_save_file 15)"; then
    report_missing_save 'the accessible Save game control was activated, but slot_01.json did not appear.'
    return 1
  fi
  printf 'App-local save file: %s\n' "$save_relative_path"
  copy_save_file "$save_relative_path" "$QA_EVIDENCE_DIR/offline-save-before.json"

  # Toggle the camera once to create a dirty gameplay snapshot, then background the app.
  activate_camera_control "First person"
  "${ADB[@]}" shell input keyevent KEYCODE_HOME # Sends the app-pause lifecycle event.
  sleep "$SUSPEND_SECONDS"
  copy_save_file "$save_relative_path" "$QA_EVIDENCE_DIR/offline-save-after-pause.json"
  python3 - "$QA_EVIDENCE_DIR/offline-save-before.json" \
    "$QA_EVIDENCE_DIR/offline-save-after-pause.json" <<'PY'
import json
import sys
from pathlib import Path


def read_snapshot(path: str) -> dict:
    raw = Path(path).read_bytes()
    try:
        return json.loads(raw.decode("utf-8"))
    except (UnicodeDecodeError, json.JSONDecodeError) as error:
        print(
            f"Could not parse save snapshot {path}: {error}; "
            f"bytes={len(raw)} prefix={raw[:120]!r}",
            file=sys.stderr,
        )
        raise


before = read_snapshot(sys.argv[1])["payload"]
after = read_snapshot(sys.argv[2])["payload"]
before_camera = before["data"]["player"]["camera"]
after_camera = after["data"]["player"]["camera"]
assert before_camera["mode"] == "third_person", before_camera
assert after_camera["mode"] == "first_person", after_camera
assert after["saved_at_unix"] > before["saved_at_unix"], (before, after)
print(
    "Offline launch/save and Android pause-save passed; camera state changed from "
    f"{before_camera['mode']} to {after_camera['mode']} and the saved timestamp advanced."
)
PY

  # Resume the same backgrounded process before exercising a separate cold relaunch.
  launch_app
  wait_for_camera_mode 'First person'
  wait_for_resumed_activity

  # Force-stop and cold-relaunch; require the saved state, then persist a second camera change.
  "${ADB[@]}" shell am force-stop "$PACKAGE_ID"
  launch_app
  sleep 10
  wait_for_camera_mode 'First person'
  activate_camera_control "Third person"
  "${ADB[@]}" shell input keyevent KEYCODE_HOME
  sleep 3
  copy_save_file "$save_relative_path" "$QA_EVIDENCE_DIR/offline-save-after-relaunch.json"
  python3 - "$QA_EVIDENCE_DIR/offline-save-after-pause.json" \
    "$QA_EVIDENCE_DIR/offline-save-after-relaunch.json" <<'PY'
import json
import sys
from pathlib import Path


def read_snapshot(path: str) -> dict:
    raw = Path(path).read_bytes()
    try:
        return json.loads(raw.decode("utf-8"))
    except (UnicodeDecodeError, json.JSONDecodeError) as error:
        print(
            f"Could not parse save snapshot {path}: {error}; "
            f"bytes={len(raw)} prefix={raw[:120]!r}",
            file=sys.stderr,
        )
        raise


paused_snapshot = read_snapshot(sys.argv[1])["payload"]
reloaded_snapshot = read_snapshot(sys.argv[2])["payload"]
paused = paused_snapshot["data"]
reloaded = reloaded_snapshot["data"]
assert paused["player"]["camera"]["mode"] == "first_person", paused
assert reloaded["player"]["camera"]["mode"] == "third_person", reloaded
assert reloaded_snapshot["saved_at_unix"] > paused_snapshot["saved_at_unix"]
print('Offline cold relaunch restored first-person; the second toggle and pause-save persisted third-person.')
PY

  # A touch-only panel assertion: do not mask a failed launcher tap with a keyboard fallback.
  launch_app
  sleep 8
  tap_accessible_control "Automation and Fishing management"
  wait_for_automation_panel
  "${ADB[@]}" shell uiautomator dump --compressed /sdcard/solarworld-accessibility.xml
  "${ADB[@]}" pull /sdcard/solarworld-accessibility.xml \
    "$QA_EVIDENCE_DIR/accessibility-tree.xml" >/dev/null
  python3 - "$QA_EVIDENCE_DIR/accessibility-tree.xml" <<'PY'
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

root = ET.parse(Path(sys.argv[1])).getroot()
values = [
    value
    for node in root.iter("node")
    for value in (node.attrib.get("text", ""), node.attrib.get("content-desc", ""))
    if value
]
required = (
    "Automation and Fishing management",
    "Automation management controls",
    "Close automation and fishing panel",
    "Select an automation device",
    "No automation device is available on this island.",
)
missing = [label for label in required if not any(label in value for value in values)]
if missing:
    print("Android accessibility tree values:", values)
    raise SystemExit(f"Accessible controls are absent from the Android runtime tree: {missing}")
print("Android UIAutomator exposed M7 Automation controls, device selector, close action, and empty-island status.")
print("Runtime node labels:", " | ".join(values))
PY
  capture_performance_snapshot "mobile-debug-${EXPECTED_ABI}"
  capture_app_process_log mobile-offline
  assert_no_application_crash "$QA_EVIDENCE_DIR/mobile-offline-application.log"
}

run_compatibility_phase() {
  mkdir -p "$QA_EVIDENCE_DIR"
  # Restore the emulator accessibility setting before testing the second renderer.
  "${ADB[@]}" shell settings delete secure enabled_accessibility_services
  "${ADB[@]}" shell settings put secure accessibility_enabled 0
  "${ADB[@]}" shell settings put secure touch_exploration_enabled 0
  "${ADB[@]}" shell am force-stop "$PACKAGE_ID"
  "${ADB[@]}" install -r "$COMPATIBILITY_APK"
  verify_installed_package compatibility
  "${ADB[@]}" logcat -c
  launch_app
  sleep 15
  if ! "${ADB[@]}" shell pidof "$PACKAGE_ID" >/dev/null 2>&1; then
    "${ADB[@]}" logcat -d -b all -v threadtime -t 2500 \
      > "$QA_EVIDENCE_DIR/compatibility-application.log"
    cat "$QA_EVIDENCE_DIR/compatibility-application.log" >&2
    echo 'APPLICATION_FAILURE: Compatibility APK did not stay running after launch.' >&2
    return 1
  fi
  capture_app_process_log compatibility
  assert_no_application_crash "$QA_EVIDENCE_DIR/compatibility-application.log"
  capture_performance_snapshot "compatibility-debug-${EXPECTED_ABI}"
  printf 'Compatibility %s APK installed, package-verified, launched and remained healthy on API %s.\n' \
    "$EXPECTED_ABI" "$("${ADB[@]}" shell getprop ro.build.version.sdk | tr -d '\r')"
}

case "$QA_PHASE" in
  install)
    verify_test_device
    run_install_phase
    ;;
  launch)
    verify_test_device
    run_launch_phase
    ;;
  offline)
    verify_test_device
    run_offline_phase
    ;;
  compatibility)
    verify_test_device
    run_compatibility_phase
    ;;
  all)
    verify_test_device
    run_install_phase
    run_launch_phase
    run_offline_phase
    run_compatibility_phase
    ;;
  *)
    echo "Unknown Android emulator QA phase '$QA_PHASE'; expected install, launch, offline, compatibility, or all." >&2
    exit 2
    ;;
esac
