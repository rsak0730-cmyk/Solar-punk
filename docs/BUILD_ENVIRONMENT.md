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
| Android Build Tools | 36.1.0 |
| Android NDK | 29.0.14206865 |
| Android CMake | 3.22.1 |
| Java/JDK | 17 |
| Primary renderer | Godot Mobile |
| Separate compatibility renderer | Godot Compatibility (`gl_compatibility`) |
| Default orientation | Landscape |

Two Android presets are maintained: `Android - ARM64 APK` for debug APK testing and `Android - ARM64 AAB` for release-format app bundles. Both use the Android Gradle build so the pinned min/target SDK overrides are valid. No network permission is requested. Signing keys are not included; configure release signing locally before making an AAB intended for distribution. The SVG application icon and Godot boot-splash background color are original project assets; store artwork and a production splash composition remain future work.

Configure Android SDK and JDK paths in Godot Editor Settings → Export → Android, or set up equivalent paths in the Godot command-line environment. No Android SDK/JDK/NDK, export templates, emulator or device is available in this sandbox.

## Official-release cloud validation

`.github/workflows/m5-validation.yml` runs on pushes, pull requests, and manual dispatch. It installs the pinned Python/JDK/Android toolchain, downloads only the official Godot `4.8-stable` Linux editor and matching export-template archive, verifies the official `SHA512-SUMS.txt` against its pinned GitHub-release SHA-256 and checks both archives against that manifest, then installs the matching Android Gradle source template. It runs the project validator, Python tests, GDScript formatter/linter, editor import, 120-frame main-scene smoke, all seven Godot suites, and a debug APK export. The project enables ETC2/ASTC texture imports so the Android preset's required texture-compression feature is available during export. The APK is checked for ZIP integrity, signing, package ID, and `arm64-v8a` libraries before upload as a workflow artifact. A rendered main-scene screenshot is attempted under Xvfb/software Vulkan when the runner supports it; screenshot capture is best effort and is not a substitute for device testing or visual review.

### M5 hosted validation checkpoint and visual-review status

[Actions run 49707387497](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49707387497) completed successfully on commit `9480951700a28f373a33102ff149416d75e4dc8c`. The official Godot 4.8 asset/checksum verification, editor import, 120-frame smoke test, all seven Godot suites, debug APK export, APK structure/signature/package-ID/ABI verification, and artifact upload all passed.

The run uploaded APK artifact `solarworld-android-debug-apk-9480951700a28f373a33102ff149416d75e4dc8c` (artifact ID `16957662364`, 74,453,993 bytes). The run's `head_sha` is the same full commit hash and the artifact name embeds it, so the verified APK artifact corresponds to that commit. It also uploaded main-scene screenshot artifact `solarworld-main-scene-screenshot-9480951700a28f373a33102ff149416d75e4dc8c` (artifact ID `16958465897`, 483,495 bytes).

The screenshot artifact could not be downloaded into this sandbox: `gh run download` terminated with `EOF` while following GitHub's signed artifact URL to `productionresultssa2.blob.core.windows.net`, which is outside the sandbox's outbound-host allowlist. The image was therefore **not opened or visually inspected**. Terrain rendering, player visibility, HUD/UI placement, text readability, clipping, lighting, and overall presentation remain unassessed; no visual defects or lack of defects are claimed. The workflow captured only the main scene: no farming/animal-interaction screenshots were captured or reviewed. The automated farming/animal suite is runtime-test evidence, not visual-review evidence. M5 visual acceptance remains pending; do not begin M6 until the screenshot can be reviewed and any resulting findings addressed.

Godot and Android export toolchain pins are sourced from `tools/versions.env`; the Build Tools pin is 36.1.0, matching Godot 4.8's documented Android setup recommendation. Workflow actions are pinned to immutable commit SHAs. The exported debug APK is a validation artifact, not a store-ready release. A successful cloud build cannot establish physical-device behavior, touch comfort, thermal performance, or battery use.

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

