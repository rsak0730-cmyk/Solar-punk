# Milestone 5 — Farming and Animals

**Status:** M5 remains **unaccepted**. Fresh engine-independent checks and headless runtime tests passed in a source-built Godot `4.8-stable` custom build from the upstream verified commit, but this is not the official release binary. Official release assets and the SHA-512 manifest remain unavailable: GitHub redirects to `objects.githubusercontent.com`, outside the allowlist, and the connected Dropbox search found no matching artifacts. No official editor, templates, or manifest bytes were obtained; no official release binary was run, and no manifest/archive checksum was independently verified. Rendered visual review, Android export/device QA, and physical touch acceptance remain open. **Do not start M6.**

**Branch/base:** `arena/426bb461-solar-punk`, based on `main` commit `0c14e8777b8b470557aa50ef6add98656f507c67`. Continue only on this branch.

**Scope boundary:** Original SolarWorld farming and animal systems that use the existing inventory, interaction, island, and save contracts. This is not a claim of source-complete Solarpunk 1.4 parity. Exact current crop, species, care, and recipe catalogues remain reference-pending; no proprietary content or assets are used.

## Baseline and architecture

M5 extends the existing home-island, inventory, interaction, construction, and crafting foundation. `IslandScene` continues to own world geometry and existing resources/structures. New M5 state is managed by `IslandFarmRuntime`, configured as an island child and merged into the active island's existing runtime snapshot. `IslandGroundCover` and `HudSafeArea` hold extracted visual/layout code.

The SaveManager envelope remains version 1; the gameplay snapshot remains schema 3; the island runtime schema remains version 1. M2 identity-only, M3 resource/pickup, and M4 structure payloads receive defaults for absent M5 fields. The earlier baseline-preparation checkpoint could not rerun its historical save/load and M2/M3/M4 fixture tests because its temporary Godot executable/source tree was absent. The later follow-up ran the custom-source `test_farming_animals.gd`, `test_save_manager.gd`, and `test_world_foundation.gd` suites successfully; these are not official-release results.

## Implemented slices

| Slice | Implementation | Current evidence / boundary |
|---|---|---|
| **M5.1 — Farming and animal definitions** | Original soil/crop definitions; stable species definition and animal catalog; seed, produce, water, tool, meal and animal-product item definitions. The Forager Meal recipe integrates harvested produce and fiber with `CraftingSystem`. | Fresh validator/resource checks pass. Two crops and one species are a prototype catalogue, not source-complete content. |
| **M5.2 — Crop loop** | Stable-ID farm plots; soil preparation with a real fiber cost; crop selection/planting; growth, moisture and health updates using island sunlight/climate; watering-can and finite rainwater-flask checks; harvest to stable world pickups; harvest interaction through the shared `Interactable` contract. | Fresh `test_farming_animals.gd` PASS in the custom-source headless build, covering preparation, planting, watering, growth/recovery, harvest, pickup capacity and conservation. Weather, offline-time rules, automated watering and the full source catalogue remain unimplemented. |
| **M5.3 — Animal behavior and care** | One original Mossback Forager with stable IDs, basic wander/idle/rooting states, hunger/condition/trust, distance-throttled simulation, safe invitation placement, meal feeding, truffle discovery and collection through real inventory. | Fresh `test_farming_animals.gd` PASS in the custom-source headless build, covering behavior, care, invitation, capacity and persistence. This is not official-release or visual acceptance; source-complete species and care rules remain open. |
| **M5.4 — Farm utilities, storage and access** | Raincatch Cistern, Farm Basket inventory container, one-time starter kit, deposit/withdraw flows, responsive Farm panel, keyboard F action and mobile FARM button. The panel routes plot, water, storage and animal actions to gameplay services. | Fresh farming/animals and player/world suites PASS; automated responsive-panel and simulated touch-control checks pass. Physical safe areas, multitouch ergonomics and rendered layout remain unverified. |
| **M5.5 — Persistence and compatibility** | Farm plots, crop state, animals, stable ordinals, starter-kit flag, cistern state and basket inventory serialize with island runtime. Restore validation preflights IDs, payload types/ranges, species limits and placement conflicts before mutation. | Fresh `test_farming_animals.gd`, `test_save_manager.gd`, and `test_world_foundation.gd` PASS in the custom-source headless build, including malformed payload and M2/M3/M4 fixtures. |
| **M5 integration — Farm/building clearance** | Building placement rejects overlap with farm plots, animals, cistern and basket; restore preflight rejects structure overlap with farm utilities. | Fresh `test_building_crafting.gd` and `test_farming_animals.gd` PASS. This is prototype-safe placement, not a source-verified placement specification; the build is custom and headless. |

## Fresh validation evidence (2026-12-14 follow-up)

The following engine-independent checks were rerun against this source snapshot. Godot import, smoke and suite results used a custom headless build from the verified upstream `4.8-stable` source commit; they are not official-release binary results.

