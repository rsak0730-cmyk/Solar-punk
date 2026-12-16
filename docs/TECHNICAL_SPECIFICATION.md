# SolarWorld technical specification

**Revision:** Feature-parity scope update, 2026-12-14.

**Authority:** This document updates the original project brief. The feature matrix and phase gates are maintained in [`FEATURE_PARITY_TRACKER.md`](FEATURE_PARITY_TRACKER.md) and [`DEVELOPMENT_ROADMAP.md`](DEVELOPMENT_ROADMAP.md).

## 1. Product objective and parity definition

SolarWorld is an Android-first 3D floating-island exploration, crafting, construction, farming, animal, renewable-energy, automation, and airship game. The revised objective is **feature-level functional parity with the documented player-facing capabilities of the referenced Solarpunk game**, adapted to Android and implemented as an original product.

Parity means that each feature tracked from a fixed public reference can be performed in SolarWorld and produces the documented functional outcome. It does **not** mean copying implementation, asset expression, proprietary content or protected presentation. SolarWorld must use original code, character/environment/building/vehicle designs, models, textures, animation, audio, maps, UI artwork, names and progression presentation. Public references may establish requirements; they are not source assets.

### Reference-traceability status

A public reference set and a written source-support audit for all 51 tracker rows are recorded in [`FEATURE_PARITY_TRACKER.md`](FEATURE_PARITY_TRACKER.md), with source title, URL, publication/version date, access date, scope, and row-level source IDs. The target snapshot is **Solarpunk version 1.4**, announced as live on all platforms on 2026-12-10; pages were checked on 2026-12-14. Current official product/store pages and versioned 1.3/1.4 release notes establish broad capabilities. Campaign, beta, pre-release and alpha posts are kept as historical leads, not current requirements without confirmation.

This is source-backed at a high level, **not an exhaustive or behavior-complete catalog**. Public pages do not enumerate every current item, recipe, crop, species, building piece, generator, drone task, island, airship component, progression unlock, or edge case. Leave those details `Reference detail pending`; do not invent them or claim confirmed parity. The Steam page conflicts on crossplay and the co-op player limit; the tracker records both conflicts, the 1.3 console rollout caveat and the still-unverified current platform/version matrix. It also records unmodeled Steam achievements/cloud and unresolved localization/accessibility scope.

## 2. Finalized product decisions

| Decision | Requirement |
|---|---|
| Primary platform | Android, landscape, touch-first. Declare and test a supported device/API/GPU range; do not claim universal compatibility. |
| Engine and language | Godot 4.8-stable baseline, GDScript, GLB/glTF interchange. The project and export templates must use the same pinned engine release. |
| Rendering | Godot Mobile is the primary Android renderer. Godot Compatibility is a separate export/import/test target. Renderer is project-wide and must not be switched at runtime. |
| Graphics | High, Medium, Low, Adaptive. Adaptive measures frame time, reacts to memory/thermal pressure, uses hysteresis, and preserves gameplay/world state. Low-cost profiles may reduce visual cost, never core functionality. |
| Art direction | Hybrid stylized silhouettes/readability plus natural materials, soft atmospheric lighting, vivid skies/clouds, vegetation, water and original renewable technology. No essential desktop-only effects. |
| World | Handcrafted SolarWorld landmark islands plus deterministic procedural exploration islands as an explicit project extension; preserve the source's handcrafted-world requirement and never copy its maps/layouts. Use stable IDs, streaming and persistent player modifications. |
| Camera | One shared player/gameplay state with first-person and third-person camera modes and mobile look controls; third-person on-foot play is a SolarWorld extension unless verified in current source docs. |
| Release order | Offline single-player first. No online account, service, or networking dependency for normal first-release play. Multiplayer is a later phase, after single-player gates pass. |
| Content/IP | Implement behavior independently. Do not copy proprietary source, models, textures, animation, sounds, maps, branded UI or authored layouts. Maintain provenance/license records for every external asset. |

Current baseline pins live in [`tools/versions.env`](../tools/versions.env). Android export settings are in [`export_presets.cfg`](../export_presets.cfg). Both the Mobile and isolated Compatibility exports target API 36/minimum API 24; Godot 4.8 rejects min API 21 because its Android library requires API 24. This configuration is not evidence of a successful export or tested support range.

## 3. System architecture and ownership

