#!/usr/bin/env python3
"""Capture bounded Android diagnostics and report every staged QA outcome."""

from __future__ import annotations

import json
import os
import platform
import shutil
import subprocess
from datetime import datetime, timezone
from html import escape as html_escape
from pathlib import Path

RUNNER_TEMP = Path(os.environ.get("RUNNER_TEMP", "/tmp"))
EVIDENCE_DIR = Path(
    os.environ.get(
        "SOLARWORLD_ANDROID_QA_EVIDENCE_DIR",
        str(RUNNER_TEMP / "solarworld-arm64-emulator-evidence"),
    )
)
STAGE_DIR = EVIDENCE_DIR / "stages"
LOG_DIR = EVIDENCE_DIR / "logs"
SERIAL = os.environ.get("ANDROID_SERIAL", "emulator-5554")
ANDROID_HOME = Path(os.environ.get("ANDROID_HOME", "/nonexistent"))
ADB = ANDROID_HOME / "platform-tools" / "adb"
NOW = datetime.now(timezone.utc)
NOW_ISO = NOW.isoformat(timespec="seconds")
NOW_EPOCH = int(NOW.timestamp())

STAGES = (
    ("boot_guest", "ARM64 guest boot"),
    ("verify_guest", "Explicit guest-ready verification"),
    ("install_mobile", "Mobile APK installation and package verification"),
    ("launch_mobile", "Mobile app launch and process-health verification"),
    ("offline_lifecycle", "Offline save, pause, cold relaunch, and restoration"),
    ("compatibility_smoke", "Compatibility APK installation and launch health"),
)
PREFLIGHTS = (
    ("checkout", "Repository checkout"),
    ("evidence", "Evidence initialization"),
    ("shell_tools", "GNU shell and core utilities setup"),
    ("jdk", "JDK setup"),
    ("android_setup", "Android SDK setup action"),
    ("android_sdk", "Pinned Android packages and ARM64 image"),
    ("godot", "Official Godot installation"),
    ("apk_export", "ARM64 APK export and verification"),
    ("host_verify", "native ARM64 macOS emulator host check"),
)


def run_capture(name: str, argv: list[str], timeout_seconds: int = 35) -> None:
    """Keep command output and exit status even when the emulator/ADB is unavailable."""
    output = EVIDENCE_DIR / name
    output.parent.mkdir(parents=True, exist_ok=True)
    with output.open("w", encoding="utf-8", errors="replace") as stream:
        stream.write(f"captured_at_utc={NOW_ISO}\ncommand={argv!r}\n")
        try:
            result = subprocess.run(
                argv,
                stdout=stream,
                stderr=subprocess.STDOUT,
                timeout=timeout_seconds,
                check=False,
                text=True,
            )
        except OSError as error:
            stream.write(f"command_unavailable={error}\n")
        except subprocess.TimeoutExpired:
            stream.write(f"diagnostic_command_timeout_seconds={timeout_seconds}\n")
        else:
            stream.write(f"\ncommand_exit_code={result.returncode}\n")


def command_or_stub(name: str, argv: list[str], timeout_seconds: int = 15) -> None:
    if Path(argv[0]).is_absolute() and not Path(argv[0]).exists():
        (EVIDENCE_DIR / name).write_text(
            f"command_unavailable={argv[0]}\n", encoding="utf-8"
        )
        return
    run_capture(name, argv, timeout_seconds)


