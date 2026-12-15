# Architecture Decision Log

This file records consequential project decisions and rejected alternatives. Update it when an accepted design materially changes.

## AD-001 — Godot 4.8, offline Android single-player baseline

**Status:** Accepted (source milestone).

**Decision:** Build the first release for Android ARM64, offline single-player with Godot 4.8-stable, a mobile renderer baseline and a separate Compatibility export route.

**Rationale:** A reproducible, low-dependency mobile baseline protects offline play and lets rendering profiles be tested independently. Online co-op must not block the single-player release.

**Consequences:** Pin engine/templates/JDK/SDK; keep network permission off; do not claim a tested Android matrix before device evidence. See `docs/BUILD_ENVIRONMENT.md` and `docs/TECHNICAL_SPECIFICATION.md`.

## AD-002 — Original assets and behavior-only references

**Status:** Accepted.

**Decision:** Create original names, layouts, code, models, dialogue, sound, UI and visual presentation; references are limited to documenting gameplay behavior. Every external asset, if later introduced, requires compatible license/provenance evidence.

**Consequences:** Prefer first-party code/procedural materials during the foundation stage; maintain an asset provenance register before external art enters the project.

## AD-003 — Reusable island definitions and explicit identity

**Status:** Implemented in part; historical M2 lifecycle and M3 resource/runtime-save records report passes in a temporary custom-headless Godot 4.8 build, including the M2 identity-only compatibility correction. The executable/source tree are absent during baseline recovery, so those tests were not rerun. Full parity acceptance and device validation remain incomplete.

**Decision:** Represent an island with a reusable scene plus an `IslandDefinition` resource containing a stable ID, seed, generator/content version, deterministic design sites, and spawn/boundary data. Keep runtime registration and activation in `WorldManager`; serialize IDs rather than scene object pointers.

**Consequences:** One home island currently uses a fixed authored design identity and deterministic sampled terrain. In-memory load/unload/reload does not yet preserve player edits or persist a world archive. The generated landscape must not be described as a procedurally generated world or a sculpted mesh.

## AD-004 — Engine built-in geometry and batched repeated scenery

**Status:** Implemented in part; historical M3 records report headless geometry, batching and gameplay checks passed. They were not rerun during baseline recovery; visual and target-device performance remain unverified.

**Decision:** Use built-in `FastNoiseLite`, mesh/physics resources and MultiMesh for this small original low-poly foundation rather than add terrain/VFX plugins. Use visibility distances for repeated scenery where appropriate.

**Consequences:** No additional plugin/runtime dependency; current meshes are generated in scripts and collisions use triangle mesh. This reduces dependency risk but requires visual review and target-device collision/performance validation. No HLOD or asynchronous streaming is implied.

## AD-005 — Verify before claiming parity

**Status:** Accepted.

**Decision:** Feature parity rows remain incomplete until their own defined acceptance tests pass. Static/source-contract checks are not substitutes for engine/runtime, Android export or real-device evidence.

**Consequences:** Record blocked checks explicitly, retain open tracker statuses, and keep milestones bounded. Historical custom-headless Godot results and current baseline revalidation are distinguished in `docs/CURRENT_PROJECT_STATE.md` and `docs/KNOWN_ISSUES.md`. M3 was not accepted as a recovered Git milestone.

## AD-006 — Verify save checksums against unambiguous source JSON

**Status:** Implemented; historical custom-headless Godot test records cover this behavior. M3 reuses the existing envelope and adds owner-bound inventory/resource state; the temporary test binary is unavailable and these tests were not rerun during baseline recovery.

**Decision:** Compute the SaveManager payload checksum from the compact raw JSON payload, not from a parser-reserialized Dictionary; reject duplicate top-level envelope keys before accepting a save.

**Rationale:** Godot's JSON parser can change numeric token representation, so reserializing parsed values can make a valid save's checksum drift. Duplicate envelope keys can make the checksum validator inspect different payload text from the Dictionary returned by the parser.

**Consequences:** Round-trip, backup recovery, migration, payload-last ordering, and duplicate-key rejection are covered by Godot headless tests. Schema migration, interruption/fault injection, and device-level recovery remain open.