Gameplay modules remain separate, data-driven and testable without binding their persistence logic to presentation. A system owns its rules and exposes small typed calls/signals; UI observes and requests actions through those APIs instead of mutating world state directly.

| Domain | Required module / responsibility |
|---|---|
| Bootstrap and settings | Load local settings/save slot, initialize services, route app suspend/resume, establish the offline player/world session. |
| Input and player | Shared movement state, keyboard/controller/touch input abstraction, grounded/falling/jumping, interaction requests, locomotion state. |
| Camera | CameraManager controls first/third person, orbit/look, collision, sensitivity, transition and interaction origin. |
| Graphics | GraphicsQualityManager gathers supported renderer/device features and timing/memory data, applies profile changes and persists manual preference. |
| World | WorldManager registry, authored/procedural islands, connections, discovery, generation requests, streaming, transition and island-delta ownership. |
| Generation | Versioned templates/seeds/profiles; generator never owns player modifications. |
| Interaction/resources | Interactable contract, prompt/targeting, gathering, node depletion/respawn and persistence. |
| Items/inventory | Stable item definitions/IDs; counts, stack rules, categories/equipment, transfer and containers; a separate owner-bound inventory per player when co-op exists. |
| Crafting/gadgets | Recipe/workstation/unlock/queue services and gadget definition/activation; costs and results flow through InventorySystem. |
| Construction/decor | Placement preview, grid and free modes, snapping/rotation, validation, costs, remove/relocate, ownership and persistent placed-instance data. |
| Farming/animals | Crop and animal state machines using world time/weather, inventory and original interaction contracts; data/catalogue traced to references before implementation. |
| Energy | Producer, consumer, battery, network-edge and wireless-distribution contracts; weather/context enters producer evaluation. |
| Automation | Scheduled rules and task state; drone collection/transport moves real inventory between real world containers. |
| Airship | Component configuration, construction, boarding, flight controller, map/world navigation, landing/docking and saved vehicle state. |
| Environment/audio | Saveable world clock/weather/wind/cloud/light state; AudioManager buses and positional/ambient playback. |
| Saving | Versioned local slots, serializers/migrations, checksum/recovery/backup; systems register stable state, not scene pointers. |
| Multiplayer boundary | Local service adapters and versioned events first. A later server-authoritative session layer enforces ownership/validation; no network package in release 1. |

### Stable identity and data contracts

Before gameplay catalogues grow, establish stable, versioned IDs for players, items, islands, buildings, resources, crops, animal species/instances, recipes, gadgets, energy nodes/edges, drones/tasks and airships/components. IDs must not depend on scene-tree paths, node names, load order or procedural regeneration. Use data resources/definitions for tunable content and separate runtime instances from definitions.

All saveable world entities expose versioned data records. Procedural identity includes both the seed and generator version. An island's generated base is immutable for a save; player edits are stored as deltas/instances, re-applied after streaming and never erased by regeneration. Energy, drone and construction systems use stable IDs in saved references rather than holding only `Node` references.

For future co-op, every item/building/task has an explicit owner/permission rule. Inventory remains individual unless a specific container/resource is deliberately shared. Network actions become validated gameplay events; clients cannot authoritatively award items, energy, building placement or island changes.

## 4. World and exploration requirements

### 4.1 Hybrid authored/procedural content

The original game's current Steam description says its world is **handcrafted, not randomly generated**. Preserve that as the parity requirement: SolarWorld must author progression-critical locations and recognizable gameplay roles (starting/home, farming, resource, special exploration, landmarks and late-game locations) as original content, without copying reference maps or authored layouts. The project's explicit hybrid-world decision adds deterministic procedural exploration islands as a **SolarWorld-only extension**, not as a claim about original-game behavior and never as a replacement for handcrafted progression content.

Procedural islands use original reusable templates and parameterized size, shape, terrain profile, resources, vegetation, decorations, landmarks and difficulty/progression profile. Randomness is seed-driven and versioned; a fixed seed + generator version must reproduce layout and stable content IDs. Keep generated content distinguishable from source-tracked parity requirements in the feature tracker.

WorldManager registers both SolarWorld island types, maintains connections and discovered locations, requests procedural instances, loads/unloads by distance, coordinates airship and market transitions, and restores modifications. Authoring a handcrafted island and generating an exploration template must use the same stable world contracts.

### 4.2 Streaming/performance

