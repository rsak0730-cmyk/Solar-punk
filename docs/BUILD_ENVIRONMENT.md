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

The project maintains debug APK and release-format AAB presets using the Android Gradle build. The presets do not request Internet permission. Configure release signing locally before an AAB intended for distribution; never commit keystores or signing credentials.

## Validation workflow

`.github/workflows/m5-validation.yml` is the pinned CI route when a local Godot/editor/template/Android toolchain is unavailable. It installs static tooling, runs the project validator and Python contracts, imports with official Godot 4.8-stable, smoke-tests the main scene for 120 frames, runs all ten Godot suites, and attempts rendered screenshot capture under Xvfb. It also exports the ARM64 debug APK and verifies package ID, signature and ABI. Screenshot capture is best-effort and its artifact must be reviewed; a headless pass is not visual evidence.

The ten Godot suites are:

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

A separate visual capture script creates `m6-energy-panel.png` using the live energy runtime. Review the exact-current-head main/Farm/animal/energy captures before describing rendered layout. The optional workflow-dispatch `publish_screenshot` input can publish reviewed PNGs to `docs/qa/screenshots/` on the current Arena branch.

### Recorded evidence

- M5 exact-head run [49722818418](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49722818418) passed the original seven Godot suites, screenshot capture and Android debug APK export/verification. The resulting APK artifact was 75,477,965 bytes (artifact 16965111194); three 1280×720 M5 screenshots were reviewed. An earlier job attempt failed during Gradle Kotlin-plugin resolution; rerunning the failed job passed.
- This result applies only to the earlier M5 baseline commit `78e882fe6ba2cd20c037651d069f94ed00c50fe8`. The M6 changes on the current branch need their own official workflow pass, energy screenshot review and APK verification.
- No local Godot executable or export templates are available in the current sandbox. The pinned workflow downloads/verifies official Godot and Android dependencies on its runner; the M5 CI pass proves that route worked at that M5 head, not that current M6 code passes.
- No physical Android device or emulator is evidenced. Physical touch/safe-area behavior, Mobile/Compatibility device coverage, thermal/performance/battery profiling and release AAB signing are separate gates.

## Renderer variants and local commands

Godot renderer selection is a project-wide build setting, not a runtime toggle. The checked-in project selects Mobile. `tools/export_android.py` creates a temporary Compatibility project copy, selects `gl_compatibility`, and lowers the min SDK to 21; the checked-in project/presets remain on Mobile/API 24. Outputs are written under ignored `build/android/`.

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

The current coding sandbox has Python, Git and GitHub CLI, but no local `godot`/`godot4`, export templates, Android SDK/JDK/NDK, emulator or physical Android device. Do not attempt to substitute a source-built/custom binary for official Godot release evidence. The GitHub Actions runner is the approved current M6 route.

Blender, Material Maker, Krita, FFmpeg and optional Sculta are not yet selected for authored asset production. Current visuals use original project-created assets; pin those tools and record provenance before adding external art/audio. `.gitattributes` anticipates Git LFS for future large source assets, but LFS is not required by the present M6 implementation.
