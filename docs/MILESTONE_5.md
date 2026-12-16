# Milestone 5 — Farming and Animals

**Status:** The M5 implementation gate passed on the exact M5 baseline head `78e882fe6ba2cd20c037651d069f94ed00c50fe8`. The M5 workflow run [49722818418](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49722818418) passed the seven Godot suites, rendered screenshot capture, Android debug APK export and APK verification. Its main-scene, Farm-panel and Mossback-interaction screenshots (1280×720) were reviewed. An earlier job attempt hit a Gradle Kotlin-plugin resolution error; rerunning the failed job passed. The verified APK artifact was 75,477,965 bytes (artifact 16965111194).

This is M5 implementation/runtime/CI evidence, not full release or parity acceptance. Physical Android touch/safe-area behavior, Android device performance, Compatibility renderer, release AAB/signing and source-complete catalogues remain open. M6 renewable-energy work and the bounded M7 Automation & Fishing prototype have separate historical exact-head CI evidence; see their milestone records. This document records M5 only.

**Historical branch context:** `arena/426bb461-solar-punk`, based on `main` commit `0c14e8777b8b470557aa50ef6add98656f507c67`. The M5 CI result above refers to its earlier exact M5 baseline commit, not the current M7 code.

## M5 scope and architecture

M5 extends the existing home-island, inventory, interaction, construction, crafting and save contracts with an original farming/animal prototype. It does not claim source-complete Solarpunk 1.4 parity or reuse proprietary code/assets.

- Two original soil and crop definitions support stable-ID plots, fiber-cost preparation, planting, timed growth/health/moisture, watering-can and finite rainwater-flask checks, and harvest pickups.
- A Raincatch Cistern, Farm Basket and one-time starter kit provide local water and storage loops.
- One original Mossback Forager species supports basic wander/rooting, care/condition/trust, safe invitation, feeding, truffle discovery/collection and persisted identity/state.
- The Forager Meal recipe integrates crop yields and fiber with the existing crafting/inventory contract; it is not a cooking station or player survival system.
- The responsive Farm panel exposes plot, crop/soil, watering, storage and animal actions through keyboard F and a mobile FARM control.
- Farm state is island-owned and saved alongside existing resources, pickups and M4 structures. The SaveManager envelope remains version 1; the gameplay snapshot remains schema 3; absent M5 fields receive safe defaults for older payloads.

## M5 validation evidence

| Gate | Result | Boundary |
|---|---|---|
| Official Godot 4.8 import and main-scene smoke | **PASS** in M5 workflow run 49722818418. | Historical exact M5 head only; later M6 and active M7 code require their own exact-head evidence. |
| Seven existing Godot regression suites | **PASS** in the M5 workflow. | Includes building/crafting, farming/animals, graphics quality, inventory, player gameplay, SaveManager and world foundation. Does not validate later M6/M7 suites. |
| Main, Farm-panel and animal-interaction screenshots | **Captured and reviewed** at 1280×720. | M5 visual evidence only; the separately reviewed M6 captures do not validate the M7 Automation panel. |
| Android debug APK export and verification | **PASS**; 75,477,965-byte APK artifact (16965111194). | No physical-device, renderer matrix, AAB/release-signing or performance claim. |
| Human visual review | **Completed** for the three M5 captures. | Does not replace physical touch/safe-area/device acceptance. |

The earlier local Godot provisioning attempt in `BUILD_ENVIRONMENT.md` is historical and does not supersede the official M5 CI result. M6 was separately validated on its exact historical head; the bounded M7 prototype has since passed its own updated pinned workflow on a separate implementation head, as recorded in [`MILESTONE_7_AUTOMATION_AND_FISHING.md`](MILESTONE_7_AUTOMATION_AND_FISHING.md).

## Explicitly not included in M5

No player hunger/thirst/survival system, cooking station, source-complete crop/species/recipe catalogue, additional animal species, breeding, weather/day-night service, offline crop simulation, automated irrigation, progression/unlocks, energy, drones, airship travel, market, multiplayer, physical Android acceptance or complete parity claim.

## Handoff

M5 is the validated implementation baseline for the farming/animal slice. Keep its source-catalogue and device-acceptance limitations explicit. The bounded M6 and M7 work have separate official CI evidence on their own implementation heads; this historical M5 workflow does not validate either. See [`MILESTONE_6_RENEWABLE_ENERGY.md`](MILESTONE_6_RENEWABLE_ENERGY.md) and [`MILESTONE_7_AUTOMATION_AND_FISHING.md`](MILESTONE_7_AUTOMATION_AND_FISHING.md) for their respective scope and remaining gaps.
