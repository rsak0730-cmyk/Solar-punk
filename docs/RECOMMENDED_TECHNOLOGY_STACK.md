# Recommended technology stack

**Decision snapshot:** 2026-12-14 (UTC)
**State:** recommendation only; no integration approval or runtime validation is implied.

## Recommendation in one sentence

Keep Godot `4.8-stable` as the only general-purpose runtime, use its built-in physics/noise/navigation/animation/particles/mesh tools, and evaluate exactly one external runtime candidate—**Terrain3D `v1.1.0-stable`**—in an isolated terrain slice only after Phase 1 passes and the user explicitly approves integration.

This is the smallest practical stack found for the stated authored-island plus procedural-exploration-island scope. Preserve the offline single-player game, the authored main-world progression/landmarks, and procedural islands as an additional SolarWorld feature. Terrain3D would provide terrain tooling, not world-generation rules, island identity, save data, or feature completion.

## Runtime and tool baseline

| Concern | Recommended choice | Why / constraint |
|---|---|---|
| Engine | Existing Godot `4.8-stable`; matching `4.8-stable` export templates | Already pinned in [`tools/versions.env`](../tools/versions.env); do not change engine during this documentation task. |
| Android renderer | Godot Mobile primary; Compatibility alternative | Already configured. Renderer is chosen per build. Test each separately; do not promise run-time renderer switching. |
| Physics | Godot's built-in physics server; compare built-in Jolt only if simulation tests justify it | Godot 4.8 includes Jolt. Do not add the separate Jolt repository or its extension. Current project file does not explicitly choose the 3D backend; confirm it in the pinned editor when available. |
| Procedural noise | Built-in `FastNoiseLite` | Available in Godot 4.8; use seed plus generator version and keep deterministic generation under SolarWorld's own data contract. |
| Navigation | Godot NavigationServer/navmesh/`NavigationAgent3D` | Recast source is already in Godot. The 4.8 docs mark `NavigationAgent3D` experimental; put it behind SolarWorld movement/path abstractions and bake with the correct agent clearance. |
| Animation | Godot `AnimationPlayer`, `AnimationTree` and `AnimationMixer` | First-party blending/state system; no ozz runtime/toolchain. |
| Particles/VFX | Godot `GPUParticles3D`, `CPUParticles3D`, materials and shaders | No extra VFX runtime until a real art requirement fails the built-in feature set. |
| Mesh processing | Godot importer and built-in meshoptimizer hooks | Avoid a second runtime copy. Use `gltfpack` only as an optional authoring step with reproducible settings if profiling proves need. |
| Terrain | Conditional Terrain3D candidate below; custom Godot meshes/heightmap collision remain fallback | Godot provides mesh and collision building blocks, but not a like-for-like clipmap terrain authoring/region system. |
| Material authoring | Optional desktop Material Maker 1.8, asset pipeline only | Not a game dependency. Verify Godot resources exported by its 4.7-era project in Godot 4.8; PNG/EXR output is the portable path. |
| Renderer replacement | None; BGFX is reference-only | Explicit project constraint: keep Godot as the game engine and renderer. |

## The one gated runtime candidate: Terrain3D

### Exact pin and rationale

- **Release:** `Terrain3D v1.1.0-stable`
- **Release commit:** `629bbd65526bbdc3d1aa371840c7028055c30b02`
- **License:** MIT; retain upstream notice and license.
- **Classification:** `RECOMMENDED FOR INTEGRATION` in the compatibility matrix, but strictly conditional on the gates and tests below.
- **Role:** heightfield clipmap terrain, editor sculpt/paint workflow, regions, LOD, collision and foliage instancing for handcrafted/procedural islands. Terrain3D's API documents runtime height and region read/write/save methods, but SolarWorld must own seed/generator version, stable island identity and versioned player-delta/save behavior.
- **Not included:** no voxel conversion, no world/quest logic, no multiplayer, no renderer swap, no automatic claim of Android compatibility.

