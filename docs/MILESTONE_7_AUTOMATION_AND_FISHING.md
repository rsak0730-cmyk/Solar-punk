# M7 — Automation and Fishing Devices

**Historical code checkpoint:** The bounded M7 prototype and follow-up UI usability work passed official CI on test-strengthening SHA `21b175545cfda38c9dd817f48dba47e74e9fe61c` in run [49821772371](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49821772371). More recent full M5 CI run [50069621522](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/50069621522) on `929de2c` passed all eleven suites and package checks but failed x86_64 emulator camera activation; it is not ARM64 app evidence. The staged ARM64 run [50069656348](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/50069656348) diagnosed that QEMU2 rejects an ARM64 guest on x86_64. The workflow now targets a native ARM64 macOS host; its actual GitHub validation is pending. No ARM64 guest/app acceptance, physical-device acceptance, or source-complete parity is established.

**Baseline:** M6 commit `d4aa8ebc54c3ec87f4b632980a8691f1339502cf` on `arena/426bb461-solar-punk`.

**Roadmap scope:** Phase 8 — AUT-01, AUT-02 and FSH-01. Phase 8 remains authoritative. M8/Phase 9 is out of scope.

## Scope and evidence boundary

Phase 8 requires functional, persistent automation that moves real resources or changes real crop state. This slice extends finite resource nodes, the M5 farm/cistern, M6 energy consumers, stable placed-structure IDs, inventory transactions and the existing island snapshot path. It does not add a decorative-only drone, unlimited item source, free crop water, or a machine that reports success while unpowered.

The current-reference register confirms transport drones and broad automation, location-dependent fishing loot, and the Fishing Drone name. Exact 1.4 drone tasks/ranges/capacities, fishing locations/loot tables, and current farm-device rules are not published. **All new SolarWorld fishing locations, loot rows, item and building IDs, visuals, task cadence, ranges, capacities and sprinkler rules are provisional original prototype content, not parity claims.** Existing M5 manual watering remains intact. The optional powered sprinkler is an original implementation of broad automated watering, not a claim about a source-specific sprinkler or farmbot.

## M7 source-requirement and feature-parity audit

| Tracker row | Public-source support in the 1.4 snapshot | M7 implementation mapping | Audit result / boundary |
|---|---|---|---|
| **AUT-01 — Transport drones** | R1 names transport drones gathering resources; R2 confirms automation broadly. Neither publishes current task types, routes, ranges, capacities, power rules, or storage semantics. R6's faster-drone detail is beta-only. | Finite `HarvestableResourceNode` sources, powered route endpoints, item filters, bounded cargo, Resource Depot destinations, inventory transactions, persistent task/flight state and UI status. | Covers the high-level documented capability with a testable original design. Task rules, numbers and depots are **not source-parity claims**; retain as provisional until confirmed against current 1.4 evidence. |
| **AUT-02 — Automated tasks and watering** | R2 supports automated resource gathering and plant watering at a high level. R5's farmbot/sprinkler details are campaign-era; R7's sensors/switches are pre-release/WIP; neither proves current 1.4 rules. | One persistent job per drone with source/destination/filter/interval/priority/pause state; an original powered sprinkler spends finite cistern water on one nearest eligible plot. | Schedules, priorities, filters, ranges, task cadence and sprinkler selection rules are original SolarWorld behavior. Offline advancement is not implemented. Do not present these details as reference requirements. |
| **FSH-01 — Fishing and aquatic collection** | R4's 1.3 notes confirm location-dependent fishing loot, increased Starter Island cotton odds, and the “Fishing Drone” name. R8's water-collection drone is alpha-era only. The sources do not publish the current 1.4 location or loot tables, exact Fishing Drone behavior, or collection limits. | Two original location tables, finite stock/replenishment, deterministic catches, manual interaction, persistent ordinal/stock, and a powered Fishing Drone-to-Depot path. | Demonstrates the documented broad capability and location variance, but every authored location/item/loot row and device rule remains provisional. Full current-source catalogue parity is **not established**. |

