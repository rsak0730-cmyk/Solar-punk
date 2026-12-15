# Playable World Foundation — M2 implementation and verification record

**Status: historical M2 verification record.** Later M3/M5 implementation and validation supersede this snapshot; see [`MILESTONE_3.md`](MILESTONE_3.md), [`MILESTONE_5.md`](MILESTONE_5.md), [`CURRENT_PROJECT_STATE.md`](CURRENT_PROJECT_STATE.md), and [`KNOWN_ISSUES.md`](KNOWN_ISSUES.md). The M2 subset was headless-verified, while visual and Android/device acceptance remain open. The original runner was a temporary, locally source-built Godot 4.8 headless editor from the official `4.8-stable` tag, not the official release binary or export templates. It was built with X11/Wayland, system-font and audio integrations disabled and only the small German documentation translation included to fit the sandbox. A later M5 follow-up reran all seven current GDScript suites using a distinct custom-source build; see [`BUILD_ENVIRONMENT.md`](BUILD_ENVIRONMENT.md). Neither custom build establishes visual quality, GPU renderer behavior, desktop input feel or Android compatibility. No parity row is Complete.

## Implemented scope

- `data/islands/home_island.tres` and `scenes/islands/home_island.tscn` describe one fixed, original home-island design with stable ID `solarworld.island.solstice_reach`. A seeded `FastNoiseLite` samples a low-poly landform inside authored extents; this is handcrafted-design procedural terrain, not a sculpted mesh or a procedural exploration world.
- `scripts/world/island_scene.gd` builds the meadow and floating cliff strata, a static triangle collider, deterministic authored-site trees/rocks, batched grass/flowers, a wayfinder landmark, spawn marker and fall-recovery volume. Terrain collision faces upward and outer cliff collision faces outward; both orientations are asserted by ray tests. Reusable definitions are in `scenes/islands/`.
- `WorldManager` registers stable IDs, tracks discovery, loads/activates/unloads/reloads island scenes, preserves the same in-process origin on reload, switches away before unloading an active island, and refuses to remove the last active island. A versioned identity payload round-trips through `SaveManager`. It does not save island edits or maintain a disk-backed island registry.
- `scenes/bootstrap/main.tscn` composes the environment, directional light, cloud layer, world manager, player, HUD and mobile controls. Bootstrap places the player at the active spawn and snapshots world identity plus validated player/camera state. Existing adaptive graphics and local save slot remain in use.
- `scenes/player/player_rig.tscn` is a provisional original capsule/silhouette, not a finished character. Existing movement/camera/input systems are reused. `SolarVirtualJoystick` avoids a Godot 4.8 native-class name collision while retaining the shared touch InputMap actions.
- Save verification now hashes the original compact JSON payload source (rather than re-stringifying parser values and silently changing integer tokens to floats). The raw top-level envelope scanner rejects duplicate keys so the verified payload cannot differ from the parsed Dictionary. World-state validation accepts exactly integral JSON numeric values for its integer metadata fields. Existing backup/migration behavior is retained.

## Godot acceptance tests

`tests/godot/test_world_foundation.gd` now exercises main-island identity/mesh creation, upward surface and outward cliff collision normals, terrain face count, MultiMesh scenery, spawn/floor contact, movement, first-/third-person camera location/body visibility, synthetic touch joystick/look/action binding, save/load of world identity, JSON numeric round-trip, fall recovery, stable-origin unload/reload, active-island restore notification, active-island switching and last-island protection.

The historical test commands used were (the temporary Godot executable is unavailable during baseline recovery):

```sh
godot --headless --editor --path . --quit
godot --headless --path . --quit-after 120
godot --headless --path . -s res://tests/godot/test_save_manager.gd
godot --headless --path . -s res://tests/godot/test_graphics_quality_manager.gd
godot --headless --path . -s res://tests/godot/test_inventory_system.gd
godot --headless --path . -s res://tests/godot/test_world_foundation.gd
```

## Evidence recorded 2026-12-14

- Official GitHub release binary recovery: the GitHub API found the 4.8-stable Linux asset, but download redirects to `release-assets.githubusercontent.com` and fails with curl exit 35 (`SSL_ERROR_SYSCALL`). Matching official export templates remain unavailable.
- Source recovery: the official Godot `4.8-stable` source archive downloaded from `codeload.github.com`. The first two editor builds hit the sandbox's 4 GiB memory limit compiling the full documentation translations. A third temporary build restricted documentation translations to `de.po` and compiled successfully with SCons 4.11.1 and GCC 12; it reports `4.8.stable.custom_build`. The executable and build tree are under `/tmp` and are not project deliverables.
- Headless project import: **passed**, exit 0; no GDScript parse/resource errors. The custom editor reports expected system-font-disabled messages because fontconfig was excluded from that build.
- Main scene runtime smoke: **passed**, exit 0 for 120 headless frames with no script/scene errors. This is not a visual rendering test.
- Four Godot suites (`test_save_manager`, `test_graphics_quality_manager`, `test_inventory_system`, `test_world_foundation`): **passed** in the custom headless build. SaveManager coverage includes payload checksum round-trip, modified-payload tamper rejection, backup recovery, v0 migration, payload-last envelope order, duplicate top-level key rejection, and invalid input. The inventory test contained an invalid assertion against inventory-only count after an item was equipped; it was corrected to assert total owned count and an available source item, preserving test strength.
- Python/static/repository checks (final rerun after documentation updates): `python3 tools/validate_project.py` passed; `python3 -m unittest discover -s tests/python -v` passed 24 tests; `gdformat --check scripts tests/godot` passed with 18 files unchanged; `gdlint scripts tests/godot` passed with no problems; `git diff --check` passed. These checks are source/configuration hygiene, not visual or Android acceptance.
- Android export/device checks: **blocked/not run**. There are no Godot export templates, JDK, Android SDK/NDK, emulator or physical device in this environment.

## Remaining acceptance limits

No desktop interactive or GPU/Mobile/Vulkan render pass was possible. Sky/cloud appearance, material readability, camera comfort, graphical settings, adaptive quality under load, device draw calls/frame time/memory, landscape touch layout/safe areas and real multitouch are unverified. Synthetic touch events verify code mapping only. No Android APK/AAB exists.

The island registry is in-memory; only island identity/discoveries and player/camera snapshot are saved. Island edits/resources/buildings, cross-session island archive, streaming, asynchronous loading, HLOD, travel UI, island graph, second biome, progression gates and player-created modifications are out of scope. The procedural capsule is not an animated character. No feature is Complete until its full parity-row acceptance criteria pass.
