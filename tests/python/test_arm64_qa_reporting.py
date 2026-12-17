from __future__ import annotations

import json
import os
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
