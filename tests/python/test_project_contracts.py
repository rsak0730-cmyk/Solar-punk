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
            "tests/godot/capture_m7_automation_panel.gd",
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

    def test_compatibility_variant_lowers_minimum_android_api(self) -> None:
        presets = (ROOT / "export_presets.cfg").read_text(encoding="utf-8")
        compatibility_presets = export_android.replace_compatibility_min_sdk(presets)
        self.assertIn('gradle_build/min_sdk="21"', compatibility_presets)
        self.assertIn('gradle_build/min_sdk="24"', presets)

    def test_renderer_replacement_requires_one_setting(self) -> None:
        with self.assertRaises(ValueError):
            export_android.replace_renderer_setting("[rendering]\n", "compatibility")

    def test_compatibility_minimum_replacement_requires_both_presets(self) -> None:
        with self.assertRaises(ValueError):
            export_android.replace_compatibility_min_sdk("[preset.0.options]\n")

    def test_unrecognized_renderer_is_rejected(self) -> None:
        with self.assertRaises(ValueError):
            export_android.replace_renderer_setting("renderer/rendering_method=\"mobile\"\n", "forward_plus")


if __name__ == "__main__":
    unittest.main()
