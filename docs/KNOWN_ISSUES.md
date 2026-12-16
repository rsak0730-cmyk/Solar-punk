# Known Issues and Validation Blockers

Last reconciled: **2026-12-14**. Separate historical M5 evidence from current M6 validation; close an item only against exact-current-head evidence.

## M6 runtime and current-head validation

- **Current blocker:** no local `godot`/`godot4` executable is available. M6 source has not yet been imported, smoke-tested, or run through the Godot suites on this branch. Use the pinned official Godot 4.8 workflow; M5's earlier CI result does not validate M6.
- The M6 workflow now includes three additional energy suites (`energy_systems`, `energy_dispatch`, and `energy_management_panel`), live energy screenshot capture, and the Android debug APK export/verification path. Current-head workflow execution and M6 screenshot review are pending.
- Current worktree checks passed: project validator, all 26 Python tests, GDScript formatter/linter, `git diff --check`, trailing-whitespace scan across 143 text files and 86 relative Markdown links. Rerun after later edits; these checks are not Godot parser/runtime or visual evidence.

## Android and rendered/device acceptance

- The M5 exact-head official workflow run 49722818418 passed Android debug APK export and verification (artifact 16965111194; 75,477,965 bytes). Re-export/verify on the M6 head.
- No physical Android device, emulator, full Mobile/Compatibility matrix, release AAB/signing, physical touch/safe-area review, or device frame-time/memory/thermal/battery profiling is evidenced. These remain separate release gates.
- M5 main-scene, Farm-panel and Mossback-interaction screenshots were captured at 1280×720 and reviewed. M6's energy-panel screenshot has not yet been generated or reviewed; do not claim its rendered layout works until that review is complete.

## M6 implementation limits (not yet accepted)

- M6 currently provides original Solar Panel, Wind Turbine, Battery Bank, Wireless Power Relay and Smart Workbench definitions, a Conductive Coil recipe, deterministic island weather/time, local wireless topology, battery dispatch/persistence, and energy HUD/network visualization. This is an implementation description, not a claim that runtime tests passed.
- Current test assertions target deterministic weather, solar/wind state transitions, battery bounds/rates/efficiencies, one- and multi-consumer allocation, no partial discharge for an unserved load, relay bridging and recovery, malformed-save preflight, legacy defaults, Smart Workbench transaction-time power, HUD text and visualization.
- Hydropower, cabled connectors, logic switches/sensors, enabled-chest transfers/toggles, Smart Workbench range/placement previews, offline simulation, full source catalogues and physical-device acceptance are not implemented or verified. Exact public-source content/output curves remain pending.

## M4–M5 and wider project scope

- M4 construction is a four-piece original prototype with free/grid placement and validation, not the source-complete build catalogue. Structural support, connector/tag snapping, water placement, durability/repair and complete source semantics remain open.
- M5 is a two-crop/one-species prototype with farm utilities/storage and a Farm panel. The exact-head M5 official workflow passed seven Godot suites and screenshot/APK capture; source-complete catalogues, weather/offline crop simulation, automated irrigation, player survival, physical touch and full device acceptance remain open.
- One authored home island is implemented. Procedural exploration, terrain-edit deltas, a multi-island archive/travel graph and streaming are not present.
- Character, environment, building and HUD visual presentation has not received broad rendered/device review. M5 screenshot review covers only the three named M5 captures; it does not establish full visual quality or mobile ergonomics.
- No multiplayer, drones, airship travel, source-complete parity release or parity row marked Complete is included in current acceptance. Do not start M7.

## Persistence boundaries

- M4 structures and M5 farm state share the schema-3 gameplay snapshot and version-1 SaveManager envelope. M6 energy adds schema-1 environment and battery data under the island runtime's `energy` key without changing those envelopes.
- M6 preflight is intended to validate environment values, battery membership, duplicate records, numeric bounds and storage capacity before mutation; missing energy fields use safe defaults for older saves. These new paths require the current official Godot suite before being treated as verified.
- General schema migrations, offline simulation, multi-island archives, app pause/crash fault injection and Android storage/suspend behavior remain open.

See [`MILESTONE_6_RENEWABLE_ENERGY.md`](MILESTONE_6_RENEWABLE_ENERGY.md), [`MILESTONE_5.md`](MILESTONE_5.md), [`BUILD_ENVIRONMENT.md`](BUILD_ENVIRONMENT.md), and [`FEATURE_PARITY_TRACKER.md`](FEATURE_PARITY_TRACKER.md) for evidence and scope.