Use near/mid/far activity budgets: full nearby collision/interactions/simulation; simplified mid-range geometry/vegetation/updates; far HLOD with only required representation. Use mesh LOD/visibility ranges, MultiMesh for repeated objects, object pooling, occlusion where measured useful, asynchronous loading, texture compression, efficient collision shapes, and throttled simulation. Only systems requiring activity run. Streaming is an implementation detail and must not change player-facing persistence or world rules.

## 5. Gameplay system requirements

### 5.1 Player, interaction and inventory

PlayerController handles walk/run/jump/fall/landing and camera-relative movement from a shared input layer. CameraManager supports first- and third-person modes, smooth look, adjustable distance/shoulder where required, collision-aware third person, camera-relative interaction, and mode-specific sensitivity. Both modes operate on the same character, inventory and world state.

Interaction supports object detection, prompts, gathering, containers, machinery, workstations and placed construction. Item definitions support stack sizes, categories, equipment and container transfers. Inventories are owner-bound and persist independently. The reference checklist must define exact item/slot semantics before parity is claimed.

### 5.2 Crafting, gadgets, construction and decoration

Crafting data describes recipes, ingredients, results, workstations, queue behavior and unlocks. A queue reserves/returns costs atomically; cancellation, insufficient resources, full inventory and save/reload cannot duplicate or lose items. Each reference-documented gadget receives a requirement row, original SolarWorld implementation, usage contract and tests.

SolarWorld must support free placement plus optional grid/snap modes, with previews, rotation, placement/support/collision/island-bound validation, material costs, removal/relocation, decorations, stable placed IDs and persistence. Exact original 1.4 placement/snap rules remain reference-detail pending; do not present an older alpha placement description as current behavior. Failed placement consumes no cost. Visual quality changes cannot alter legal placement or simulation.

**M4 implementation boundary (2026-12-14):** the recovered source contains four original `BuildingDefinition` resources (raised timber platform, reed privacy screen, woven shade canopy, field workbench), a translucent preview, free and grid-snapped placement, quarter-turn rotation, safe-ground/edge/slope/distance/collision/overlap checks, material costs, full-cost dismantling refunds, and stable structure instances in the active island's runtime snapshot. The original `SaveManager` envelope version is unchanged; earlier records report M2 identity-only and M3 runtime-state compatibility fixtures. Crafting includes hand-twisted fiber cord and workbench-shaped timber planks, with cancellable pre-confirmation selection, atomic inventory transactions, and output-capacity preflight for full and partial stacks. Build/craft panels, touch BUILD routing, and workstation interaction are wired to those systems. Earlier custom-headless Godot results are historical; the temporary executable/source tree is absent and those tests were not rerun during baseline recovery. This does not establish rendered or Android acceptance.


**M5 implementation boundary (2026-12-14):** a prototype adds two original soil/crop definitions, stable-ID plots, manual watering with a finite flask/cistern loop, harvest pickups, a Farm Basket, a one-time starter kit and one original Mossback Forager with safe invitation, care and truffle behavior. A hand-crafting Forager Meal recipe feeds the animal; it is not a cooking station or player hunger/thirst system. `IslandFarmRuntime` owns the M5 island state while preserving the SaveManager envelope version 1 and gameplay snapshot schema 3. A keyboard F action and mobile FARM button open the Farm panel. Building placement also checks clearance from farm plots, animals and farm utilities. The exact-head M5 official workflow run 49722818418 passed the seven Godot suites, screenshot capture, Android debug APK export and verification; its three M5 screenshots were reviewed. Physical touch/device/performance and exact source catalogues remain open. No weather/offline growth or automated irrigation is included; see `MILESTONE_5.md` and `REPOSITORY_BASELINE.md`.

**M6 implementation boundary (2026-12-14):** five renewable structures and a Conductive Coil recipe are integrated with an island-seeded time/weather model, solar/wind generation, wireless range/relay networks, bounded battery charge/discharge, a powered Smart Workbench, island energy serialization, HUD and link visualization. The bounded slice passed the exact-head official Godot 4.8 run [49755459797](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49755459797) on `e73a10a`: import, 120-frame smoke, all ten suites, rendered screenshot capture/review, debug APK export and package/signature/ABI verification. The battery snapshot typo was corrected to `_battery_energy_kwh`, and the energy panel layout was adjusted so its visualization control is fully visible. This validates the M6 implementation gates, not full parity or device acceptance. Hydropower, cables, logic devices, enabled-chest/range behavior, source-complete device/output catalogues, offline simulation and physical-device acceptance remain open. See [`MILESTONE_6_RENEWABLE_ENERGY.md`](MILESTONE_6_RENEWABLE_ENERGY.md).

