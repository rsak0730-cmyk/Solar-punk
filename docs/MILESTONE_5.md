# Milestone 5 — Farming and Animals

**Status:** M5 remains at human review and is **not accepted**. The project baseline is a source snapshot; it does not reconstruct the missing M1–M4 milestone history or imply M5 acceptance. The latest prior baseline-preparation report records passing engine-independent checks, including all 25 Python tests, the project validator, formatting of 51 GDScript files, and lint; these were not rerun during this documentation-only recovery. Official GitHub metadata for Godot `4.8-stable` was verified, but outbound restrictions blocked official asset retrieval. SourceForge was not contacted because it is outside the allowlist; no request was sent, no mirror archive or manifest was downloaded, and the SHA-512 manifest was never independently verified. No fresh M5 Godot runtime checks were run. Earlier custom-headless results remain historical only; official release/export, rendered visual, Android/device, and physical-touch acceptance remain open. **Do not start M6.**

**Branch/base:** `arena/426bb461-solar-punk`, based on `main` commit `0c14e8777b8b470557aa50ef6add98656f507c67`. Continue only on this branch.

**Scope boundary:** Original SolarWorld farming and animal systems that use the existing inventory, interaction, island, and save contracts. This is not a claim of source-complete Solarpunk 1.4 parity. Exact current crop, species, care, and recipe catalogues remain reference-pending; no proprietary content or assets are used.

## Baseline and architecture

M5 extends the existing home-island, inventory, interaction, construction, and crafting foundation. `IslandScene` continues to own world geometry and existing resources/structures. New M5 state is managed by `IslandFarmRuntime`, configured as an island child and merged into the active island's existing runtime snapshot. `IslandGroundCover` and `HudSafeArea` hold extracted visual/layout code.

The SaveManager envelope remains version 1; the gameplay snapshot remains schema 3; the island runtime schema remains version 1. M2 identity-only, M3 resource/pickup, and M4 structure payloads receive defaults for absent M5 fields. Historical Godot tests were reported to cover save/load and M2/M3/M4 fixtures. They were not rerun during this baseline preparation because the temporary Godot executable/source tree is absent.

## Implemented slices

| Slice | Implementation | Current evidence / boundary |
|---|---|---|
| **M5.1 — Farming and animal definitions** | Original soil/crop definitions; stable species definition and animal catalog; seed, produce, water, tool, meal and animal-product item definitions. The Forager Meal recipe integrates harvested produce and fiber with `CraftingSystem`. | Static project/resource checks pass. Two crops and one species are a prototype catalogue, not source-complete content. |
| **M5.2 — Crop loop** | Stable-ID farm plots; soil preparation with a real fiber cost; crop selection/planting; growth, moisture and health updates using island sunlight/climate; watering-can and finite rainwater-flask checks; harvest to stable world pickups; harvest interaction through the shared `Interactable` contract. | Earlier `test_farming_animals.gd` record reports crop preparation, planting, watering, growth/recovery, harvest, pickup capacity and conservation coverage and a PASS on the temporary custom build. Not rerun here. Weather, offline-time rules, automated watering and the full source catalogue are not implemented. |
| **M5.3 — Animal behavior and care** | One original Mossback Forager with stable IDs, basic wander/idle/rooting states, hunger/condition/trust, distance-throttled simulation, safe invitation placement, meal feeding, truffle discovery and collection through real inventory. | Earlier custom-headless test record reports behavior, care, invitation, capacity and persistence coverage and a PASS. Not rerun here. Mechanics not source-confirmed remain SolarWorld design choices; species diversity and robust navigation remain open. |
| **M5.4 — Farm utilities, storage and access** | Raincatch Cistern, Farm Basket inventory container, one-time starter kit, deposit/withdraw flows, responsive Farm panel, keyboard F action and mobile FARM button. The panel routes plot, water, storage and animal actions to gameplay services. | Earlier test record covers starter kit, UI selection, crafting/storage and responsive-panel checks. Mobile ergonomics, physical safe areas and multitouch remain unverified. |
| **M5.5 — Persistence and compatibility** | Farm plots, crop state, animals, stable ordinals, starter-kit flag, cistern state and basket inventory serialize with island runtime. Restore validation preflights IDs, payload types/ranges, species limits and placement conflicts before mutation. | Earlier custom-headless test record reports save/load, malformed payload, and M2/M3/M4 compatibility coverage and a PASS. Not rerun here. |
| **M5 integration — Farm/building clearance** | Building placement rejects overlap with farm plots, animals, cistern and basket; restore preflight rejects structure overlap with farm utilities. | Earlier building/crafting and farming/animals suite records report clearance coverage and PASS. Not rerun here. This is prototype-safe placement, not a source-verified placement specification. |