| Check | Result |
|---|---|
| `PYTHONDONTWRITEBYTECODE=1 python3 tools/validate_project.py` | **PASS** — static project, resource, configuration and milestone checks. |
| `PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s tests/python -v` | **PASS — 25 tests.** |
| `/tmp/solarworld-gdtoolkit-audit-venv/bin/gdformat --check scripts tests/godot` | **PASS — 51 GDScript files unchanged.** |
| `/tmp/solarworld-gdtoolkit-audit-venv/bin/gdlint scripts tests/godot` | **PASS** — no lint findings. |
| `git diff --check` | **PASS** — no whitespace errors in the follow-up documentation diff. |
| Godot editor import | **PASS (custom headless source build)** — project editor import completed without project parse/import failures; only expected fontconfig-disabled diagnostics from the custom build. |
| Main scene smoke, `--quit-after 120` | **PASS (custom headless source build)** — exit 0, no project errors or warnings. |
| Seven `tests/godot/test_*.gd` suites | **PASS (custom headless source build)** — building/crafting, farming/animals, graphics quality, inventory, player gameplay, SaveManager, and world foundation all exited 0; no project error/warning/leak diagnostics. |
| Rendered visual review / Android export/device / physical touch | **NOT RUN / NOT VERIFIED.** No X11/Wayland display or Xvfb; no Android SDK/JDK/adb, official templates, emulator or device; no APK/AAB produced. Headless UI/touch assertions are not visual or physical-device proof. |

## Official Godot release availability and runtime gate

The GitHub release API verified metadata for the official `4.8-stable` editor, export-template, and `SHA512-SUMS.txt` assets, but not their contents. Current metadata lists the editor at 66,987,858 bytes (advertised SHA-256 `df6cc1aa1dab73ae61bfe9607a4cbcd8e9d8312f1c2792bc7234c2c3bb3b8893`), templates at 1,351,038,273 bytes (advertised SHA-256 `b8469c093e25fab3b78c8e3e12474cd962550116ba363eac7bb83adc9c730c78`), and manifest at 5,559 bytes (advertised SHA-256 `e569114d7006b63d3c95b1a6bd14afa81c71d01c35612454b45c88d66d8a7d61`). Requests to the approved `github.com` release routes returned HTTP 302 to `objects.githubusercontent.com`, outside the outbound allowlist; earlier API asset requests also ended at the disallowed release-asset host. Dropbox filename searches for `Godot_v4.8-stable` and `Godot 4.8` found no archive/manifest. No official editor, templates, or manifest bytes were obtained; no official archive checksum or manifest SHA-512 entry was independently verified. SourceForge was not contacted. See [`BUILD_ENVIRONMENT.md`](BUILD_ENVIRONMENT.md) for route evidence.

As a fallback for independent tests, the upstream GitHub API reported a valid verified signature for commit `6b1d9928daae3867beddb1110a99468b4b09cf34` (`4.8-stable`); the local clone matched the commit and passed `git fsck --full --no-reflogs --connectivity-only`. A custom headless editor built from that source reports `4.8.stable.custom_build.6b1d9928d`; its SHA-256 is recorded in `BUILD_ENVIRONMENT.md`. It is not the official release binary and is not suitable for official-release, rendered-visual, or Android acceptance. It passed project import, a 120-frame main-scene smoke, and all seven GDScript suites. The import emitted expected fontconfig-disabled diagnostics; no project parser/runtime errors were found. Desktop integrations and documentation translations were disabled/omitted for the custom build to fit the sandbox. M5 remains unaccepted.

## Explicitly not included

No player hunger/thirst/survival system, cooking station or verified current recipe catalogue, additional animal species, breeding, weather/day-night system, offline crop simulation, automated irrigation, progression/unlocks, energy, drones, airship travel, market, multiplayer, Android export, device QA, or source-complete parity claim is part of this M5 implementation.

## Manual review and verification checklist

- [x] Run headless project import and a 120-frame main-scene smoke with the source-built custom Godot 4.8 editor; no project parser/runtime errors were reported. The import did log expected fontconfig-disabled diagnostics.
- [x] Run all seven `tests/godot/test_*.gd` suites with that custom headless build; all exited 0, including the building/crafting and farming/animals legacy/persistence coverage.
- [ ] Repeat import, smoke and suites with the official Godot `4.8-stable` release binary when an approved verifiable download route is available.
- [ ] Claim the starter kit once, verify inventory counts, and confirm a second claim yields nothing.
- [ ] Prepare a plot; verify fiber cost and safe placement; plant each crop, water with finite flask inventory/cistern, observe growth/recovery, harvest once, and verify pickup/storage capacity without duplication or loss.
- [ ] Invite/feed the Mossback; verify safe placement, inventory costs, care/trust changes, truffle discovery/collection and persistence.
- [ ] Save/load with farm plots, crops, animal, cistern and basket; reject malformed/overlapping payloads without partial state mutation; keep M2/M3/M4 fixtures compatible.
- [ ] Exercise Farm keyboard and touch entry points, viewport sizes, safe areas and multitouch on physical Android hardware; inspect rendered layout and usability.
- [ ] Separately test official Mobile and Compatibility exports, APK/AAB, supported devices, frame time, memory, thermals and battery. Do not infer these results from headless tests.

## Review boundary and next action

Continue only within M5 without waiting for approval: address defects found by accessible runtime/static checks and keep the evidence current. Remaining external gates are the official release binary/templates, rendered visual review, and Android/physical-touch QA; do not claim acceptance until those are resolved and reviewed. **Do not start M6.**
