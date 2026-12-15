# Current Project State

Last updated: 2026-12-14 during full-project baseline recovery. **M5 remains at human review and is not accepted.** Current baseline revalidation passed the project validator, all 25 Python tests, GDScript formatting (51 files unchanged), and lint. The temporary custom Godot binary/source tree used earlier are no longer available, so the previously reported editor import, 120-frame smoke, and seven Godot suites were not rerun in this environment. Those historical headless results are not official export, visual, Android/device, or physical-touch acceptance. M1–M4 Git history could not be recovered; this full-project baseline does not reconstruct it. See [`REPOSITORY_BASELINE.md`](REPOSITORY_BASELINE.md). Stop at M5 human review; do not start M6.

## Project baseline and history provenance

- Godot 4.8-stable project for an original Android-first, offline single-player SolarWorld; see `TECHNICAL_SPECIFICATION.md`, `DEVELOPMENT_ROADMAP.md`, `BUILD_ENVIRONMENT.md`, and `FEATURE_PARITY_TRACKER.md`.
- Current Arena branch: `arena/426bb461-solar-punk`, based on `main` commit `0c14e8777b8b470557aa50ef6add98656f507c67`. Keep review corrections on this branch.
- The recovered local/remote history exposes only the root `Initial commit` at that hash, containing `README.md`. No earlier M1–M4 commits, trees, tags, or pull refs were recovered. The M3 SHA cited in its historical record could not be found. The baseline records current source without inventing a historical milestone chain; see `REPOSITORY_BASELINE.md`.
- No feature-parity row is Complete. Headless implementation/tests do not establish rendered quality, official Godot export, Android compatibility, or device acceptance.

## M4 building, construction and crafting — implementation summary

- Four original data-driven building definitions provide free placement, coordinate-grid snapping, quarter-turn rotation, safe-ground/edge/slope/distance/collision/overlap checks, costs/refunds, dismantling, and active-island persistence. Farm plots, animals, and utilities are included in current placement-conflict checks.
- Two original recipes and a Field Workbench route through atomic inventory transactions. A powered Smart Workbench, nearby enabled-chest/range workflow, connector/tag snapping, support/water rules, relocation/durability, complete source catalogue, and mobile/visual review remain open.
- Placed structures persist stable IDs, definitions, positions, rotations, placement modes, and an ordinal in the active island runtime state. The SaveManager envelope remains version 1 and gameplay snapshot schema 3; older M2/M3 payload compatibility was historically tested.

## M5 farming and animals — implementation summary

- `scripts/world/island_farm_runtime.gd` owns original soil/crop catalogues, plots, animal instances, safe placement, starter-pack state, and M5 preflight/restore; `IslandScene` delegates M5 runtime state. Island runtime schema and SaveManager envelope versions remain unchanged.
- Two soil resources and two crops support stable-ID plots, fiber-cost preparation, planting, growth/health/moisture, finite flask watering and cistern water, harvest pickups, Farm Basket storage, and a one-time persisted starter kit.
- One original Mossback Forager species has simple wander/rooting, hunger/condition/trust, invitation costs and safe placement, feeding, truffle discovery/collection, stable identity, and persisted state. A Forager Meal is a hand-crafting recipe used for care; there is no player hunger/thirst or cooking-station system.
- A Farm HUD panel routes plot and animal actions through keyboard F and a mobile FARM button. Human review, visual/mobile usability, physical safe-area and multitouch testing remain open.
- Prior test records describe crop transitions, conservation/capacity, animal care/invitation, storage, save/load, malformed input, M2/M3/M4 compatibility, and farm-aware construction placement. The Godot suite is **not currently rerunnable** because the temporary executable/source tree is absent; the earlier results are historical only.
- Not implemented/verified: source-complete crop/species/recipe catalogues, weather/offline growth, automated irrigation, player survival effects, Android/device behavior, visual review, physical multitouch, and performance.

## M3 foundation retained

- `PlayerController`, the player rig and an original articulated primitive-built field character provide movement, sprint, jump, gravity, floor snap, collisions, and fall recovery. `CameraManager` supports first-/third-person views; the interaction detector provides range/occlusion checks and target prompts.
- `MobileControls` and the virtual joystick route touch movement, jump/sprint, look, USE, camera, BUILD and FARM actions; responsive sizing and safe-area margins are implemented, but physical multitouch/cutout ergonomics remain unverified.
- The authored home-island resources and stable-ID pickups transfer only accepted inventory quantities. `WorldManager`, `IslandScene`, `InventorySystem`, `AppBootstrap`, and `SaveManager` preserve inventory and active-island state within the implemented scope. This is not a full multi-island registry/travel system.

## Validation record — 2026-12-14 baseline preparation

| Check | Result | Evidence / limitation |
|---|---|---|
| `PYTHONDONTWRITEBYTECODE=1 python3 tools/validate_project.py` | **PASS** | Static project/config/resource/milestone checks; not an engine/runtime/device substitute. |
| `PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s tests/python -v` | **PASS — 25 tests** | Tracker, project-contract, and world-source-contract tests. |
| `/tmp/solarworld-gdtoolkit-venv/bin/gdformat --check scripts tests/godot` | **PASS — 51 files unchanged** | Third-party formatter/parser; not the Godot engine compiler. |
| `/tmp/solarworld-gdtoolkit-venv/bin/gdlint scripts tests/godot` | **PASS** | No lint findings. |
| `git diff --check` and `git diff --cached --check` | **PASS** | Working-tree and complete 206-path staged baseline diffs contain no whitespace errors. |
| Godot editor import | **Historical PASS; not rerun** | Earlier temporary `4.8.stable.custom_build` headless editor reportedly imported successfully with nonfatal fontconfig diagnostics. Executable/source tree absent now. |
| Main-scene startup smoke | **Historical PASS; not rerun** | Earlier record reports 120 headless frames; this is not rendered/visual evidence. |
| Seven `tests/godot/test_*.gd` suites | **Historical PASS; not rerun** | Earlier temporary custom-headless build reportedly passed building/crafting, farming/animals, graphics quality, inventory, player gameplay, SaveManager and world foundation. |
| Save compatibility | **Historical Godot-test evidence** | Earlier M5 records report M2 identity-only and M3/M4 payload compatibility; this does not count as a fresh baseline rerun. |
| Official Godot templates / Android export / APK or AAB | **NOT AVAILABLE / NOT RUN** | No official export templates, Android SDK/JDK/NDK, emulator or physical device; no APK/AAB generated or verified. |
| Rendered visual review / physical touch / device performance | **NOT RUN** | Visual materials, Mobile/Vulkan behavior, safe areas, real multitouch, frame time, memory, thermal and battery behavior remain unverified. |

## Review boundary

M5 is **not accepted**. Keep parity statuses incomplete and do not start M6. Human review should focus on M5 source/data contracts, safe plot/animal/building placement, inventory accounting, persistence defaults, and the Farm keyboard/mobile entry point. After Godot becomes available, rerun editor import, main-scene smoke, all seven suites (especially building/crafting and farming/animals), and save compatibility before treating current runtime behavior as verified. Separately perform rendered visual review, both renderer exports, APK/AAB and Android-device checks, physical touch/safe-area testing, and a representative-device performance matrix.
