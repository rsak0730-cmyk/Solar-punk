# Milestone 6 — Renewable Energy and Powered Workbench

**Historical M6 record (2026-12-14):** The bounded M6 implementation and its requested CI acceptance gates were **validated** on branch `arena/426bb461-solar-punk`. Exact-head official run [49755459797](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49755459797) on `e73a10a92d088548487a887263d5abc3ac3e1477` passed project/static checks, official Godot 4.8 import, the 120-frame smoke, all ten Godot suites, rendered capture/review, Android debug APK export, and APK verification/upload. The APK artifact is 75,817,296 bytes. This is not source-complete Solarpunk parity or physical-device acceptance. The active branch has since advanced to M7 Automation & Fishing; this historical M6 result does not validate M7, whose separate bounded prototype gates are recorded in [`MILESTONE_7_AUTOMATION_AND_FISHING.md`](MILESTONE_7_AUTOMATION_AND_FISHING.md).

**Previous milestone evidence:** The M5 baseline's exact-head GitHub Actions run [49722818418](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49722818418) passed its seven Godot suites, rendered screenshot capture, Android debug APK export, and APK verification. Its three M5 screenshots were reviewed. This is historical M5 evidence, not the validation result for the M6 code.

## Scope

M6 adds an original, island-local renewable power loop to the existing construction, crafting, world-runtime, and SaveManager contracts:

- **Solar Panel:** data-driven generation affected by day/night, weather, island ambient sunlight, and local crop/shade sunlight.
- **Wind Turbine:** data-driven generation from deterministic island wind, with cut-in, rated output, and safety cut-out behavior.
- **Battery Bank:** bounded stored energy, charge/discharge power limits, and explicit charge/discharge efficiencies.
- **Wireless Power Relay:** a range-limited node that can extend the same wireless mesh across a gap.
- **Smart Workbench:** a real powered consumer/station. Missing power prevents its interactions and any power-required recipe transaction.
- **Conductive Coil:** a powered Smart Workbench recipe used by the Wireless Power Relay.
- **Island energy management:** deterministic day/weather state, network topology and dispatch, persisted battery/weather state, device feedback, a live HUD panel, and optional wireless-link visualization.

This is an original prototype catalogue, not a source-complete parity claim. Hydropower/cabled connectors, switches/sensors, logic circuits, nearby chest transfers/toggles, placement range previews, the full reference device/recipe catalogue, and source-verified output curves remain out of scope or reference-pending. The M6 implementation does **not** claim the complete 1.4 Smart Workbench workflow: power dependency and station availability are integrated; enabled-chest/range behavior is still open.

## Implementation notes

| Area | Current implementation | Validation boundary |
|---|---|---|
| Data and identity | Stable building/recipe IDs, role-specific `BuildingDefinition` fields, positive/bounded ratings and efficiencies, registered renewable definitions, conductive-coil item/recipe. Catalogue grows from four to nine buildings. | Static resource checks and official Godot 4.8 import pass in run [49755459797](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49755459797); all ten suites pass. |
| Environment | `RenewableEnvironment` uses the island seed; 600-second in-game days, 90-second weather periods, clear/cloudy/rain/storm states, and deterministic weather/wind. Solar weather multipliers are 1.00/0.68/0.42/0.20. | Determinism, midday/night, weather response, and seeded cut-out gust assertions pass in the official M6 suite run. |
| Generation | Solar output combines rated output, efficiency, daylight, ambient sunlight, local shade and weather. Wind uses cut-in/rated/cut-out speeds of 2.5/10/22 m/s and a bounded cubic ramp to rated output. | Output and state-transition assertions pass. This is project behavior, not a sourced reconstruction of exact reference curves. |
| Networks and dispatch | Island-local nodes connect by distance using the shorter endpoint range. Stable-ID ordering makes consumer dispatch deterministic. Only fully served loads are marked powered. Dispatch plans battery allocations before mutation so an under-supplied load cannot partially drain storage. | Direct and relay-bridged links, disconnection/recovery, unavailable consumers, battery rate limits, one-/multi-consumer allocation, and energy accounting pass the official suites. |
| Storage | Battery state is bounded by capacity; charging is capped by surplus, input rate, and free capacity; discharging is capped by output rate, stored energy, and conversion efficiency. | Charge/discharge limits and losses, exact capacity, and no-partial-withdrawal assertions pass. |
| Workbench integration | The powered Smart Workbench reports its operating state; station checks occur at recipe selection and confirmation. Power loss between those points prevents item consumption. | Unpowered rejection, confirmation-time power loss, atomic inventory preservation, and powered Conductive Coil crafting pass in the official building/crafting and energy suites. |
| Persistence | `IslandScene` owns `IslandEnergyRuntime`; its snapshot adds an `energy` payload with environment clock/weather and stable-ID battery records. Preflight validates schema, battery membership, uniqueness, numeric bounds, and capacity before restore. Older island snapshots without energy receive safe defaults. SaveManager envelope and existing gameplay snapshot schema remain unchanged. | SaveManager round-trip, malformed-capacity non-mutation, and legacy M2–M5 restore assertions pass in the official suite run. |
| Player feedback | Foundation HUD exposes energy totals, network count/status, time/weather/sunlight/wind, per-device state, and a toggle for visible wireless edges. Energy and Farm panels close one another rather than overlap. | HUD text/UI tests pass. The rendered M6 panel is reviewed; its visualization toggle is fully visible after the panel's summary/device minimum heights were reduced. |

