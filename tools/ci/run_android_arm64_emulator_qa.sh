#!/usr/bin/env bash
# Run exactly one bounded, independently recorded ARM64 Android QA stage.
set -Eeuo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
RUNNER_TEMP="${RUNNER_TEMP:-/tmp}"
EVIDENCE_DIR="${SOLARWORLD_ANDROID_QA_EVIDENCE_DIR:-$RUNNER_TEMP/solarworld-arm64-emulator-evidence}"
STAGE_DIR="$EVIDENCE_DIR/stages"
LOG_DIR="$EVIDENCE_DIR/logs"
STAGE="${1:-}"

case "$STAGE" in
  boot_guest) STAGE_BUDGET_SECONDS=600 ;;
  verify_guest) STAGE_BUDGET_SECONDS=180 ;;
  install_mobile) STAGE_BUDGET_SECONDS=360 ;;
  launch_mobile) STAGE_BUDGET_SECONDS=240 ;;
  offline_lifecycle) STAGE_BUDGET_SECONDS=720 ;;
  compatibility_smoke) STAGE_BUDGET_SECONDS=360 ;;
  --execute)
    if [[ "${2:-}" == "" ]]; then
      echo 'Internal stage execution requires a stage name.' >&2
      exit 2
    fi
    source "$ROOT/tools/versions.env"
    exec bash "$ROOT/tools/ci/run_android_arm64_emulator_qa_phase.sh" "$2"
    ;;
  *)
    echo "Expected one stage: boot_guest, verify_guest, install_mobile, launch_mobile, offline_lifecycle, compatibility_smoke; got '${STAGE:-<empty>}'" >&2
    exit 2
    ;;
esac

mkdir -p "$STAGE_DIR" "$LOG_DIR"
STAGE_RECORD="$STAGE_DIR/$STAGE.json"
STAGE_LOG="$LOG_DIR/$STAGE.log"
START_EPOCH="$(date +%s)"
START_UTC="$(date -u +'%Y-%m-%dT%H:%M:%SZ')"
: > "$STAGE_LOG"
python3 - "$STAGE_RECORD" "$STAGE" "$START_UTC" "$START_EPOCH" "$STAGE_BUDGET_SECONDS" <<'PY'
import json
import sys
from pathlib import Path

path = Path(sys.argv[1])
record = {
    "stage": sys.argv[2],
    "start_utc": sys.argv[3],
    "start_epoch": int(sys.argv[4]),
    "end_utc": None,
    "duration_seconds": None,
    "status": "running",
    "failure_class": None,
    "exit_code": None,
    "budget_seconds": int(sys.argv[5]),
}
path.write_text(json.dumps(record, indent=2) + "\n", encoding="utf-8")
PY

