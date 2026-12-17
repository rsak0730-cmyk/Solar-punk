#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
source "$ROOT/tools/versions.env"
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
ADB=("$ADB_BIN" -s "$SERIAL")
RUNNER_TEMP="${RUNNER_TEMP:-/tmp}"
PERFORMANCE_OUTPUT_DIR="${SOLARWORLD_ANDROID_PERFORMANCE_OUTPUT_DIR:-$RUNNER_TEMP/solarworld-android-performance-evidence}"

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

for artifact in "$DEBUG_APK" "$COMPATIBILITY_APK"; do
  if [[ ! -s "$artifact" ]]; then
    echo "Required emulator-test APK is missing: $artifact" >&2
    exit 1
  fi
done

"${ADB[@]}" wait-for-device
for _ in $(seq 1 180); do
  if [[ "$("${ADB[@]}" shell getprop sys.boot_completed | tr -d '\r')" == "1" ]]; then
    break
  fi
  sleep 1
done
if [[ "$("${ADB[@]}" shell getprop sys.boot_completed | tr -d '\r')" != "1" ]]; then
  echo "Android emulator did not finish booting." >&2
  exit 1
fi
abi_list="$("${ADB[@]}" shell getprop ro.product.cpu.abilist | tr -d '\r')"
printf 'Emulator API: %s\nEmulator ABI list: %s\n' \
  "$("${ADB[@]}" shell getprop ro.build.version.sdk | tr -d '\r')" "$abi_list"
if [[ ",$abi_list," != *",$EXPECTED_ABI,"* ]]; then
  echo "The emulator image does not advertise $EXPECTED_ABI compatibility for the QA APK." >&2
  exit 1
fi

apk_permissions="$("$ANDROID_HOME/build-tools/$ANDROID_BUILD_TOOLS/aapt" dump permissions "$DEBUG_APK")"
printf '%s\n' "$apk_permissions"
if grep -Fq "android.permission.INTERNET" <<<"$apk_permissions"; then
  echo "The offline-first Android APK unexpectedly requests Internet permission." >&2
  exit 1
fi

"${ADB[@]}" install -r "$DEBUG_APK"
# Android 15 denies shell broadcasts of AIRPLANE_MODE; set its state and disable radios directly.
"${ADB[@]}" shell settings put global airplane_mode_on 1
"${ADB[@]}" shell svc wifi disable >/dev/null
"${ADB[@]}" shell svc data disable >/dev/null 2>&1 || true
if [[ "$("${ADB[@]}" shell settings get global airplane_mode_on | tr -d '\r')" != "1" ]]; then
  echo "Android airplane mode could not be enabled for the offline launch test." >&2
  exit 1
fi

