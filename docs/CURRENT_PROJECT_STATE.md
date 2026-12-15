# Current Project State

Last updated: 2026-12-14 after the read-only history-recovery review. **M5 remains at human review and is not accepted.** The latest prior baseline-preparation report records passing engine-independent checks, including all 25 Python tests, the project validator, formatting of 51 GDScript files, and lint; these results were not rerun during this documentation-only recovery. Official GitHub metadata for Godot `4.8-stable` was verified, but outbound restrictions blocked official asset retrieval. SourceForge was not contacted because it is outside the allowlist; no request was sent, no mirror archive or manifest was downloaded, and the SHA-512 manifest was never independently verified. No fresh M5 Godot runtime checks were run. Earlier custom-headless results remain historical only and do not establish official release/export, visual, Android/device, or physical-touch acceptance. The original checkout's history discrepancy was preserved; the verified remote baseline and missing-commit result are recorded below. See [`REPOSITORY_BASELINE.md`](REPOSITORY_BASELINE.md) and [`BUILD_ENVIRONMENT.md`](BUILD_ENVIRONMENT.md). Stop at M5 human review; do not start M6.

## Project baseline and history provenance

- Godot 4.8-stable project for an original Android-first, offline single-player SolarWorld; see `TECHNICAL_SPECIFICATION.md`, `DEVELOPMENT_ROADMAP.md`, `BUILD_ENVIRONMENT.md`, and `FEATURE_PARITY_TRACKER.md`.
- Current Arena branch: `arena/426bb461-solar-punk`, based on `main` commit `0c14e8777b8b470557aa50ef6add98656f507c67`. Keep review corrections on this branch.
- At the read-only audit, the original `/home/user/Solar-punk` checkout was shallow at `0c14e8777b8b470557aa50ef6add98656f507c67`; its worktree had a modified `README.md` and 205 untracked paths, and its local object database did not contain remote baseline `c87ee82defe637c2301642826f813d0b32ab7e3a`. The original checkout was preserved without recovery integration or ref changes.
- A separate, non-shallow bare clone of the configured GitHub repository verified `refs/heads/arena/426bb461-solar-punk` at `c87ee82defe637c2301642826f813d0b32ab7e3a`, tree `ff387391637ec43b1370862fd558112c63c79378`, parent `0c14e8777b8b470557aa50ef6add98656f507c67`, and a two-commit graph; it has no tags. The current original checkout and this remote history discrepancy were not reconciled.
- The recovery archive `/tmp/solarworld-recovery-snapshot.idOcPu/solarworld-working-tree-and-git.tar` was preserved and verified with SHA-256 `42700a38ed3e415c88fc025c2d55db2d3df0a6d2f719d4c7f22c77947fd469c2`.
- Expected documentation commit `f618821fa9c0f1c0f4b4ad119a2282b58a555e6f` was absent from the original local objects and verified bare clone; GitHub API returned “No commit found for SHA.” It was not recreated. The full-project baseline records a source snapshot, not reconstructed milestone history; see `REPOSITORY_BASELINE.md`.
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

## Validation and release-availability record

### Latest prior baseline-preparation report — engine-independent checks

The latest prior baseline-preparation report records the following checks as passing. They are historical report results and were **not rerun during this documentation-only recovery**.

| Check | Reported result | Evidence boundary |
|---|---|---|
| `PYTHONDONTWRITEBYTECODE=1 python3 tools/validate_project.py` | **PASS** | Static project/config/resource checks; not a Godot engine or runtime test. |
| `PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s tests/python -v` | **PASS — 25 tests** | Python contract/tracker checks; does not execute GDScript. |
| `/tmp/solarworld-gdtoolkit-venv/bin/gdformat --check scripts tests/godot` | **PASS — 51 files unchanged** | Third-party formatter/parser; not the Godot engine compiler. |
| `/tmp/solarworld-gdtoolkit-venv/bin/gdlint scripts tests/godot` | **PASS** | Static lint only. |
| Baseline `git diff --check` | **PASS, as reported** | Whitespace check only; not a runtime result. |

### Official release and M5 runtime boundary

| Check / artifact | Result | Evidence / limitation |
|---|---|---|
| Official Godot `4.8-stable` release metadata | **VERIFIED** | Read-only GitHub API metadata lists the official editor, matching templates, and SHA-512 manifest asset; metadata is not file content. |
| Official editor/template downloads | **BLOCKED / NOT OBTAINED** | GitHub release-asset download attempts ended with EOF after redirecting outside the outbound allowlist; the official download-endpoint probe returned curl exit 35 (`SSL_ERROR_SYSCALL`). |
| SourceForge access | **NOT CONTACTED** | SourceForge is outside the outbound allowlist; access was blocked before any request was sent. |
| Godot mirror archive / SHA-512 manifest | **NOT DOWNLOADED / NOT VERIFIED** | No mirror archive or manifest was downloaded; SHA-512 was never independently verified. |
| Fresh M5 Godot runtime checks | **NOT RUN** | No fresh editor import, main-scene smoke, or GDScript-suite result is claimed. |
| Earlier custom-headless import, smoke, and seven suites | **HISTORICAL REPORT ONLY** | These prior reports are not fresh results or official-release acceptance. |
| Android export/device, rendered visual, physical touch | **NOT RUN / NOT VERIFIED** | No official templates or Android toolchain/device; no APK/AAB or device evidence. |

## Review boundary

M5 is **not accepted**. Keep parity statuses incomplete and do not start M6. Human review should focus on M5 source/data contracts, safe plot/animal/building placement, inventory accounting, persistence defaults, and the Farm keyboard/mobile entry point. After Godot becomes available, rerun editor import, main-scene smoke, all seven suites (especially building/crafting and farming/animals), and save compatibility before treating current runtime behavior as verified. Separately perform rendered visual review, both renderer exports, APK/AAB and Android-device checks, physical touch/safe-area testing, and a representative-device performance matrix.