## Engine-independent checks in the latest baseline-preparation report (historical)

The latest prior baseline-preparation report records these checks as passing; none was rerun during this documentation-only recovery.

| Check | Result |
|---|---|
| `PYTHONDONTWRITEBYTECODE=1 python3 tools/validate_project.py` | **PASS** — static project, resource, configuration and milestone checks. |
| `PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s tests/python -v` | **PASS — 25 tests.** |
| `/tmp/solarworld-gdtoolkit-venv/bin/gdformat --check scripts tests/godot` | **PASS — all 51 GDScript files already formatted.** |
| `/tmp/solarworld-gdtoolkit-venv/bin/gdlint scripts tests/godot` | **PASS** — no lint findings. |
| `git diff --check` and `git diff --cached --check` | **PASS** — no whitespace errors in the working-tree or 206-path staged baseline diff. |
| Godot editor import / 120-frame main-scene smoke | **Historical PASS; not rerun** — temporary custom Godot executable/source tree are absent. |
| Seven `tests/godot/test_*.gd` suites | **Historical PASS; not rerun** — earlier custom-headless record lists building/crafting, farming/animals, graphics quality, inventory, player gameplay, SaveManager and world foundation. |
| Android export/device, rendered UI, visual review, physical touch | **NOT RUN / NOT VERIFIED.** No official templates, Android SDK/JDK/NDK, emulator or device; no APK/AAB produced. |

## Official Godot release availability and runtime gate

A read-only GitHub API query verified metadata for the official `4.8-stable` release and its editor, matching export-template, and `SHA512-SUMS.txt` asset entries. GitHub release-asset download attempts for the editor and checksum file ended with `EOF` after redirects outside the outbound allowlist; the official download-endpoint probe returned curl exit 35 (`SSL_ERROR_SYSCALL`). SourceForge is outside the allowlist and was not contacted; no request was sent. No Godot mirror archive or manifest was downloaded, and the SHA-512 manifest was never independently verified. No fresh M5 editor import, smoke, or GDScript runtime checks were run. See [`BUILD_ENVIRONMENT.md`](BUILD_ENVIRONMENT.md) for the recorded route evidence.

Historical toolchain used: `/tmp/godot-recovery/godot-4.8-stable/bin/godot.linuxbsd.editor.x86_64` reported `4.8.stable.custom_build`. It was built from the official Godot `4.8-stable` source archive with desktop integrations disabled, including fontconfig/system-font support. The executable and source tree are absent in the current environment, so the recorded results cannot be rerun here. An official release binary and matching export templates were not available. The custom build was suitable only for headless import, script and physics checks—not official distribution, Android export or visual proof. Build details and limitations are in [`BUILD_ENVIRONMENT.md`](BUILD_ENVIRONMENT.md).

## Explicitly not included

No player hunger/thirst/survival system, cooking station or verified current recipe catalogue, additional animal species, breeding, weather/day-night system, offline crop simulation, automated irrigation, progression/unlocks, energy, drones, airship travel, market, multiplayer, Android export, device QA, or source-complete parity claim is part of this M5 implementation.

## Manual review and verification checklist

- [ ] Run in a Godot 4.8 project editor; resolve all import, parser, signal, resource, and runtime errors.
- [ ] Run the main scene, then all seven `tests/godot/test_*.gd` suites. Recheck `test_building_crafting.gd` and `test_farming_animals.gd` for farm-aware placement, persistence, and legacy M2/M3/M4 data.
- [ ] Claim the starter kit once, verify inventory counts, and confirm a second claim yields nothing.
- [ ] Prepare a plot; verify fiber cost and safe placement; plant each crop, water with finite flask inventory/cistern, observe growth/recovery, harvest once, and verify pickup/storage capacity without duplication or loss.
- [ ] Invite/feed the Mossback; verify safe placement, inventory costs, care/trust changes, truffle discovery/collection and persistence.
- [ ] Save/load with farm plots, crops, animal, cistern and basket; reject malformed/overlapping payloads without partial state mutation; keep M2/M3/M4 fixtures compatible.
- [ ] Exercise Farm keyboard and touch entry points, viewport sizes, safe areas and multitouch on physical Android hardware; inspect rendered layout and usability.
- [ ] Separately test official Mobile and Compatibility exports, APK/AAB, supported devices, frame time, memory, thermals and battery. Do not infer these results from headless tests.

## Review boundary and next action

Human review should focus on M5 code/data contracts, safe plot/animal/building placement, inventory accounting, persistence defaults and validation, the Farm keyboard/mobile entry point, and the prototype catalogue limits. Apply only requested M5 corrections on this branch. **Stop after M5 review; do not begin M6 without explicit user approval.**
