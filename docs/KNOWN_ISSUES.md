# Known Issues and Validation Boundaries

Last reconciled: **2026-12-14**. Current M6 CI results supersede the earlier suite and export failures; keep physical-device and source-parity gaps explicit.

## M6 runtime and current-head validation

- The exact-head official run [49755459797](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49755459797) on `e73a10a92d088548487a887263d5abc3ac3e1477` passed project/static checks, official Godot 4.8 import, the 120-frame smoke, all ten suites, rendered captures, Android debug APK export, APK verification, and artifact upload. The requested bounded M6 CI gate is passed.
- Earlier suite diagnostics found two undeclared `_battery_energy` references in the battery snapshot path; commit `e7499f4` corrected them to `_battery_energy_kwh`. Screenshot review found the network-visualization control partly below the fold; commit `2a8f0eb` reduced the summary/device label minimum heights, and the updated M6 capture shows the control fully.
- No local `godot`/`godot4` executable is available. Official CI provides the current Godot evidence. Static checks are not a substitute for this engine/runtime evidence.

## Android and rendered/device acceptance

- M6's verified debug APK was uploaded by run 49755459797 as a 75,817,296-byte artifact. Two intermediate runs failed while Gradle resolved external Maven/plugin dependencies; the exact-head retry passed export and structure/signature/package ID/ABI verification. No unresolved APK-build failure remains for the validated head.
- Four 1280×720 screenshots are captured, tracked in `docs/qa/screenshots/`, and reviewed: main scene, Farm panel, animal interaction, and M6 energy panel. The latter shows live generation, consumption, storage, network/environment, device status, and the visualization control. This is screenshot review, not device ergonomics or performance acceptance.
- No physical Android device, Compatibility-renderer/device matrix, release AAB/signing, physical touch/safe-area review, or device frame-time/memory/thermal/battery profiling is evidenced. These remain separate release gates.

## M6 implementation limits (not parity-complete)

- The validated M6 slice provides original Solar Panel, Wind Turbine, Battery Bank, Wireless Power Relay and Smart Workbench definitions; a Conductive Coil recipe; deterministic island weather/time; local wireless topology; bounded battery dispatch/persistence; and energy HUD/network visualization.
- Official Godot assertions passed for deterministic weather, solar/wind transitions, battery bounds/rates/efficiencies, one- and multi-consumer allocation, no partial discharge for an unserved load, relay bridging/recovery, malformed-save preflight, legacy defaults, Smart Workbench transaction-time power, and HUD state.
- Hydropower, cabled connectors, logic switches/sensors, enabled-chest transfers/toggles, Smart Workbench range/placement previews, offline simulation, complete source catalogues/output curves, and physical-device acceptance are not included or verified. Exact public-source content remains pending.

## M4–M5 and wider project scope

- M4 construction remains a four-piece original prototype with free/grid placement and validation, not the source-complete building catalogue. Structural support, connector/tag snapping, water placement, durability/repair and complete source semantics remain open.
- M5 remains a two-crop/one-species prototype with farm utilities/storage and a Farm panel. Its exact-head official workflow passed seven Godot suites and screenshot/APK capture; source-complete catalogues, weather/offline crop simulation, automated irrigation, player survival, physical touch and full device acceptance remain open.
- One authored home island is implemented. Procedural exploration, terrain-edit deltas, a multi-island archive/travel graph and streaming are not present.
- Character, environment, building and HUD visuals have received scoped CI screenshot review only; broad visual, mobile-ergonomics and target-device review remain open.
- No multiplayer, drones, airship travel, source-complete parity release or parity row marked Complete is included. Do not start M7.

## Persistence boundaries

- M4 structures and M5 farm state share the schema-3 gameplay snapshot and version-1 SaveManager envelope. M6 energy uses schema 1 under the island runtime's `energy` key without changing those envelopes.
- M6 preflight validates environment values, battery membership, duplicate records, numeric bounds and storage capacity before mutation; missing energy fields use safe defaults for older saves. The M6 official Godot suites passed these assertions.
- General schema migrations, offline simulation, multi-island archives, app pause/crash fault injection and Android storage/suspend behavior remain open.

See [`MILESTONE_6_RENEWABLE_ENERGY.md`](MILESTONE_6_RENEWABLE_ENERGY.md), [`MILESTONE_5.md`](MILESTONE_5.md), [`BUILD_ENVIRONMENT.md`](BUILD_ENVIRONMENT.md), and [`FEATURE_PARITY_TRACKER.md`](FEATURE_PARITY_TRACKER.md) for evidence and scope.
