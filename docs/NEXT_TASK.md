# M7 Automation & Fishing — Validation Handoff

**Active branch:** `arena/426bb461-solar-punk`, based on `main` commit `0c14e8777b8b470557aa50ef6add98656f507c67`. The M7 UI code follow-up is `ba559ac9ecc52dcdd1238e582ac4539aecaafeec`; test-strengthening head is `21b175545cfda38c9dd817f48dba47e74e9fe61c`; M6 baseline is `d4aa8ebc54c3ec87f4b632980a8691f1339502cf`.

## Current state

The bounded M7 prototype integrates finite location-specific fishing, manual catches and powered Fishing Drone delivery, finite-source transport drones, filters/routes/scheduling, bounded cargo and Resource Depots, a powered finite-cistern sprinkler, island save/restore, and the HUD/F8 Automation panel. M1–M6 snapshots without M7 payloads restore with safe defaults. Follow-up device-ergonomics work adds larger touch targets, safe-area-aware HUD action placement, readable touch labels, mutually exclusive right-side panels, keyboard focus/escape handling, and accessible names/descriptions/label relationships/live status properties. New items, locations, loot, building IDs, visuals, route rules, ranges, schedules, capacities and sprinkler behavior remain provisional SolarWorld prototype content—not Solarpunk 1.4 parity claims. M8/Phase 9 and unrelated work remain out of scope.

A first run on the follow-up UI commit, [49819163580](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49819163580), found two schedule `SpinBox` controls that had accessible names/descriptions but lacked keyboard focus. Both now explicitly use `FOCUS_ALL`; exact-head run [49819557368](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49819557368) passed on the corrected UI code. Test-only commit `21b175545cfda38c9dd817f48dba47e74e9fe61c` then tightened the focus assertions to require `FOCUS_ALL` for all interactive Automation/mobile controls. Exact-head run [49821772371](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49821772371) passed the full official workflow:

- project validator, Python tests, GDScript formatter and linter;
- official Godot 4.8-stable import and 120-frame main-scene smoke;
- all eleven Godot suites, covering the existing M1–M6 regression set and M7 automation/fishing;
- M5/M6/M7 capture and layout assertions;
- Android debug APK export, archive/signature/package-ID/ABI verification, and upload.

The verified Android artifact is `17011398337` (76,456,848 bytes), package ID `com.solarworld.game`, ABI `arm64-v8a`. Initial APK-export attempts hit Gradle dependency-resolution failures; an exact-head rerun passed without code changes. This is a CI debug APK, not a physical installation or release build.

Locally, `tools/validate_project.py`, all 27 Python tests, `gdformat --check scripts tests/godot`, `gdlint scripts tests/godot`, `gdparse` on all eight changed GDScript files, and `git diff --check` passed. No local Godot executable, Android SDK/JDK, emulator, `adb`, or physical device is available; official CI supplied current engine and APK evidence.

## Visual evidence boundary

The tracked M7 desktop (1280×720) and compact (640×480) captures were approved by the user; do not repeat their visual review. Exact-head run 49821772371 generated new capture artifacts and passed the layout assertions, but those generated images were not published or reviewed. The approval applies only to the already tracked PNGs. Synthetic viewport assertions, Godot accessibility-property checks, and APK verification do not establish physical touch ergonomics, OS safe-area reporting, TalkBack/VoiceOver announcements, WCAG conformance, renderer compatibility, or device performance.

Six deterministic gameplay-test viewports (480×320, 640×360 with expanded margins, 640×480, 800×480, 1280×720, and 1920×1080) check 48-unit action targets, safe-area bounds and pairwise non-overlap. Panel/hud tests cover accessible property contracts, focus restoration, Escape-close and panel transitions. These are useful regressions, not device acceptance.

## Open acceptance gates

- Physical Android touch, cutout/safe-area, screen-reader/assistive-technology, performance, thermal and battery checks.
- Compatibility-renderer build/device matrix and release AAB/signing.
- Broader source-catalogue and feature-parity work; M7 prototype rules remain explicitly provisional.
- Offline/suspend behavior, long-session/fault-injection coverage, and the broader Phase 8 requirements.

No M7 parity row or roadmap phase is marked Complete. CI gates for this bounded code slice pass; the remaining items are real device/source/release acceptance gaps, not a current CI blocker. Do not infer sign-off for later screenshots or mark M7 complete without evidence for every required gate.

## Relevant files

- `scripts/automation/`, `scripts/fishing/`, `scripts/world/island_feature_services.gd`, `scripts/world/island_scene.gd` — runtime, lifecycle, simulation and persistence.
- `scripts/ui/automation_management_panel.gd`, `scripts/ui/foundation_hud_accessibility.gd`, `scripts/ui/mobile_controls.gd` — Automation panel, HUD launcher behavior and touch/accessibility changes.
- `tests/godot/test_automation_fishing.gd`, `tests/godot/automation_panel_draft_test.gd`, `tests/godot/test_player_gameplay.gd`, `tests/godot/capture_m7_automation_panel.gd` — runtime, accessibility/focus, synthetic mobile layout and screenshot assertions.
- `tools/validate_project.py`, `tests/python/`, `.github/workflows/m5-validation.yml`, `tools/ci/verify_android_apk.sh` — static, official engine and APK validation.
- `docs/MILESTONE_7_AUTOMATION_AND_FISHING.md`, `docs/DEVELOPMENT_ROADMAP.md`, `docs/FEATURE_PARITY_TRACKER.md`, `docs/CURRENT_PROJECT_STATE.md` — scope, evidence boundaries and status.