wait_for_app() {
  for _ in $(seq 1 90); do
    if "${ADB[@]}" shell pidof "$PACKAGE_ID" >/dev/null 2>&1; then
      return 0
    fi
    sleep 1
  done
  "${ADB[@]}" logcat -d -t 250 > "$RUNNER_TEMP/solarworld-android-startup.log"
  cat "$RUNNER_TEMP/solarworld-android-startup.log" >&2
  echo "SolarWorld did not remain running on the Android emulator." >&2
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
    "${ADB[@]}" shell dumpsys accessibility > "$RUNNER_TEMP/solarworld-accessibility-service.txt"
    cat "$RUNNER_TEMP/solarworld-accessibility-service.txt" >&2
    echo "TalkBack did not become an enabled Android accessibility service." >&2
    return 1
  fi
  for _ in $(seq 1 30); do
    "${ADB[@]}" shell dumpsys accessibility > "$RUNNER_TEMP/solarworld-accessibility-service.txt"
    if grep -Fq "$TALKBACK_PACKAGE" "$RUNNER_TEMP/solarworld-accessibility-service.txt"; then
      echo "TalkBack is enabled before app input and save verification."
      return 0
    fi
    sleep 1
  done
  cat "$RUNNER_TEMP/solarworld-accessibility-service.txt" >&2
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
  # A TalkBack-enabled emulator may treat the first tap as focus and the next as
  # activation, while some images deliver both taps as clicks. Camera is a toggle:
  # blindly sending a double tap can change mode twice and return to the old state.
  tap_accessible_control "Camera view" once
  if wait_for_camera_mode_briefly "$expected_mode"; then
    echo "The first accessible camera tap reached $expected_mode; no duplicate tap was sent."
    return 0
  fi
  echo "The first tap did not change the camera; sending one TalkBack activation tap."
  tap_accessible_control "Camera view" once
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

if [[ "$ENABLE_TALKBACK" == "true" ]]; then
  enable_talkback
else
  echo "TalkBack service setup skipped by explicit ARM64-emulator test configuration; UIAutomator labels and touch input remain tested."
fi
"${ADB[@]}" logcat -c
launch_app
sleep 12
dismiss_android_startup_prompts
wait_for_accessible_game_hud
if ! tap_accessible_control "Save game"; then
  report_missing_save "The Android runtime UI tree did not expose the Save game control."
  exit 1
fi
if ! save_relative_path="$(find_save_file 15)"; then
  report_missing_save "the accessible Save game control was activated, but slot_01.json did not appear."
  exit 1
fi
printf 'App-local save file: %s\n' "$save_relative_path"
copy_save_file "$save_relative_path" "$RUNNER_TEMP/solarworld-offline-save-before.json"

# Toggle the camera to create a real dirty gameplay snapshot, then background the app.
activate_camera_control "First person"
"${ADB[@]}" shell input keyevent KEYCODE_HOME # Sends the app-pause lifecycle event.
sleep "$SUSPEND_SECONDS"
copy_save_file "$save_relative_path" "$RUNNER_TEMP/solarworld-offline-save-after-pause.json"
python3 - "$RUNNER_TEMP/solarworld-offline-save-before.json" \
  "$RUNNER_TEMP/solarworld-offline-save-after-pause.json" <<'PY'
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

# Resume the same backgrounded process first, then exercise a separate cold relaunch below.
launch_app
wait_for_camera_mode "First person"
wait_for_resumed_activity

# Force-stop and cold-relaunch; a second camera toggle plus pause-save verifies the restored state.
"${ADB[@]}" shell am force-stop "$PACKAGE_ID"
launch_app
sleep 10
wait_for_camera_mode "First person" # Cold relaunch should restore the paused first-person state.
activate_camera_control "Third person"
"${ADB[@]}" shell input keyevent KEYCODE_HOME
sleep 3
copy_save_file "$save_relative_path" "$RUNNER_TEMP/solarworld-offline-save-after-relaunch.json"
python3 - "$RUNNER_TEMP/solarworld-offline-save-after-pause.json" \
  "$RUNNER_TEMP/solarworld-offline-save-after-relaunch.json" <<'PY'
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
print("Offline cold relaunch restored the saved first-person state; a second toggle and pause-save persisted third-person.")
PY

# Use the app's accessible launcher label; TalkBack is enabled on the standard Google Play image.
launch_app
sleep 8
tap_accessible_control "Automation and Fishing management"
if ! wait_for_automation_panel; then
  echo "The accessible launcher tap did not open the panel; retrying with the mapped F8 shortcut." >&2
  "${ADB[@]}" shell input keyevent KEYCODE_F8
  wait_for_automation_panel
fi
"${ADB[@]}" shell uiautomator dump --compressed /sdcard/solarworld-accessibility.xml
"${ADB[@]}" pull /sdcard/solarworld-accessibility.xml \
  "$RUNNER_TEMP/solarworld-accessibility-tree.xml" >/dev/null
python3 - "$RUNNER_TEMP/solarworld-accessibility-tree.xml" <<'PY'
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
print("Android UIAutomator exposed the M7 Automation panel, device selector, close action, and empty-island status in the runtime accessibility tree.")
print("Runtime node labels:", " | ".join(values))
PY
capture_performance_snapshot "mobile-debug-${EXPECTED_ABI}"

# Restore the emulator's accessibility setting before testing the second renderer.
"${ADB[@]}" shell settings delete secure enabled_accessibility_services
"${ADB[@]}" shell settings put secure accessibility_enabled 0
"${ADB[@]}" shell settings put secure touch_exploration_enabled 0
"${ADB[@]}" shell am force-stop "$PACKAGE_ID"
"${ADB[@]}" install -r "$COMPATIBILITY_APK"
"${ADB[@]}" logcat -c
launch_app
sleep 15
if ! "${ADB[@]}" shell pidof "$PACKAGE_ID" >/dev/null 2>&1; then
  "${ADB[@]}" logcat -d -t 1200 > "$RUNNER_TEMP/solarworld-compatibility-runtime.log"
  cat "$RUNNER_TEMP/solarworld-compatibility-runtime.log" >&2
  echo "The Compatibility APK did not stay running on the Android emulator." >&2
  exit 1
fi
"${ADB[@]}" logcat -d -t 1200 > "$RUNNER_TEMP/solarworld-compatibility-runtime.log"
if grep -Eiq 'FATAL EXCEPTION|Fatal signal|SIGSEGV' "$RUNNER_TEMP/solarworld-compatibility-runtime.log"; then
  cat "$RUNNER_TEMP/solarworld-compatibility-runtime.log" >&2
  echo "The Compatibility renderer emitted an Android process-crash diagnostic." >&2
  exit 1
fi
capture_performance_snapshot "compatibility-debug-${EXPECTED_ABI}"
if [[ "$ENABLE_TALKBACK" == "true" ]]; then
  accessibility_result="TalkBack runtime-tree assertions"
else
  accessibility_result="Android UIAutomator accessibility-tree assertions (screen reader not enabled)"
fi
printf 'Offline %s Mobile QA APK install/run, %s, background/resume lifecycle, cold-relaunch save/load, and %s Compatibility APK install/run passed on Android API %s.\n' \
  "$EXPECTED_ABI" "$accessibility_result" "$EXPECTED_ABI" \
  "$("${ADB[@]}" shell getprop ro.build.version.sdk | tr -d '\r')"
