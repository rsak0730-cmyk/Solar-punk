# Milestone 1 — Foundation status and test report

**Scope:** Establish the Godot project and Android baseline, modular project layout, initial input/camera, graphics-quality, and save architecture. At that stage, the start scene was a small test harness, not a representative vertical slice of the eventual world.

**Later scope update:** The product goal now includes feature-level functional parity with the referenced game's publicly documented capabilities. The [feature-parity tracker](FEATURE_PARITY_TRACKER.md) records the official Solarpunk 1.4 snapshot as of 2026-12-14 and a row-by-row citation audit of all 51 features. Current release evidence is separated from campaign, beta, pre-release and alpha detail; crossplay/group-size conflicts, platform omissions, localization/accessibility scope, and current content catalogues remain open. See also the [updated technical specification](TECHNICAL_SPECIFICATION.md) and [development roadmap](DEVELOPMENT_ROADMAP.md).

**Historical follow-up validation (2026-12-14):** The original engine-unverified statements below describe the earlier M1 baseline. The earlier temporary custom Godot 4.8 build reportedly passed import, a 120-frame main-scene smoke and four Godot suites; see [`PLAYABLE_WORLD_FOUNDATION.md`](PLAYABLE_WORLD_FOUNDATION.md). That runner was absent at the earlier baseline-recovery checkpoint, so those checks were not rerun then. A later M5 follow-up did run project import, the same 120-frame smoke and all seven current suites using another custom-source build; details and limitations are in [`BUILD_ENVIRONMENT.md`](BUILD_ENVIRONMENT.md). This is not the official release binary/templates and supplies no Android/device evidence. The user-scoped Playable World Foundation was a partial M2 slice; no parity row or phase is Complete.

## Implemented in source

| Area | Current implementation |
|---|---|
| Project baseline | Godot 4.8-stable / feature baseline 4.8, Mobile renderer selected in `project.godot`, landscape window defaults, offline-oriented Android ARM64 APK and AAB presets, application ID `com.solarworld.game`, original SVG icon, project folders for future systems. |
| Renderer variants | Mobile remains the working-tree default. `tools/export_android.py` exports Compatibility from an isolated temporary copy with `gl_compatibility`; both renderers retain min API 24 because Godot 4.8 rejects a lower Android min SDK. There is no renderer runtime toggle. |
| Input foundation | InputMap actions cover keyboard and gamepad movement/actions. A touch virtual joystick drives the same actions; a separate right-side drag area emits camera-look input; touch action buttons use those shared actions. |
| Player/camera | A small CharacterBody3D test rig implements walk, sprint, jump, gravity, camera-relative movement, and an interaction interface hook. CameraManager supports first/third person, smooth transforms, orbit/look controls, third-person physics-ray collision avoidance, and a camera-relative interaction ray. |
| Graphics quality | Manual Low / Medium / High and Adaptive modes; initial 3-second frame-time assessment after a short warm-up; p90-based profile selection; rolling p90 checks, cooldown and asymmetric thresholds; profile persistence. Profiles adjust 3D viewport scale/MSAA and opt-in shadow, particle, foliage, and fog nodes. The manager reports runtime renderer/driver, GPU adapter and texture-compression support, OS/CPU/screen and OS memory information when the platform exposes it. |
| Save foundation | Three numbered slots; JSON-compatible schema; format version and timestamp; SHA-256 verification; `.tmp` write/flush followed by main/backup replacement; backup fallback on missing/corrupt primary; explicit version-0-to-1 migration; provider-based 60-second dirty autosave hook; manual save and app-pause/close save hook. The preview snapshot contains player position and camera mode/orientation only. |
| Test harness | Simple original sky/floor/player scene and HUD expose camera selection, quality mode selection, FPS/p90 status, and manual save. It is deliberately labelled “Foundation Preview.” Godot-side test scripts cover save recovery/migration and graphics-profile selection/adaptive startup. |

### Graphics behavior and boundaries

The manager makes changes gradually only in Adaptive mode and never changes player/world state. Adaptive aims to preserve a 30-FPS frame budget; its startup tier thresholds also permit High when measured p90 is near 55 FPS. Device reporting includes the runtime renderer/driver, adapter name/vendor/type/API version, available texture-compression features, screen size, CPU and OS memory data. A pressure callback can be wired to an Android integration later via `notify_memory_pressure()` and `notify_thermal_pressure()`. A Godot Android thermal-status bridge/plugin is **not** included. If the OS does not expose available physical memory, the manager uses the engine process-memory monitor as a conservative signal; that value is not total device RAM.

Nodes opt into profile-controlled behavior through the groups `quality_shadow_lights`, `quality_particles`, `quality_foliage`, and `quality_environment`. Untagged gameplay/world objects are not deleted or modified. All levels retain the same gameplay and world state.

### Save behavior and boundaries

`SaveManager` owns file format and storage; the active scene supplies a snapshot callable. Unsupported objects, non-string dictionary keys, non-finite numbers, and invalid slot numbers are rejected before writing. When both the main file and backup are invalid, the load result reports failure without silently replacing either file. A recovered backup is returned to the caller and is not automatically written over the corrupt primary. The three-slot API exists, but the preview currently selects slot 1 and has no save-slot selection screen.

## Verification performed in the coding sandbox

