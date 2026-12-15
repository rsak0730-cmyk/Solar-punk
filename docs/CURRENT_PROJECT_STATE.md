# Current Project State

Last updated: 2026-12-14 after the M5 validation follow-up. **M5 remains unaccepted; continue work only within M5.** Fresh project validation, all 25 Python tests, GDScript formatting of 51 files, and lint passed. A custom headless editor built from the GitHub-verified Godot `4.8-stable` source commit passed project import, a 120-frame main-scene smoke, and all seven Godot suites. This custom build is not the official release binary. Official editor/templates/manifest bytes remain unobtained because approved GitHub release URLs redirect to `objects.githubusercontent.com`; Dropbox filename searches found no alternate artifact. No official archive checksum or SHA-512 manifest entry was verified. Rendered visual QA, Android export, and physical touch/device acceptance remain open because no display, Android toolchain, templates, emulator, or device is available. The original checkout's history discrepancy remains preserved; the verified baseline and missing-commit details are below. See [`REPOSITORY_BASELINE.md`](REPOSITORY_BASELINE.md) and [`BUILD_ENVIRONMENT.md`](BUILD_ENVIRONMENT.md). Do not start M6.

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
- A Farm HUD panel routes plot and animal actions through keyboard F and a mobile FARM button. Rendered visual/mobile usability review, physical safe-area and multitouch testing remain open.
- Fresh M5 headless validation with custom source-built Godot `4.8.stable.custom_build.6b1d9928d` passed editor import, the 120-frame main-scene smoke, and all seven suites, including crop transitions, conservation/capacity, animal care/invitation, storage, save/load, malformed input, M2/M3/M4 compatibility, and farm-aware placement. This is not official-release evidence; the official binary remains blocked.
- Not implemented/verified: source-complete crop/species/recipe catalogues, weather/offline growth, automated irrigation, player survival effects, Android/device behavior, visual review, physical multitouch, and performance.

## M3 foundation retained

- `PlayerController`, the player rig and an original articulated primitive-built field character provide movement, sprint, jump, gravity, floor snap, collisions, and fall recovery. `CameraManager` supports first-/third-person views; the interaction detector provides range/occlusion checks and target prompts.
- `MobileControls` and the virtual joystick route touch movement, jump/sprint, look, USE, camera, BUILD and FARM actions; responsive sizing and safe-area margins are implemented, but physical multitouch/cutout ergonomics remain unverified.
- The authored home-island resources and stable-ID pickups transfer only accepted inventory quantities. `WorldManager`, `IslandScene`, `InventorySystem`, `AppBootstrap`, and `SaveManager` preserve inventory and active-island state within the implemented scope. This is not a full multi-island registry/travel system.

## Validation and release-availability record

### Current M5 follow-up — 2026-12-14

- Fresh `python3 tools/validate_project.py`: **PASS**; Python unittest discovery: **25 PASS**; `gdformat --check scripts tests/godot`: **51 files unchanged**; `gdlint scripts tests/godot`: **PASS**.
- Verified upstream source commit `6b1d9928daae3867beddb1110a99468b4b09cf34` produced the custom headless editor `4.8.stable.custom_build.6b1d9928d`. Project import, 120-frame smoke, and all seven GDScript suites exited 0. This is a source-derived custom build, not the official release binary or export template.
- Official download metadata is available, but the official assets/manifest could not be retrieved from the allowed network routes; release URLs redirect to `objects.githubusercontent.com`. Dropbox searches found no matching archive. No official archive or SHA-512 manifest content/checksum was independently verified.
- No rendered visual session or physical Android/touch QA was possible: no display server/Xvfb, official templates, Android SDK/JDK/NDK, `adb`, emulator, or device. Automated headless mobile-control/layout assertions passed but are not a substitute.

### Latest prior baseline-preparation report — engine-independent checks

The latest prior baseline-preparation report records the following checks as passing. They were historical and **not rerun during that earlier documentation-only recovery**; current follow-up results are recorded above.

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
| Official editor/template downloads | **BLOCKED / NOT OBTAINED** | Approved GitHub release URLs return HTTP 302 to `objects.githubusercontent.com`, outside the outbound allowlist; Dropbox filename searches found no matching artifacts. |
| SourceForge access | **NOT CONTACTED** | SourceForge is outside the outbound allowlist; no request was sent. |
| Official manifest/archive checksums | **NOT VERIFIED** | Only API-advertised SHA-256 digests/sizes are available; no official archive or SHA-512 manifest bytes were downloaded. |
| Custom-source headless M5 runtime checks | **PASS** | Verified upstream source commit built as `4.8.stable.custom_build.6b1d9928d`; import, 120-frame smoke, and seven suites exited 0. Not an official release binary. |
| Rendered visual, Android export/device, physical touch | **NOT RUN / NOT VERIFIED** | No display/Xvfb, official templates, Android toolchain, emulator, or device; no APK/AAB. |

## Review boundary

M5 is **not accepted**. Keep parity statuses incomplete and do not start M6. The custom-source headless import, smoke, and seven suites passed; continue M5 automatically by addressing any new defects and rerunning affected checks. The official release binary/templates remain blocked, so repeat the engine gates with the official build if an approved route becomes available. Rendered visual review, both renderer exports, APK/AAB and Android-device checks, physical touch/safe-area testing, and a representative-device performance matrix remain open.
