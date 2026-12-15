from __future__ import annotations

import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


class PlayableWorldFoundationContractTests(unittest.TestCase):
    def test_launch_scene_composes_the_world_and_player(self) -> None:
        scene = (ROOT / "scenes/bootstrap/main.tscn").read_text(encoding="utf-8")
        for required in (
            "WorldEnvironment",
            'name="Sun" type="DirectionalLight3D"',
            'name="WorldManager" parent="." instance=',
            'name="CloudLayer" type="Node3D"',
            'name="Player" parent="." instance=',
            'name="MobileControls" type="CanvasLayer"',
        ):
            self.assertIn(required, scene)
        self.assertNotIn('name="Ground" type="StaticBody3D"', scene)

    def test_home_island_is_a_fixed_authored_definition(self) -> None:
        definition = (ROOT / "data/islands/home_island.tres").read_text(encoding="utf-8")
        self.assertIn('island_id = &"solarworld.island.solstice_reach"', definition)
        self.assertIn('content_type = &"handcrafted"', definition)
        self.assertIn("tree_sites = PackedVector2Array", definition)
        self.assertIn("rock_sites = PackedVector2Array", definition)
        self.assertIn("spawn_position = Vector2", definition)

    def test_terrain_collision_and_repeated_scenery_are_explicit(self) -> None:
        island = (ROOT / "scripts/world/island_scene.gd").read_text(encoding="utf-8")
        for required in (
            "ConcavePolygonShape3D.new()",
            "top_mesh.get_faces()",
            "cliff_mesh.get_faces()",
            "MultiMesh.new()",
            "visibility_range_end = visible_distance",
            "FallRecoveryBoundary",
            "_is_reserved_for_landmark",
        ):
            self.assertIn(required, island)

    def test_world_manager_persists_identity_and_supports_lifecycle(self) -> None:
        manager = (ROOT / "scripts/world/world_manager.gd").read_text(encoding="utf-8")
        for required in (
            "func load_island(",
            "func unload_island(",
            "func reload_island(",
            "func serialize_state()",
            "func restore_state(",
            '"generator_version"',
            '"discovered_island_ids"',
        ):
            self.assertIn(required, manager)

    def test_touch_controls_use_a_project_specific_joystick_class(self) -> None:
        controls = (ROOT / "scripts/ui/mobile_controls.gd").read_text(encoding="utf-8")
        joystick = (ROOT / "scripts/ui/virtual_joystick.gd").read_text(encoding="utf-8")
        self.assertIn("class_name SolarVirtualJoystick", joystick)
        self.assertNotIn("class_name VirtualJoystick", joystick)
        self.assertIn("var _joystick: SolarVirtualJoystick", controls)
        self.assertIn("SolarVirtualJoystick.new()", controls)

    def test_foundation_uses_builtin_engine_features_only(self) -> None:
        project_files = [
            ROOT / "project.godot",
            ROOT / "scenes/bootstrap/main.tscn",
            ROOT / "scripts/world/island_scene.gd",
            ROOT / "scripts/world/world_manager.gd",
        ]
        combined = "\n".join(path.read_text(encoding="utf-8") for path in project_files)
        self.assertNotIn("Terrain3D", combined)
        self.assertNotIn("godot_voxel", combined)
        self.assertNotIn("Effekseer", combined)
        self.assertIn("FastNoiseLite", combined)


if __name__ == "__main__":
    unittest.main()
