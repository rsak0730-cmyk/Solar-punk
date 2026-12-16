# Milestone 6 — Renewable Energy and Powered Workbench

**Status (2026-12-14):** M6 implementation and validation are in progress. The first exact-head official run [49749888156](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49749888156) on `d0499d78402fe3d6075ad4ce8c442dc2a4c386ed` passed Godot 4.8 import and the 120-frame smoke, but the ten-suite step failed with exit code 4 before exposing the failing suite; screenshot and APK stages were skipped. M6 is **not accepted**. The current branch is `arena/426bb461-solar-punk`, based on `main` commit `0c14e8777b8b470557aa50ef6add98656f507c67`. No M7 work is included or authorized by this milestone.

**Previous milestone evidence:** The M5 baseline's exact-head GitHub Actions rerun ([run 49722818418](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49722818418)) passed its seven Godot suites, rendered screenshot capture, Android debug APK export, and APK verification after an earlier Gradle Kotlin-plugin resolution failure. Its 1280×720 main-scene, Farm-panel, and Mossback-interaction screenshots were reviewed. This historical M5 result does not validate the M6 code now in this branch; the M6 Godot workflow must run against the current commit.

## Scope

M6 adds an original, island-local renewable power loop to the existing construction, crafting, world-runtime, and SaveManager contracts:

- **Solar Panel:** data-driven generation affected by day/night, weather, island ambient sunlight, and local crop/shade sunlight.
- **Wind Turbine:** data-driven generation from deterministic island wind, with cut-in, rated output, and safety cut-out behavior.
- **Battery Bank:** bounded stored energy, charge/discharge power limits, and explicit charge/discharge efficiencies.
- **Wireless Power Relay:** a range-limited node that can extend the same wireless mesh across a gap.
- **Smart Workbench:** a real powered consumer/station. A missing-power state prevents its interactions and any power-required recipe transaction.
- **Conductive Coil:** a powered Smart Workbench recipe used by the Wireless Power Relay.
- **Island energy management:** deterministic day/weather state, network topology and dispatch, persisted battery/weather state, device feedback, a live HUD panel, and optional wireless-link visualization.

This is an original prototype catalogue, not a source-complete parity claim. Hydropower/cabled connectors, switches/sensors, logic circuits, nearby chest transfers/toggles, placement range previews, the full reference device/recipe catalogue, and source-verified output curves remain out of scope or reference-pending. The M6 implementation does **not** claim the complete 1.4 Smart Workbench workflow: power dependency and station availability are integrated; enabled-chest/range behavior is still open.

## Implementation notes

| Area | Current implementation | Validation boundary |
|---|---|---|
| Data and identity | Stable building/recipe IDs, role-specific `BuildingDefinition` fields, positive/bounded ratings and efficiencies, registered renewable definitions, conductive-coil item/recipe. Catalogue grows from four to nine buildings. | Static resource checks pass; official Godot import passed in run [49749888156](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49749888156). The malformed-definition runtime result is unconfirmed because the suite step exited 4. |
| Environment | `RenewableEnvironment` uses the island seed; 600-second in-game days, 90-second weather periods, clear/cloudy/rain/storm states, and deterministic weather/wind. Solar weather multipliers are 1.00/0.68/0.42/0.20. | Determinism, midday/night, weather response, and a seeded cut-out gust are covered by authored tests; their per-suite result is unconfirmed after run 49749888156 exited 4 in the combined test step. |
| Generation | Solar output combines rated output, efficiency, daylight, ambient sunlight, local shade and weather. Wind uses cut-in/rated/cut-out speeds of 2.5/10/22 m/s and a bounded cubic ramp to rated output. | Test fixtures assert calculated output and state transitions. This is project behavior, not a sourced reconstruction of exact reference curves. |
| Networks and dispatch | Island-local nodes are connected by distance using the shorter endpoint range. Stable-ID ordering makes consumer dispatch deterministic. Only fully served loads are marked powered. Dispatch plans all battery allocations before mutation so an under-supplied load cannot partially drain storage. | Authored tests cover direct and relay-bridged links, disconnection/recovery, unavailable consumers, battery rate limits, one- and multi-consumer allocation, and energy accounting; their per-suite result is unconfirmed after run 49749888156 failed in the combined suite step. |
| Storage | Battery state is bounded by capacity; charging is capped by surplus, input rate, and free capacity; discharging is capped by output rate, stored energy, and conversion efficiency. | Tests compare charge/discharge changes against the configured limits and losses, verify exact full capacity, and assert no partial withdrawal for an unserved consumer. |
| Workbench integration | The powered Smart Workbench reports its actual operating state; station checks occur at recipe selection and confirmation. Power loss between those points prevents item consumption. | The building/crafting suite and energy suite contain assertions for unpowered rejection, confirmation-time power loss, and powered conductive-coil crafting. The combined suite step in run 49749888156 failed with exit 4 before its per-suite result was exposed; no pass is claimed. |
| Persistence | `IslandScene` owns `IslandEnergyRuntime`; its snapshot adds an `energy` payload with environment clock/weather and stable-ID battery records. Preflight validates schema, battery membership, uniqueness, numeric bounds, and capacity before restore. Older island snapshots without energy receive safe defaults. SaveManager envelope and existing gameplay snapshot schema remain unchanged. | SaveManager round-trip, malformed-capacity non-mutation, and legacy M2–M5 restore tests are authored; the combined suite step failed in run 49749888156, so their per-suite result is unconfirmed. |
| Player feedback | Foundation HUD exposes energy totals, network count/status, time/weather/sunlight/wind, per-device state, and a toggle for visible wireless edges. Energy and Farm panels close one another rather than overlap. | HUD text/panel behavior has a focused Godot test; its result is unconfirmed because the combined suite step failed in run 49749888156. No M6 screenshot was generated; rendered layout remains unreviewed. |

