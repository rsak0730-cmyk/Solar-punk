# Build environment and reproducibility

## Project baseline

The project targets the current Godot **4.8-stable** release and declares the Godot `4.8` feature baseline. Install the **matching 4.8-stable export templates**; using a different release for the editor and templates is unsupported. `tools/versions.env` is the source of pinned versions.

Android export baseline:

| Component | Pinned value |
|---|---:|
| Android application ID | `com.solarworld.game` |
| Android ABI | `arm64-v8a` |
| Minimum API | 24 Mobile (Android 7.0); 21 for Compatibility builds (OpenGL) |
| Target API | 36 |
| Android Build Tools | 36.0.0 |
| Java/JDK | 17 |
| Primary renderer | Godot Mobile |
| Separate compatibility renderer | Godot Compatibility (`gl_compatibility`) |
| Default orientation | Landscape |

Two Android presets are maintained: `Android - ARM64 APK` for debug APK testing and `Android - ARM64 AAB` for release-format app bundles. Both use the Android Gradle build so the pinned min/target SDK overrides are valid. No network permission is requested. Signing keys are not included; configure release signing locally before making an AAB intended for distribution. The SVG application icon and Godot boot-splash background color are original project assets; store artwork and a production splash composition remain future work.

Configure Android SDK and JDK paths in Godot Editor Settings → Export → Android, or set up equivalent paths in the Godot command-line environment. No Android SDK/JDK/NDK, export templates, emulator or device is available in this sandbox; no APK/AAB has been produced.

## Renderer variants

Godot's renderer is a project-wide setting, not a runtime toggle. The checked-in `project.godot` selects Mobile. `tools/export_android.py` makes a temporary project copy when a Compatibility export is requested: it selects `gl_compatibility` and lowers the preset min SDK from 24 to 21 for the OpenGL path. The checked-in project and presets remain on the Vulkan Mobile baseline. It does not switch the working tree or produce a renderer hybrid.

Examples, after installing the pinned editor, templates, SDK and JDK:

```sh
python3 tools/export_android.py --renderer mobile --configuration debug --godot /path/to/godot
python3 tools/export_android.py --renderer compatibility --configuration debug --godot /path/to/godot
# Configure a local release keystore in Godot before the signed AAB export.
python3 tools/export_android.py --renderer mobile --configuration release --godot /path/to/godot
```

The APK/AAB outputs go under ignored `build/android/`. Do not commit keystores or signing credentials. Godot may require network access to download Android build dependencies that is not available in the current sandbox.

## Observed coding sandbox

Measured on 2026-12-14:

- OS: Debian GNU/Linux 12 (Bookworm), Linux kernel `6.1.158+`, x86_64, 64-bit.
- CPU: Intel Xeon Processor @ 2.60 GHz; 2 logical CPUs reported.
- Memory: about 3.8 GiB total, about 3.6 GiB available at inspection; no swap.
- Workspace filesystem: 21 GiB total, about 20 GiB free at inspection.
- Available: Python 3.11.2, GCC/G++ 12.2, Git, GitHub CLI, curl, zip/unzip, and standard shell utilities.
- `gdtoolkit` 4.8.0 is pinned as an optional development dependency in `requirements-dev.txt`. No project-local `.venv` was present during baseline recovery; the pinned formatter and linter were run from a temporary environment outside the checkout, which is not part of the baseline.
- Not installed on `PATH`: official Godot release binary, export templates, Blender, Java, `adb`, Android SDK/NDK, FFmpeg, Material Maker, Krita, or Git LFS.
- No physical Android device or Android emulator was exposed.

These are sandbox resources, **not** the supported Android-device specification and not representative of mobile performance.

## Godot recovery and headless validation — 2026-12-14

An initial probe of the official `downloads.godotengine.org` release endpoint failed with curl exit 35 (`SSL_ERROR_SYSCALL`); matching official export templates were unavailable. As a limited validation workaround, the official `4.8-stable` source archive was downloaded from `codeload.github.com` to `/tmp/godot-recovery/godot-4.8-stable`. SCons 4.11.1 and `zstandard` were installed in a temporary environment. After two `-j1` builds timed out at 30 minutes, the third source build completed with exit 0 in 1:01:17 and produced `bin/godot.linuxbsd.editor.x86_64`, reporting `4.8.stable.custom_build`. This temporary source tree and executable are absent during the current baseline recovery; the Godot commands below record prior invocations and cannot be rerun in this environment.

