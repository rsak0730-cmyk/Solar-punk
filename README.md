# SolarWorld

SolarWorld is an original Android-first, offline single-player 3D floating-island game. Its feature requirements, public-reference boundaries, dependencies and completion rules are recorded in [`docs/TECHNICAL_SPECIFICATION.md`](docs/TECHNICAL_SPECIFICATION.md) and [`docs/FEATURE_PARITY_TRACKER.md`](docs/FEATURE_PARITY_TRACKER.md). The original Solarpunk reference informs documented behavior only; this repository contains no copied proprietary code, maps, models, dialogue, music or UI artwork. Multiplayer remains a later release phase.

## Current milestone: Renewable Energy (M6 — CI-validated, bounded scope)

The game opens on **Solstice Reach**, one fixed handcrafted home island. M3/M4 provide the original player/camera, touch controls, resource and inventory loops, construction persistence and base recipes. M5 adds the bounded farming/animal prototype: two soil/crop definitions, plots, watering/harvest, a Raincatch Cistern, Farm Basket, one Mossback Forager, and keyboard/mobile Farm-panel actions.

M6 adds five original structures—Solar Panel, Wind Turbine, Battery Bank, Wireless Power Relay and a power-gated Smart Workbench—plus the Conductive Coil recipe. An island-seeded day/weather model drives solar and wind; a wireless network runtime dispatches loads, limits storage and serializes environment/battery state. The HUD adds a live power panel and optional network visualization. The energy panel opens with keyboard **P** or the HUD **POWER** control. Hydropower, cabled connectors, logic controls, Smart Workbench enabled-chest/range behavior and source-complete catalogues remain open; this is not a full Solarpunk 1.4 parity claim.

M5's exact-head official GitHub Actions run [49722818418](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49722818418) passed its seven Godot suites, screenshot capture, Android debug APK export and verification; its three screenshots were reviewed. This is historical M5 evidence only. The bounded M6 implementation passed the exact-head official Godot 4.8 workflow [49755459797](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49755459797) on `e73a10a`: project/Python/format/lint checks, import, 120-frame smoke, all ten Godot suites, four rendered screenshots, debug APK export, and APK structure/signature/package ID/ABI verification. The 75,817,296-byte APK was uploaded as a workflow artifact. All four 1280×720 captures in [`docs/qa/screenshots/`](docs/qa/screenshots/) were reviewed; the energy panel's visualization toggle is fully visible after a small layout correction. The earlier battery-snapshot parse error was corrected to use `_battery_energy_kwh`. No local Godot executable is available; physical Android touch/performance, release packaging, and unresolved source-catalogue behavior remain separate gates. The M1–M4 Git history could not be recovered; this checkout records a full project baseline snapshot rather than reconstructed milestone commits (see [`docs/REPOSITORY_BASELINE.md`](docs/REPOSITORY_BASELINE.md)). No parity row is marked Complete. Stop at M6; do not start M7.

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
godot --headless --path . -s res://tests/godot/test_energy_systems.gd
godot --headless --path . -s res://tests/godot/test_energy_dispatch.gd
godot --headless --path . -s res://tests/godot/test_energy_management_panel.gd
```

The pinned official-Godot and Android validation workflow is `.github/workflows/m5-validation.yml`; it runs the full ten-suite set, captures an M6 energy-panel screenshot when rendering is supported, exports the debug APK and verifies its package/signature/ABI. For Android, use Godot 4.8-stable, matching templates, the pinned JDK/SDK and required Android NDK. See [`docs/BUILD_ENVIRONMENT.md`](docs/BUILD_ENVIRONMENT.md). An APK build alone does not establish device compatibility.

## Project records

- [`docs/DEVELOPMENT_ROADMAP.md`](docs/DEVELOPMENT_ROADMAP.md) — dependency-ordered game phases.
- [`docs/MILESTONE_1.md`](docs/MILESTONE_1.md), [`docs/MILESTONE_3.md`](docs/MILESTONE_3.md), [`docs/MILESTONE_5.md`](docs/MILESTONE_5.md), and [`docs/MILESTONE_6_RENEWABLE_ENERGY.md`](docs/MILESTONE_6_RENEWABLE_ENERGY.md) — milestone scope and evidence; M6's bounded CI gates pass, while broader parity and physical-device gates remain open.
- [`docs/PHASE_1_VALIDATION_REPORT.md`](docs/PHASE_1_VALIDATION_REPORT.md) — blocked official Godot/Android environment gate.
- [`docs/AI_DEVELOPER_GUIDE.md`](docs/AI_DEVELOPER_GUIDE.md), [`docs/ARCHITECTURE_DECISIONS.md`](docs/ARCHITECTURE_DECISIONS.md), [`docs/KNOWN_ISSUES.md`](docs/KNOWN_ISSUES.md), [`docs/CURRENT_PROJECT_STATE.md`](docs/CURRENT_PROJECT_STATE.md) and [`docs/NEXT_TASK.md`](docs/NEXT_TASK.md) — continuity, current status and review handoff.