An initial probe of the official `downloads.godotengine.org` release endpoint failed with curl exit 35 (`SSL_ERROR_SYSCALL`); matching official export templates were unavailable. As a limited validation workaround, the official `4.8-stable` source archive was downloaded from `codeload.github.com` to `/tmp/godot-recovery/godot-4.8-stable`. SCons 4.11.1 and `zstandard` were installed in a temporary environment. After two `-j1` builds timed out at 30 minutes, the third source build completed with exit 0 in 1:01:17 and produced `bin/godot.linuxbsd.editor.x86_64`, reporting `4.8.stable.custom_build`. At the earlier baseline-recovery checkpoint, this temporary source tree and executable were absent; the commands below preserve historical invocations. A separate custom source build from the same official tag is recorded in the later M5 validation follow-up.

The custom build disables desktop integrations, including fontconfig/system-font support; it is not an official Godot release, Android export binary or visual-validation tool. Historical translation note: most Godot documentation `.po` files were temporarily moved to `/tmp/godot-recovery/doc-translations-full` during compilation, and an earlier record reported restoring/counting 17 files at that time. At the earlier baseline-recovery checkpoint, `/tmp/godot-recovery` and its `doc-translations-full` subdirectory were absent, and no `.po` files were found in the then-inspected locations. The later M5 build used a separate source tree and staged/restored its own 17 translation files, as recorded below; this does not verify the earlier recovery tree. A temporary `pkg-config` stub was also used by the build and is outside this project repository.

Earlier custom-build commands used from the project root (historical; the executable at this path is no longer present):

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

The latest prior baseline-preparation report records the following checks as passing. They were historical and were **not rerun during that earlier documentation-only recovery**; fresh follow-up results are recorded below.

```sh
python3 tools/validate_project.py
PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s tests/python -v
/tmp/solarworld-gdtoolkit-venv/bin/gdformat --check scripts tests/godot
/tmp/solarworld-gdtoolkit-venv/bin/gdlint scripts tests/godot
```

The report records the project validator, all **25 Python tests**, formatting check (**51 GDScript files**), and lint as passing. Those checks were not rerun during the earlier documentation-only recovery; the M5 follow-up below reran them and records current results. That earlier recovery separately ran relative Markdown-link validation and `git diff --check`; those are documentation/whitespace checks, not Godot runtime results. The earlier custom-source build's import, 120-frame smoke and seven-suite results remain historical for that earlier run. The later follow-up below provides fresh custom-source results, but neither custom build satisfies official-release M5 acceptance.

## Official Godot 4.8-stable release-access follow-up

A read-only GitHub API query verified metadata for the official `4.8-stable` release, including entries for the Linux x86_64 editor archive, matching export-template archive, and `SHA512-SUMS.txt`. Release metadata confirms the listed assets; it is not the archive or checksum-manifest content.

Official asset retrieval was blocked in this environment. GitHub CLI download attempts for the editor archive and `SHA512-SUMS.txt` ended with `EOF` after redirecting to `release-assets.githubusercontent.com`, which is outside the Arena outbound allowlist. The release route also redirects to `objects.githubusercontent.com`, outside that allowlist. A probe of `downloads.godotengine.org` failed with curl exit 35 (`SSL_ERROR_SYSCALL`). No official editor archive or export-template archive was obtained.

SourceForge is outside the outbound allowlist. The access-policy check stopped before any request was sent; **SourceForge was not contacted**. No Godot mirror archive or manifest was downloaded. The official `SHA512-SUMS.txt` content was not obtained and its SHA-512 entries were never independently verified. API-reported digest metadata is not a substitute for downloading and checking the official SHA-512 manifest.

At the earlier baseline-recovery checkpoint, no fresh M5 Godot runtime checks had run; the later M5 validation follow-up below records fresh custom-source headless checks. M5 remains unaccepted, and M6 remains out of scope. Detailed repository history provenance is recorded in `CURRENT_PROJECT_STATE.md`.

## M5 validation follow-up — 2026-12-14

### Official release assets: still blocked

