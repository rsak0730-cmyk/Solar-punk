# M7 — Automation and Fishing Devices

**Status:** Prototype implementation and integration are in place. Local static validation is passing; Godot runtime, rendered capture review, Android export, and exact-head official CI are still pending.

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

`tests/godot/capture_m7_automation_panel.gd` creates a live, powered route and captures the Automation panel at 1280×720 and 640×480. The official workflow stores both PNGs as an artifact when rendered screenshot capture is available. Captures still require human visual review; screenshot generation alone is not visual acceptance.

## Current evidence and remaining gates

**Passed locally:** `python tools/validate_project.py`, all 27 Python tests, `gdformat --check scripts tests/godot`, `gdlint scripts tests/godot`, and `git diff --check`.

**Not yet evidenced:** Godot 4.8 editor import, main-scene smoke, execution of the eleven Godot suites (including the new suite), rendered M7 screenshots and review, Android debug APK export/verification, or exact-head GitHub Actions. No local Godot executable is available; an earlier direct 4.8 download attempt failed at GitHub's redirected asset host. The historical M6 workflow result does not validate M7.

Before calling this bounded M7 prototype CI-validated, run the updated official workflow on the exact M7 head, resolve any parse/runtime/test/export failures, and review both M7 screenshots. Keep physical Android/device, Compatibility renderer, release AAB/signing, offline simulation, the full source catalogue, and broader Phase 8/parity acceptance explicitly open.

## Non-goals

No M8 airship/world-travel work; no multiplayer; no assumed current-source recipe/device/loot catalogue; no M6 hydropower/cable/logic expansion; no offline-time policy; no decorative-only UI or simulation; no claim that Phase 8, M1–M7, or any parity row is fully accepted merely because static checks or CI pass.
