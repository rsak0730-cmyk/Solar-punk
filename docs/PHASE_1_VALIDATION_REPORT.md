# Phase 1 validation report — Godot and Android environment

**Date:** 2026-12-14 (UTC)
**Branch:** `arena/426bb461-solar-punk`
**Status:** **BLOCKED / not passed.** The pinned official Godot executable, matching export templates, Android SDK/JDK and test device are not available in this environment. The GDScript engine tests did not start during this initial Phase 1 check; no APK was produced. This report records those attempts and static evidence, not a runtime pass.

**Scope note:** A temporary custom Godot 4.8 source build and later M2/M3 headless tests were run afterward; see [`BUILD_ENVIRONMENT.md`](BUILD_ENVIRONMENT.md) and [`CURRENT_PROJECT_STATE.md`](CURRENT_PROJECT_STATE.md). They do not satisfy the official release/export-template or Android/device gate recorded here.

## 1. Requested Godot version and install investigation

The repository pins the editor to `4.8-stable`, the project feature baseline to `4.8`, and export templates to `4.8-stable` in [`tools/versions.env`](../tools/versions.env). The public Godot GitHub release API was reachable and returned the `4.8-stable` tag (published 2026-12-10) and Linux x86_64 asset `Godot_v4.8-stable_linux.x86_64.zip` (66,987,858 bytes): [release metadata](https://api.github.com/repos/godotengine/godot/releases/tags/4.8-stable).

**Installed engine version:** none. `godot`, `godot4` and `Godot` were not found on `PATH`, in the checked `/opt`, `/usr/local/bin` and `/home/user` locations, or in the usual Godot export-template directories. `godot --version` / `godot4 --version` therefore could not run. The configured version is known; no installed version can be reported.

Install routes checked:

- Local APT cache: `apt-cache policy godot4 godot godot3 godot3-server` returned no package entries/candidates.
- Official release binary: attempted the API-listed x86_64 archive from GitHub. `curl` exited **35** with `OpenSSL SSL_connect: SSL_ERROR_SYSCALL in connection to release-assets.githubusercontent.com:443`. The API metadata host was reachable, but the binary redirect endpoint was not.
- Source build feasibility: `gcc`/`g++` 12.2.0 and Python 3.11.2 exist, but `scons`, `pkg-config`, CMake/Ninja and the checked Linux development headers (X11, Xcursor, Xinerama, Xi, XRandR, OpenGL, audio, udev, D-Bus/Wayland) are absent. A source build was not attempted because its build prerequisites are missing and cannot be installed from the available package channels here.

No non-official engine binary was substituted. The matching Godot 4.8-stable export templates are also absent.

## 2. Project run and GDScript integration tests

At the time of this initial report, three GDScript test scripts were present in `tests/godot/`. Each listed command was attempted then; each stopped before project import, script parsing by Godot, or test execution because the official executable was missing (`bash: godot: command not found`, exit **127**).

| Attempt | Result |
|---|---|
| `godot --headless --editor --path . --quit` (editor import) | **Blocked — exit 127.** |
| `godot --headless --path . --quit-after 10` (run the main scene headlessly) | **Blocked — exit 127.** |
| `godot --headless --path . -s res://tests/godot/test_save_manager.gd` | **Blocked — exit 127.** |
| `godot --headless --path . -s res://tests/godot/test_graphics_quality_manager.gd` | **Blocked — exit 127.** |
| `godot --headless --path . -s res://tests/godot/test_inventory_system.gd` | **Blocked — exit 127.** |

These are **not passing engine tests**. No Godot runtime error was observable because the engine never launched; the inventory test and existing foundation tests remain unverified in Godot. No test was removed, weakened or skipped to make the suite appear green.

## 3. Engine-independent checks that did run

| Command | Result | Evidence boundary |
|---|---|---|
| `python3 tools/validate_project.py` | **PASS** — project checks passed. | Static configuration, resources and Android preset validation only; not a Godot import/export. |
| `python3 -m unittest discover -s tests/python -v` | **PASS** — 18 tests. | Python contract and tracker checks; does not execute GDScript. |
| `/tmp/solarworld-gdtoolkit-venv/bin/gdformat --check scripts tests/godot` | **PASS** — 13 files unchanged; gdtoolkit 4.8.0. | Third-party GDScript parser/formatter, not the Godot 4.8 compiler/runtime. |
| `/tmp/solarworld-gdtoolkit-venv/bin/gdlint scripts tests/godot` | **PASS** — no lint problems. | Static lint only. |
| `git diff --check` | **PASS**. | Whitespace/conflict-marker check only. |

## 4. Android export configuration and missing dependencies

Static configuration matches the repository's declared baseline:

| Setting | Configured value |
|---|---|
| Godot editor / templates | `4.8-stable` / `4.8-stable` |
| Android ABI | `arm64-v8a` |
| Mobile minimum API | 24 |
| Compatibility minimum API | 24 (Godot 4.8 export validation rejects API 21 because the Android library requires API 24) |
| Target API | 36 |
| Android Build Tools | 36.0.0 |
| Java/JDK | 17 |
| Export presets | Debug ARM64 APK and release ARM64 AAB; Gradle build enabled; Internet permission disabled |
| App ID | `com.solarworld.game` |

The repository does **not** pin an Android NDK or CMake revision. Confirm the versions required by the matching Godot 4.8 export templates before installing/configuring the toolchain.

Missing at inspection: Godot executable; matching export templates; Java/JDK 17 (`java` and `javac`); Android SDK (`ANDROID_HOME`/`ANDROID_SDK_ROOT` unset, no checked SDK directory); `sdkmanager`; platform tools/`adb`; Android platform/build-tools payloads (API 36 / Build Tools 36.0.0); `aapt`, `apksigner` and `zipalign`; system `gradle`; and an emulator or physical Android device. `JAVA_HOME`, `ANDROID_NDK_HOME` and `ANDROID_NDK_ROOT` are also unset. No release keystore was supplied/configured.

Both export-wrapper attempts stopped at the missing engine check:

- `python3 tools/export_android.py --renderer mobile --configuration debug` — **exit 2**, “Godot was not found.”
- `python3 tools/export_android.py --renderer compatibility --configuration debug` — **exit 2**, “Godot was not found.”

No Mobile APK, Compatibility APK or AAB exists under the expected `build/android/` output paths. Export configuration is statically present; export itself has not been tested.

## 5. Gate decision and next action

Phase 1 remains **Implemented—unverified / BLOCKED**. The next required action is to provide an approved Godot 4.8-stable binary and matching templates plus the pinned JDK/Android toolchain, then rerun the editor import, headless project run, all current GDScript tests, and both debug APK exports. Install and smoke-test on the declared real Android device range before claiming Android compatibility. An APK build alone would not establish device compatibility.

The official Phase 1 release/device gate remains blocked. The original broader M2 inventory/save proposal is retained in [`MILESTONE_2.md`](MILESTONE_2.md); the separately authorized Playable World Foundation (M2) and M3 gameplay slices are recorded in their own documents and do not close this gate. No parity row is Complete from this report.