def collect_diagnostics() -> None:
    EVIDENCE_DIR.mkdir(parents=True, exist_ok=True)
    STAGE_DIR.mkdir(parents=True, exist_ok=True)
    LOG_DIR.mkdir(parents=True, exist_ok=True)

    host = [
        f"captured_at_utc={NOW_ISO}",
        f"python={platform.python_version()}",
        f"platform={platform.platform()}",
        f"machine={platform.machine()}",
        f"ANDROID_HOME={ANDROID_HOME}",
        f"ANDROID_SERIAL={SERIAL}",
        f"runner_temp={RUNNER_TEMP}",
    ]
    try:
        host.append(f"uname={subprocess.check_output(['uname', '-a'], text=True).strip()}")
    except (OSError, subprocess.CalledProcessError) as error:
        host.append(f"uname_unavailable={error}")
    (EVIDENCE_DIR / "host-metadata.txt").write_text(
        "\n".join(host) + "\n", encoding="utf-8"
    )
    command_or_stub("host-cpu.txt", ["lscpu"])
    command_or_stub("host-memory.txt", ["free", "-h"])
    command_or_stub("host-filesystems.txt", ["df", "-h"])
    command_or_stub(
        "host-emulator-processes.txt",
        [
            "bash",
            "-c",
            "ps -eo pid,ppid,state,comm,args | grep -E 'emulator|qemu|adb' | grep -v grep || true",
        ],
    )

    avd_home = Path(os.environ.get("ANDROID_AVD_HOME", str(RUNNER_TEMP / "android-avd")))
    avd_config = avd_home / "solarworld-api35-arm64.avd" / "config.ini"
    if avd_config.is_file():
        shutil.copy2(avd_config, EVIDENCE_DIR / "avd-config-final.ini")
    else:
        (EVIDENCE_DIR / "avd-config-final.ini").write_text(
            f"AVD config not found: {avd_config}\n", encoding="utf-8"
        )

    if not ADB.is_file():
        for name in (
            "adb-devices-final.txt",
            "guest-properties-final.txt",
            "system-logcat-final.txt",
            "application-log-final.txt",
            "application-crash-buffer-final.txt",
            "activity-dump-final.txt",
            "package-dump-final.txt",
            "memory-dump-final.txt",
        ):
            (EVIDENCE_DIR / name).write_text(
                f"ADB unavailable: {ADB}\n", encoding="utf-8"
            )
        return

    adb = [str(ADB)]
    command_or_stub("adb-devices-final.txt", adb + ["devices", "-l"], 20)
    device = [str(ADB), "-s", SERIAL]
    for name, args in (
        ("guest-properties-final.txt", ["shell", "getprop"]),
        ("system-logcat-final.txt", ["logcat", "-b", "all", "-d", "-v", "threadtime", "-t", "5000"]),
        ("application-crash-buffer-final.txt", ["logcat", "-b", "crash", "-d", "-v", "threadtime", "-t", "3000"]),
        ("activity-dump-final.txt", ["shell", "dumpsys", "activity", "activities"]),
        ("package-dump-final.txt", ["shell", "dumpsys", "package", "com.solarworld.game"]),
        ("memory-dump-final.txt", ["shell", "dumpsys", "meminfo", "com.solarworld.game"]),
    ):
        run_capture(name, device + args, 45)

    pid_file = EVIDENCE_DIR / "app.pid"
    app_pid = pid_file.read_text(encoding="utf-8").strip() if pid_file.is_file() else ""
    if app_pid and app_pid.isdigit():
        run_capture(
            "application-log-final.txt",
            device
            + [
                "logcat",
                "-b",
                "all",
                "-d",
                "-v",
                "threadtime",
                "--pid",
                app_pid,
                "-t",
                "3000",
            ],
            45,
        )
    else:
        candidates = (
            EVIDENCE_DIR / "compatibility-application.log",
            EVIDENCE_DIR / "mobile-offline-application.log",
            EVIDENCE_DIR / "mobile-launch-application.log",
        )
        copied = False
        for candidate in candidates:
            if candidate.is_file():
                shutil.copy2(candidate, EVIDENCE_DIR / "application-log-final.txt")
                copied = True
                break
        if not copied:
            (EVIDENCE_DIR / "application-log-final.txt").write_text(
                "No app PID was recorded; inspect system-logcat-final.txt and stage logs.\n",
                encoding="utf-8",
            )

    # Preserve earlier UI hierarchy captures as diagnostics without replacing originals.
    ui_names = (
        "solarworld-accessibility-tree.xml",
        "solarworld-camera-mode.xml",
        "solarworld-automation-panel.xml",
        "solarworld-save-failure.xml",
        "solarworld-system-ui.xml",
        "solarworld-game-ready.xml",
        "solarworld-accessible-controls.xml",
    )
    ui_dir = EVIDENCE_DIR / "ui-diagnostics"
    for name in ui_names:
        source = RUNNER_TEMP / name
        if source.is_file():
            ui_dir.mkdir(parents=True, exist_ok=True)
            target = ui_dir / name
            if not target.exists():
                shutil.copy2(source, target)