record_failure() {
  local failure_class="$1"
  local message="$2"
  python3 - "$EVIDENCE_DIR/failure.json" "$STAGE" "$failure_class" "$message" "$STAGE_LOG" <<'PY'
import json
import sys
from datetime import datetime, timezone
from pathlib import Path

path = Path(sys.argv[1])
log_path = Path(sys.argv[5])
excerpt = ""
if log_path.is_file():
    lines = log_path.read_text(encoding="utf-8", errors="replace").splitlines()
    markers = (
        "INFRASTRUCTURE_TIMEOUT:",
        "INFRASTRUCTURE_COMMAND_TIMEOUT:",
        "INFRASTRUCTURE_FAILURE:",
        "APPLICATION_PACKAGE_FAILURE:",
        "APPLICATION_FAILURE:",
    )
    matching = [
        index for index, line in enumerate(lines)
        if any(marker in line for marker in markers)
    ]
    timeout_log_name = {
        "install_mobile": "adb-timeouts-install.log",
        "launch_mobile": "adb-timeouts-launch.log",
        "offline_lifecycle": "adb-timeouts-offline.log",
        "compatibility_smoke": "adb-timeouts-compatibility.log",
    }.get(sys.argv[2])
    timeout_lines = []
    if timeout_log_name:
        timeout_log = log_path.parent / timeout_log_name
        if timeout_log.is_file():
            timeout_lines = timeout_log.read_text(
                encoding="utf-8", errors="replace"
            ).splitlines()
    if matching:
        marker_index = matching[-1]
        context_lines = 80 if sys.argv[2] == "boot_guest" else 5
        excerpt = "\n".join(lines[max(0, marker_index - context_lines):marker_index + 6])
    elif timeout_lines:
        excerpt = timeout_lines[-1]
    else:
        excerpt = "\n".join(lines[-20:])
    excerpt = excerpt[-12000:]

if path.exists():
    # Preserve the earliest failure's stage, class, and message while enriching its evidence.
    try:
        payload = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        raise SystemExit(0)
    payload.setdefault("stage_log", str(log_path))
    if excerpt and not payload.get("original_failure_excerpt"):
        payload["original_failure_excerpt"] = excerpt
    path.write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")
    raise SystemExit(0)

payload = {
    "stage": sys.argv[2],
    "failure_class": sys.argv[3],
    "message": sys.argv[4],
    "original_failure_excerpt": excerpt or None,
    "stage_log": str(log_path),
    "recorded_at_utc": datetime.now(timezone.utc).isoformat(timespec="seconds"),
}
path.write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")
PY
}

classify_failure() {
  local status="$1"
  local adb_timeout_log=''
  case "$STAGE" in
    install_mobile) adb_timeout_log="$EVIDENCE_DIR/adb-timeouts-install.log" ;;
    launch_mobile) adb_timeout_log="$EVIDENCE_DIR/adb-timeouts-launch.log" ;;
    offline_lifecycle) adb_timeout_log="$EVIDENCE_DIR/adb-timeouts-offline.log" ;;
    compatibility_smoke) adb_timeout_log="$EVIDENCE_DIR/adb-timeouts-compatibility.log" ;;
  esac
  if grep -Fq 'INFRASTRUCTURE_TIMEOUT:' "$STAGE_LOG"; then
    printf 'infrastructure_timeout'
  elif grep -Fq 'INFRASTRUCTURE_COMMAND_TIMEOUT:' "$STAGE_LOG" \
    || { [[ -n "$adb_timeout_log" ]] \
      && grep -Fq 'INFRASTRUCTURE_COMMAND_TIMEOUT:' "$adb_timeout_log" 2>/dev/null; }; then
    printf 'infrastructure_command_timeout'
  elif [[ "$status" -eq 124 || "$status" -eq 137 || "$status" -eq 143 ]]; then
    case "$STAGE" in
      boot_guest|verify_guest|install_mobile) printf 'infrastructure_timeout' ;;
      *) printf 'application_stage_timeout' ;;
    esac
  elif grep -Fq 'INFRASTRUCTURE_FAILURE:' "$STAGE_LOG"; then
    printf 'infrastructure_failure'
  elif grep -Fq 'APPLICATION_PACKAGE_FAILURE:' "$STAGE_LOG"; then
    printf 'application_package_failure'
  elif grep -Fq 'APPLICATION_FAILURE:' "$STAGE_LOG"; then
    printf 'application_failure'
  elif grep -Eiq 'device offline|no devices/emulators found|device not found|error: closed|adb: failed to|command not found' "$STAGE_LOG"; then
    printf 'infrastructure_failure'
  elif [[ "$STAGE" == 'boot_guest' || "$STAGE" == 'verify_guest' ]]; then
    printf 'infrastructure_failure'
  elif [[ "$STAGE" == 'install_mobile' ]]; then
    printf 'application_package_failure'
  else
    printf 'application_test_failure'
  fi
}

