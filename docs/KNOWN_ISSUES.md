# Known Issues and Validation Blockers

Last reconciled after the read-only Godot artifact and repository-history review. Confirm each item against current workspace evidence before closing it.

## Official Godot 4.8 release binary/templates: unavailable

- Read-only GitHub API metadata verified the official `4.8-stable` release and listed editor, matching template, and `SHA512-SUMS.txt` assets. This verifies release metadata only, not the files.
- Official GitHub release-asset download attempts for the editor and checksum file ended with `EOF` after redirecting to a host outside the Arena outbound allowlist. A probe of `downloads.godotengine.org` returned curl exit 35 (`SSL_ERROR_SYSCALL`). No official editor or template archive was obtained.
- SourceForge is outside the outbound allowlist; access was stopped before any request was sent. SourceForge was not contacted. No Godot mirror archive or manifest was downloaded, and the SHA-512 manifest was never independently verified. API digest metadata does not replace that verification.
- No fresh M5 Godot runtime checks were run in this recovery. M5 remains unaccepted; the older custom-headless results below are historical only.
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
- The latest prior baseline-preparation report records static validation, 25 Python tests, `gdformat` (51 files unchanged), and `gdlint` as passing. These are historical report entries, not checks rerun during this documentation-only recovery. The earlier Godot import, smoke and seven-suite results are historical custom-build results, not fresh or official-release evidence. Android export/device checks and rendered visual review remain open.
- The original checkout was shallow at `0c14e8777b8b470557aa50ef6add98656f507c67` and lacked the remote `c87ee82defe637c2301642826f813d0b32ab7e3a` object; the separate bare clone verified c87 and tree `ff387391637ec43b1370862fd558112c63c79378`. The original checkout and recovery archive were preserved. `f618821fa9c0f1c0f4b4ad119a2282b58a555e6f` remains unavailable and was not recreated.
- Current review boundary: M5 only. No fresh M5 runtime validation was performed; M5 has not received human acceptance and no parity row is Complete. Do not start M6 until the user reviews and explicitly approves continuing.