def load_results() -> list[dict[str, object]]:
    results: list[dict[str, object]] = []
    prior_failure = False
    for step_id, label in STAGES:
        outcome = os.environ.get(f"ARM64_STEP_{step_id.upper()}", "unknown")
        path = STAGE_DIR / f"{step_id}.json"
        if path.is_file():
            try:
                record = json.loads(path.read_text(encoding="utf-8"))
            except (OSError, json.JSONDecodeError) as error:
                record = {
                    "stage": step_id,
                    "status": "invalid_stage_record",
                    "failure_class": "diagnostic_record_error",
                    "message": str(error),
                    "start_utc": None,
                    "end_utc": NOW_ISO,
                    "duration_seconds": 0,
                }
            record["label"] = label
            record["workflow_step_outcome"] = outcome
            if record.get("status") == "running":
                start_epoch = record.get("start_epoch")
                duration = max(0, NOW_EPOCH - int(start_epoch)) if start_epoch else 0
                record.update(
                    {
                        "status": "interrupted",
                        "failure_class": "outer_step_timeout_or_runner_termination_unclassified",
                        "end_utc": NOW_ISO,
                        "duration_seconds": duration,
                        "message": (
                            "The workflow step ended without its stage recorder finishing; "
                            "this is not classified as an application failure."
                        ),
                    }
                )
            if record.get("status") not in ("passed", "not_run", "not_run_after_prior_failure"):
                prior_failure = True
            results.append(record)
            continue

        if outcome == "success":
            status = "missing_stage_record"
            failure_class = "diagnostic_record_error"
            message = "Workflow step succeeded but did not write a stage record."
            prior_failure = True
        elif outcome in ("failure", "cancelled", "timed_out"):
            status = "interrupted"
            failure_class = "outer_step_timeout_or_runner_termination_unclassified"
            message = (
                "Workflow step failed before a stage result was written; inspect the raw step log "
                "and runner annotations."
            )
            prior_failure = True
        else:
            status = "not_run_after_prior_failure" if prior_failure else "not_reached"
            failure_class = None
            message = "Stage did not start; no test was skipped inside an executed stage."
        results.append(
            {
                "stage": step_id,
                "label": label,
                "status": status,
                "failure_class": failure_class,
                "message": message,
                "start_utc": None,
                "end_utc": NOW_ISO,
                "duration_seconds": 0,
                "recorded_at_utc": NOW_ISO,
                "workflow_step_outcome": outcome,
            }
        )
    return results


def load_preflight_results() -> list[dict[str, str]]:
    return [
        {
            "step": step_id,
            "label": label,
            "outcome": os.environ.get(
                f"ARM64_PREFLIGHT_{step_id.upper()}", "unknown"
            ),
        }
        for step_id, label in PREFLIGHTS
    ]


def read_stage_log_excerpt(stage: str) -> str | None:
    if stage not in {stage_id for stage_id, _ in STAGES}:
        return None
    path = LOG_DIR / f"{stage}.log"
    if not path.is_file():
        return None
    lines = path.read_text(encoding="utf-8", errors="replace").splitlines()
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
    if matching:
        index = matching[-1]
        context_lines = 80 if stage == "boot_guest" else 5
        excerpt = "\n".join(lines[max(0, index - context_lines) : index + 6])
    else:
        excerpt = "\n".join(lines[-20:])
    excerpt = excerpt[-12000:]
    return excerpt or None


