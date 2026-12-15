# Known Issues and Validation Blockers

Last reconciled after the M5 Godot-source validation follow-up on 2026-12-14. M5 remains unaccepted; read each blocker against current workspace evidence before closing it.

## Official Godot 4.8 release binary/templates: unavailable

- GitHub API metadata lists the official `4.8-stable` editor (66,987,858 bytes; advertised SHA-256 `df6cc1aa1dab73ae61bfe9607a4cbcd8e9d8312f1c2792bc7234c2c3bb3b8893`), export templates (1,351,038,273 bytes; `b8469c093e25fab3b78c8e3e12474cd962550116ba363eac7bb83adc9c730c78`), and `SHA512-SUMS.txt` (5,559 bytes; `e569114d7006b63d3c95b1a6bd14afa81c71d01c35612454b45c88d66d8a7d61`). These are API metadata only, not verified file contents.
- Approved GitHub release URLs return HTTP 302 to `objects.githubusercontent.com`, outside the outbound allowlist; earlier GitHub API asset requests also ended at a disallowed release-asset host. Dropbox filename searches for the official 4.8 archive/manifest names returned no matches. No official editor, templates, or manifest bytes were obtained; no official archive checksum or SHA-512 entry was independently verified. SourceForge was not contacted.
- A fallback custom headless editor was built from the upstream `4.8-stable` source commit `6b1d9928daae3867beddb1110a99468b4b09cf34`; GitHub API reported a valid verified signature, local tag matched, and `git fsck` passed. `4.8.stable.custom_build.6b1d9928d` passed headless project import, the 120-frame smoke, and all seven GDScript suites. This build is not the official release binary and cannot establish official export, rendered visual, Android, or device acceptance. Its fontconfig-disabled import diagnostics are expected from the custom build.
- The successful custom build disabled X11, Wayland, fontconfig/system fonts, audio backends, AccessKit and SDL; documentation PO files were temporarily omitted to fit the memory limit and then restored. The binary also lacks those documentation translations. Full command, binary hash, and logs are recorded in `BUILD_ENVIRONMENT.md`.

## Android toolchain and device blockers

No official Godot export templates, JDK, Android SDK/NDK, emulator or physical Android device are available in the recorded environment. No APK/AAB was generated or verified. Mobile/Vulkan and Compatibility renderer exports, suspend/resume, performance, memory, thermal, battery and physical touch/safe-area tests have not been run.

## M4 building/crafting scope and acceptance limits

- M4 adds four original data-driven structure definitions, free and coordinate-grid placement, preview/quarter-turn rotation, edge/slope/distance/collision/overlap validation, costs/refunds, dismantling and active-island persistence. It adds two simple recipes and a Field Workbench, not the current reference game's complete content catalogue.
- Grid snapping aligns coordinates only. There is no connector/tag piece-to-piece snapping, structural-support graph, water-placement rules, relocation, durability or repair system. Current source-defined placement semantics and building/recipe catalogues remain pending.
- The Field Workbench is not a powered Smart Workbench. Power, nearby enabled-chest inputs, chest toggles, range/closest-workbench previews, research/unlocks and queues are not implemented. No reference-parity claim is made.
- Build and craft panels are functional service UI, but have not been visually reviewed at mobile resolutions. Their physical touch reachability, safe-area behavior, button spacing and interaction with the joystick/look zone are unverified.


## M5 farming/animal prototype and acceptance boundaries

- M5 includes original crop/soil data, stable-ID farm plots, watering and finite cistern state, harvest pickups, basket storage, a starter kit, one Mossback Forager species, animal care/invitation behavior, M5 island persistence and a hand-crafted Forager Meal. Source-complete crop/species/recipe catalogues and care rules remain pending; these are SolarWorld implementations, not complete parity.
- The Farm panel is reachable by the F keyboard action and a mobile FARM button. Scripted panel/action checks pass, but physical touch, safe-area/cutout behavior, gesture conflicts and visual layout have not been reviewed.
- Fresh follow-up: project import, 120-frame smoke, and all seven Godot suites passed on the custom source build. No project parser/runtime errors, suite warnings, or leak diagnostics were found; import emitted only the expected fontconfig-disabled diagnostics. These are headless source-build results, not official release/export evidence or visual proof.
- M5 exclusions: player hunger/thirst/survival, cooking station, weather/offline growth, automated irrigation, additional species, Android export/device QA, rendered visual review and source-complete catalogues.

## M3 visual and device acceptance

- The articulated field character, resource nodes/pickups, home island, building pieces and HUD use original procedural primitives/materials, but were **not visually reviewed** in a rendered Godot session. No art-quality, animation-foot-sliding, camera-comfort, renderer or visual-parity claim is made.
- Mobile controls include responsive sizing and safe-area margins; synthetic headless tests cover joystick, look, jump, sprint, USE, camera and BUILD routing. These checks do not prove physical multi-touch, touch-zone arbitration, notch/cutout layout, latency, ergonomics or Android compatibility.

## World and persistence boundaries

- One authored home island only. Its fixed original design uses deterministic `FastNoiseLite` height sampling; it is not procedural exploration. Placed structures persist on the active island, but terrain-edit deltas, a world graph, travel, disk-backed island archives and a cross-session multi-island registry are absent.
- M4 adds structure state and M5 adds crops, animals and farm utilities to the existing schema-3 gameplay snapshot and independently version-1 island runtime state. The SaveManager envelope stays version 1. The fresh custom-source `test_farming_animals.gd`, `test_save_manager.gd`, and `test_world_foundation.gd` suites passed, including M2/M3/M4 compatibility fixtures. This is headless custom-build evidence only. Other system serializers, general migrations, multi-island archives, app pause/crash fault injection and Android storage/suspend behavior remain open.
- Island runtime and inventory restore validate before mutating their owned state; AppBootstrap preflights world and inventory payloads before applying either.

## Save and JSON semantics

- SaveManager hashes the compact raw JSON payload source during verification, avoiding parser re-stringification of integer JSON tokens before checksum comparison; it rejects duplicate top-level envelope keys. Headless tests cover round-trip, modified-payload rejection, backup recovery, v0 migration, payload-last ordering, duplicate keys and invalid inputs.
- World, resource-node, inventory, pickup and structure validators accept exact integral JSON-decoded floating-point values where needed, while rejecting fractional/unsafe values. Additional schema migrations and real application pause/crash/device fault-injection remain open.

## Documentation and status boundary

- `PHASE_1_VALIDATION_REPORT.md` and `MILESTONE_3.md` are historical records; do not rewrite them to imply Android tools, official binaries/templates, or M4 features were available earlier.
- `FEATURE_PARITY_TRACKER.md` retains in-progress and blocked statuses. No parity row is Complete from code or headless tests alone.
- Fresh engine-independent checks also passed: project validator; 25 Python tests; `gdformat --check` (51 files unchanged); and `gdlint`. The previous baseline-preparation report remains historical for its own date; this follow-up provides new results. Android export/device checks and rendered visual review remain open.
- The original checkout was shallow at `0c14e8777b8b470557aa50ef6add98656f507c67` and lacked the remote `c87ee82defe637c2301642826f813d0b32ab7e3a` object; the separate bare clone verified c87 and tree `ff387391637ec43b1370862fd558112c63c79378`. The original checkout and recovery archive were preserved. `f618821fa9c0f1c0f4b4ad119a2282b58a555e6f` remains unavailable and was not recreated.
- Current review boundary: M5 only. Fresh custom-source headless validation is recorded, but M5 has not received human acceptance and no parity row is Complete. Continue M5 automatically; do not start M6.
