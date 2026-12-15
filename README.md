# SolarWorld

SolarWorld is an original Android-first, offline single-player 3D floating-island game. Its feature requirements, public-reference boundaries, dependencies and completion rules are recorded in [`docs/TECHNICAL_SPECIFICATION.md`](docs/TECHNICAL_SPECIFICATION.md) and [`docs/FEATURE_PARITY_TRACKER.md`](docs/FEATURE_PARITY_TRACKER.md). The original Solarpunk reference informs documented behavior only; this repository contains no copied proprietary code, maps, models, dialogue, music or UI artwork. Multiplayer remains a later release phase.

## Current milestone: Farming and Animals (M5 — human review)

The game opens on **Solstice Reach**, one fixed handcrafted home island with collidable low-poly terrain, original scenery, a wayfinder, sky/clouds and fall recovery. Earlier M3/M4 slices provide an original articulated player, camera-relative movement and camera modes, touch controls, resource gathering/pickups, owner-bound inventory, construction/building persistence, and two basic crafting recipes.

M5 adds two original soil/crop definitions, stable farm plots, seed planting, watering with finite rainwater, growth/health changes, harvest pickups, a one-time starter kit, a Raincatch Cistern, a Farm Basket, and one original Mossback Forager with feeding, trust/condition and truffle-finding behavior. A Forager Meal recipe integrates harvested produce with crafting. The responsive Farm panel is reachable by keyboard **F** and a mobile **FARM** button. This is a bounded SolarWorld prototype, not a source-complete Solarpunk 1.4 catalogue or parity claim. The SaveManager envelope remains version 1 and the gameplay snapshot remains schema 3; legacy M2/M3/M4 restore defaults are maintained.

The latest prior baseline-preparation report records passing engine-independent checks: `python3 tools/validate_project.py`, all 25 Python tests, `gdformat --check` (51 files unchanged), and `gdlint`. These are reported historical results, not checks rerun during this documentation-only recovery. Official GitHub metadata for Godot `4.8-stable` was verified, but official asset downloads were blocked by this environment's outbound restrictions: GitHub release-asset downloads ended with EOF after redirects outside the allowlist, and a probe of the official download endpoint returned curl exit 35 (`SSL_ERROR_SYSCALL`). SourceForge was not contacted because it is outside the allowlist; no request was sent, no mirror archive or manifest was downloaded, and the SHA-512 manifest was never independently verified. No fresh M5 Godot runtime checks were performed; earlier custom-headless results are historical only and do not establish M5 acceptance or official release/export, rendered visual, Mobile/Vulkan, Android/device, physical-touch or performance evidence. A history discrepancy in the original checkout was preserved: it remained shallow at `0c14e8777b8b470557aa50ef6add98656f507c67`, while a separate bare clone verified baseline `c87ee82defe637c2301642826f813d0b32ab7e3a` and tree `ff387391637ec43b1370862fd558112c63c79378`. The original checkout and verified recovery archive were left untouched; `f618821fa9c0f1c0f4b4ad119a2282b58a555e6f` remains unavailable and was not recreated. This baseline records a full project snapshot rather than reconstructed milestone commits (see [`docs/REPOSITORY_BASELINE.md`](docs/REPOSITORY_BASELINE.md)). M5 remains at human review and is not accepted; no parity row is marked Complete. Do not begin M6 before explicit approval.

## Run the project

1. Install Godot **4.8-stable** and matching export templates (pins are in [`tools/versions.env`](tools/versions.env)).
2. Open this directory in Godot, allow project import, and run the main scene.
3. Desktop: WASD move, Shift sprint, Space jump, mouse look, C switches camera, E interacts with the currently available in-range target, F opens the Farm panel, F5 saves locally, and Escape releases/re-captures the mouse.
4. Touchscreen: left virtual joystick, right-side drag-look zone, Jump/Sprint/Use/Camera buttons, and Save/Camera/graphics/Farm controls in the HUD. The project is offline and does not request Internet permission. Physical touch behavior has not been device-verified.

The renderer is selected per build, not switched at runtime. Mobile/Vulkan is the checked-in baseline. `tools/export_android.py` makes an isolated temporary project for a Compatibility/OpenGL export.

## Available checks

Engine-independent checks:

```sh
python3 tools/validate_project.py
python3 -m unittest discover -s tests/python -v
python3 -m venv .venv
.venv/bin/pip install -r requirements-dev.txt
.venv/bin/gdformat --check scripts tests/godot
.venv/bin/gdlint scripts tests/godot
git diff --check
```

With a supported Godot 4.8 executable, run the project import, main-scene smoke and all GDScript suites:

```sh
godot --headless --editor --path . --quit
godot --headless --path . --quit-after 120
godot --headless --path . -s res://tests/godot/test_building_crafting.gd
godot --headless --path . -s res://tests/godot/test_farming_animals.gd
godot --headless --path . -s res://tests/godot/test_graphics_quality_manager.gd
godot --headless --path . -s res://tests/godot/test_inventory_system.gd
godot --headless --path . -s res://tests/godot/test_player_gameplay.gd
godot --headless --path . -s res://tests/godot/test_save_manager.gd
godot --headless --path . -s res://tests/godot/test_world_foundation.gd
```

For Android, install Godot 4.8-stable, matching templates, the pinned JDK/SDK and the required Android NDK. Use the renderer-specific export examples in [`docs/BUILD_ENVIRONMENT.md`](docs/BUILD_ENVIRONMENT.md). An APK build alone does not establish device compatibility.

## Project records

- [`docs/DEVELOPMENT_ROADMAP.md`](docs/DEVELOPMENT_ROADMAP.md) — dependency-ordered game phases.
- [`docs/MILESTONE_1.md`](docs/MILESTONE_1.md), [`docs/MILESTONE_3.md`](docs/MILESTONE_3.md), and [`docs/MILESTONE_5.md`](docs/MILESTONE_5.md) — milestone scope and evidence; M3 is historical, M5 is the current review boundary.
- [`docs/PHASE_1_VALIDATION_REPORT.md`](docs/PHASE_1_VALIDATION_REPORT.md) — blocked official Godot/Android environment gate.
- [`docs/AI_DEVELOPER_GUIDE.md`](docs/AI_DEVELOPER_GUIDE.md), [`docs/ARCHITECTURE_DECISIONS.md`](docs/ARCHITECTURE_DECISIONS.md), [`docs/KNOWN_ISSUES.md`](docs/KNOWN_ISSUES.md), [`docs/CURRENT_PROJECT_STATE.md`](docs/CURRENT_PROJECT_STATE.md) and [`docs/NEXT_TASK.md`](docs/NEXT_TASK.md) — continuity, current status and review handoff.