The custom build disables desktop integrations, including fontconfig/system-font support; it is not an official Godot release, Android export binary or visual-validation tool. Historical translation note: most Godot documentation `.po` files were temporarily moved to `/tmp/godot-recovery/doc-translations-full` during compilation, and an earlier record reported restoring/counting 17 files at that time. During the current baseline recovery, `/tmp/godot-recovery` and its `doc-translations-full` subdirectory were absent; searches found zero `.po` files under `/tmp` or in this project. Present restoration and unchanged contents cannot be verified; do not treat the historical count as current evidence. A temporary `pkg-config` stub was also used by the build and is outside this project repository.

Historical commands used from the project root (the executable is no longer present):

```sh
GODOT=/tmp/godot-recovery/godot-4.8-stable/bin/godot.linuxbsd.editor.x86_64
$GODOT --version
$GODOT --headless --editor --path . --quit
$GODOT --headless --path . --quit-after 120
$GODOT --headless --path . -s res://tests/godot/test_building_crafting.gd
$GODOT --headless --path . -s res://tests/godot/test_farming_animals.gd
$GODOT --headless --path . -s res://tests/godot/test_graphics_quality_manager.gd
$GODOT --headless --path . -s res://tests/godot/test_inventory_system.gd
$GODOT --headless --path . -s res://tests/godot/test_player_gameplay.gd
$GODOT --headless --path . -s res://tests/godot/test_save_manager.gd
$GODOT --headless --path . -s res://tests/godot/test_world_foundation.gd
```

The earlier recorded editor import, 120-frame smoke and **all seven** GDScript suites exited 0. Import printed repeated `Godot was compiled without fontconfig` system-font diagnostics even though the command succeeded. The farming suite was also reported to pass in verbose mode without warning/error or leaked-ObjectDB diagnostics after temporary candidate plots used by restore preflight were explicitly freed. These are historical test results, not reruns from the baseline recovery.

### Engine-independent checks recorded in the latest baseline-preparation report

The latest prior baseline-preparation report records the following checks as passing. They are historical report results and were **not rerun during this documentation-only recovery**:

```sh
python3 tools/validate_project.py
PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s tests/python -v
/tmp/solarworld-gdtoolkit-venv/bin/gdformat --check scripts tests/godot
/tmp/solarworld-gdtoolkit-venv/bin/gdlint scripts tests/godot
```

The report records the project validator, all **25 Python tests**, formatting check (**51 GDScript files**), and lint as passing. Those checks were not rerun during this documentation-only recovery. This recovery separately ran relative Markdown-link validation and `git diff --check` on the documentation changes; those are documentation/whitespace checks, not Godot runtime results. The earlier custom-source-build editor import, 120-frame smoke, and seven GDScript-suite results remain historical only. They do not meet official-release M5 acceptance.

## Official Godot 4.8-stable release-access follow-up

A read-only GitHub API query verified metadata for the official `4.8-stable` release, including entries for the Linux x86_64 editor archive, matching export-template archive, and `SHA512-SUMS.txt`. Release metadata confirms the listed assets; it is not the archive or checksum-manifest content.

Official asset retrieval was blocked in this environment. GitHub CLI download attempts for the editor archive and `SHA512-SUMS.txt` ended with `EOF` after redirecting to `release-assets.githubusercontent.com`, which is outside the Arena outbound allowlist. The release route also redirects to `objects.githubusercontent.com`, outside that allowlist. A probe of `downloads.godotengine.org` failed with curl exit 35 (`SSL_ERROR_SYSCALL`). No official editor archive or export-template archive was obtained.

SourceForge is outside the outbound allowlist. The access-policy check stopped before any request was sent; **SourceForge was not contacted**. No Godot mirror archive or manifest was downloaded. The official `SHA512-SUMS.txt` content was not obtained and its SHA-512 entries were never independently verified. API-reported digest metadata is not a substitute for downloading and checking the official SHA-512 manifest.

No fresh M5 Godot runtime checks were run in this recovery. M5 remains unaccepted. The earlier custom-headless results are historical only, and M6 remains out of scope. Detailed repository history provenance is recorded in `CURRENT_PROJECT_STATE.md`.

## Art pipeline status

The foundation currently uses original built-in/generated geometry and materials and contains no imported art/audio. Blender, Material Maker, Krita, FFmpeg and optional Sculta have not been selected or installed. Pin those tool versions and export presets before any future external art pipeline work. `.gitattributes` routes future large binary source assets through Git LFS; Git LFS itself was not installed in the sandbox.
