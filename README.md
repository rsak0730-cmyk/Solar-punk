# SolarWorld

SolarWorld is an original Android-first, offline single-player 3D floating-island game. Its feature requirements, public-reference boundaries, dependencies and completion rules are recorded in [`docs/TECHNICAL_SPECIFICATION.md`](docs/TECHNICAL_SPECIFICATION.md) and [`docs/FEATURE_PARITY_TRACKER.md`](docs/FEATURE_PARITY_TRACKER.md). The original Solarpunk reference informs documented behavior only; this repository contains no copied proprietary code, maps, models, dialogue, music or UI artwork. Multiplayer remains a later release phase.

## Current milestone: Automation & Fishing (M7 — prototype integration; acceptance pending)

The game opens on **Solstice Reach**, one fixed handcrafted home island. M3/M4 provide the original player/camera, touch controls, resource and inventory loops, construction persistence and base recipes. M5 adds the bounded farming/animal prototype: two soil/crop definitions, plots, watering/harvest, a Raincatch Cistern, Farm Basket, one Mossback Forager, and keyboard/mobile Farm-panel actions. M6 adds original solar/wind generation, battery storage, wireless relays, a power-gated Smart Workbench, and live energy UI.

M7 adds provisional original SolarWorld content: finite location-specific fishing spots and loot; manual catches and powered Fishing Drone delivery; finite-source transport drones with filters, schedule/priority, bounded cargo and Resource Depot storage; a powered cistern-fed sprinkler; island save/restore and a keyboard/HUD Automation panel. The panel opens with **F8** or the HUD **AUTO** control. These prototype names, loot tables, routes, task rules, ranges, capacities, visuals and sprinkler behavior are not claims about the Solarpunk 1.4 catalogue. Hydropower, cabled connectors, logic controls, Smart Workbench chest/range behavior, broader source-complete catalogues and full parity remain open.

Historical exact-head runs [49722818418](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49722818418) (M5) and [49755459797](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49755459797) (bounded M6) validate only their respective past heads; neither is M7 evidence. First M7 official run [49788756786](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49788756786) on `7ea33a1` passed Godot import and the 120-frame smoke but failed the suite loop due to a non-constant M7 test initializer, stale nine-building count assertions, and an invalid TorusMesh property. The fixes are in the current worktree and need a fresh exact-head run; M7 screenshot review and Android APK export/verification remain pending. Local static validation passes. No local Godot executable is available, and the earlier direct 4.8 download failed at GitHub's redirected asset host. Physical Android touch/performance, Compatibility renderer, release packaging, and unresolved source-catalogue behavior remain separate gates. The M1–M4 Git history could not be recovered; this checkout records a full project baseline snapshot rather than reconstructed milestone commits (see [`docs/REPOSITORY_BASELINE.md`](docs/REPOSITORY_BASELINE.md)). No parity row is marked Complete. M8/Phase 9 is out of scope for this M7 slice.

## Run the project

1. Install Godot **4.8-stable** and matching export templates (pins are in [`tools/versions.env`](tools/versions.env)).
2. Open this directory in Godot, allow project import, and run the main scene.
3. Desktop: WASD move, Shift sprint, Space jump, mouse look, C switches camera, E interacts with the currently available in-range target, F opens the Farm panel, F8 opens Automation, F5 saves locally, and Escape releases/re-captures the mouse.
4. Touchscreen: left virtual joystick, right-side drag-look zone, Jump/Sprint/Use/Camera buttons, and Save/Camera/graphics/Farm/Auto controls in the HUD. The project is offline and does not request Internet permission. Physical touch behavior has not been device-verified.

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
godot --headless --path . -s res://tests/godot/test_energy_systems.gd
godot --headless --path . -s res://tests/godot/test_energy_dispatch.gd
godot --headless --path . -s res://tests/godot/test_energy_management_panel.gd
godot --headless --path . -s res://tests/godot/test_automation_fishing.gd
```

The pinned official-Godot and Android validation workflow is `.github/workflows/m5-validation.yml`; it runs all eleven Godot suites, attempts M5/M6/M7 visual captures when rendering is supported, exports the debug APK and verifies its package/signature/ABI. M7 screenshots are captured at desktop and compact panel sizes and still require human review. For Android, use Godot 4.8-stable, matching templates, the pinned JDK/SDK and required Android NDK. See [`docs/BUILD_ENVIRONMENT.md`](docs/BUILD_ENVIRONMENT.md). An APK build alone does not establish device compatibility.

## Project records

- [`docs/DEVELOPMENT_ROADMAP.md`](docs/DEVELOPMENT_ROADMAP.md) — dependency-ordered game phases.
- [`docs/MILESTONE_1.md`](docs/MILESTONE_1.md), [`docs/MILESTONE_3.md`](docs/MILESTONE_3.md), [`docs/MILESTONE_5.md`](docs/MILESTONE_5.md), [`docs/MILESTONE_6_RENEWABLE_ENERGY.md`](docs/MILESTONE_6_RENEWABLE_ENERGY.md), and [`docs/MILESTONE_7_AUTOMATION_AND_FISHING.md`](docs/MILESTONE_7_AUTOMATION_AND_FISHING.md) — milestone scope/evidence; M7 runtime, screenshots and Android/CI acceptance remain pending.
- [`docs/PHASE_1_VALIDATION_REPORT.md`](docs/PHASE_1_VALIDATION_REPORT.md) — blocked official Godot/Android environment gate.
- [`docs/AI_DEVELOPER_GUIDE.md`](docs/AI_DEVELOPER_GUIDE.md), [`docs/ARCHITECTURE_DECISIONS.md`](docs/ARCHITECTURE_DECISIONS.md), [`docs/KNOWN_ISSUES.md`](docs/KNOWN_ISSUES.md), [`docs/CURRENT_PROJECT_STATE.md`](docs/CURRENT_PROJECT_STATE.md) and [`docs/NEXT_TASK.md`](docs/NEXT_TASK.md) — continuity, current status and review handoff.
