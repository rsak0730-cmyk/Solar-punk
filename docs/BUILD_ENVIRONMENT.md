# Build environment and reproducibility

## Pinned project baseline

Use Godot **4.8-stable** and matching `4.8-stable` export templates. `tools/versions.env` is the version source of truth.

| Component | Pinned value |
|---|---:|
| Android application ID | `com.solarworld.game` |
| Android ABI | `arm64-v8a` |
| Minimum API | 24 Mobile/Vulkan; 21 Compatibility/OpenGL |
| Target API | 36 |
| Android Build Tools | 36.1.0 |
| Android NDK | 29.0.14206865 |
| Android CMake | 3.22.1 |
| Java/JDK | 17 |
| Primary renderer | Godot Mobile |
| Compatibility renderer | Godot Compatibility (`gl_compatibility`), isolated export variant |
| Orientation | Landscape |
| GDScript tooling | gdtoolkit 4.8.0 |

The project maintains debug APK and release-format AAB presets using the Android Gradle build. The presets do not request Internet permission. Godot 4.8 maps `window/handheld/orientation=0` to `SCREEN_LANDSCAPE` ([upstream enum](https://github.com/godotengine/godot/blob/4.8-stable/servers/display/display_server_enums.h#L164-L174)); the validator and project contract test pin that value. This matters because Android UIAutomator coordinates are device-orientation-specific. The signed QA export is not production signing. Production signing, versioning, bundle verification, store testing, distribution and key custody are documented in [`ANDROID_RELEASE_PROCESS.md`](ANDROID_RELEASE_PROCESS.md); no production key or store account is configured.

Exact-head run [49821772371](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49821772371) passed on test-strengthening head `21b175545cfda38c9dd817f48dba47e74e9fe61c`: the interactive Automation/mobile-action focus checks now require `FOCUS_ALL`, and all eleven Godot suites, M5–M7 capture/layout checks, Android ARM64 debug APK export, and APK archive/signature/package-ID/ABI verification passed. APK artifact `17011398337` is 76,456,848 bytes. The initial export attempts in this run encountered Gradle dependency-resolution failures; a rerun on the same exact head passed without code changes. CI screenshots were generated as artifacts but not published or human-reviewed; the previously tracked M7 desktop/compact images remain the user-approved captures. This is debug-APK evidence, not a release AAB or physical-device acceptance.

## Validation workflow

`.github/workflows/m5-validation.yml` is the pinned CI route when a local Godot/editor/template/Android toolchain is unavailable. It installs static tooling, runs the project validator and Python contracts, imports with official Godot 4.8-stable, smoke-tests the main scene for 120 frames, runs all eleven Godot suites (including M7 automation/fishing), and attempts M5/M6/M7 rendered screenshot capture under Xvfb. The M7 harness captures desktop and compact Automation-panel states when rendering is available. It also exports the ARM64 debug APK and verifies package ID, signature and ABI. Screenshot capture is best-effort; a headless pass is not visual evidence. Earlier exact-head run [49821772371](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49821772371) passed on `21b175545cfda38c9dd817f48dba47e74e9fe61c`, including all eleven Godot suites, capture/layout checks, and APK export/verification. The workflow generated screenshot artifacts but did not publish or review them; the tracked M7 PNGs remain the user-approved captures. Synthetic viewport assertions and accessibility-property tests do not prove physical touch behavior or assistive-technology compatibility. This is scoped prototype evidence, not physical-device or full-parity acceptance.

The eleven Godot suites are:

1. `building_crafting`
2. `farming_animals`
3. `graphics_quality_manager`
4. `inventory_system`
5. `player_gameplay`
6. `save_manager`
7. `world_foundation`
8. `energy_systems`
9. `energy_dispatch`
10. `energy_management_panel`
11. `automation_fishing`

Separate visual capture scripts create the M6 energy panel and live M7 Automation panel at desktop and compact sizes. Review exact-head main/Farm/animal/energy/automation captures before describing rendered layout. The optional workflow-dispatch `publish_screenshot` input can publish all captured/reviewed PNGs to `docs/qa/screenshots/` on the current Arena branch.

### Recorded evidence

- M5 exact-head run [49722818418](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49722818418) passed the original seven Godot suites, screenshot capture and Android debug APK export/verification. The resulting APK artifact was 75,477,965 bytes (artifact 16965111194); three 1280×720 M5 screenshots were reviewed. An earlier job attempt failed during Gradle Kotlin-plugin resolution; rerunning the failed job passed.
- This M5 result applies only to the earlier baseline commit `78e882fe6ba2cd20c037651d069f94ed00c50fe8`; M6 separately passed its exact-head official run [49755459797](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49755459797). Neither historical run validates current M7.
- First M7 exact-head run [49788756786](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49788756786) on `7ea33a1c226322c69ad7d3fefc5724f35737acc5` passed project/static checks, Godot 4.8 import and the 120-frame smoke, then failed the eleven-suite step. Diagnostics identified the non-constant M7 test initializer, M4/M6 catalogue-count expectations, and an invalid `TorusMesh.radial_segments` assignment; these were corrected in implementation head `546232b81bd2d5d7296be07d7645eefb4e1b86ac`.
- The first post-fix run [49795182520](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49795182520) passed import, smoke, all eleven suites and screenshot capture but failed Android export while Gradle resolved Kotlin plugin `org.jetbrains.kotlin.android:2.1.21`. Exact-head retry [49795912002](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49795912002) on the same SHA passed every step, including export, archive/signature/package ID/ABI verification and upload. Artifact 16996494266 is 76,444,904 bytes. Those earlier M7 images were superseded by the responsive-layout PNGs published in commit `f736f95747a74806e7ee97ecc2f330e4d9630550`; the user approved the refreshed captures on 2026-12-16.
- Responsive M7 panel refinement code head `6d359e09ec49829b1a6d83e8c8f2ad20554fa04c` passed run [49804602176](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49804602176), including the refreshed 1280×720/640×480 captures and responsive layout assertions. The workflow published updated PNGs in commit `f736f95747a74806e7ee97ecc2f330e4d9630550`; the user approved those tracked captures. Earlier exact-head run [49821772371](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49821772371) on test-strengthening head `21b175545cfda38c9dd817f48dba47e74e9fe61c` passed all eleven suites, M5–M7 layout/capture checks and APK verification; artifact `17011398337` (76,456,848 bytes) was the latest verified APK before the M7 release/ARM64 additions. Newer run captures were not published or human-reviewed.
- No local Godot executable or export templates are available in the current sandbox. The pinned workflow downloads/verifies official Godot and Android dependencies on its runner.
- No physical Android device is evidenced. Exact-head x86_64-emulator run [50069621522](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/50069621522) passed Godot/static checks and APK/AAB packaging, then failed offline Android QA when TalkBack-focused camera activation left the UI in first person. Earlier exact-head x86 run [50062658416](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/50062658416) failed the M7 runtime-tree assertion for Automation controls. These are unresolved x86-emulator app/accessibility failures, not ARM64-guest evidence. Physical touch/safe-area behavior, Mobile/Compatibility device coverage, thermal/performance/battery profiling and production AAB signing remain separate gates.

## Hosted ARM64 emulator probe and performance evidence

`.github/workflows/m7-arm64-emulator-probe.yml` is a test-only Android **ARM64 guest** probe, now routed to GitHub's documented ARM64 `macos-15` host. It installs GNU Bash/coreutils for the bounded shell stages, uses the checksum-verified official Godot 4.8 macOS ARM64 editor to export Mobile and Compatibility `arm64-v8a` debug APKs, and requests an API 35 `google_apis;arm64-v8a` guest with native acceleration (`-accel auto`). Emulator startup is detached portably with Python `start_new_session`, and AVD configuration uses Python rather than GNU-only `sed -i`. The QA remains split into independently timed stages: guest boot (450-second readiness deadline after emulator launch; 13-minute step guard), stable API/ABI guest-ready verification (5-minute guard), Mobile APK and package verification (8 minutes), Mobile launch/process health (6 minutes), offline save/pause/cold-relaunch restoration and touch-driven M7 panel assertions (15 minutes), and Compatibility APK install/launch health (8 minutes). Each stage records UTC start/end and duration, writes its own original log, and stops the pipeline on failure. Per-step guards plus a 130-minute job ceiling leave time for the always-run finalizer and artifact upload after a bounded stage timeout. The finalizer records preflight and interrupted-stage outcomes separately, includes a bounded original-log excerpt in the GitHub annotation and workflow summary, captures emulator/ADB/system/application diagnostics, and always attempts evidence upload. Only expected missing/offline ADB transport while the guest is booting is polled; app tests are not retried or bypassed. The workflow supports both `workflow_dispatch` and `workflow_call`; dispatch the registered `.github/workflows/m5-validation.yml` on the current ref with `run_arm64_emulator_probe=true` to run only this probe. Its manual validation job is isolated from (and will not cancel) the normal full-validation job.

The first Linux ARM64-host attempt [50009707293](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/50009707293) failed during SDK setup because Android SDK Manager did not offer the `emulator` package on `aarch64`. The initial x86_64-host attempt [50061748378](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/50061748378) failed at guest boot with only a generic infrastructure annotation; its log and artifact downloads returned EOF. A diagnostic-instrumentation change then made the rerun annotation expose the concrete cause: run [50069656348](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/50069656348) reports `FATAL | Avd's CPU Architecture 'arm64' is not supported by the QEMU2 emulator on x86_64 host. System image must match the host architecture.` Therefore `-accel off` cannot make an ARM64 guest run on the x86_64 Android Emulator host. The workflow now targets `macos-15`, which GitHub's [ARM64 image documentation](https://github.com/actions/runner-images/blob/main/images/macos/macos-15-arm64-Readme.md) identifies as native ARM64. The preceding `macos-26` dispatch [50072783137](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/50072783137) on head `1eb3664` did not acquire a hosted runner after 15 minutes; its annotation cites macOS ARM64 capacity constraints and the job had no steps/artifact. The `macos-15` rerun [50076576048](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/50076576048) on `798f66f` did acquire the ARM64 runner and passed SDK/image setup, official Godot macOS ARM64 installation, Mobile/Compatibility APK export, and native-host verification. It failed in `boot_guest` with `infrastructure_failure`: the emulator process exited before reporting guest boot completion; guest-ready and all app stages were skipped. The 31,620-byte evidence artifact exists (17128043996), but artifact and raw workflow-log downloads returned EOF. The annotation's bounded excerpt showed emulator shutdown output but not the initiating error, so the boot-stage reporter now retains up to 80 preceding log lines (12 KB cap); local synthetic diagnostics tests pass. The current reporter fix still needs an exact-head runner execution. No Android ARM64 guest or app acceptance is established. Only an exact-head run with guest boot/readiness and every required app stage passing can establish emulator evidence; it never substitutes for physical-device acceptance or parity, and uses no production signing secrets. Account-level runner quotas/billing eligibility were not independently inspected and should be confirmed by the repository owner.

The regular API 35 emulator QA also runs a 60-second foreground soak against the release-mode x86_64 QA APK. Both routes capture Android `dumpsys meminfo`, `dumpsys gfxinfo`, device/ABI metadata, and (where available) process CPU output as short-retention workflow artifacts. These are emulator diagnostics, not representative physical-device benchmarks or proof of FPS, thermal, battery, memory-budget, or supported-device targets. No performance threshold is inferred from these captures. No runtime optimization was made without device profiling; changing the deterministic scheduler, per-tick order, or rendering settings without a measured bottleneck could change behavior or make saves less reproducible.

## Renderer variants and local commands

Godot renderer selection is a project-wide build setting, not a runtime toggle. The checked-in project selects Mobile. `tools/export_android.py` creates a temporary Compatibility project copy and selects `gl_compatibility`; both renderer builds keep the Godot 4.8 minimum API 24 because the engine export library rejects a lower min SDK. Renderer and ABI variants are isolated in the temporary copy. Outputs are written under ignored `build/android/`.

With the pinned editor, matching templates, SDK/JDK/NDK and CMake installed:

```sh
python3 tools/export_android.py --renderer mobile --configuration debug --godot /path/to/godot
python3 tools/export_android.py --renderer compatibility --configuration debug --godot /path/to/godot
python3 tools/export_android.py --renderer mobile --configuration release --godot /path/to/godot
```

Run engine-independent checks from the repository root:

```sh
python3 tools/validate_project.py
PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s tests/python -p 'test_*.py' -v
gdformat --check scripts tests/godot
gdlint scripts tests/godot
git diff --check
```

With an official Godot executable and matching templates, import and run the main scene and suites listed above. CI remains the source of truth when the local sandbox lacks those binaries.

## Current sandbox and remaining acceptance

The current coding sandbox has Python, Git and GitHub CLI, but no local `godot`/`godot4`, export templates, Android SDK/JDK/NDK, emulator or physical Android device. The hosted API 35 emulator results described above are CI-only evidence and do not imply a local or physical-device test. Do not substitute a source-built/custom binary for official Godot release evidence. The GitHub Actions runner is the approved M7 engine/export validation route.

Blender, Material Maker, Krita, FFmpeg and optional Sculta are not yet selected for authored asset production. Current visuals use original project-created assets; pin those tools and record provenance before adding external art/audio. `.gitattributes` anticipates Git LFS for future large source assets, but LFS is not required by the current M7 prototype.