finish_stage() {
  local status=$?
  trap - EXIT
  local end_epoch end_utc duration failure_class stage_status message
  end_epoch="$(date +%s)"
  end_utc="$(date -u +'%Y-%m-%dT%H:%M:%SZ')"
  duration=$((end_epoch - START_EPOCH))
  if [[ "$status" -eq 0 ]]; then
    stage_status='passed'
    failure_class=''
    message='Stage completed successfully.'
  else
    failure_class="$(classify_failure "$status")"
    case "$failure_class" in
      infrastructure_timeout)
        stage_status='timed_out'
        message='The bounded emulator/guest infrastructure deadline expired; application acceptance was not reached.'
        ;;
      application_stage_timeout)
        stage_status='timed_out'
        message='The bounded application/test stage deadline expired; inspect the last completed assertion and system/application logs.'
        ;;
      infrastructure_command_timeout)
        stage_status='failed'
        message='A bounded Android host/ADB infrastructure command timed out before the stage deadline.'
        ;;
      *)
        stage_status='failed'
        message="Stage exited with status $status; see the untouched per-stage log for the original failure output."
        ;;
    esac
    record_failure "$failure_class" "$message"
    local original_excerpt annotation_excerpt
    original_excerpt="$(python3 - "$EVIDENCE_DIR/failure.json" <<'PY'
import json
import sys
from pathlib import Path

try:
    payload = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8"))
except (OSError, json.JSONDecodeError):
    payload = {}
print(payload.get("original_failure_excerpt") or "", end="")
PY
)"
    annotation_excerpt="${original_excerpt//%/%25}"
    annotation_excerpt="${annotation_excerpt//$'\r'/%0D}"
    annotation_excerpt="${annotation_excerpt//$'\n'/%0A}"
    if [[ -n "$annotation_excerpt" ]]; then
      printf '::error title=ARM64 QA %s::Stage %s: %s (class=%s). Log: %s. Original failure log excerpt: %s\n' \
        "$stage_status" "$STAGE" "$message" "$failure_class" "$STAGE_LOG" "$annotation_excerpt"
    else
      printf '::error title=ARM64 QA %s::Stage %s: %s (class=%s). Log: %s\n' \
        "$stage_status" "$STAGE" "$message" "$failure_class" "$STAGE_LOG"
    fi
  fi
  python3 - "$STAGE_RECORD" "$end_utc" "$end_epoch" "$duration" "$stage_status" \
    "$failure_class" "$status" "$message" <<'PY'
import json
import sys
from pathlib import Path

path = Path(sys.argv[1])
record = json.loads(path.read_text(encoding="utf-8"))
record.update(
    {
        "end_utc": sys.argv[2],
        "end_epoch": int(sys.argv[3]),
        "duration_seconds": int(sys.argv[4]),
        "status": sys.argv[5],
        "failure_class": sys.argv[6] or None,
        "exit_code": int(sys.argv[7]),
        "message": sys.argv[8],
    }
)
path.write_text(json.dumps(record, indent=2) + "\n", encoding="utf-8")
PY
  printf 'Stage %s: %s; start=%s; end=%s; duration=%ss.\n' \
    "$STAGE" "$stage_status" "$START_UTC" "$end_utc" "$duration"
  exit "$status"
}

trap finish_stage EXIT
printf 'Starting ARM64 QA stage %s at %s (internal budget %ss).\n' \
  "$STAGE" "$START_UTC" "$STAGE_BUDGET_SECONDS" | tee -a "$STAGE_LOG"

set +e
timeout --signal=TERM --kill-after=15s \
  "${STAGE_BUDGET_SECONDS}s" bash "$0" --execute "$STAGE" 2>&1 | tee -a "$STAGE_LOG"
pipe_status=("${PIPESTATUS[@]}")
set -e
status="${pipe_status[0]}"
if [[ "$status" -eq 0 && "${pipe_status[1]}" -ne 0 ]]; then
  status="${pipe_status[1]}"
fi
exit "$status"
