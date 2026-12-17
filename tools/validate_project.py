#!/usr/bin/env python3
"""Static contract checks for the SolarWorld Godot project (standard library only)."""

from __future__ import annotations

import configparser
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def _parse_config(path: Path) -> configparser.ConfigParser:
    parser = configparser.ConfigParser(interpolation=None, strict=True)
    content = path.read_text(encoding="utf-8")
    if not content.lstrip().startswith("["):
        content = "[global]\n" + content
    parser.read_string(content, source=str(path))
    return parser


def validate_project(root: Path = ROOT) -> list[str]:
    errors: list[str] = []
    project_path = root / "project.godot"
    preset_path = root / "export_presets.cfg"
    if not project_path.is_file():
        return ["project.godot is missing"]
    if not preset_path.is_file():
        return ["export_presets.cfg is missing"]

    try:
        project = _parse_config(project_path)
        presets = _parse_config(preset_path)
    except (configparser.Error, OSError) as error:
        return [f"Could not parse project configuration: {error}"]

    expected_settings = {
        ("application", "config/name"): '"SolarWorld"',
        ("application", "run/main_scene"): '"res://scenes/bootstrap/main.tscn"',
        ("application", "config/icon"): '"res://assets/icons/solarworld_icon.svg"',
        ("display", "window/handheld/orientation"): "0",
        ("rendering", "renderer/rendering_method"): '"mobile"',
        ("rendering", "textures/vram_compression/import_etc2_astc"): "true",
    }
    for (section, key), expected in expected_settings.items():
        actual = project.get(section, key, fallback=None)
        if actual != expected:
            errors.append(f"Expected [{section}] {key}={expected}, got {actual!r}")

    if "4.8" not in project.get("application", "config/features", fallback=""):
        errors.append("Project feature baseline must declare Godot 4.8")
    if project.get("autoload", "SaveManager", fallback=None) != '"*res://scripts/saving/save_manager.gd"':
        errors.append("SaveManager autoload is not configured")
    if project.get("autoload", "GraphicsQualityManager", fallback=None) != '"*res://scripts/graphics/graphics_quality_manager.gd"':
        errors.append("GraphicsQualityManager autoload is not configured")

    required_actions = {
        "move_forward",
        "move_backward",
        "move_left",
        "move_right",
        "jump",
        "sprint",
        "interact",
        "camera_toggle",
        "build_mode",
        "inventory",
        "pause",
        "manual_save",
        "energy_panel",
        "automation_panel",
    }
    missing_actions = required_actions.difference(project["input"] if project.has_section("input") else set())
    if missing_actions:
        errors.append("Missing InputMap actions: " + ", ".join(sorted(missing_actions)))

    expected_presets = {
        "preset.0": ("Android - ARM64 APK", "0", "build/android/solarworld-mobile-debug.apk"),
        "preset.1": ("Android - ARM64 AAB", "1", "build/android/solarworld-mobile-release.aab"),
    }
    for section, (name, export_format, output_path) in expected_presets.items():
        if presets.get(section, "name", fallback=None) != f'"{name}"':
            errors.append(f"Missing Android export preset: {name}")
        if presets.get(section, "platform", fallback=None) != '"Android"':
            errors.append(f"{name} must target Android")
        options_section = f"{section}.options"
        if presets.get(options_section, "package/unique_name", fallback=None) != '"com.solarworld.game"':
            errors.append(f"{name} must use application ID com.solarworld.game")
        if presets.get(options_section, "architectures/arm64-v8a", fallback=None) != "true":
            errors.append(f"{name} must enable arm64-v8a")
        if presets.get(options_section, "gradle_build/use_gradle_build", fallback=None) != "true":
            errors.append(f"{name} must use the Android Gradle build for SDK overrides")
        if presets.get(options_section, "gradle_build/export_format", fallback=None) != export_format:
            errors.append(f"{name} has the wrong APK/AAB export format")
        if presets.get(options_section, "gradle_build/min_sdk", fallback=None) != '"24"':
            errors.append(f"{name} must pin Android min SDK 24 for Vulkan")
        if presets.get(options_section, "gradle_build/target_sdk", fallback=None) != '"36"':
            errors.append(f"{name} must pin Android target SDK 36")
        if presets.get(options_section, "permissions/internet", fallback=None) != "false":
            errors.append(f"{name} must not request internet permission")
        if presets.get(section, "export_path", fallback=None) != f'"{output_path}"':
            errors.append(f"{name} output path is incorrect")

    resource_paths: set[str] = set()
    project_text_files = [
        project_path,
        *root.glob("scenes/**/*.tscn"),
        *root.glob("scripts/**/*.gd"),
        *root.glob("data/**/*.tres"),
    ]
    for source_path in project_text_files:
        content = source_path.read_text(encoding="utf-8")
        resource_paths.update(re.findall(r'res://([^"\s)]+)', content))
    for resource_path in sorted(resource_paths):
        if not (root / resource_path).exists():
            errors.append(f"Referenced project resource does not exist: res://{resource_path}")

    required_files = [
        "scripts/core/app_bootstrap.gd",
        "scripts/camera/camera_manager.gd",
        "scripts/player/player_controller.gd",
        "scripts/graphics/graphics_quality_manager.gd",
        "scripts/saving/save_manager.gd",
        "scripts/ui/foundation_hud.gd",
        "scripts/ui/mobile_controls.gd",
        "scripts/ui/virtual_joystick.gd",
        "scripts/world/island_definition.gd",
        "scripts/world/island_scene.gd",
        "scripts/world/world_manager.gd",
        "scripts/world/cloud_layer.gd",
        "scripts/building/building_definition.gd",
        "scripts/building/building_catalog.gd",
        "scripts/building/placed_structure.gd",
        "scripts/building/placement_validator.gd",
        "scripts/building/construction_system.gd",
        "scripts/crafting/recipe_definition.gd",
        "scripts/crafting/recipe_catalog.gd",
        "scripts/crafting/crafting_system.gd",
        "scripts/energy/energy_contract.gd",
        "scripts/energy/renewable_environment.gd",
        "scripts/energy/energy_network_visualizer.gd",
        "scripts/energy/island_energy_runtime.gd",
        "scripts/ui/energy_management_panel.gd",
        "scripts/ui/foundation_hud_layout.gd",
        "scripts/ui/foundation_hud_status.gd",
        "scripts/core/runtime_value_validator.gd",
        "scripts/automation/automation_contract.gd",
        "scripts/automation/automation_persistence_validator.gd",
        "scripts/automation/automation_state_presenter.gd",
        "scripts/automation/automation_storage.gd",
        "scripts/automation/island_automation_runtime.gd",
        "scripts/fishing/fishing_catalog.gd",
        "scripts/fishing/fishing_location_definition.gd",
        "scripts/fishing/fishing_spot.gd",
        "scripts/fishing/island_fishing_runtime.gd",
        "scripts/ui/automation_management_panel.gd",
        "scripts/world/island_feature_services.gd",
        "data/buildings/timber_platform.tres",
        "data/buildings/reed_screen.tres",
        "data/buildings/woven_canopy.tres",
        "data/buildings/field_workbench.tres",
        "data/buildings/solar_panel.tres",
        "data/buildings/wind_turbine.tres",
        "data/buildings/battery.tres",
        "data/buildings/wireless_relay.tres",
        "data/buildings/smart_workbench.tres",
        "data/items/conductive_coil.tres",
        "data/recipes/conductive_coil.tres",
        "data/recipes/fiber_cord.tres",
        "data/recipes/timber_plank.tres",
        "data/items/fiber_cord.tres",
        "data/items/timber_plank.tres",
        "data/items/sunscale_fish.tres",
        "data/items/glassfin.tres",
        "data/items/cloudfin.tres",
        "data/items/tide_fiber.tres",
        "data/buildings/resource_depot.tres",
        "data/buildings/transport_drone.tres",
        "data/buildings/fishing_drone.tres",
        "data/buildings/automated_sprinkler.tres",
        "data/fishing/sunwell_pool.tres",
        "data/fishing/windward_pool.tres",
        "tests/godot/test_building_crafting.gd",
        "tests/godot/test_energy_systems.gd",
        "tests/godot/test_energy_dispatch.gd",
        "tests/godot/test_energy_management_panel.gd",
        "tests/godot/capture_m6_energy_panel.gd",
        "tests/godot/test_automation_fishing.gd",
        "tests/godot/automation_panel_draft_test.gd",
        "tests/godot/capture_m7_automation_panel.gd",
        "docs/MILESTONE_7_AUTOMATION_AND_FISHING.md",
        ".github/workflows/m5-validation.yml",
        "docs/MILESTONE_6_RENEWABLE_ENERGY.md",
        "scenes/world/world_manager.tscn",
        "scenes/islands/island_base.tscn",
        "scenes/islands/home_island.tscn",
        "scenes/islands/home_wayfinder.tscn",
        "data/islands/home_island.tres",
        "tests/godot/test_save_manager.gd",
        "tests/godot/test_graphics_quality_manager.gd",
        "tests/godot/test_world_foundation.gd",
        "docs/MILESTONE_1.md",
        "docs/PLAYABLE_WORLD_FOUNDATION.md",
        "docs/TECHNICAL_SPECIFICATION.md",
        "docs/FEATURE_PARITY_TRACKER.md",
        "docs/DEVELOPMENT_ROADMAP.md",
        "docs/AI_DEVELOPER_GUIDE.md",
        "docs/CURRENT_PROJECT_STATE.md",
        "docs/ARCHITECTURE_DECISIONS.md",
        "docs/KNOWN_ISSUES.md",
        "docs/NEXT_TASK.md",
    ]
    for relative_path in required_files:
        if not (root / relative_path).is_file():
            errors.append(f"Required milestone file is missing: {relative_path}")
    workflow_path = root / ".github/workflows/m5-validation.yml"
    if workflow_path.is_file():
        workflow_text = workflow_path.read_text(encoding="utf-8")
        for suite in (
            "energy_systems",
            "energy_dispatch",
            "energy_management_panel",
            "automation_fishing",
        ):
            if suite not in workflow_text:
                errors.append(f"Official validation workflow is missing the {suite} Godot suite")
    return errors


def main() -> int:
    errors = validate_project()
    if errors:
        print("SolarWorld project checks FAILED:")
        for error in errors:
            print(f" - {error}")
        return 1
    print("SolarWorld project checks passed (configuration, resources, Android preset, and milestone files).")
    print("Note: this static check does not replace Godot parsing, runtime, or Android-device tests.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
