# SolarWorld

SolarWorld is an original Android-first, offline single-player 3D floating-island game. Its feature requirements, public-reference boundaries, dependencies and completion rules are recorded in [`docs/TECHNICAL_SPECIFICATION.md`](docs/TECHNICAL_SPECIFICATION.md) and [`docs/FEATURE_PARITY_TRACKER.md`](docs/FEATURE_PARITY_TRACKER.md). The original Solarpunk reference informs documented behavior only; this repository contains no copied proprietary code, maps, models, dialogue, music or UI artwork. Multiplayer remains a later release phase.

## Current milestone: Automation & Fishing (M7 — historical code CI and approved layouts pass; ARM64 host correction and device/parity gates remain open)

The game opens on **Solstice Reach**, one fixed handcrafted home island. M3/M4 provide the original player/camera, touch controls, resource and inventory loops, construction persistence and base recipes. M5 adds the bounded farming/animal prototype: two soil/crop definitions, plots, watering/harvest, a Raincatch Cistern, Farm Basket, one Mossback Forager, and keyboard/mobile Farm-panel actions. M6 adds original solar/wind generation, battery storage, wireless relays, a power-gated Smart Workbench, and live energy UI.

M7 adds provisional original SolarWorld content: finite location-specific fishing spots and loot; manual catches and powered Fishing Drone delivery; finite-source transport drones with filters, schedule/priority, bounded cargo and Resource Depot storage; a powered cistern-fed sprinkler; island save/restore and a keyboard/HUD Automation panel. The panel opens with **F8** or the HUD **AUTO** control. These prototype names, loot tables, routes, task rules, ranges, capacities, visuals and sprinkler behavior are not claims about the Solarpunk 1.4 catalogue. Hydropower, cabled connectors, logic controls, Smart Workbench chest/range behavior, broader source-complete catalogues and full parity remain open.

Historical exact-head runs [49722818418](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49722818418) (M5) and [49755459797](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49755459797) (bounded M6) validate only their respective past heads. The first M7 run [49788756786](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49788756786) exposed three Godot suite issues, fixed on M7 implementation head `546232b81bd2d5d7296be07d7645eefb4e1b86ac`. Exact-head run [49795912002](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49795912002) passed the original M7 implementation gates; a responsive-panel refinement then passed all eleven Godot suites, 1280×720 and 640×480 layout assertions/captures, Android debug APK export, and APK verification in run [49804602176](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49804602176). Current PNGs are tracked in [`docs/qa/screenshots/`](docs/qa/screenshots/) and were refreshed in screenshot-only commit `f736f95747a74806e7ee97ecc2f330e4d9630550`. The desktop panel supports internal scrolling; the compact capture renders 16px effective body text with route inputs and task actions visible and no panel clipping or HUD overlap. The user approved both tracked captures on 2026-12-16; this is scoped rendered-layout sign-off only, not device or accessibility acceptance.

Follow-up accessibility/mobile-control runtime changes on code head `ba559ac9ecc52dcdd1238e582ac4539aecaafeec` passed run [49819557368](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49819557368). A test-only follow-up `21b175545cfda38c9dd817f48dba47e74e9fe61c` tightened the regression checks to require `FOCUS_ALL` for interactive Automation and mobile-action controls; exact-head run [49821772371](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49821772371) passed all eleven suites, M5–M7 capture/layout checks, Android debug APK export, and APK verification (artifact `17011398337`, 76,456,848 bytes). The initial APK-export attempts in that run encountered Gradle dependency-resolution failures; an exact-head rerun passed without code changes. The later CI captures were not published or re-reviewed; the committed M7 images remain the user-approved ones. This validates the bounded SolarWorld runtime/build prototype, not source-complete parity, actual assistive-technology behavior, or physical-device acceptance. Physical Android touch/safe-area/accessibility/performance, Compatibility renderer, release packaging, and unresolved source-catalogue behavior remain separate gates. No local Godot executable is available; official CI supplied the engine evidence. The M1–M4 Git history could not be recovered; this checkout records a full project baseline snapshot rather than reconstructed milestone commits (see [`docs/REPOSITORY_BASELINE.md`](docs/REPOSITORY_BASELINE.md)). No parity row is marked Complete. M8/Phase 9 is out of scope for this M7 slice.

