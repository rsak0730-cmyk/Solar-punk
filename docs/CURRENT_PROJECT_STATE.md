# Current Project State

Last updated: **2026-12-14**. M7 Automation & Fishing integration is active on branch `arena/426bb461-solar-punk`, based on `main` commit `0c14e8777b8b470557aa50ef6add98656f507c67`; its M6 code baseline is commit `d4aa8ebc54c3ec87f4b632980a8691f1339502cf`. Automated M7 CI/runtime/build gates passed on exact implementation head `546232b81bd2d5d7296be07d7645eefb4e1b86ac` in official run [49795912002](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49795912002): Godot 4.8 import, 120-frame smoke, eleven suites, rendered M7 captures, Android debug export and APK verification. The captures were published in screenshot-only commit `72f30f15d95893df528cb310fea71a2d2a3f35aa`; preliminary visual inspection found no obvious overlap/cutoff, but human screenshot sign-off is still pending. A first post-fix attempt failed only during Gradle Kotlin-plugin resolution; the exact-head retry passed without code changes. Historical M6 run [49755459797](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49755459797) does not validate M7. M7 content remains a provisional SolarWorld prototype, not parity acceptance; physical-device, compatibility-renderer, release-signing and source-catalogue gaps remain open. M8/Phase 9 and unrelated work are out of scope.

## Evidence boundary

- M5 was validated separately on exact baseline `78e882fe6ba2cd20c037651d069f94ed00c50fe8`. GitHub Actions run [49722818418](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49722818418) passed its seven Godot suites, rendered screenshots, Android debug APK export, and verification. This remains historical M5 evidence.
- M6 run [49755459797](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49755459797) passed project/Python/format/lint checks, official Godot 4.8 import, the 120-frame smoke, all ten Godot suites, all four rendered captures, Android debug APK export, APK structure/signature/package ID/ABI verification, and artifact upload. Its APK artifact is 75,817,296 bytes. The run tested exact branch head `e73a10a`; the published screenshot assets are tracked under `docs/qa/screenshots/`.
- The earlier M6 diagnostic failures were resolved: undeclared `_battery_energy` snapshot references now use `_battery_energy_kwh` (commit `e7499f4`), and the energy panel's vertical sizing was reduced so the network-visualization control is fully visible (commit `2a8f0eb`). Two intermediate Android exports failed during Gradle/Maven plugin resolution; the subsequent exact-head run 49755459797 passed export and verification.
- There is no local `godot`/`godot4` executable. Current engine validation is from the pinned official Godot 4.8-stable workflow, not a local binary.
- Static checks and rendered captures do not establish physical Android behavior, Compatibility-renderer coverage, release AAB/signing, device performance, or source-complete parity. Do not mark a tracker row Complete solely because implementation or CI evidence exists.

## M4–M5 foundation retained

- The project remains an original Android-first, offline single-player SolarWorld. The repository's recoverable Git history starts at `0c14e8777b8b470557aa50ef6add98656f507c67`; it does not reconstruct missing M1–M4 commits.
- M4 provides four original building definitions, free/grid placement, validation, costs/refunds, dismantling, two recipes, atomic inventory transactions and active-island structure persistence.
- M5 adds a bounded original prototype: two soil/crop definitions, farm plots, planting/growth/watering/harvest pickups, a raincatch cistern, basket storage/starter kit, one Mossback Forager care/invitation/truffle loop, save state and keyboard/mobile Farm panel.
- The M5 CI result does not cover physical Android touch/safe areas, device performance, release AAB/signing, or source-complete parity. These remain open release gates.

## M6 renewable-energy implementation

- Five original energy-enabled structures are registered in the nine-building catalogue: Solar Panel, Wind Turbine, Battery Bank, Wireless Power Relay and Smart Workbench. A Conductive Coil item/recipe powers the relay crafting loop.
- `RenewableEnvironment` provides island-seeded weather/wind and a 600-second day; `IslandEnergyRuntime` computes solar/wind output, wireless topology, deterministic consumer dispatch, battery limits/efficiency, device status and energy serialization.
- The Smart Workbench is a real power-gated consumer. Craft selection and confirmation recheck power; loss before confirmation preserves inventory. Nearby enabled-chest toggles, placement/range previews, hydropower, cabled connectors and logic devices remain outside the implemented slice.
- Island energy schema 1 is nested under the existing island `energy` runtime key. Battery records and environment state are preflight-validated; old snapshots with no energy state receive defaults. The SaveManager envelope and gameplay snapshot schema are unchanged.
- The HUD adds live generation/consumption/storage/network/weather/device information and optional wireless-link visualization. The energy management panel shows the full visualization control within the captured viewport after the M6 layout correction.
- New M6 suites cover environment, generation, storage, atomic/multi-consumer dispatch, relay connectivity, persistence/malformed restore, powered crafting and HUD state; all passed in the latest official run.

