# Known Issues and Validation Boundaries

Last reconciled: **2026-12-16**. The bounded M7 automation/fishing prototype and responsive Automation-panel refinement passed the official Godot CI and debug-APK gates in run [49804602176](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49804602176) on code SHA `6d359e09ec49829b1a6d83e8c8f2ad20554fa04c`. Refreshed M7 screenshots are captured and published; the user approved both captures on 2026-12-16. Broader device and source-parity gates remain open. Physical-device, renderer/release and source-parity gaps remain explicit.

## M7 runtime and scoped CI validation (CI and capture sign-off passed; broader gates remain open)

- Historical M6 exact-head official run [49755459797](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49755459797) on `e73a10a92d088548487a887263d5abc3ac3e1477` passed project/static checks, official Godot 4.8 import, the 120-frame smoke, all ten suites, rendered captures, Android debug APK export, APK verification, and artifact upload. It validates only the historical M6 head, not M7.
- Local M7 validation currently passes the project validator, all 27 Python tests, GDScript format/lint across 78 files, workflow YAML parsing, and `git diff --check`. No local `godot`/`godot4` executable is available; an earlier 4.8 download attempt failed at GitHub's redirected asset host.
- First official M7 run [49788756786](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49788756786) on `7ea33a1` passed import and the 120-frame smoke but failed the suite step on a non-constant `PackedStringArray` test initializer, stale nine-building expectations, and an invalid `TorusMesh.radial_segments` assignment. These were fixed on implementation SHA `546232b`. The first post-fix run [49795182520](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49795182520) passed tests/captures but hit a Gradle Kotlin-plugin resolution error during APK export; exact-head retry [49795912002](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49795912002) passed all steps without a code change.
- Earlier suite diagnostics found two undeclared `_battery_energy` references in the battery snapshot path; commit `e7499f4` corrected them to `_battery_energy_kwh`. Screenshot review found the network-visualization control partly below the fold; commit `2a8f0eb` reduced the summary/device label minimum heights, and the updated M6 capture shows the control fully.
- No local `godot`/`godot4` executable is available. Official CI provides the current Godot evidence. Static checks are not a substitute for this engine/runtime evidence.

## Android and rendered/device acceptance

- M6's historical verified debug APK was uploaded by run 49755459797 as a 75,817,296-byte artifact. M7 run [49795912002](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49795912002) uploaded artifact 16996494266 (76,444,904 bytes); the workflow verified archive integrity, signing, package ID `com.solarworld.game`, and `arm64-v8a` libraries. The earlier M7 Gradle plugin-resolution failure was transient; its exact-head retry passed.
- Six screenshots are tracked in `docs/qa/screenshots/`: the main scene, M5 Farm/animal views, M6 energy panel, and refreshed M7 Automation desktop (1280×720) and compact (640×480) panels. Run 49804602176 verifies 16px-effective body text, initially visible compact route controls/task actions, automatic desktop scrolling, and no panel bounds or Foundation-HUD overlap. The user approved these captures on 2026-12-16; they do not establish touch ergonomics, safe-area behavior or device performance.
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
- M7 adds provisional finite-source transport and Fishing Drones, Resource Depots, authored fishing spots, a powered cistern sprinkler, and a HUD/F8 Automation panel. Their bounded runtime behavior, save/test paths, refreshed responsive captures and debug APK passed official CI on code head `6d359e0` (run [49804602176](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49804602176)). The user approved both updated M7 layouts on 2026-12-16. This does not validate source-complete catalogues or parity, physical devices, multiplayer, airship travel or release packaging; M8/Phase 9 remains out of scope.

## Persistence boundaries

- M4 structures and M5 farm state share the schema-3 gameplay snapshot and version-1 SaveManager envelope. M6 energy uses schema 1 under the island runtime's `energy` key without changing those envelopes.
- M6 preflight validates environment values, battery membership, duplicate records, numeric bounds and storage capacity before mutation; missing energy fields use safe defaults for older saves. The M6 official Godot suites passed these assertions.
- General schema migrations, offline simulation, multi-island archives, app pause/crash fault injection and Android storage/suspend behavior remain open.

See [`MILESTONE_6_RENEWABLE_ENERGY.md`](MILESTONE_6_RENEWABLE_ENERGY.md), [`MILESTONE_5.md`](MILESTONE_5.md), [`BUILD_ENVIRONMENT.md`](BUILD_ENVIRONMENT.md), and [`FEATURE_PARITY_TRACKER.md`](FEATURE_PARITY_TRACKER.md) for evidence and scope.
