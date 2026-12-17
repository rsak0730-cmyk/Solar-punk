from __future__ import annotations

import json
import os
import signal
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
FINALIZER = ROOT / "tools/ci/finalize_android_arm64_emulator_qa.py"
STAGE_IDS = (
    "boot_guest",
    "verify_guest",
    "install_mobile",
    "launch_mobile",
    "offline_lifecycle",
    "compatibility_smoke",
)


class Arm64QaReportingTests(unittest.TestCase):
    def run_finalizer(
        self,
        temp_root: Path,
        outcomes: dict[str, str],
        preflight: dict[str, str] | None = None,
    ) -> dict:
        runner_temp = temp_root / "runner"
        evidence_dir = runner_temp / "evidence"
        summary_path = temp_root / "step-summary.md"
        runner_temp.mkdir(parents=True, exist_ok=True)
        env = os.environ.copy()
        env.update(
            {
                "RUNNER_TEMP": str(runner_temp),
                "SOLARWORLD_ANDROID_QA_EVIDENCE_DIR": str(evidence_dir),
                "ANDROID_HOME": str(temp_root / "missing-android-sdk"),
                "ANDROID_SERIAL": "emulator-5554",
                "GITHUB_SHA": "test-head",
                "GITHUB_RUN_ID": "test-run",
                "GITHUB_STEP_SUMMARY": str(summary_path),
            }
        )
        for stage in STAGE_IDS:
            env[f"ARM64_STEP_{stage.upper()}"] = outcomes.get(stage, "skipped")
        for step in (
            "checkout",
            "evidence",
            "shell_tools",
            "jdk",
            "android_setup",
            "android_sdk",
            "godot",
            "apk_export",
            "host_verify",
        ):
            env[f"ARM64_PREFLIGHT_{step.upper()}"] = (preflight or {}).get(step, "success")
        subprocess.run(
            [sys.executable, str(FINALIZER)],
            cwd=ROOT,
            env=env,
            check=True,
            timeout=90,
            stdout=subprocess.DEVNULL,
        )
        return json.loads((evidence_dir / "stage-summary.json").read_text(encoding="utf-8"))

    def test_boot_failure_annotation_includes_original_infrastructure_output(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            temp_root = Path(temp)
            fake_bin = temp_root / "fake-bin"
            android_home = temp_root / "android-sdk"
            avd_home = temp_root / "android-avd"
            evidence_dir = temp_root / "evidence"
            fake_bin.mkdir()
            (android_home / "emulator").mkdir(parents=True)
            (android_home / "platform-tools").mkdir(parents=True)
            (android_home / "system-images/android-35/google_apis/arm64-v8a").mkdir(
                parents=True
            )

            fake_commands = {
                "sdkmanager": "#!/bin/sh\nexit 0\n",
                "uname": """#!/usr/bin/env bash
if [[ $1 == -m ]]; then echo arm64
elif [[ $1 == -a ]]; then echo 'Synthetic arm64 test host'
else exec /usr/bin/uname "$@"
fi
""",
                "avdmanager": """#!/usr/bin/env bash
set -euo pipefail
name=''
while (($#)); do
  if [[ $1 == --name ]]; then name=$2; shift 2; else shift; fi
done
mkdir -p "$ANDROID_AVD_HOME/$name.avd"
printf 'AvdId=%s\\n' "$name" > "$ANDROID_AVD_HOME/$name.avd/config.ini"
""",
            }
            for name, content in fake_commands.items():
                script = fake_bin / name
                script.write_text(content, encoding="utf-8")
                script.chmod(0o755)
            fake_adb = android_home / "platform-tools/adb"
            fake_adb.write_text(
                """#!/bin/sh
if [ "$1" = start-server ]; then exit 0; fi
if [ "$1" = devices ]; then
  printf 'List of devices attached\\n'
  exit 0
fi
echo "Unexpected synthetic adb arguments: $*" >&2
exit 1
""",
                encoding="utf-8",
            )
            fake_adb.chmod(0o755)
            fake_emulator = android_home / "emulator/emulator"
            fake_emulator.write_text(
                """#!/bin/sh
echo 'FATAL | Synthetic ARM64 emulator could not initialize its host hypervisor' >&2
index=1
while [ "$index" -le 12 ]; do
  printf 'Synthetic boot diagnostic line %s\\n' "$index" >&2
  index=$((index + 1))
done
sleep 3
exit 17
""",
                encoding="utf-8",
            )
            fake_emulator.chmod(0o755)

            env = os.environ.copy()
            env.update(
                {
                    "PATH": f"{fake_bin}{os.pathsep}{env['PATH']}",
                    "RUNNER_TEMP": str(temp_root / "runner-temp"),
                    "SOLARWORLD_ANDROID_QA_EVIDENCE_DIR": str(evidence_dir),
                    "ANDROID_HOME": str(android_home),
                    "ANDROID_AVD_HOME": str(avd_home),
                    "ANDROID_SERIAL": "emulator-5554",
                    "SOLARWORLD_ANDROID_DEBUG_APK": "project.godot",
                    "SOLARWORLD_ANDROID_COMPATIBILITY_APK": "project.godot",
                }
            )
            result = subprocess.run(
                ["bash", "tools/ci/run_android_arm64_emulator_qa.sh", "boot_guest"],
                cwd=ROOT,
                env=env,
                check=False,
                capture_output=True,
                text=True,
                timeout=45,
            )
            pid_file = evidence_dir / "emulator.pid"
            if pid_file.is_file():
                try:
                    os.kill(int(pid_file.read_text(encoding="utf-8")), signal.SIGTERM)
                except ProcessLookupError:
                    pass

            self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
            self.assertIn("Original failure log excerpt", result.stdout)
            self.assertIn("%0A", result.stdout)
            self.assertIn(
                "FATAL | Synthetic ARM64 emulator could not initialize its host hypervisor",
                result.stdout,
            )
            failure = json.loads(
                (evidence_dir / "failure.json").read_text(encoding="utf-8")
            )
            self.assertEqual(failure["stage"], "boot_guest")
            self.assertEqual(failure["failure_class"], "infrastructure_failure")
            self.assertIn(
                "FATAL | Synthetic ARM64 emulator could not initialize its host hypervisor",
                failure["original_failure_excerpt"],
            )
            self.assertIn(
                "Synthetic boot diagnostic line 12", failure["original_failure_excerpt"]
            )
            self.assertLessEqual(len(failure["original_failure_excerpt"]), 12000)

    def test_unstarted_stages_are_reported_without_claiming_acceptance(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            summary = self.run_finalizer(Path(temp), {})
        self.assertIn("not established", summary["acceptance"])
        self.assertEqual([item["stage"] for item in summary["stages"]], list(STAGE_IDS))
        self.assertTrue(
            all(item["status"] == "not_reached" for item in summary["stages"])
        )
        self.assertTrue(
            all(item["duration_seconds"] == 0 for item in summary["stages"])
        )

    def test_finalizer_surfaces_stage_log_excerpt_when_stage_recorder_is_interrupted(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            temp_root = Path(temp)
            logs = temp_root / "runner" / "evidence" / "logs"
            logs.mkdir(parents=True)
            startup_lines = [
                "Guest boot started.",
                "FATAL | synthetic host hypervisor failure",
                *(f"Synthetic startup detail {index}" for index in range(1, 13)),
                "INFRASTRUCTURE_FAILURE: synthetic <boot> failure.",
            ]
            (logs / "boot_guest.log").write_text(
                "\n".join(startup_lines) + "\n", encoding="utf-8"
            )
            summary = self.run_finalizer(temp_root, {"boot_guest": "failure"})
            step_summary = (temp_root / "step-summary.md").read_text(encoding="utf-8")

        excerpt = summary["primary_failure"]["original_failure_excerpt"]
        self.assertIn("synthetic <boot> failure", excerpt)
        self.assertIn("FATAL | synthetic host hypervisor failure", excerpt)
        self.assertIn("Synthetic startup detail 12", excerpt)
        self.assertIn("Bounded original failure-log excerpt", step_summary)
        self.assertIn("synthetic &lt;boot&gt; failure", step_summary)
        self.assertNotIn("synthetic <boot> failure", step_summary)

    def test_interrupted_outer_stage_is_not_mislabeled_as_application_failure(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            temp_root = Path(temp)
            evidence_dir = temp_root / "runner" / "evidence"
            stage_dir = evidence_dir / "stages"
            stage_dir.mkdir(parents=True)
            started = int(time.time()) - 8
            (stage_dir / "boot_guest.json").write_text(
                json.dumps(
                    {
                        "stage": "boot_guest",
                        "start_utc": "2026-12-14T00:00:00Z",
                        "start_epoch": started,
                        "end_utc": None,
                        "duration_seconds": None,
                        "status": "running",
                        "failure_class": None,
                        "exit_code": None,
                    }
                ),
                encoding="utf-8",
            )
            summary = self.run_finalizer(temp_root, {"boot_guest": "failure"})
        first = summary["stages"][0]
        self.assertEqual(first["status"], "interrupted")
        self.assertEqual(
            first["failure_class"],
            "outer_step_timeout_or_runner_termination_unclassified",
        )
        self.assertGreaterEqual(first["duration_seconds"], 8)
        self.assertNotIn("application_failure", first["failure_class"])
        self.assertEqual(summary["primary_failure"]["stage"], "boot_guest")

    def test_preflight_failure_is_retained_when_no_qa_stage_started(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            summary = self.run_finalizer(
                Path(temp), {}, preflight={"android_sdk": "failure"}
            )
        self.assertEqual(
            summary["primary_failure"]["failure_class"],
            "preflight_step_failure_or_timeout",
        )
        self.assertEqual(summary["primary_failure"]["stage"], "android_sdk")
        self.assertTrue(
            all(item["status"] == "not_reached" for item in summary["stages"])
        )

    def test_passed_stages_explicitly_keep_physical_device_gate_open(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            temp_root = Path(temp)
            evidence_dir = temp_root / "runner" / "evidence"
            stage_dir = evidence_dir / "stages"
            stage_dir.mkdir(parents=True)
            for stage in STAGE_IDS:
                (stage_dir / f"{stage}.json").write_text(
                    json.dumps(
                        {
                            "stage": stage,
                            "start_utc": "2026-12-14T00:00:00Z",
                            "end_utc": "2026-12-14T00:00:05Z",
                            "duration_seconds": 5,
                            "status": "passed",
                            "failure_class": None,
                        }
                    ),
                    encoding="utf-8",
                )
            summary = self.run_finalizer(
                temp_root, {stage: "success" for stage in STAGE_IDS}
            )
        self.assertTrue(all(item["status"] == "passed" for item in summary["stages"]))
        self.assertIn("not physical-device acceptance", summary["acceptance"])


if __name__ == "__main__":
    unittest.main()
