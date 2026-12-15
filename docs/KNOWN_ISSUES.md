# Known Issues and Validation Blockers

Last reconciled during full-project baseline recovery: 2026-12-14. Confirm each item against current workspace evidence before closing it.

## Official Godot binary/templates: partial recovery only

- The official Godot 4.8 Linux release download failed with curl exit 35 (`SSL_ERROR_SYSCALL`). Matching official export templates are unavailable.
- A temporary custom Godot 4.8 editor was built from the official `4.8-stable` source archive from `codeload.github.com`; it reports `4.8.stable.custom_build`. The full documentation-translation build exceeded sandbox memory. The successful build is headless-only and excludes X11, Wayland, fontconfig/system fonts, audio, accesskit and SDL integrations; it is suitable for headless import/script/physics validation, not distribution or visual proof.
- Earlier M5 records report that `/tmp/godot-recovery/godot-4.8-stable/bin/godot.linuxbsd.editor.x86_64` passed headless import, the 120-frame smoke and all seven Godot suites. The custom build printed nonfatal fontconfig/system-font diagnostics and was not an official release/export toolchain. The temporary source tree and executable are absent in the current baseline environment, so those results were not rerun here; see `BUILD_ENVIRONMENT.md`. The historical M4 baseline had six suites.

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
- Earlier M5 records report that the temporary custom headless Godot 4.8 source build passed import, smoke and all seven Godot suites. Restore preflight freed temporary candidate plots, and the farming suite reportedly exited without ObjectDB leak diagnostics. The executable/source tree are absent during baseline recovery; these results were not rerun. Do not treat them as M5 acceptance, official-engine/export evidence or visual proof.
- M5 exclusions: player hunger/thirst/survival, cooking station, weather/offline growth, automated irrigation, additional species, Android export/device QA, rendered visual review and source-complete catalogues.

## M3 visual and device acceptance

- The articulated field character, resource nodes/pickups, home island, building pieces and HUD use original procedural primitives/materials, but were **not visually reviewed** in a rendered Godot session. No art-quality, animation-foot-sliding, camera-comfort, renderer or visual-parity claim is made.
- Mobile controls include responsive sizing and safe-area margins; synthetic headless tests cover joystick, look, jump, sprint, USE, camera and BUILD routing. These checks do not prove physical multi-touch, touch-zone arbitration, notch/cutout layout, latency, ergonomics or Android compatibility.

## World and persistence boundaries

- One authored home island only. Its fixed original design uses deterministic `FastNoiseLite` height sampling; it is not procedural exploration. Placed structures persist on the active island, but terrain-edit deltas, a world graph, travel, disk-backed island archives and a cross-session multi-island registry are absent.
- M4 adds structure state and M5 adds crops, animals and farm utilities to the existing schema-3 gameplay snapshot and independently version-1 island runtime state. The SaveManager envelope stays version 1. Earlier M5 records report that M2 identity-only world data and M3/M4 runtime payloads without later fields passed the M5 suite; this was not rerun during baseline recovery. Other system serializers, general migrations, multi-island archives, app pause/crash fault injection and Android storage/suspend behavior remain open.
- Island runtime and inventory restore validate before mutating their owned state; AppBootstrap preflights world and inventory payloads before applying either.

## Save and JSON semantics

- SaveManager hashes the compact raw JSON payload source during verification, avoiding parser re-stringification of integer JSON tokens before checksum comparison; it rejects duplicate top-level envelope keys. Headless tests cover round-trip, modified-payload rejection, backup recovery, v0 migration, payload-last ordering, duplicate keys and invalid inputs.
- World, resource-node, inventory, pickup and structure validators accept exact integral JSON-decoded floating-point values where needed, while rejecting fractional/unsafe values. Additional schema migrations and real application pause/crash/device fault-injection remain open.

## Documentation and status boundary

- `PHASE_1_VALIDATION_REPORT.md` and `MILESTONE_3.md` are historical records; do not rewrite them to imply Android tools, official binaries/templates, or M4 features were available earlier.
- `FEATURE_PARITY_TRACKER.md` retains in-progress and blocked statuses. No parity row is Complete from code or headless tests alone.
- M4 validation is historical baseline evidence. The M5 Godot import, smoke and seven-suite results in older records are also historical; they were not rerun because the temporary binary/source tree is absent. Current baseline checks pass: static validation, 25 Python tests, gdformat (51 files unchanged), gdlint, `git diff --check` and `git diff --cached --check`. Android export/device checks and rendered visual review remain open.
- Current review boundary: M5 only. Engine-independent checks pass; the earlier scripted Godot results were not rerun during baseline recovery. M5 has not received human acceptance and no parity row is Complete. Do not start M6 until the user reviews and explicitly approves continuing.
