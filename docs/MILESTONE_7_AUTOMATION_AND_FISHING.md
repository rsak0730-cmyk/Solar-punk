# M7 — Automation and Fishing Devices

**Status:** The bounded M7 prototype and responsive Automation-panel refinement passed the official CI/runtime/build gates. The latest code head `6d359e09ec49829b1a6d83e8c8f2ad20554fa04c` passed run [49804602176](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49804602176): static checks, official Godot 4.8 import, 120-frame smoke, all eleven suites, desktop/compact layout assertions and captures, Android debug APK export, and APK verification. Refreshed screenshots were published in screenshot-only commit `f736f95747a74806e7ee97ecc2f330e4d9630550`. The desktop panel scrolls internally; the compact capture keeps 16px-effective text and the route inputs/task actions visible without panel clipping or overlap. Human visual sign-off on these two captures was approved by the user on 2026-12-16. This is not source-complete parity or physical-device acceptance. See the evidence section below for the earlier suite and transient Gradle resolution failures.

**Baseline:** M6 commit `d4aa8ebc54c3ec87f4b632980a8691f1339502cf` on `arena/426bb461-solar-punk`.

**Roadmap scope:** Phase 8 — AUT-01, AUT-02 and FSH-01. Phase 8 remains authoritative. M8/Phase 9 is out of scope.

## Scope and evidence boundary

Phase 8 requires functional, persistent automation that moves real resources or changes real crop state. This slice extends finite resource nodes, the M5 farm/cistern, M6 energy consumers, stable placed-structure IDs, inventory transactions and the existing island snapshot path. It does not add a decorative-only drone, unlimited item source, free crop water, or a machine that reports success while unpowered.

The current-reference register confirms transport drones and broad automation, location-dependent fishing loot, and the Fishing Drone name. Exact 1.4 drone tasks/ranges/capacities, fishing locations/loot tables, and current farm-device rules are not published. **All new SolarWorld fishing locations, loot rows, item and building IDs, visuals, task cadence, ranges, capacities and sprinkler rules are provisional original prototype content, not parity claims.** Existing M5 manual watering remains intact. The optional powered sprinkler is an original implementation of broad automated watering, not a claim about a source-specific sprinkler or farmbot.

## Implemented prototype

1. **Data and construction**
   - Adds validated fishing-location resources, four provisional aquatic/resource items, two drone definitions, a 24-slot Resource Depot, and a powered Automated Sprinkler.
   - Extends the existing building catalogue, placement validator, energy roles and construction interactions; no parallel placement or power system was introduced.
   - Makes aquatic items available to player inventory and to bounded drone/depot inventories.
2. **Finite, observable fishing**
   - Authors two visible fishing pools with different deterministic weighted tables, finite stock and timed replenishment.
   - Manual interaction and the Fishing Drone share the same catch contract. Filter mismatch, a full inventory, or insufficient drone capacity does not consume stock or advance the catch ordinal.
   - The Fishing Drone collects one location-specific catch into real cargo and then transfers it to an installed depot.
3. **Persistent transport and scheduling**
   - Adds one configurable job per placed drone: compatible finite source, Resource Depot destination, optional item filter, priority, interval, enabled/paused state, phase, progress, status and bounded cargo.
   - Transport drones extract only from existing `HarvestableResourceNode` state. Fishing drones use a `FishingSpot`. Job order is stable by priority then structure ID, and routes require both endpoint ranges and network power.
   - Real source stock and cargo move through inventory transactions. Pause, power loss, range failure, source/filter failure and destination capacity preserve the appropriate progress, source stock and cargo. Drone visuals move between endpoints and retain their in-flight position while paused or without power.
   - A powered sprinkler waters at most one nearest eligible crop per interval, requires one finite cistern unit, and uses stable plot-ID tie-breaking for equal-distance candidates. It does not water an empty, wet, or out-of-range plot.
   - A depot with contents or referenced routes, and a drone with cargo or a configured job, fail structure-removal preflight.
4. **Save and restore**
   - Serializes versioned island `fishing` and `automation` payloads. M1–M6 snapshots without those payloads receive safe defaults when they contain no M7 structures.
   - Preflights stable IDs, owners, item definitions, depot/cargo inventories, routes, task phases, intervals, priorities, positions, sprinkler state and capacities before mutation.
   - Saves during either outbound or inbound travel retain task state and cargo; restoring an inbound flight can deliver the saved cargo once. Invalid automation data is rejected before live resources or depot contents mutate.
   - Simulation remains active-island-only. No offline advancement while the app is suspended or an island is unloaded has been added.