The upstream v1.1 release explicitly claims Godot 4.5–4.8+ support and announces Godot 4.8 support. Its platform guide says Android is experimental, reports Android since Terrain3D 0.9.1/Godot 4.2, and says release builds include arm32/arm64. It also documents Mobile Vulkan and Compatibility/OpenGLES 3 support. This is adequate evidence to select a controlled 4.8 prototype, not to mark SolarWorld compatible. See the [release](https://github.com/TokisanGames/Terrain3D/releases/tag/v1.1.0-stable), [platform matrix](https://github.com/TokisanGames/Terrain3D/blob/v1.1.0-stable/doc/docs/platforms.md) and [performance guide](https://github.com/TokisanGames/Terrain3D/blob/v1.1.0-stable/doc/docs/performance.md).

### Integration method (after approval only)

Use the official **GDExtension plus editor plugin**, not a Godot engine fork. Start in a separate test project/isolated test scene using the official `v1.1.0-stable` package. If approved for the game, keep it behind a SolarWorld-owned terrain adapter and store generated base data separately from versioned player edits. Keep authored progression islands explicit; use the same island data contract for authored and procedural islands.

Do not replace existing scenes or change project configuration until the Phase 1 gate is passed and explicit approval is received. A plugin resource may not be readable by an engine version that lacks the extension, so plan for a built-in mesh fallback and a clean removal path before it becomes a save dependency.

### Android binary/source-build plan

**Preferred path:** use the official `Terrain3D_v1.1.0-stable.zip` / AssetLib package with its released platform binaries; verify the extension config resolves the Android `arm64` release/debug library for the exact pinned 4.8 build before exporting. Do not install or download it as part of this audit.

**Source-build fallback:** use only if the release package does not provide a compatible target binary. Follow the [v1.1 source-build guide](https://github.com/TokisanGames/Terrain3D/blob/v1.1.0-stable/doc/docs/building_from_source.md): Python 3, SCons, a C++ compiler, initialized `godot-cpp` submodule matched to Godot 4.8, and the Android NDK/toolchain required by the 4.8 export templates. Upstream commands identify the Android platform and template targets:

```sh
scons platform=android target=template_debug
scons platform=android target=template_release
```

Build only the extension for the Android targets needed; do not rebuild Godot unless a diagnosed requirement makes a GDExtension build impossible. The project's Godot report notes Android NDK is not pinned, so first resolve the exact toolchain from the matching Godot 4.8 templates rather than guessing. No build was run here.

### Device-performance starting points (not accepted settings)

Terrain3D documentation calls out GPU texture arrays, region maps, texture resolution/compression, shader features, foliage, LOD and uniform-buffer limits. Start conservative and measure:

| Android tier | Initial experiment, not a guarantee | Main risk to measure |
|---|---|---|
| Low-end | `max_regions` near 64; few texture layers; mipmapped ETC2/ASTC imports; 256–512 textures where artwork allows; lightweight shader; sparse/LOD foliage; separate islands/scenes | Texture-array/uniform limits, VRAM/RAM from allocated region maps, shader/foliage cost, generation or collider update spikes |
| Mid-range | `max_regions` near 128 (upstream reports broadest coverage); test 512–1K art assets before increasing; load only needed island data | Peak memory during island transition, texture import/compression, terrain draw/mesh and collision rebuild cost |
| High-end | Test higher quality and up to 256 `max_regions` only with profiling; keep maps/compression and culling controlled | More headroom is not evidence of acceptable heat, memory or frame time; VRAM arrays still scale with allocation |

The upstream guide says 256–512 textures may be sufficient for mobile and 1K–2K are usually adequate in broader use. Crucially, `Max Regions` limits rendering/uniform use but does not itself free VRAM. Automatic region streaming is listed as future v1.2 work; do not design around it for v1.1. Manual island/scene segmentation and explicit load/unload tests are required.

### Acceptance tests before adopting it

All tests below are **future work**, gated by Phase 1 and user approval. A passing editor import or APK build alone does not establish device compatibility.

1. **Version/import:** launch the Godot 4.8 editor; import the plugin and its demo; enable it; open/save/close/reopen a SolarWorld test project with no extension load errors or editor crash.
2. **Renderer parity:** run the terrain slice under Mobile Vulkan and Compatibility/OpenGLES 3; verify terrain shader, collision, occlusion, material arrays and plugin initialization separately.
3. **Android packaging:** export ARM64 debug APK from both renderer presets using matching Godot templates; verify extension libraries are packaged and load on device. Test a signed release format before release work.
4. **Island contract:** fixed seed plus generator version reproduces height map and stable IDs; different seeds vary within allowed bounds; authored landmarks/progression stay authored and untouched.
5. **Persistence:** create player terrain edits, save through the proposed SolarWorld adapter, unload/reload the island, restart, then compare the exact saved edit/delta. Do not make a plugin's raw region file the only save-game record until schema/version migration is tested.
6. **Systems agreement:** verify terrain query, visual surface, collision, character controller, building placement, navigation baking/path and resource placement stay aligned after edits and scene transitions.
7. **Streaming and memory:** travel away/back and unload/reload; measure peak process memory and GPU/texture usage during transitions, not just steady state. Verify v1.1 doesn't retain every island's regions unexpectedly.
8. **Low/mid/high device profile:** run on named real ARM64 devices representing the project's support tiers; capture frame-time distribution, CPU/GPU load, memory, thermal behavior, crashes, device/OS and renderer. No tier is passed without real-device evidence.
9. **License/package:** retain MIT and audit all bundled notices; record the exact add-on commit, library file checksums, imported-data format and build toolchain in the integration commit.

### Rollback plan

- Keep Terrain3D in one isolated dependency/integration commit and isolate calls behind a SolarWorld terrain adapter.
- Preserve original island source maps and player deltas independently of Terrain3D-generated working data.
- If any editor/export/device/persistence/performance test fails, revert that integration commit, remove only the add-on binaries/plugin/resources and plugin-specific scene references, restore the built-in generated-mesh/heightmap-collision fallback, and reimport with the matching Godot editor. Never delete player save data as part of rollback; provide a migration/export step first if a later build has created Terrain3D-format saves.
- No rollback is needed now because the repository has not been modified for this dependency.

## Why the other candidates are not in the runtime stack

| Candidate | Use instead / reconsideration trigger |
|---|---|
| Jolt Physics upstream | Godot 4.8 built-in backend; compare built-in physics backends only if a reproducible game test demands it. |
| Godot Voxel Tools | Defer until a confirmed voxel feature such as caves/overhangs/destructible volume justifies its native extension/custom-template risk. |
| Effekseer | Godot particles/materials first; reconsider only when a concrete effect cannot be made or profiled adequately. |
| Material Maker | Optional desktop authoring only; no shipped runtime plugin. |
| FastNoiseLite upstream | Godot's built-in `FastNoiseLite`. |
| Recast Navigation upstream | Godot's built-in navigation/Recast; wrap experimental agent APIs. |
| meshoptimizer upstream | Godot importer; consider desktop `gltfpack` offline only when assets show a measured need. |
| ozz-animation | Godot `AnimationPlayer`/`AnimationTree`; revisit only if a required animation capability is missing. |
| BGFX | Renderer reference only; never substitute for Godot. |

## Recommendation status and blockers

- No new runtime dependency has been installed, committed or enabled.
- The project remains Godot 4.8-stable, Mobile-primary, Android ARM64; no project settings/gameplay have changed.
- Phase 1 remains **BLOCKED**, not passed, because official engine/templates/Android toolchain/device validation are unavailable. The separately authorized Playable World Foundation (M2) and M3 gameplay slices do not close the release/device gate or authorize Terrain3D integration.
- The Terrain3D recommendation is a proposal for a future controlled prototype only. **Wait for explicit approval before integration.**