Environment and repository were inspected before the original M1 implementation. The table below records that baseline verification; post-M1 checks, including added parity-tracker tests, are recorded in the inventory update section. See [Build environment](BUILD_ENVIRONMENT.md) for the exact host/tool inventory.

| Check | Result |
|---|---|
| `python3 tools/validate_project.py` | Passed. Checks project/export configuration, resource paths, and required milestone files only. |
| `python3 -m unittest discover -s tests/python -v` | Passed: 7 tests covering project contracts and isolated renderer-setting transformations. They did not establish a lower Compatibility min SDK; official Godot 4.8 export validation confirms the API 24 floor. |
| `gdformat --check scripts tests/godot` (gdtoolkit 4.8.0, installed in a temporary sandbox venv) | Passed. Parser accepted all ten GDScript files; this is not the Godot 4.8 engine compiler. |
| `gdlint scripts tests/godot` | Passed with repository `gdlintrc` (guard-heavy save validation permits more than the default six return paths). |
| `godot --headless --path . -s res://tests/godot/test_save_manager.gd` and `test_graphics_quality_manager.gd` | Not run: Godot executable is absent. Scripts cover save round-trip, backup recovery, migration, invalid inputs, profile selection, render-scale application and Adaptive startup. |
| Godot editor import / launch | Not run: Godot executable is absent. |
| Android export / install | Not run: SDK, JDK, export templates, `adb`, emulator and physical Android devices are absent. |
| Compatibility renderer / real-device FPS, memory, thermal tests | Not run; requires Godot export tooling and devices. |

The Python checks are not substitutes for parsing/running the project in the pinned engine. Static completion does **not** establish Android compatibility or performance targets.

## Post-M1 work and current status

The repository includes `ItemDefinition`, an owner-bound `InventorySystem` core, two original sample item resources, and `tests/godot/test_inventory_system.gd`. The core covers stacking, partial capacity, metadata-aware removal, slot movement/merge/swap, cross-inventory transfer, equipment, and strict versioned serialize/restore validation. At the M1/M2 baseline this inventory remained in progress, without player-facing UI, container/workstation integration or a SaveManager inventory adapter. M3 subsequently integrated owner-bound inventory and resource/pickup state into the existing snapshot without changing the SaveManager envelope version; UI, containers and Android acceptance remain open. The broader inventory/save-contract proposal remains in [`MILESTONE_2.md`](MILESTONE_2.md); the user-scoped Playable World Foundation M2 is recorded separately in [`PLAYABLE_WORLD_FOUNDATION.md`](PLAYABLE_WORLD_FOUNDATION.md). No parity row is Complete. Current project validation and evidence boundaries are summarized in [`CURRENT_PROJECT_STATE.md`](CURRENT_PROJECT_STATE.md); the historical Phase 1 binary-download failure and missing Android dependencies are recorded in [`PHASE_1_VALIDATION_REPORT.md`](PHASE_1_VALIDATION_REPORT.md) and [`BUILD_ENVIRONMENT.md`](BUILD_ENVIRONMENT.md).

## Remaining / explicitly incomplete

- The temporary custom Godot 4.8 source build passed project import, a 120-frame main-scene smoke run and the four M2-baseline Godot suites in the earlier validation environment. It is not the official release binary, lacks display/font/audio integrations, and supplies no visual or Android-renderer evidence; retain the official toolchain/device gate. The later M3 validation chronology is recorded in `MILESTONE_3.md`.
- Produce and install debug APKs for both Mobile and Compatibility renderers; configure release signing separately. Target API 36 is the pinned development baseline, not a guarantee of future store compliance.
- SaveManager round-trip, backup recovery, version-0 migration and invalid-input suites passed in the custom headless runner. Interrupted-write fault injection, app suspend/close behavior and on-device recovery remain untested.
- Headless GraphicsQualityManager tests pass Low/High scale, unknown-mode rejection and Adaptive assessment startup. Measure Adaptive profiles on representative low-, mid- and high-tier Android devices; the 30-FPS budget and thresholds remain unbenchmarked.
- Connect actual Android memory/thermal-pressure signals to the provided callback methods; verify behavior under system memory warnings and sustained heat.
- Add safe-area insets/customizable touch layout, screen-resolution validation, controller UI, pause/settings menus and user-facing slot selection in later UI work.
- M2 added one fixed original home-island design and a provisional player/world slice; M3 upgrades that player loop and adds owner-bound inventory plus resource/pickup persistence. There is still no second island/biome, traversal progression, procedural exploration, inventory menu/containers, crafting, building, farming, energy, automation, airship, audio or multiplayer feature.
- Blender/Material Maker/Krita/FFmpeg versions and content-export presets remain unpinned until the asset pipeline is scheduled. Git LFS attributes are present, but Git LFS was not installed here.

**Historical M1/repository status:** Static checks and the M1-era custom-headless Godot import/runtime tests provided partial engine evidence at the time. They were not rerun during the earlier baseline-recovery checkpoint. The later M5 follow-up freshly passed custom-source import, smoke and all seven suites, but does not replace official-release/template validation, Mobile/Compatibility APK installation, Android-device coverage, visual acceptance or the full parity criteria; no milestone or feature is called complete from this evidence. The separate M1–M4 Git history could not be recovered; see `REPOSITORY_BASELINE.md`.