GitHub API metadata for Godot `4.8-stable` lists the Linux x86_64 editor (66,987,858 bytes; advertised SHA-256 `df6cc1aa1dab73ae61bfe9607a4cbcd8e9d8312f1c2792bc7234c2c3bb3b8893`), export templates (1,351,038,273 bytes; `b8469c093e25fab3b78c8e3e12474cd962550116ba363eac7bb83adc9c730c78`), and `SHA512-SUMS.txt` (5,559 bytes; `e569114d7006b63d3c95b1a6bd14afa81c71d01c35612454b45c88d66d8a7d61`). These are API-advertised SHA-256 digests and sizes, not downloaded or independently verified file content. Requests to the approved `github.com` release URLs returned HTTP 302 redirects to `objects.githubusercontent.com`, outside the outbound allowlist; earlier API asset attempts also terminated at a disallowed release-asset host. Dropbox filename-only searches for `Godot_v4.8-stable` and `Godot 4.8` (zip/tpz/txt) returned no matches. No official editor, export-template archive, or checksum manifest bytes were obtained. No SHA-512 manifest entries or official archive checksums were verified. SourceForge was not contacted.

### Verified source-derived custom headless build (not an official release binary)

- GitHub API reported the upstream `4.8-stable` commit `6b1d9928daae3867beddb1110a99468b4b09cf34` with a valid verified commit signature. The local `4.8-stable` tag resolved to that exact commit; `git fsck --full --no-reflogs --connectivity-only` passed, and the source worktree was clean after restoring temporarily excluded translation files.
- SCons 4.11.1 and zstandard 0.26.0 were installed in a temporary Python environment from PyPI. GCC/G++ 12.2 built the editor from this verified source commit. A first `-j2` attempt was killed for memory use; the successful build used `-j1`. Seventeen upstream `doc/translations/*.po` files (about 154 MiB) were temporarily moved out to avoid the generated 127 MiB `doc_translations.gen.cpp` exceeding the sandbox memory limit, then all 17 files were restored. The generated build source omits those documentation translations.
- Successful build command (run from `/tmp/solarworld-godot-4.8-source`):

  ```sh
  PATH="/tmp/solarworld-build-shims:$PATH" /tmp/solarworld-godot-build-venv/bin/scons -j1 platform=linuxbsd target=editor arch=x86_64 use_static_cpp=no debug_symbols=no optimize=speed fast_unsafe=yes accesskit=no sdl=no fontconfig=no alsa=no pulseaudio=no dbus=no speechd=no udev=no x11=no wayland=no libdecor=no
  ```

- The output `/tmp/solarworld-godot-4.8-source/bin/godot.linuxbsd.editor.x86_64` reports `4.8.stable.custom_build.6b1d9928d`; SHA-256: `149248c046f452ee45dc4237c6d8c3ef122400a1fe2fec8edba6fd8bdbcf3443`. It is a custom source build, **not** the official release binary; it omits X11/Wayland, fontconfig/system fonts, audio backends, SDL, AccessKit and documentation translations. Do not use it as official export/Android/visual acceptance evidence.
- Validation commands, run from the project checkout:

  ```sh
  GODOT=/tmp/solarworld-godot-4.8-source/bin/godot.linuxbsd.editor.x86_64
  PROJECT=/tmp/solarworld-phase3.vhDPMM/working
  "$GODOT" --headless --editor --path "$PROJECT" --quit
  "$GODOT" --headless --path "$PROJECT" --quit-after 120
  for suite in building_crafting farming_animals graphics_quality_manager inventory_system player_gameplay save_manager world_foundation; do
    "$GODOT" --headless --path "$PROJECT" -s "res://tests/godot/test_${suite}.gd"
  done
  ```

- On `/tmp/solarworld-phase3.vhDPMM/working`, headless editor import exited 0, main-scene smoke with `--quit-after 120` exited 0, and all seven `tests/godot/test_*.gd` suites exited 0. Import emitted only the expected `Godot was compiled without fontconfig` diagnostics; no project parser/runtime errors, suite warnings or leak diagnostics were found. Suite logs are in `/tmp/solarworld-m5-test_*.log` for this sandbox session.
- The player/world and farming suites exercise automated touch-routing and responsive-panel assertions, but no rendered visual review or physical touch test was possible. `DISPLAY`/`WAYLAND_DISPLAY`, Xvfb, Java/JDK, Android SDK/NDK, `adb`, emulator, physical device and official export templates are absent. No APK/AAB was produced.

## Art pipeline status

The foundation currently uses original built-in/generated geometry and materials and contains no imported art/audio. Blender, Material Maker, Krita, FFmpeg and optional Sculta have not been selected or installed. Pin those tool versions and export presets before any future external art pipeline work. `.gitattributes` routes future large binary source assets through Git LFS; Git LFS itself was not installed in the sandbox.
