# Dependency integration roadmap

**Status:** proposed, documentation-only. No dependency is integrated or authorized.<br>
**Review date:** 2026-12-14 (UTC).

## Non-negotiable entry gates

1. **Phase 1 remains an open physical-device/release gate.** M5, M6 and the bounded M7 prototype have separate exact-head official Godot workflows that passed their scoped CI/import, suite, screenshot and Android debug APK gates. These results do not establish physical Android, renderer-matrix, touch, performance, release AAB or full Phase 1 acceptance. The [Phase 1 validation report](PHASE_1_VALIDATION_REPORT.md) remains a historical record of the initial blocked environment attempt.
2. **Explicit approval is required before third-party dependency integration.** This roadmap is a recommendation, not approval. Do not add plugins, binaries, submodules or dependency-related project settings without explicit review. M7 Automation & Fishing is active as a built-in Godot/runtime prototype and adds no third-party dependency; this feature scope is not authorization for Terrain3D or another dependency.
3. **Keep SolarWorld's project decisions:** Godot `4.8-stable`; Android-first; Mobile renderer primary and Compatibility alternative; ARM64 baseline; offline single-player; handcrafted progression/landmark world; deterministic procedural exploration islands only as an additional SolarWorld feature; switchable first-/third-person cameras; adaptive graphics; multiplayer later.
4. **No compatibility claims without their evidence level.** An upstream release statement or ARM64 library filename does not prove the exact SolarWorld export/device/renderer works. Do not mark features Complete based on this audit.

## Phase 0 — Audit and recommendation record (this documentation task)

**Result:** the ten repositories have been compared in [Technology Stack Audit](TECHNOLOGY_STACK_AUDIT.md) and [Dependency Compatibility Matrix](DEPENDENCY_COMPATIBILITY_MATRIX.md). The smallest candidate stack is Godot 4.8 built-ins plus one conditional terrain extension: Terrain3D `v1.1.0-stable`.

The original Phase 0 audit itself was documentation-only. Keep any future dependency prototype/integration in a separate, reviewable commit; this recommendation does not authorize dependency integration or change the separately tracked M3 gameplay work.

## Phase 1 — Unblock and pass the existing Godot/Android gate

**This phase is required before the optional Terrain3D spike or any full Android/device acceptance claim.** M5's separate official CI APK/export pass proves the automated build route, not physical-device support. Use Godot `4.8-stable` and matching templates plus the pinned Android toolchain: Java 17, Android Build Tools 36.1.0, target API 36, minimum API 24 for both renderers (the Godot 4.8 Android library rejects a lower min SDK), ARM64 and Android NDK 29.0.14206865 (see `tools/versions.env`).

Run and record:

1. `godot --headless --editor --path . --quit` to import the checked-in project.
2. `godot --headless --path . --quit-after 10` to run the main scene.
3. All existing GDScript tests documented in `docs/PHASE_1_VALIDATION_REPORT.md`.
4. Existing static project/Python/GDScript checks, recording their scope separately from engine tests.
5. Debug ARM64 APK exports for Mobile and Compatibility using the repository's `tools/export_android.py` wrapper and matching export templates.
6. Install and smoke-test both APKs on real Android devices; test touch/graphics startup, native plugin loading if/when one is approved, save/load, thermal/memory behavior and crashes. Treat API 24 as the minimum for both renderer exports unless a future Godot library version explicitly supports a lower API.
7. Record every pass/fail/blocker, command/tool version, device/OS/GPU, renderer and APK hash in a separate Phase 1 report. APK creation alone is not a device compatibility pass.

**Gate:** Phase 1 passes only when the required official-engine checks and Android device validations are complete and documented. If any required test is blocked or fails, keep the release/device gate blocked and defer the Terrain3D spike. Do not promote features to Complete from static checks or from M2/M3 headless tests alone.

## Approval checkpoint — before any integration code

After Phase 1 has a documented pass, present the Terrain3D prototype plan and its device matrix for explicit approval. If approval is not given, stop at the built-in Godot stack. Approval to write documentation is not approval to add a dependency.

## Phase 2 — Isolated Terrain3D feasibility spike (only after both gates)