**M6 runtime evidence:** Exact-head run [49755459797](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49755459797) passed the pinned official Godot 4.8 import, 120-frame main-scene smoke, and all ten regression suites. The same run captured the main scene, Farm panel, animal interaction, and M6 energy panel; all four 1280×720 images are tracked in [`qa/screenshots/`](qa/screenshots/) and were reviewed. The energy screenshot confirms visible generation, consumption, battery storage, network/weather and device states, with the network-visualization control fully in view. The exact-head run also exported, verified, and uploaded the Android debug APK. Earlier diagnostic suites exposed two undeclared `_battery_energy` snapshot references; commit `e7499f4` corrected them to `_battery_energy_kwh`. Screenshot review then identified a partly clipped visualization control; commit `2a8f0eb` tightened label minimum heights. Two intermediate Gradle dependency-resolution failures were superseded by the successful exact-head retry.

The current representative authored ratings are 2.5 kW at 0.88 efficiency for Solar Panels, 2.0 kW at 0.86 efficiency for Wind Turbines, a 12 kWh Battery Bank (0.94 charge and 0.90 discharge efficiency; 2.0 kW charge and 1.5 kW discharge limits), and a 0.35 kW Smart Workbench. All are tunable prototype values.

The runtime ticks power at one-second intervals, caps per-frame simulation to five seconds, and marks the island dirty at ten-second intervals. These bounds do not imply offline-time simulation or gameplay completion.

## Validation and acceptance gates

| Gate | Evidence / required result | Current status |
|---|---|---|
| Static resource/config contracts | `PYTHONDONTWRITEBYTECODE=1 python3 tools/validate_project.py`; `PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s tests/python -p 'test_*.py' -v`. | **PASS —** project validator and all 26 Python tests. |
| GDScript structure | `gdformat --check scripts tests/godot`; `gdlint scripts tests/godot`. | **PASS —** 64 GDScript files formatted; no lint findings. |
| Whitespace and Markdown links | `git diff --check`, trailing-whitespace scan, and relative Markdown-link check. | **PASS —** no findings in the checked worktree. |
| Official Godot runtime | Import with official Godot 4.8-stable; run the main-scene smoke and all ten suites in `.github/workflows/m5-validation.yml`, including `test_building_crafting.gd`, `test_energy_systems.gd`, `test_energy_dispatch.gd`, and `test_energy_management_panel.gd`. | **PASS —** exact-head run [49755459797](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49755459797), including import, smoke, and all ten suites. |
| Screenshot review | Inspect main-scene, Farm, animal-interaction, and `m6-energy-panel.png` outputs from a successful M6 workflow run. | **PASS — REVIEWED.** All four captures are tracked in [`qa/screenshots/`](qa/screenshots/); the M6 power panel and its full visualization control are visible. |
| Android export | Official Godot Android debug APK export, signature/package/ABI verification through the workflow. | **PASS —** run [49755459797](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49755459797) verified and uploaded the 75,817,296-byte debug APK artifact. Physical-device and release AAB gates remain separate. |
| Data safety | Battery conservation and bounds; atomic workbench actions; malformed restore rejection without live-world mutation; legacy state compatibility. | **PASS —** authored M6 assertions passed in the official Godot suites; offline simulation and device suspend/resume remain untested. |
| Product/device acceptance | Physical touch/safe-area usability, Mobile and Compatibility rendering, performance/thermal/battery profiling, complete reference catalogue, and release packaging. | **Open; not claimed by the headless/CI gates.** |

The requested bounded M6 runtime, screenshot-review, and APK gates passed for the historical M6 head. Keep the remaining source/device requirements explicit; a passing prototype milestone does not make broader feature-parity rows Complete. The M6 stop boundary applied to that milestone handoff only; the bounded M7 prototype has since passed its own CI gates on a separate implementation head, with scope and residual gaps recorded in [`MILESTONE_7_AUTOMATION_AND_FISHING.md`](MILESTONE_7_AUTOMATION_AND_FISHING.md).

## Current limitations / follow-up

1. No local Godot executable is available; the official pinned workflow provides current engine/runtime evidence.
2. Hydropower, cabled connectors, logic controls, enabled nearby-chest transfers/toggles, Smart Workbench range/placement previews, offline simulation, and source-complete device/output catalogues remain outside this validated slice or reference-pending.
3. Physical Android install/touch/safe-area behavior, Compatibility-renderer builds/devices, release AAB/signing, and performance/thermal/battery profiling remain separate release gates.
4. Any future changes to M6 code must rerun the pinned official workflow; update M6 evidence against the exact tested head. The active M7 implementation and its separate validation status are documented in [`MILESTONE_7_AUTOMATION_AND_FISHING.md`](MILESTONE_7_AUTOMATION_AND_FISHING.md).