The staged ARM64 probe's rerun [50069656348](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/50069656348) diagnosed that Android Emulator QEMU2 cannot boot an ARM64 system image on an x86_64 host. The workflow now targets GitHub's documented ARM64 `macos-15` image ([runner details](https://github.com/actions/runner-images/blob/main/images/macos/macos-15-arm64-Readme.md)). Run [50076576048](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/50076576048) acquired that runner and passed SDK, Godot, APK-export and host preflight, but failed during `boot_guest` before guest readiness; no app stage ran. The first `macos-26` dispatch [50072783137](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/50072783137) had not acquired a runner. A follow-up diagnostic change now preserves a wider bounded emulator-startup excerpt; its GitHub rerun is pending. No ARM64 guest/app acceptance is established. A separate full x86_64 Android run [50069621522](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/50069621522) passed all eleven Godot suites and package checks but failed TalkBack camera activation. No run establishes ARM64 Android app acceptance. See [`docs/BUILD_ENVIRONMENT.md`](docs/BUILD_ENVIRONMENT.md) and [`docs/CURRENT_PROJECT_STATE.md`](docs/CURRENT_PROJECT_STATE.md) for details.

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

The pinned official-Godot and Android validation workflow is `.github/workflows/m5-validation.yml`; it runs all eleven Godot suites, attempts M5/M6/M7 visual captures when rendering is supported, exports the debug APK and verifies its package/signature/ABI. The tracked M7 desktop and compact captures from run [49804602176](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49804602176) received human visual sign-off on 2026-12-16. The latest follow-up run [49821772371](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49821772371) passed the strengthened keyboard-focus regression tests, all eleven suites, M5–M7 capture-layout checks and APK verification, but its generated M7 PNGs were not published or re-reviewed; the tracked approved captures were not changed. Geometry assertions and named-property tests do not establish physical-device ergonomics or actual assistive-technology behavior. For Android, use Godot 4.8-stable, matching templates, the pinned JDK/SDK and required Android NDK. See [`docs/BUILD_ENVIRONMENT.md`](docs/BUILD_ENVIRONMENT.md). An APK build alone does not establish device compatibility.

## Project records

- [`docs/DEVELOPMENT_ROADMAP.md`](docs/DEVELOPMENT_ROADMAP.md) — dependency-ordered game phases.
- [`docs/MILESTONE_1.md`](docs/MILESTONE_1.md), [`docs/MILESTONE_3.md`](docs/MILESTONE_3.md), [`docs/MILESTONE_5.md`](docs/MILESTONE_5.md), [`docs/MILESTONE_6_RENEWABLE_ENERGY.md`](docs/MILESTONE_6_RENEWABLE_ENERGY.md), and [`docs/MILESTONE_7_AUTOMATION_AND_FISHING.md`](docs/MILESTONE_7_AUTOMATION_AND_FISHING.md) — milestone scope/evidence; M7 CI gates pass and the tracked layouts have human approval, while physical-device/assistive-technology acceptance and source parity remain open.
- [`docs/PHASE_1_VALIDATION_REPORT.md`](docs/PHASE_1_VALIDATION_REPORT.md) — blocked official Godot/Android environment gate.
- [`docs/AI_DEVELOPER_GUIDE.md`](docs/AI_DEVELOPER_GUIDE.md), [`docs/ARCHITECTURE_DECISIONS.md`](docs/ARCHITECTURE_DECISIONS.md), [`docs/KNOWN_ISSUES.md`](docs/KNOWN_ISSUES.md), [`docs/CURRENT_PROJECT_STATE.md`](docs/CURRENT_PROJECT_STATE.md) and [`docs/NEXT_TASK.md`](docs/NEXT_TASK.md) — continuity, current status and review handoff.