## M7 Automation & Fishing implementation (active; bounded prototype CI-validated)

- Adds authored finite Fishing Spots with distinct deterministic location loot, manual interaction, stock regeneration, persisted stock/ordinal, and a powered Fishing Drone that delivers real catches to depots.
- Adds transport drones that extract from existing finite resource nodes, apply item filters, carry bounded cargo, deliver through real inventory transactions, and save route/schedule/priority/phase/cargo. Power loss/pause preserves progress and cargo; invalid restore is preflight-rejected.
- Adds Resource Depot storage and capacity/removal guards; an original powered Automated Sprinkler spends finite cistern water on only the nearest eligible crop; an F8/HUD Automation panel exposes route/schedule/task/storage status and per-device unsaved draft retention.
- M1–M6 island snapshots without M7 payloads are covered for safe defaults. New locations, loot, IDs, devices, ranges, schedules, capacities, visuals, and sprinkler rules are provisional SolarWorld prototype content—not Solarpunk 1.4 parity claims.
- `tests/godot/test_automation_fishing.gd`, its helper `tests/godot/automation_panel_draft_test.gd`, and `tests/godot/capture_m7_automation_panel.gd` are included in the official workflow. The initial test-constant parse error and the catalogue/TorusMesh diagnostics were fixed before implementation head `546232b`; all eleven suites, including `automation_fishing`, passed on that exact head in run [49795912002](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49795912002).

## Current validation status

| Gate | Current status |
|---|---|
| Project validator and Python contracts | **PASS** — validator and all 27 Python tests; the official workflow repeated these checks. |
| GDScript format/lint | **PASS** — 78 files unchanged by `gdformat --check`; `gdlint` reports no problems. |
| Whitespace and resource/static contracts | **PASS** — validator resolves project resources; `git diff --check` passes. |
| Official Godot 4.8 import and main-scene smoke | **PASS** on implementation head `546232b` in run [49795912002](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49795912002); 120 frames. |
| Godot regression suites | **PASS** — all eleven suites, including M7 automation/fishing, passed on the same exact head. |
| Rendered screenshots | **CAPTURED; HUMAN SIGN-OFF PENDING** — M7 desktop (1280×720) and compact (640×480) captures are tracked in `docs/qa/screenshots/`. Preliminary inspection found compact controls fit without obvious overlap/cutoff, with small text; desktop controls scroll internally. |
| Android debug APK | **PASS** — run 49795912002 exported and verified archive structure, signature, package ID `com.solarworld.game`, and `arm64-v8a`; uploaded artifact 16996494266 is 76,444,904 bytes. |
| Exact-head official M7 CI | **PASS** on M7 implementation SHA `546232b81bd2d5d7296be07d7645eefb4e1b86ac`. A prior run failed at Gradle Kotlin-plugin resolution; exact-head retry passed without source changes. |
| Physical Android, Compatibility renderer, AAB/release signing, touch/safe-area, performance/thermal/battery | **Open** — not validated by the bounded prototype CI gate. |
| Feature parity | No feature row or roadmap phase is marked Complete. Current reference catalogues and platform scope remain open. |

See [`MILESTONE_6_RENEWABLE_ENERGY.md`](MILESTONE_6_RENEWABLE_ENERGY.md), [`DEVELOPMENT_ROADMAP.md`](DEVELOPMENT_ROADMAP.md), [`FEATURE_PARITY_TRACKER.md`](FEATURE_PARITY_TRACKER.md), [`BUILD_ENVIRONMENT.md`](BUILD_ENVIRONMENT.md), and [`NEXT_TASK.md`](NEXT_TASK.md).
