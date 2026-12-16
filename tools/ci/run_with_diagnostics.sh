#!/usr/bin/env bash
set -euo pipefail

if [[ $# -lt 2 ]]; then
  echo "Usage: $0 <step-label> <command> [args...]" >&2
  exit 2
fi

label="$1"
shift
if [[ ! "$label" =~ ^[a-z0-9-]+$ ]]; then
  echo "Step labels must contain only lowercase letters, numbers, and hyphens." >&2
  exit 2
fi
log_file="${RUNNER_TEMP:-/tmp}/solarworld-${label}.log"

if "$@" 2>&1 | tee "$log_file"; then
  exit 0
else
  status=$?
fi

diagnostic="$(tail -n 50 "$log_file" | tr '\r\n' ' ')"
diagnostic="${diagnostic//%/%25}"
diagnostic="${diagnostic//:/%3A}"
diagnostic="${diagnostic//,/%2C}"
printf '::error title=SolarWorld Android QA failed (%s)::%s\n' "$label" "$diagnostic"
if [[ -n "${GITHUB_STEP_SUMMARY:-}" ]]; then
  {
    printf '### SolarWorld Android QA failed: `%s`\n\n' "$label"
    printf 'Exit code: `%s`.\n\n' "$status"
    echo '```text'
    tail -n 50 "$log_file"
    echo '```'
  } >> "$GITHUB_STEP_SUMMARY"
fi
exit "$status"