The source register and row-by-row audit in [`FEATURE_PARITY_TRACKER.md`](FEATURE_PARITY_TRACKER.md) remain authoritative. The bounded gameplay implementation is testable; AUT-01, AUT-02 and FSH-01 remain in progress/reference-detail-pending. No M7 prototype test pass marks a parity row Complete.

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
   - Transport drones extract only from existing `HarvestableResourceNode` state. Fishing drones use a `FishingSpot`. Jobs run by ascending numeric priority, then ascending stable structure ID; routes require both endpoint ranges and network power.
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

## Follow-up device ergonomics and accessibility checks

The follow-up UI work on code head `ba559ac9ecc52dcdd1238e582ac4539aecaafeec` adds platform-sensitive 48-unit automation-panel controls, a larger Auto launcher, touch-control font scaling and safer USE/SPRINT/BUILD placement. It also closes competing right-side HUD panels when Automation opens, preventing overlap and stale Farm/Power labels. Keyboard/gamepad focus is enabled for touch actions and Automation controls; opening Automation focuses Close, Escape closes it, and focus returns to Auto unless another HUD panel is active. Test-only head `21b1755` tightened the focus assertions to require `FOCUS_ALL` for all interactive panel/touch controls; that exact-head workflow passed in run 49821772371.

Accessible names and descriptions now cover the Automation panel, selectors, schedule fields and actions; selectors expose programmatic label relationships; the device-status label is a polite live region and is reachable through accessibility focus. Mobile joystick/look controls have screen-reader labels and accessibility focus. A Godot contract test checks those properties, label links, the live-region mode, the current status wording and a 4.5:1 estimate for the panel title against a worst-case translucent backing.

The M7 gameplay suite synthesizes six viewport layouts (480×320, 640×360 with larger cutout margins, 640×480, 800×480, 1280×720 and 1920×1080) and checks minimum 48-unit action targets, safe-area bounds and pairwise non-overlap with the joystick. The rendered compact capture additionally checks actual panel hit-target bounds and the Auto launcher. These are deterministic geometry/property checks, not measurements on physical Android devices. They do not establish TalkBack/VoiceOver announcement quality, physical-density touch dimensions, device safe-area reporting, battery/performance behavior, or WCAG conformance. No adjustable joystick sensitivity/placement UI was added. The previously approved desktop/compact images were not re-reviewed; CI capture artifacts are regression evidence only.

## Official M7 evidence and remaining boundaries