This remains a bounded SolarWorld implementation, not a claim of Solarpunk 1.4 content parity. Grid mode snaps coordinates; there is no connector/tag-based piece-to-piece snapping, structural support graph, water placement, relocation or durability. The Smart Workbench slice now requires network power, but enabled nearby chests, toggles, range previews, research/queues, and source-defined rules remain unimplemented. See the tracker for outstanding gates.

### 5.3 Farming, food and animals

The current storefront describes planting seeds and harvesting mature fruit/vegetables as the main food source. Track the source-backed crop loop and the publisher's more detailed campaign descriptions (watering, crop-specific growth/yield, hand watering and irrigation automation) separately; any detail not confirmed for 1.4 remains reference-pending. Crop growth is owned by world time and documented environmental inputs, not frame-rate loops. Save each verified crop state, growth rule and water condition. Cooking/food-effect recipes have historical developer-post evidence, but their current catalogue must be verified before they are treated as confirmed 1.4 requirements.

The current storefront says animals coexist with the player and that well-treated pigs can find truffles. Use original models and data-driven species/state machines. Track exact species, care inputs, outputs, breeding, and other behaviors only where supported by current references; campaign/pre-release detail is provisional until rechecked. For every behavior record input/conditions, state transition, feedback/reward and persistence. Simulation is distance-throttled without changing elapsed-time outcomes. Do not invent hostile or exploitative animal systems or present speculative care mechanics as verified parity.

### 5.4 Energy and automation

Track publisher-documented solar, wind and water producers behind one energy contract, while verifying the exact 1.4 device list and output curves. Weather/time/wind/water context affects generation where current references confirm it, using data-driven, testable rules. Batteries enforce capacity/charge/discharge behavior. Implement wireless/cabled distribution only where verified; use documented topology/range/connection rules and leave losses or priorities pending unless sourced. Consumers expose real powered/unpowered status and behavior. Energy accounting must not create or duplicate energy during streaming, pause, save/load or profile changes.

Autonomous drones execute real configured collection/transport tasks between world containers. Task state includes source, destination, item/filter, amount, route/progress, capacity, energy, schedule and failure/retry state as required by the verified reference. Resource movement is atomic and exactly once, including interruption and save/reload. Automation rules are deterministic, inspectable and persistent.

### 5.5 Airships and travel

The public store description says each player can build an airship to reach surrounding islands and find new resources. Build and upgrade original SolarWorld airships from data-driven components; the campaign-era battery/solar recharge, engine, rudder, storage and other component details remain provisional until checked against version 1.4. The current 1.4 announcement adds a co-op passenger seat with seat switching, plus an onboard workbench and chests usable by passengers. Preserve these documented behaviors with original vehicle art and mechanics.

The player can board/exit, control flight through mobile controls, navigate among handcrafted and SolarWorld-extension islands, land/dock, and resume after save/load. Vehicle/world transitions preserve player, vehicle, island and inventory identity. Keep exact source-defined propulsion, damage, component, passenger, travel and docking edge cases in the tracker until their current-build details are confirmed.

### 5.6 Survival, progression, trade and collection

The publisher's campaign description documents health, hunger and thirst, food use, a death/respawn loop, and recoverable dropped items; exact current 1.4 values and rules remain reference-pending. Implement the verified survival loop as an explicit state system, not decorative bars, and make every inventory/drop/recovery transition atomic and persistent.

Version 1.4 adds Cloudsail, a cyclical traveling market island with NPCs/tasks/trades, repairable market buildings, a Workshop that unlocks permanent airship upgrades, a Diner with rotating vendor trades, and Coupons. Implement these as data-driven schedules, interactions and transactions with original dialogue/art. Research stations, blueprints, recipe unlocks, and shared progression appear in campaign/beta and patch-note sources; current unlock paths/catalogues still need validation.

Version 1.3 notes also document Lost Cargo drops/markers, collectible postcards and a Postcard Pinboard, fishing loot/a Fishing Drone, UI scaling and an in-game radio. Preserve the verified player capabilities and test them through original SolarWorld presentation. Their complete drop tables, catalogue and platform details remain open requirements in the tracker.

