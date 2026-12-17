from __future__ import annotations

import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))

import export_android
import validate_project


class ProjectContractTests(unittest.TestCase):
    def test_static_project_contracts(self) -> None:
        self.assertEqual(validate_project.validate_project(ROOT), [])

    def test_android_default_orientation_is_landscape(self) -> None:
        project = (ROOT / "project.godot").read_text(encoding="utf-8")
        self.assertIn("window/handheld/orientation=0", project)

    def test_m4_building_and_crafting_systems_are_required(self) -> None:
        required = (
            "scripts/building/construction_system.gd",
            "scripts/building/building_catalog.gd",
            "scripts/building/placed_structure.gd",
            "scripts/building/placement_validator.gd",
            "scripts/crafting/crafting_system.gd",
            "data/buildings/field_workbench.tres",
            "data/recipes/fiber_cord.tres",
            "tests/godot/test_building_crafting.gd",
        )
        for relative_path in required:
            with self.subTest(path=relative_path):
                self.assertTrue((ROOT / relative_path).is_file())

    def test_m6_energy_systems_are_required(self) -> None:
        required = (
            "scripts/energy/energy_contract.gd",
            "scripts/energy/renewable_environment.gd",
            "scripts/energy/energy_network_visualizer.gd",
            "scripts/energy/island_energy_runtime.gd",
            "data/buildings/solar_panel.tres",
            "data/buildings/wind_turbine.tres",
            "data/buildings/battery.tres",
            "data/buildings/wireless_relay.tres",
            "data/buildings/smart_workbench.tres",
            "data/recipes/conductive_coil.tres",
            "tests/godot/test_energy_systems.gd",
            "tests/godot/test_energy_dispatch.gd",
            "tests/godot/test_energy_management_panel.gd",
            "tests/godot/capture_m6_energy_panel.gd",
            ".github/workflows/m5-validation.yml",
            "docs/MILESTONE_6_RENEWABLE_ENERGY.md",
        )
        for relative_path in required:
            with self.subTest(path=relative_path):
                self.assertTrue((ROOT / relative_path).is_file())
        project = (ROOT / "project.godot").read_text(encoding="utf-8")
        self.assertIn("energy_panel=", project)
        runtime = (ROOT / "scripts/world/island_scene.gd").read_text(encoding="utf-8")
        self.assertIn("IslandEnergyRuntime", runtime)
        self.assertIn('state["energy"]', runtime)

    def test_m7_automation_fishing_and_ci_are_required(self) -> None:
        required = (
            "scripts/automation/automation_contract.gd",
            "scripts/automation/automation_storage.gd",
            "scripts/automation/island_automation_runtime.gd",
            "scripts/automation/automation_persistence_validator.gd",
            "scripts/automation/automation_state_presenter.gd",
            "scripts/fishing/fishing_catalog.gd",
            "scripts/fishing/fishing_location_definition.gd",
            "scripts/fishing/island_fishing_runtime.gd",
            "scripts/fishing/fishing_spot.gd",
            "scripts/world/island_feature_services.gd",
            "scripts/ui/automation_management_panel.gd",
            "data/buildings/resource_depot.tres",
            "data/buildings/transport_drone.tres",
            "data/buildings/fishing_drone.tres",
            "data/buildings/automated_sprinkler.tres",
            "data/fishing/sunwell_pool.tres",
            "data/fishing/windward_pool.tres",
            "data/items/sunscale_fish.tres",
            "data/items/glassfin.tres",
            "data/items/cloudfin.tres",
            "data/items/tide_fiber.tres",
            "tests/godot/test_automation_fishing.gd",
            "tests/godot/automation_panel_draft_test.gd",
            "tests/godot/automation_priority_test.gd",
            "tests/godot/automation_long_session_test.gd",
            "tests/godot/capture_m7_automation_panel.gd",
            "tools/ci/run_with_diagnostics.sh",
            "tools/ci/capture_android_emulator_diagnostics.sh",
            "tools/ci/run_android_emulator_qa.sh",
            "tools/ci/run_android_arm64_emulator_qa.sh",
            "tools/ci/test_android_emulator.sh",
            "tools/ci/test_android_release_apk.sh",
            "tools/ci/verify_android_aab.sh",
            ".github/workflows/m7-arm64-emulator-probe.yml",
            "docs/ANDROID_RELEASE_PROCESS.md",
            "docs/MILESTONE_7_AUTOMATION_AND_FISHING.md",
        )
        for relative_path in required:
            with self.subTest(path=relative_path):
                self.assertTrue((ROOT / relative_path).is_file())
        workflow = (ROOT / ".github/workflows/m5-validation.yml").read_text(encoding="utf-8")
        self.assertIn("Run all eleven Godot test suites", workflow)
        self.assertIn("automation_fishing", workflow)
        self.assertIn("capture_m7_automation_panel.gd", workflow)
        project = (ROOT / "project.godot").read_text(encoding="utf-8")
        self.assertIn("automation_panel=", project)
        automation_binding = next(
            line for line in project.splitlines() if line.startswith("automation_panel=")
        )
        self.assertRegex(automation_binding, r'"physical_keycode":4194339(?:\D|$)')
        milestone = (ROOT / "docs/MILESTONE_7_AUTOMATION_AND_FISHING.md").read_text(
            encoding="utf-8"
        )
        self.assertIn("not parity claims", milestone)
        self.assertIn("Automation and Fishing", milestone)
        self.assertIn("ascending numeric priority", milestone)
        self.assertIn("M7 source-requirement and feature-parity audit", milestone)
        self.assertIn("AUT-01", milestone)
        self.assertIn("AUT-02", milestone)
        self.assertIn("FSH-01", milestone)
        self.assertIn("current 1.4", milestone)

    def test_release_apk_format_can_be_selected_without_changing_default_aab(self) -> None:
        self.assertEqual(export_android.resolve_artifact_format("debug"), "apk")
        self.assertEqual(export_android.resolve_artifact_format("release"), "aab")
        self.assertEqual(export_android.resolve_artifact_format("release", "apk"), "apk")
        self.assertEqual(export_android.PRESET_NAMES["apk"], "Android - ARM64 APK")
        self.assertEqual(export_android.PRESET_NAMES["aab"], "Android - ARM64 AAB")
        with self.assertRaises(ValueError):
            export_android.resolve_artifact_format("release", "bundle")

    def test_android_compatibility_release_and_emulator_gates_are_wired(self) -> None:
        workflow = (ROOT / ".github/workflows/m5-validation.yml").read_text(encoding="utf-8")
        self.assertIn("run: bash tools/ci/run_android_emulator_qa.sh", workflow)
        self.assertIn("release-x86-apk-export", workflow)
        self.assertIn("--configuration release", workflow)
        self.assertIn("--format apk", workflow)
        self.assertIn("solarworld-mobile-x86_64-release.apk", workflow)
        self.assertIn("solarworld-android-release-qa-aab-${{ github.sha }}", workflow)
        self.assertIn("solarworld-android-release-qa-apk-${{ github.sha }}", workflow)
        self.assertIn("id: android_emulator", workflow)
        self.assertNotIn("reactivecircus/android-emulator-runner", workflow)
        self.assertIn("Export and verify the isolated Compatibility renderer APK", workflow)
        self.assertIn("verify_android_aab.sh", workflow)
        self.assertIn("run_with_diagnostics.sh", workflow)
        self.assertIn("Surface Android emulator QA failure details", workflow)
        self.assertIn("Upload Android emulator setup diagnostics", workflow)
        self.assertIn("Upload Android emulator performance snapshots", workflow)
        self.assertIn("solarworld-android-emulator-runtime.log", workflow)
        self.assertIn("solarworld-android-emulator-setup-diagnostics-${{ github.sha }}", workflow)
        emulator_setup = (ROOT / "tools/ci/run_android_emulator_qa.sh").read_text(encoding="utf-8")
        self.assertIn("API_LEVEL=35", emulator_setup)
        self.assertIn("google_apis_playstore;x86_64", emulator_setup)
        self.assertIn('"$SDKMANAGER_BIN" --install', emulator_setup)
        self.assertIn("--device pixel_6", emulator_setup)
        self.assertIn("PlayStore.enabled yes", emulator_setup)
        self.assertIn("start-server", emulator_setup)
        self.assertIn("sys.boot_completed", emulator_setup)
        self.assertIn("stable_state", emulator_setup)
        self.assertIn("test_android_emulator.sh", emulator_setup)
        self.assertIn("test_android_release_apk.sh", emulator_setup)
        self.assertIn("solarworld-ci-temporary-release.jks", workflow)
        release_install = (ROOT / "tools/ci/test_android_release_apk.sh").read_text(encoding="utf-8")
        self.assertIn('shell getprop ro.build.version.sdk', release_install)
        self.assertIn('targetSdkVersion:', release_install)
        self.assertIn('shell settings get global airplane_mode_on', release_install)
        self.assertIn('shell pm uninstall "$PACKAGE_ID"', release_install)
        self.assertIn('shell monkey -p "$PACKAGE_ID"', release_install)
        self.assertIn('shell dumpsys activity activities', release_install)
        self.assertIn("foreground soak", release_install)
        self.assertIn("SOAK_SECONDS", release_install)
        self.assertIn('shell dumpsys meminfo "$PACKAGE_ID"', release_install)
        self.assertIn('shell dumpsys gfxinfo "$PACKAGE_ID"', release_install)
        versions = (ROOT / "tools/versions.env").read_text(encoding="utf-8")
        self.assertIn("BUNDLETOOL_VERSION=1.18.3", versions)
        self.assertIn("BUNDLETOOL_SHA256=a099cfa1543f55593bc2ed16a70a7c67fe54b1747bb7301f37fdfd6d91028e29", versions)
        aab_verifier = (ROOT / "tools/ci/verify_android_aab.sh").read_text(encoding="utf-8")
        self.assertIn("java -jar", aab_verifier)
        self.assertIn("validate --bundle", aab_verifier)
        self.assertIn("jarsigner -verify", aab_verifier)
        emulator_test = (ROOT / "tools/ci/test_android_emulator.sh").read_text(encoding="utf-8")
        self.assertIn("airplane_mode_on", emulator_test)
        self.assertNotIn("android.intent.action.AIRPLANE_MODE", emulator_test)
        self.assertIn("svc wifi disable", emulator_test)
        self.assertIn("svc data disable", emulator_test)
        self.assertIn("enabled_accessibility_services", emulator_test)
        self.assertIn("settings delete secure enabled_accessibility_services", emulator_test)
        self.assertNotIn('settings put secure enabled_accessibility_services ""', emulator_test)
        self.assertIn("Camera view", emulator_test)
        self.assertNotIn("input keyevent 141", emulator_test)
        self.assertIn("solarworld-mobile-x86_64-debug.apk", emulator_test)
        self.assertIn('shell run-as "$PACKAGE_ID" find . -type f -name slot_01.json -print', emulator_test)
        self.assertIn("grep -m1 '/saves/slot_01.json$'", emulator_test)
        self.assertNotIn('shell run-as "$PACKAGE_ID" sh -c', emulator_test)
        self.assertIn("dismiss_android_startup_prompts", emulator_test)
        self.assertIn('node.attrib.get("text", "").strip() == "Got it"', emulator_test)
        self.assertIn('"accessibility suite" in joined_labels', emulator_test)
        self.assertIn("don’t allow", emulator_test)
        self.assertIn("enable_talkback", emulator_test)
        self.assertIn('pm grant "$TALKBACK_PACKAGE" android.permission.POST_NOTIFICATIONS', emulator_test)
        self.assertIn('grep -Fxq "package:$TALKBACK_PACKAGE" <<<"$installed_packages"', emulator_test)
        self.assertNotIn("pm list packages | tr -d '\\r' | grep -Fxq", emulator_test)
        self.assertIn("touch_exploration_enabled 1", emulator_test)
        self.assertIn("touch_exploration_enabled | tr -d", emulator_test)
        self.assertIn('input tap $x $y; sleep 0.12; input tap $x $y', emulator_test)
        self.assertIn("double-tap window", emulator_test)
        talkback_gate_at = emulator_test.index('if [[ "$ENABLE_TALKBACK" == "true" ]]')
        first_launch_at = emulator_test.index("\n  launch_app\n", talkback_gate_at)
        self.assertLess(talkback_gate_at, first_launch_at)
        self.assertIn("wait_for_resumed_activity", emulator_test)
        self.assertIn('echo "APPLICATION_FAILURE: SolarWorld did not remain running on the Android emulator."', emulator_test)
        self.assertIn("sleep \"$SUSPEND_SECONDS\"", emulator_test)
        self.assertIn("capture_performance_snapshot", emulator_test)
        self.assertIn('shell dumpsys meminfo "$PACKAGE_ID"', emulator_test)
        self.assertIn('shell dumpsys gfxinfo "$PACKAGE_ID"', emulator_test)
        self.assertIn('SUSPEND_SECONDS="${SOLARWORLD_ANDROID_SUSPEND_SECONDS:-10}"', emulator_test)
        self.assertIn("uiautomator dump --compressed", emulator_test)
        self.assertIn("wait_for_accessible_game_hud", emulator_test)
        self.assertIn('grep -Fq "Save game" "$host_tree"', emulator_test)
        self.assertIn("sleep 12\n  dismiss_android_startup_prompts", emulator_test)
        self.assertIn('label.startswith(f"{target}:")', emulator_test)
        self.assertIn('tap_accessible_control "Save game"', emulator_test)
        self.assertIn('tap_accessible_control "Camera view" once', emulator_test)
        self.assertIn('activate_camera_control "First person"', emulator_test)
        self.assertIn('activate_camera_control "Third person"', emulator_test)
        self.assertIn("blindly sending a double tap can change mode twice", emulator_test)
        self.assertIn("wait_for_camera_mode_briefly", emulator_test)
        emulator_diagnostics = (ROOT / "tools/ci/capture_android_emulator_diagnostics.sh").read_text(
            encoding="utf-8"
        )
        self.assertIn("solarworld-camera-mode.xml", emulator_diagnostics)
        self.assertIn('node.attrib.get("content-desc", "").strip()', emulator_diagnostics)
        self.assertIn('grep -Fq "Camera: $expected_mode" "$host_tree"', emulator_test)
        self.assertIn("wait_for_automation_panel", emulator_test)
        self.assertNotIn("retrying with the mapped F8 shortcut", emulator_test)
        self.assertNotIn("KEYCODE_F8", emulator_test)
        self.assertIn('tap_accessible_control "Automation and Fishing management"', emulator_test)
        self.assertIn('"Select an automation device"', emulator_test)
        self.assertIn('"No automation device is available on this island."', emulator_test)
        self.assertIn("Recent application warnings/errors for PID", emulator_test)
        self.assertIn("Visible Android accessibility labels after the save attempt", emulator_test)
        self.assertIn("the accessible Save game control was activated, but slot_01.json did not appear.", emulator_test)
        self.assertIn("Save game", emulator_test)
        self.assertIn("slot_01.json", emulator_test)
        foundation_hud = (ROOT / "scripts/ui/foundation_hud.gd").read_text(encoding="utf-8")
        self.assertIn('save_button.accessibility_name = "Save game"', foundation_hud)
        exporter = (ROOT / "tools/export_android.py").read_text(encoding="utf-8")
        self.assertIn('"--abi", choices=SUPPORTED_ABIS', exporter)
        self.assertIn('"--editor"', exporter)
        self.assertIn("--abi x86_64", workflow)

    def test_manual_hosted_arm64_probe_uses_bounded_independent_stages_and_preserves_evidence(self) -> None:
        workflow = (ROOT / ".github/workflows/m7-arm64-emulator-probe.yml").read_text(
            encoding="utf-8"
        )
        self.assertIn("workflow_dispatch:", workflow)
        self.assertIn("workflow_call:", workflow)
        dispatcher = (ROOT / ".github/workflows/m5-validation.yml").read_text(encoding="utf-8")
        self.assertIn("run_arm64_emulator_probe", dispatcher)
        self.assertIn("cancel-in-progress: ${{ github.event_name != 'workflow_dispatch' || inputs.run_arm64_emulator_probe != true }}", dispatcher)
        self.assertIn("'arm64-probe' || 'full-validation'", dispatcher)
        self.assertIn("uses: ./.github/workflows/m7-arm64-emulator-probe.yml", dispatcher)
        self.assertIn("runs-on: macos-26", workflow)
        self.assertIn("brew install --quiet bash coreutils", workflow)
        self.assertIn("cancel-in-progress: false", workflow)
        self.assertIn("timeout-minutes: 130", workflow)
        stage_runner = (ROOT / "tools/ci/run_android_arm64_emulator_qa.sh").read_text(encoding="utf-8")
        self.assertIn("Original failure log excerpt:", stage_runner)
        self.assertIn('payload["original_failure_excerpt"] = excerpt', stage_runner)
        finalizer = (ROOT / "tools/ci/finalize_android_arm64_emulator_qa.py").read_text(encoding="utf-8")
        self.assertIn("read_stage_log_excerpt", finalizer)
        self.assertIn("Bounded original failure-log excerpt:", finalizer)
        self.assertIn("system-images;android-35;google_apis;arm64-v8a", workflow)
        self.assertIn("native ARM64 macOS emulator host", workflow)
        self.assertIn("SOLARWORLD_ANDROID_EXPECTED_ABI: arm64-v8a", workflow)
        for stage in (
            "boot_guest",
            "verify_guest",
            "install_mobile",
            "launch_mobile",
            "offline_lifecycle",
            "compatibility_smoke",
        ):
            with self.subTest(stage=stage):
                self.assertIn(f"id: {stage}", workflow)
                self.assertIn(f"run_android_arm64_emulator_qa.sh {stage}", workflow)
        self.assertNotIn("timeout-minutes: 75", workflow)
        self.assertIn("if: always()", workflow)
        self.assertIn("finalize_android_arm64_emulator_qa.py", workflow)
        self.assertIn("ARM64_PREFLIGHT_SHELL_TOOLS: ${{ steps.setup_shell_tools.outcome }}", workflow)
        self.assertIn("ARM64_PREFLIGHT_ANDROID_SDK: ${{ steps.android_sdk.outcome }}", workflow)
        self.assertIn("ARM64_PREFLIGHT_APK_EXPORT: ${{ steps.export_apks.outcome }}", workflow)
        self.assertIn("Upload staged ARM64 emulator diagnostics and test evidence", workflow)
        self.assertIn("if-no-files-found: warn", workflow)
        job_environment = workflow.split("    steps:", maxsplit=1)[0]
        self.assertNotIn("runner.temp", job_environment)
        self.assertIn("SOLARWORLD_ANDROID_QA_EVIDENCE_DIR=%s", workflow)
        self.assertIn("ANDROID_AVD_HOME=%s", workflow)
        self.assertIn("sdk-install.log", workflow)
        self.assertIn("ARM64 Android SDK setup failed", workflow)
        self.assertNotIn("GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD", workflow)

        stage_runner = (ROOT / "tools/ci/run_android_arm64_emulator_qa.sh").read_text(
            encoding="utf-8"
        )
        phase_runner = (ROOT / "tools/ci/run_android_arm64_emulator_qa_phase.sh").read_text(
            encoding="utf-8"
        )
        for stage in (
            "boot_guest",
            "verify_guest",
            "install_mobile",
            "launch_mobile",
            "offline_lifecycle",
            "compatibility_smoke",
        ):
            with self.subTest(stage=stage):
                self.assertIn(stage, stage_runner)
                self.assertIn(stage, workflow)
        self.assertIn("STAGE_BUDGET_SECONDS=600", stage_runner)
        self.assertIn("STAGE_BUDGET_SECONDS=720", stage_runner)
        self.assertIn("timeout --signal=TERM", stage_runner)
        self.assertIn("start_utc", stage_runner)
        self.assertIn("duration_seconds", stage_runner)
        self.assertIn("sys.boot_completed", phase_runner)
        self.assertIn("primary_abi", phase_runner)
        self.assertIn("\"-accel\", \"auto\"", phase_runner)
        self.assertIn("start_new_session=True", phase_runner)
        self.assertIn("host_arch\" != 'arm64'", phase_runner)
        self.assertNotIn("setsid \"$EMULATOR_BIN\"", phase_runner)
        self.assertIn("450-second boot deadline", phase_runner)
        self.assertIn("test_android_emulator.sh", phase_runner)
        self.assertIn("infrastructure_timeout", stage_runner)
        self.assertIn("application_test_failure", stage_runner)

        emulator_test = (ROOT / "tools/ci/test_android_emulator.sh").read_text(encoding="utf-8")
        for phase in ("install", "launch", "offline", "compatibility", "all"):
            self.assertIn(f'  {phase})', emulator_test)
        self.assertIn("airplane_mode_on 1", emulator_test)
        self.assertIn("offline-save-after-pause.json", emulator_test)
        self.assertIn("offline-save-after-relaunch.json", emulator_test)
        self.assertIn("wait_for_resumed_activity", emulator_test)
        self.assertIn("INFRASTRUCTURE_COMMAND_TIMEOUT:", emulator_test)
        self.assertIn("adb-timeouts-${QA_PHASE}.log", emulator_test)
        self.assertIn("adb-timeouts-offline.log", stage_runner)
        self.assertIn("trap capture_phase_diagnostics EXIT", emulator_test)
        self.assertIn('"$base-system.log"', emulator_test)
        self.assertIn('"$base-crash.log"', emulator_test)
        self.assertIn('"$base-application.log"', emulator_test)
        self.assertIn('"$QA_EVIDENCE_DIR/app-startup.log"', emulator_test)
        self.assertIn("APPLICATION_FAILURE: SolarWorld did not remain running", emulator_test)
        self.assertNotIn("retrying with the mapped F8 shortcut", emulator_test)
        self.assertNotIn("KEYCODE_F8", emulator_test)

        finalizer = (ROOT / "tools/ci/finalize_android_arm64_emulator_qa.py").read_text(
            encoding="utf-8"
        )
        self.assertIn("system-logcat-final.txt", finalizer)
        self.assertIn("application-log-final.txt", finalizer)
        self.assertIn("application-crash-buffer-final.txt", finalizer)
        self.assertIn("stage-summary.json", finalizer)
        self.assertIn("not physical-device acceptance", finalizer)
        installer = (ROOT / "tools/ci/install_official_godot.sh").read_text(
            encoding="utf-8"
        )
        self.assertIn("Linux:aarch64|Linux:arm64", installer)
        self.assertIn('godot_host_platform="macos"', installer)
        self.assertIn("${godot_host_platform}.${godot_host_arch}.zip", installer)
        self.assertIn("Library/Application Support/Godot/export_templates", installer)

    def test_production_android_signing_procedure_keeps_secrets_out_of_source(self) -> None:
        release_doc = (ROOT / "docs/ANDROID_RELEASE_PROCESS.md").read_text(encoding="utf-8")
        self.assertIn("No production key", release_doc)
        self.assertIn("GODOT_ANDROID_KEYSTORE_RELEASE_PATH", release_doc)
        self.assertIn("protected secret manager", release_doc)
        self.assertIn("Do not put password values in shell arguments", release_doc)
        self.assertIn("restricted **internal testing** track", release_doc)
        self.assertIn("never be uploaded as a production release", release_doc)
        gitignore = (ROOT / ".gitignore").read_text(encoding="utf-8")
        for pattern in ("*.keystore", "*.jks", "*.p12", "*.pfx", "*.pem", "*.key", ".env.*"):
            with self.subTest(pattern=pattern):
                self.assertIn(pattern, gitignore)

    def test_android_abi_override_is_isolated_to_the_temporary_presets(self) -> None:
        original = (ROOT / "export_presets.cfg").read_text(encoding="utf-8")
        x86_64 = export_android.replace_android_architecture(original, "x86_64")
        self.assertEqual(original.count("architectures/arm64-v8a=true"), 2)
        self.assertEqual(x86_64.count("architectures/arm64-v8a=true"), 0)
        self.assertEqual(x86_64.count("architectures/x86_64=true"), 2)
        self.assertIn("architectures/arm64-v8a=true", original)
        with self.assertRaises(ValueError):
            export_android.replace_android_architecture(original, "armeabi-v7a")
        with self.assertRaises(ValueError):
            export_android.replace_android_architecture("[preset.0.options]\n", "x86_64")

    def test_mobile_renderer_variant_is_isolated_setting(self) -> None:
        original = (ROOT / "project.godot").read_text(encoding="utf-8")
        compatibility = export_android.replace_renderer_setting(original, "compatibility")
        self.assertIn('renderer/rendering_method="gl_compatibility"', compatibility)
        self.assertIn('renderer/rendering_method="mobile"', original)
        self.assertNotIn('renderer/rendering_method="gl_compatibility"', original)

    def test_mobile_variant_keeps_primary_setting(self) -> None:
        original = (ROOT / "project.godot").read_text(encoding="utf-8")
        mobile = export_android.replace_renderer_setting(original, "mobile")
        self.assertIn('renderer/rendering_method="mobile"', mobile)

    def test_compatibility_export_preserves_godot_minimum_android_api(self) -> None:
        presets = (ROOT / "export_presets.cfg").read_text(encoding="utf-8")
        compatibility_presets = export_android.replace_android_architecture(
            presets, "arm64-v8a"
        )
        self.assertEqual(presets.count('gradle_build/min_sdk="24"'), 2)
        self.assertEqual(compatibility_presets.count('gradle_build/min_sdk="24"'), 2)

    def test_renderer_replacement_requires_one_setting(self) -> None:
        with self.assertRaises(ValueError):
            export_android.replace_renderer_setting("[rendering]\n", "compatibility")

    def test_unrecognized_renderer_is_rejected(self) -> None:
        with self.assertRaises(ValueError):
            export_android.replace_renderer_setting("renderer/rendering_method=\"mobile\"\n", "forward_plus")


if __name__ == "__main__":
    unittest.main()