- **Follow-up exact-head runs:** UI code head `ba559ac9ecc52dcdd1238e582ac4539aecaafeec` passed in run [49819557368](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49819557368). Test-strengthening head `21b175545cfda38c9dd817f48dba47e74e9fe61c` passed in run [49821772371](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49821772371): project/Python/format/lint checks, official Godot 4.8 import and 120-frame smoke, all eleven suites, M5/M6/M7 capture/layout checks, Android debug APK export, verification and upload. APK artifact `17011398337` is 76,456,848 bytes. Initial export attempts hit Gradle dependency-resolution errors; a same-head rerun passed without code changes. This run generated new M7 capture artifacts but did not publish them or repeat visual review; the tracked images remain the earlier user-approved screenshots.
- **Accessibility regression and fix:** intermediate run [49819163580](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49819163580) caught two schedule `SpinBox` controls that had accessible names/descriptions but lacked keyboard focus. The follow-up explicitly sets `FOCUS_ALL` on those fields; the exact-head pass above includes the correction.
- **Initial diagnostic run:** [49788756786](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49788756786) on `7ea33a1c226322c69ad7d3fefc5724f35737acc5` passed official Godot 4.8 import and the 120-frame smoke, then exposed three suite failures: a non-constant M7 `PackedStringArray` initializer, stale nine-building expectations in M4/M6 tests, and an invalid `TorusMesh.radial_segments` assignment. The fixes were committed in implementation head `546232b81bd2d5d7296be07d7645eefb4e1b86ac`.
- **Transient Android dependency failure:** post-fix run [49795182520](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49795182520) on that exact implementation head passed static checks, import, smoke, all eleven suites, and captures, but Gradle could not resolve `org.jetbrains.kotlin.android` version `2.1.21` during APK export.
- **Passing exact-head retry:** run [49795912002](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49795912002) on the same code SHA passed every workflow step: project/Python/format/lint checks, official import, 120-frame smoke, all eleven Godot suites, screenshots, APK export, verification, and upload. The Android verifier checked archive integrity, signature, package ID `com.solarworld.game`, and `arm64-v8a` libraries. The uploaded debug APK artifact is 16996494266 (76,444,904 bytes). The exact-head retry resolved the dependency issue without a code change.
- **Rendered evidence:** run [49804602176](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49804602176) captured the refreshed desktop and compact M7 panels plus the main/M5/M6 views. The six PNGs are tracked in `docs/qa/screenshots/`; the workflow published them in screenshot-only commit `f736f95747a74806e7ee97ecc2f330e4d9630550`. Layout regression assertions passed at 1280×720 and 640×480; the compact image shows 16px-effective body text with route inputs and task actions visible, while desktop remains internally scrollable. The user approved these captures on 2026-12-16. This does not establish physical-device ergonomics or touch behavior.
- **Local checks:** `python tools/validate_project.py`, all 27 Python tests, `gdformat --check scripts tests/godot`, `gdlint scripts tests/godot`, and `git diff --check` passed. No local Godot executable is available; official CI supplied the engine/export evidence.

The bounded M7 gameplay implementation and its earlier Godot/runtime, capture-generation and debug-APK gates are recorded above; the user approved the two tracked M7 captures on 2026-12-16, completing visual review for those images. Their later generated CI replacements were not published or re-reviewed. The validation workflow now also contains the release-package checks below; its exact final-head outcome and download links are provided in the completion handoff and on the [M7 Android/Godot workflow page](https://github.com/rsak0730-cmyk/Solar-punk/actions/workflows/m5-validation.yml).

## Release export, packaging, and emulator launch gate

- The production-ABI candidate is the Mobile-renderer ARM64 release AAB, exported from the pinned Godot 4.8-stable preset. CI signs it with an ephemeral seven-day QA key, validates the bundle with pinned bundletool, checks its manifest/package/ABI, and verifies the JAR signature. The ephemeral key is deleted after export; this is **not production signing**.
- For API 35 installation on the hosted x86_64 emulator, CI additionally exports a release-mode x86_64 APK from the APK preset using the same temporary QA signing key. It verifies archive integrity, APK signature, package ID, ABI, target SDK and the no-Internet-permission contract, then installs and launches it offline on the existing API 35 emulator after the debug and Compatibility checks. The release package must remain running in the foreground without fatal/native-crash diagnostics.
- Artifacts are published as `solarworld-android-release-qa-aab-<commit SHA>` and `solarworld-android-release-qa-apk-<commit SHA>`, alongside the ARM64 debug APK. Both release artifacts are QA-signed, not store-ready; the x86_64 APK is an emulator-test build, not the ARM64 deliverable. No physical-device install or production keystore is available in this environment.

This emulator gate establishes a release-configuration export/package/install/launch path in CI; it does not substitute for a physical ARM64 device, store-signing/release process, broader product acceptance or source-complete parity. Physical Android touch/safe-area/performance, actual assistive-technology behavior, production signing, offline simulation, complete source catalogues, and broader Phase 8 acceptance remain open. Keep all new M7 content and behavior provisional SolarWorld prototype work; do not mark a roadmap phase or parity row Complete from this scoped result.

## Non-goals

No M8 airship/world-travel work; no multiplayer; no assumed current-source recipe/device/loot catalogue; no M6 hydropower/cable/logic expansion; no offline-time policy; no decorative-only UI or simulation; no claim that Phase 8, M1–M7, or any parity row is fully accepted merely because static checks or CI pass.