**Candidate pin:** Terrain3D `v1.1.0-stable`, upstream commit `629bbd65526bbdc3d1aa371840c7028055c30b02`, MIT.<br>
**Method:** Godot GDExtension/editor plugin in a small isolated test project/scene; use the official release package first. Do not fork Godot or replace existing authored scenes. See the exact release, Android evidence, build steps, cost profile, tests and rollback in [Recommended Technology Stack](RECOMMENDED_TECHNOLOGY_STACK.md#the-one-gated-runtime-candidate-terrain3d).

### Spike sequence

1. Record the exact Godot 4.8 editor/templates, plugin tag/commit, extension configuration, binary paths, Android NDK and build host.
2. Import the official v1.1.0-stable release into a test project; open its demo and make a minimal island terrain. Confirm no editor crash or native load error.
3. Test Mobile Vulkan first and Compatibility/OpenGLES 3 separately. Check materials, texture arrays, terrain collision, navmesh bake, player movement, island edge handling and low-cost renderer options.
4. Reproduce a SolarWorld seed/generator-version pair and record stable island IDs. Preserve authored main-world landmarks and progression; do not substitute procedural terrain for them.
5. Test any needed runtime height edits with save/reload and use a SolarWorld-owned versioned delta layer. Measure island load/unload, memory while transitioning, and persistent save behavior. Terrain3D v1.1 docs list automated region streaming as future work; do not assume it exists.
6. If the official Android package is missing/mismatched, stop and decide whether to source-build. The upstream source guide requires Python 3, SCons, C++ compiler, a `godot-cpp` version matched to Godot 4.8, and Android NDK. Its Android targets are:

   ```sh
   scons platform=android target=template_debug
   scons platform=android target=template_release
   ```

   Recheck the built library's ABI and GDExtension path before export. The commands are documented steps, not commands run in this audit.
7. Run the prototype acceptance suite on named low-, mid- and high-end real ARM64 Android devices with each supported renderer. Capture frame-time distribution, process/GPU memory, transitions, thermals, crashes, graphics artifacts and save/load integrity. Agree project budgets before interpreting results; do not invent a universal FPS/memory target.

### Go/no-go decision

**Go** only if all of these are true:

- the extension loads in the pinned Godot 4.8 editor and both required renderer exports;
- ARM64 Android exports install and run on the project's named device tiers;
- terrain, physics collision, navigation and player building/gathering contracts remain aligned;
- same seed plus generator version reproduces the same generated base and stable IDs;
- player terrain changes survive save/quit/unload/reload without corrupting generated base or other island state;
- measured memory/frame-time/thermal results meet the pre-agreed project budgets; and
- user explicitly approves moving from the spike to integration.

**No-go** if a required renderer/Android ABI cannot load, persistence is not safe, the memory/performance budget fails, or editor stability is inadequate. Revert the isolated spike and use the built-in fallback; do not silently switch to Voxel Tools or another runtime.

## Phase 3 — Approved integration or built-in fallback

If the spike passes and integration is approved:

1. Integrate only the pinned Terrain3D version through a separate, reviewable commit; preserve its MIT notice and the exact native library mapping.
2. Put plugin calls behind SolarWorld terrain/world interfaces. Keep the WorldManager, authored-island registry, procedural generator seed/version, stable IDs, world delta/save format and camera/renderer choices engine-owned.
3. Keep generated terrain base data immutable per save and persist player edits as versioned SolarWorld deltas. Add migration/rollback tests before shipping plugin-owned data.
4. Limit the dependency to terrain scenes/resources actually needed. Keep islands segmented so inactive terrain does not stay in memory; no promise of automatic v1.1 region streaming.
5. Document Android/renderer test results before describing compatibility. Update the matrix only from new evidence. Do not mark terrain/procedural features Complete until their feature tracker acceptance tests pass.

If the spike fails or approval is withheld, use Godot `SurfaceTool`/`ArrayMesh` for generated terrain and `HeightMapShape3D` for simple heightfield collision, with explicit mesh supplements where an overhang/cave is needed. `HeightMapShape3D` is collision geometry, not a full terrain renderer/editor. Keep the fallback simple and profile it before considering another dependency.

## Phase 4 — Other repositories (not in the integration queue)

| Candidate | Roadmap treatment |
|---|---|
| Jolt Physics | No upstream dependency. If physics comparison is needed, compare Godot's built-in backends using a reproducible gameplay physics test; isolate any setting change and test rollback. |
| Godot Voxel Tools | Deferred until voxel destructibility/caves/overhangs are a confirmed requirement. Re-audit exact Godot/Android release artifacts before any approval; extension testing warning and module custom-engine burden remain. |
| Effekseer | Optional art/tool prototype only if built-in particles/shaders fail a concrete requirement. Recheck exact Godot 4.8 and ARM64 package contents first; prefer a source build only with a pinned NDK and full runtime license audit. |
| Material Maker | Optional offline desktop authoring only; import test generated textures/resources in Godot 4.8. Never add it to the runtime/export dependency list. |
| FastNoiseLite | Use the engine's built-in `FastNoiseLite`; do not vendor or compile a second copy. |
| Recast Navigation | Use Godot's built-in navigation/Recast; wrap the experimental `NavigationAgent3D` API. |
| meshoptimizer | Use Godot importer; assess upstream `gltfpack` only as an offline content step after a measured asset need. |
| ozz-animation | Use Godot animation APIs; reconsider only if required features cannot be authored/imported with them. |
| BGFX | Never integrate or replace the renderer; reference-only per project constraint. |

## Rollback and evidence handling

- Keep the Terrain3D spike/integration in one isolated dependency commit so it can be reverted without disturbing gameplay, docs or the project baseline.
- Before a rollback, export/back up any terrain inputs and player-edit data; never erase save data as a side effect of removing the plugin.
- Remove only plugin binaries/resources/settings and their scene references, restore the built-in fallback, reimport with the pinned Godot editor, then rerun the same tests and Android exports.
- Record each failure with exact version, renderer, ABI, command, device/OS and logs. A generic upstream support statement is not a substitute for a SolarWorld pass.
- Current state: no dependency runtime changes exist to roll back; Phase 1's physical-device/release gate remains open; the Terrain3D spike is deferred. M6 energy and the active M7 prototype use built-in Godot/runtime code and add no third-party runtime dependency. M7 does not approve or start a dependency integration.