5. **Management UI**
   - Adds a scrollable Automation & Fishing panel with device routes, source filters, scheduling/priority, start/pause/clear actions, live power/travel/cargo/storage status, sprinkler control and nearby depot transfers.
   - Unsaved route/schedule drafts are retained per device during state refresh and device selection. The panel is wired to F8 (`automation_panel`) and can be opened from the HUD's Auto button.

## Validation coverage added

`tests/godot/test_automation_fishing.gd` (with the route-draft UI helper in `tests/godot/automation_panel_draft_test.gd`) is integrated into the official Godot suite loop. It covers:

- original prototype catalogue loading, distinct location tables, deterministic loot selection, manual fishing, filter/full-inventory rejection, replenishment, and fishing state restore;
- compatibility with an M6-style island snapshot that has no M7 keys;
- transport filter/range rejection, powered route setup, no-power progress/visual hold, finite source extraction, bounded cargo, pause/resume, outbound and inbound snapshot restore, exactly-once delivery, partial/full depot capacity, removal preflight, and clear-task visual reset;
- Fishing Drone filter mismatch without stock/cargo loss followed by unfiltered delivery;
- sprinkler nearest-plot selection, finite cistern use, out-of-range behavior, no-power behavior, and empty-cistern behavior;
- per-device unsaved route-draft retention; and malformed-restore preflight atomicity.

`tests/godot/capture_m7_automation_panel.gd` creates a live, powered route and captures the Automation panel at 1280×720 and 640×480. The refreshed PNGs from run [49804602176](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49804602176) are tracked in [`qa/screenshots/`](qa/screenshots/). Layout assertions verify 16px-effective body text at both sizes, automatic vertical scrolling, visible compact route inputs/task controls, and no panel bounds or Foundation-HUD overlap. The desktop panel scrolls internally; the compact panel uses a wider full-height column with readable text. The user approved these two captures on 2026-12-16; this scoped rendered-layout sign-off does not establish touch, safe-area, accessibility, or target-device acceptance.

## Official M7 evidence and remaining boundaries

- **Initial diagnostic run:** [49788756786](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49788756786) on `7ea33a1c226322c69ad7d3fefc5724f35737acc5` passed official Godot 4.8 import and the 120-frame smoke, then exposed three suite failures: a non-constant M7 `PackedStringArray` initializer, stale nine-building expectations in M4/M6 tests, and an invalid `TorusMesh.radial_segments` assignment. The fixes were committed in implementation head `546232b81bd2d5d7296be07d7645eefb4e1b86ac`.
- **Transient Android dependency failure:** post-fix run [49795182520](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49795182520) on that exact implementation head passed static checks, import, smoke, all eleven suites, and captures, but Gradle could not resolve `org.jetbrains.kotlin.android` version `2.1.21` during APK export.
- **Passing exact-head retry:** run [49795912002](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49795912002) on the same code SHA passed every workflow step: project/Python/format/lint checks, official import, 120-frame smoke, all eleven Godot suites, screenshots, APK export, verification, and upload. The Android verifier checked archive integrity, signature, package ID `com.solarworld.game`, and `arm64-v8a` libraries. The uploaded debug APK artifact is 16996494266 (76,444,904 bytes). The exact-head retry resolved the dependency issue without a code change.
- **Rendered evidence:** run [49804602176](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49804602176) captured the refreshed desktop and compact M7 panels plus the main/M5/M6 views. The six PNGs are tracked in `docs/qa/screenshots/`; the workflow published them in screenshot-only commit `f736f95747a74806e7ee97ecc2f330e4d9630550`. Layout regression assertions passed at 1280×720 and 640×480; the compact image shows 16px-effective body text with route inputs and task actions visible, while desktop remains internally scrollable. The user approved these captures on 2026-12-16. This does not establish physical-device ergonomics or touch behavior.
- **Local checks:** `python tools/validate_project.py`, all 27 Python tests, `gdformat --check scripts tests/godot`, `gdlint scripts tests/godot`, and `git diff --check` passed. No local Godot executable is available; official CI supplied the engine/export evidence.

The bounded M7 prototype's automated CI/runtime, capture-generation and debug-APK gates are passed; the user approved the two M7 captures on 2026-12-16, completing the requested visual-review gate for these layouts. Physical Android/touch/safe-area/performance, Compatibility renderer, release AAB/signing, offline simulation, complete source catalogues, and broader Phase 8/parity acceptance remain open. Keep all new M7 content and behavior provisional SolarWorld prototype work; do not mark a roadmap phase or parity row Complete from this scoped result.

## Non-goals

No M8 airship/world-travel work; no multiplayer; no assumed current-source recipe/device/loot catalogue; no M6 hydropower/cable/logic expansion; no offline-time policy; no decorative-only UI or simulation; no claim that Phase 8, M1–M7, or any parity row is fully accepted merely because static checks or CI pass.