def write_summary(
    results: list[dict[str, object]], preflight: list[dict[str, str]]
) -> None:
    failure_record: dict[str, object] | None = None
    failure_path = EVIDENCE_DIR / "failure.json"
    if failure_path.is_file():
        try:
            failure_record = json.loads(failure_path.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError):
            failure_record = {"failure_class": "failure_record_unreadable"}

    if failure_record is None:
        failed_stage = next(
            (
                item
                for item in results
                if item.get("status")
                in (
                    "failed",
                    "timed_out",
                    "interrupted",
                    "missing_stage_record",
                    "invalid_stage_record",
                )
            ),
            None,
        )
        if failed_stage is not None:
            failure_record = {
                "stage": failed_stage.get("stage"),
                "failure_class": failed_stage.get("failure_class"),
                "message": failed_stage.get("message"),
                "source": "stage-summary; inspect the untouched per-stage log",
            }
        else:
            failed_preflight = next(
                (
                    item
                    for item in preflight
                    if item.get("outcome") in ("failure", "cancelled", "timed_out")
                ),
                None,
            )
            if failed_preflight is not None:
                failure_record = {
                    "stage": failed_preflight["step"],
                    "failure_class": "preflight_step_failure_or_timeout",
                    "message": (
                        f"Preflight step '{failed_preflight['label']}' ended with "
                        f"outcome '{failed_preflight['outcome']}'; inspect its original "
                        "workflow log and any matching evidence file."
                    ),
                }

    if failure_record is not None:
        failure_stage = str(failure_record.get("stage", ""))
        if not failure_record.get("original_failure_excerpt"):
            excerpt = read_stage_log_excerpt(failure_stage)
            if excerpt:
                failure_record["original_failure_excerpt"] = excerpt
        stage_log = LOG_DIR / f"{failure_stage}.log"
        if stage_log.is_file():
            failure_record.setdefault("stage_log", str(stage_log))

    payload = {
        "head_sha": os.environ.get("GITHUB_SHA", "unknown"),
        "run_id": os.environ.get("GITHUB_RUN_ID", "unknown"),
        "run_attempt": os.environ.get("GITHUB_RUN_ATTEMPT", "unknown"),
        "recorded_at_utc": NOW_ISO,
        "acceptance": (
            "ARM64 emulator QA stages passed; this is not physical-device acceptance."
            if results and all(item.get("status") == "passed" for item in results)
            else "ARM64 emulator acceptance is not established; one or more required stages did not pass."
        ),
        "primary_failure": failure_record,
        "preflight": preflight,
        "stages": results,
    }
    (EVIDENCE_DIR / "stage-summary.json").write_text(
        json.dumps(payload, indent=2) + "\n", encoding="utf-8"
    )

    lines = [
        "## Staged ARM64 Android QA outcome",
        "",
        f"- Tested commit: `{payload['head_sha']}`",
        f"- Run: `{payload['run_id']}` (attempt `{payload['run_attempt']}`)",
        f"- Recorded at: `{NOW_ISO}`",
        f"- Acceptance boundary: {payload['acceptance']}",
        "",
        "| Preflight | Workflow outcome |",
        "|---|---|",
    ]
    for item in preflight:
        lines.append(f"| {item['label']} | {item['outcome']} |")
    lines.extend(
        [
            "",
            "| Stage | Result | Failure class | Start (UTC) | End / recorded (UTC) | Duration (s) |",
            "|---|---|---|---|---|---:|",
        ]
    )
    for item in results:
        lines.append(
            "| {label} | {status} | {failure} | {start} | {end} | {duration} |".format(
                label=item.get("label", item.get("stage", "unknown")),
                status=item.get("status", "unknown"),
                failure=item.get("failure_class") or "—",
                start=item.get("start_utc") or "not started",
                end=item.get("end_utc") or item.get("recorded_at_utc") or "unknown",
                duration=item.get("duration_seconds", 0),
            )
        )
    if failure_record is not None:
        lines.extend(["", "### Primary failure details", ""])
        failure_stage = html_escape(str(failure_record.get("stage", "unknown")))
        failure_class = html_escape(str(failure_record.get("failure_class", "unknown")))
        lines.append(f"- Stage: `{failure_stage}`")
        lines.append(f"- Failure class: `{failure_class}`")
        excerpt = failure_record.get("original_failure_excerpt")
        if excerpt:
            lines.extend(
                [
                    "",
                    "Bounded original failure-log excerpt:",
                    "",
                    "<pre>",
                    html_escape(str(excerpt), quote=False),
                    "</pre>",
                ]
            )
    lines.extend(
        [
            "",
            "Raw per-stage logs, emulator boot output, Android system/application logs, and bounded failure diagnostics are in the uploaded evidence artifact.",
            "",
        ]
    )
    summary = "\n".join(lines)
    (EVIDENCE_DIR / "stage-summary.md").write_text(summary, encoding="utf-8")
    summary_path = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary_path:
        with Path(summary_path).open("a", encoding="utf-8") as stream:
            stream.write(summary)


def main() -> None:
    EVIDENCE_DIR.mkdir(parents=True, exist_ok=True)
    collect_diagnostics()
    results = load_results()
    preflight = load_preflight_results()
    write_summary(results, preflight)
    print(f"ARM64 staged QA diagnostics and timing summary written to {EVIDENCE_DIR}.")


if __name__ == "__main__":
    main()
