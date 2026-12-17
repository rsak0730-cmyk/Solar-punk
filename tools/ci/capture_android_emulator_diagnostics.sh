#!/usr/bin/env bash
set -u

RUNNER_TEMP="${RUNNER_TEMP:-/tmp}"
OUTPUT="$RUNNER_TEMP/solarworld-android-emulator-setup-diagnostics.txt"
mkdir -p "$RUNNER_TEMP"

capture() {
  printf '\n$'
  printf ' %q' "$@"
  printf '\n'
  "$@"
  local status=$?
  if [[ "$status" -ne 0 ]]; then
    printf '[diagnostic command exited with status %s]\n' "$status"
  fi
  return 0
}

{
  printf 'SolarWorld Android emulator setup diagnostics\n'
  printf 'UTC timestamp: %s\n' "$(date -u +'%Y-%m-%dT%H:%M:%SZ')"
  printf 'ANDROID_HOME=%s\n' "${ANDROID_HOME:-<unset>}"
  printf 'ANDROID_AVD_HOME=%s\n' "${ANDROID_AVD_HOME:-<unset>}"
  printf 'ANDROID_SERIAL=%s\n' "${ANDROID_SERIAL:-<unset>}"
  printf 'RUNNER_TEMP=%s\n' "$RUNNER_TEMP"
  printf 'HOME=%s\n' "${HOME:-<unset>}"

  capture uname -a
  capture id
  capture nproc
  capture free -h
  capture df -h
  if [[ -e /dev/kvm ]]; then
    capture ls -l /dev/kvm
  else
    printf '\n/dev/kvm is not present.\n'
  fi

  for tool in sdkmanager avdmanager emulator adb; do
    if command -v "$tool" >/dev/null 2>&1; then
      printf '\n%s path: %s\n' "$tool" "$(command -v "$tool")"
    else
      printf '\n%s is not on PATH.\n' "$tool"
    fi
  done

  if command -v sdkmanager >/dev/null 2>&1; then
    capture timeout 90 sdkmanager --version
    capture timeout 120 sdkmanager --list_installed
  fi
  if command -v avdmanager >/dev/null 2>&1; then
    capture timeout 90 avdmanager list avd
    capture timeout 90 bash -c 'avdmanager list device | grep -i -E "pixel[_ ]6|pixel 6" | head -n 15 || true'
  fi
  if command -v emulator >/dev/null 2>&1; then
    capture timeout 30 emulator -version
    capture timeout 30 emulator -list-avds
    capture timeout 30 emulator -accel-check
  fi
  if command -v adb >/dev/null 2>&1; then
    capture timeout 30 adb devices -l
    capture timeout 30 adb version
  fi

  avd_home="${ANDROID_AVD_HOME:-${HOME:-/tmp}/.android/avd}"
  if [[ -d "$avd_home" ]]; then
    capture find "$avd_home" -maxdepth 3 -type f -name config.ini -print -exec sed -n '1,120p' {} \;
  else
    printf '\nAVD directory does not exist: %s\n' "$avd_home"
  fi
  for image_path in \
    "${ANDROID_HOME:-/nonexistent}/system-images/android-35/google_apis_playstore/x86_64" \
    "${ANDROID_HOME:-/nonexistent}/emulator" \
    "${ANDROID_HOME:-/nonexistent}/platform-tools"; do
    if [[ -e "$image_path" ]]; then
      capture ls -ld "$image_path"
    else
      printf '\nExpected SDK path is missing: %s\n' "$image_path"
    fi
  done

  capture bash -c 'ps -eo pid,ppid,comm | grep -E "emulator|qemu" || true'
  emulator_log="$RUNNER_TEMP/solarworld-android-emulator-startup.log"
  if [[ -s "$emulator_log" ]]; then
    printf '\n--- Android emulator startup log ---\n'
    capture tail -n 100 "$emulator_log"
  else
    printf '\nThe emulator launcher did not create %s.\n' "$emulator_log"
  fi
  runtime_log="$RUNNER_TEMP/solarworld-android-emulator-runtime.log"
  if [[ -s "$runtime_log" ]]; then
    printf '\n--- Emulator QA runtime log ---\n'
    capture tail -n 120 "$runtime_log"
  else
    printf '\nThe emulator QA script did not create %s.\n' "$runtime_log"
  fi

  for ui_tree in \
    solarworld-accessible-controls.xml \
    solarworld-camera-mode.xml \
    solarworld-automation-panel.xml \
    solarworld-save-failure.xml; do
    ui_tree_path="$RUNNER_TEMP/$ui_tree"
    if [[ -s "$ui_tree_path" ]]; then
      printf '\n--- Android UI hierarchy: %s ---\n' "$ui_tree"
      capture python3 - "$ui_tree_path" <<'PY'
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

root = ET.parse(Path(sys.argv[1])).getroot()
for node in root.iter("node"):
    text = node.attrib.get("text", "").strip()
    description = node.attrib.get("content-desc", "").strip()
    if text or description:
        print({
            "text": text,
            "content_desc": description,
            "bounds": node.attrib.get("bounds", ""),
            "clickable": node.attrib.get("clickable", ""),
            "focusable": node.attrib.get("focusable", ""),
            "focused": node.attrib.get("focused", ""),
            "selected": node.attrib.get("selected", ""),
        })
PY
    fi
  done
} 2>&1 | tee "$OUTPUT"

printf '\nAndroid emulator setup diagnostics saved to %s\n' "$OUTPUT"
