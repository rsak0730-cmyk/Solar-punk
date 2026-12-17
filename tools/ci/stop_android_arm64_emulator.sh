#!/usr/bin/env bash
# Best-effort cleanup runs after diagnostics, never before evidence capture.
set -uo pipefail

RUNNER_TEMP="${RUNNER_TEMP:-/tmp}"
EVIDENCE_DIR="${SOLARWORLD_ANDROID_QA_EVIDENCE_DIR:-$RUNNER_TEMP/solarworld-arm64-emulator-evidence}"
SERIAL="${ANDROID_SERIAL:-emulator-5554}"
ANDROID_HOME="${ANDROID_HOME:-}"
ADB_BIN="$ANDROID_HOME/platform-tools/adb"

if [[ -x "$ADB_BIN" ]]; then
  timeout --foreground --signal=TERM --kill-after=5s 20s \
    "$ADB_BIN" -s "$SERIAL" emu kill \
    > "$EVIDENCE_DIR/emulator-stop.log" 2>&1 || true
fi

pid_file="$EVIDENCE_DIR/emulator.pid"
if [[ -s "$pid_file" ]]; then
  pid="$(head -n 1 "$pid_file")"
  if [[ "$pid" =~ ^[0-9]+$ ]] && kill -0 "$pid" 2>/dev/null; then
    ps -p "$pid" -o args= >> "$EVIDENCE_DIR/emulator-stop.log" 2>&1 || true
    kill -TERM "$pid" 2>/dev/null || true
    for _ in $(seq 1 10); do
      if ! kill -0 "$pid" 2>/dev/null; then
        break
      fi
      sleep 1
    done
    if kill -0 "$pid" 2>/dev/null; then
      kill -KILL "$pid" 2>/dev/null || true
    fi
  fi
fi
printf 'Emulator cleanup attempted after the diagnostic capture at %s.\n' \
  "$(date -u +'%Y-%m-%dT%H:%M:%SZ')" >> "$EVIDENCE_DIR/emulator-stop.log"