## 6. Android input, UI, graphics and performance

Default landscape UI handles notches/safe areas and aspect ratios. Provide left virtual joystick, right-side look, jump, sprint, interact, build, inventory, camera toggle, map/navigation, pause/settings and touch feedback. Support scalable targets, configurable sensitivity/placement and optional controller. UI must not cover essential view or conflict across simultaneous touch zones.

Graphics profiles are High, Medium, Low and Adaptive. Detect runtime rendering method/driver, adapter and relevant supported features, screen and memory data. Benchmark after warm-up using frame-time percentiles. Adapt gradually with hysteresis/cooldowns; reduce render scale, shadows, foliage distance, optional effects/particles before any nonvisual complexity. Memory and thermal pressure can request downshift. Preserve core mechanics, authoritative world state and identical simulation outcomes across profiles. Targets (not guarantees): 30 FPS low-end, stable 30–45 FPS mid-range, 60 FPS capable; document actual devices and measurements.

Test Mobile and Compatibility exports separately. Do not build a runtime renderer toggle. Compression, shadows, sky/water/fog/particles and shaders must have a compatible low-cost path. Performance work is based on physical-device measurements, not advertised GPU/RAM alone.

## 7. Persistence, offline guarantees and multiplayer phase boundary

The first release works offline with no account. Save data includes player position/progression/inventory; stable island IDs/seeds/generator version/discovery; placed buildings and modifications; resource nodes; crops/animals; energy network/batteries; automation/drone tasks; airship configuration/position; world time/weather; and settings. Implement multiple slots, manual and dirty autosave, safe temporary write/replace, backup, corruption detection, recovery reporting, schema versioning and migration fixtures.

Multiplayer is not a first-release feature. Keep stable identity, ownership and serializable local service boundaries, but add no required networking dependency. R1's Steam copy conflicts on crossplay and on whether the cap is four total players or four friends plus a host; R4 documents Steam crossplay in 1.3 with a staged console rollout, while R3 only says 1.4 is live on all platforms. Verify the reference build's group size and platform/version matrix before claiming parity. After single-player acceptance, define hosted sessions, server authority, sessions/invites, presence, permissions, shared construction/exploration/resources, disconnect/rejoin and security before implementation. R1 also states no public servers, PvP, raids or base attacks; do not add combat/PvP systems.

## 8. Audio, content and toolchain

AudioManager provides independent music, environment, player, building, machinery, UI and weather buses; volume persistence, positional attenuation, ambient loops and background/suspend behavior. All sounds are original or licensed for intended distribution.

Use Blender for modeling/rigging/animation; Material Maker for procedural materials; Krita for concepts/UI/2D textures; GLB/glTF as standard exchange; FFmpeg for conversion; optional Sculta only after integration tests. Pin tool/editor/export versions, scale/material/texture/audio budgets and import presets before content production. Use Git LFS for large binary source assets; keep build caches, exports, saves and secrets out of Git.

## 9. Verification, release gates and completion rule

Each module has unit tests plus integration tests in the complete game. Required test families include: deterministic procedural seeds; modifications after stream/unstream; camera switching/interaction; touch conflicts and screen sizes; item accounting; construction validation/persistence; crop and animal state transitions; energy/weather/network accounting; drone delivery and interruption; airship flight/docking; offline boot/save; interrupted write and migration; suspend/resume; low memory/thermal; renderer variants; long-session stability; battery use; physical-device performance.

A requirement is **Complete** only when its implementation exists, its row-specific tests pass in Godot 4.8, integration tests pass, and required Android/device acceptance is recorded. Static parsing, documentation, UI presence, a test harness, or a passing mock test alone never marks a gameplay feature complete. Unknown/unclear source behavior stays `Reference pending`; performance targets remain targets until measured.

Current baseline and validation evidence are recorded in [`CURRENT_PROJECT_STATE.md`](CURRENT_PROJECT_STATE.md), [`MILESTONE_5.md`](MILESTONE_5.md), and [`REPOSITORY_BASELINE.md`](REPOSITORY_BASELINE.md). The original M1 implementation record is historical. The authoritative row-by-row scope, dependencies, status, and per-feature tests are in [`FEATURE_PARITY_TRACKER.md`](FEATURE_PARITY_TRACKER.md).