**M6 runtime evidence:** The exact-head run [49749888156](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49749888156) passed official import and smoke, then exited 4 in the combined ten-suite step without exposing the failing suite. No M6 suite pass is recorded; screenshot and APK stages were skipped. The next workflow run includes per-suite failure annotations and summary diagnostics.

The current representative authored ratings are 2.5 kW at 0.88 efficiency for Solar Panels, 2.0 kW at 0.86 efficiency for Wind Turbines, a 12 kWh Battery Bank (0.94 charge and 0.90 discharge efficiency; 2.0 kW charge and 1.5 kW discharge limits), and a 0.35 kW Smart Workbench. All are tunable prototype values.

The runtime ticks power at one-second intervals, caps per-frame simulation to five seconds, and marks the island dirty at ten-second intervals. These bounds do not imply offline-time simulation or gameplay completion.

## Validation and acceptance gates

| Gate | Evidence / required result | Current status |
|---|---|---|
| Static resource/config contracts | `PYTHONDONTWRITEBYTECODE=1 python3 tools/validate_project.py`; `PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s tests/python -p 'test_*.py' -v`. | **PASS — validator and 26 Python tests** on the current worktree. |
| GDScript structure | `gdformat --check scripts tests/godot`; `gdlint scripts tests/godot`. | **PASS — 64 GDScript files formatted; no lint findings.** These tools do not replace the engine. |
| Whitespace and Markdown links | `git diff --check`, trailing-whitespace scan across project text files, and relative Markdown-link check. | **PASS — 143 text files and 86 relative links checked**; no findings. |
| Official Godot runtime | Import with official Godot 4.8-stable; run the main-scene smoke and all ten suites in `.github/workflows/m5-validation.yml`, including `test_building_crafting.gd`, `test_energy_systems.gd`, `test_energy_dispatch.gd`, and `test_energy_management_panel.gd`. | **PARTIAL / FAILED** — run [49749888156](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49749888156) passed import and smoke, but the combined ten-suite step exited 4 without exposing the failing suite. Rerun with diagnostics and resolve failures. |
| Screenshot review | Inspect main-scene, Farm, animal-interaction, and `m6-energy-panel.png` outputs from a successful M6 workflow run before making visual/usability claims. | Pending; workflow stopped at the suite failure, so no current-head screenshots were generated or reviewed. |
| Android export | Official Godot Android debug APK export, signature/package/ABI verification through the workflow. | M5's APK passed; M6 export/verification was skipped after the suite failure. Physical-device and release AAB gates remain separate. |
| Data safety | Battery conservation and bounds; atomic workbench actions; malformed restore rejection without live-world mutation; legacy state compatibility. | Assertions are authored, but no per-suite runtime result is confirmed after the failed test step. |
| Product/device acceptance | Physical touch/safe-area usability, Mobile and Compatibility rendering, performance/thermal/battery profiling, complete reference catalogue, and release packaging. | Open; not claimed by headless or CI tests. |

M6 may be called implementation-complete only after the official workflow passes on the exact M6 commit, any generated screenshot is reviewed, and any defects are resolved. Device/release acceptance remains tracked separately; no parity row becomes Complete from code presence alone.

## Current limitations / follow-up

1. Static validation, all 26 Python tests, GDScript formatting/lint, whitespace scan across 143 text files, and 86 relative Markdown links have passed on the current worktree; rerun them if later source or documentation changes are made.
2. Diagnose the failed ten-suite step in run [49749888156](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49749888156) using the new per-suite workflow annotations/summary; fix validated defects, then rerun the full official workflow on the exact branch head.
3. Inspect all new screenshots before claiming the HUD or energy structures render correctly; if a capture fails, diagnose it rather than treating headless suite success as visual proof.
4. Fix only validated M6 defects; update the tracker/state docs with exact run and artifact evidence.
5. Keep physical Android and source-catalogue gaps explicit. Stop after M6; do not start M7.
