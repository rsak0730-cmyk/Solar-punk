# M7 Automation & Fishing — Active Validation Handoff

**Active branch:** `arena/426bb461-solar-punk`, based on `main` commit `0c14e8777b8b470557aa50ef6add98656f507c67`. M7 started from the M6 code baseline `d4aa8ebc54c3ec87f4b632980a8691f1339502cf`.

## Current state

M7 prototype integration is implemented across finite location-specific fishing, manual catches and Fishing Drone delivery, finite-source transport drones, filters/routes/scheduling, bounded cargo and Resource Depots, a powered finite-cistern sprinkler, island save/restore and the HUD/F8 Automation panel. M1–M6 snapshots without the M7 payloads are intended to restore with safe M7 defaults. New items, locations, loot, building IDs, visuals, route rules, ranges, schedules, capacities, and sprinkler behavior are provisional SolarWorld prototype content—not Solarpunk 1.4 parity claims. M8/Phase 9 and unrelated feature work remain out of scope.

The expanded `tests/godot/test_automation_fishing.gd` is included in the official workflow suite loop; `tests/godot/capture_m7_automation_panel.gd` captures desktop and compact live-panel screenshots when rendering is available. A full M7 diff review has been completed, covering persistence preflight/restore order, lifecycle wiring, task/water accounting, responsive layout, test fixtures and workflow capture handling. Review fixes restored the documented F8 binding, persisted partial fishing timer changes, tightened depot-state validation, made powered test/capture fixtures deterministic with solar generation, and reconstruct in-flight drone visuals from saved travel progress. Initial exact-head run [49788756786](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49788756786) on `7ea33a1c226322c69ad7d3fefc5724f35737acc5` passed import and the 120-frame smoke but failed the suite loop: the M7 test declared a non-constant `PackedStringArray`, M4/M6 tests expected nine rather than thirteen building definitions, and Wireless Relay visuals set `radial_segments` on a `TorusMesh`. These are fixed in the current worktree but not rerun. M7 screenshots/review and Android export/verification are pending. There is no local Godot executable; an earlier official 4.8 download attempt failed at GitHub's redirected asset host. Historical M6 workflow [49755459797](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49755459797) is not M7 evidence.

## Passed local checks

- `PYTHONDONTWRITEBYTECODE=1 python tools/validate_project.py`
- `PYTHONDONTWRITEBYTECODE=1 python -m unittest discover -s tests/python -p 'test_*.py' -v` — all 27 tests passed.
- `.venv/bin/gdformat --check scripts tests/godot` — 78 files unchanged.
- `.venv/bin/gdlint scripts tests/godot` — no problems.
- Workflow YAML parsed with PyYAML `BaseLoader`; eleven-suite, independent M7 capture, and APK-verification steps were confirmed.
- `git diff --check` — passed.

These static checks do not replace Godot, Android, screenshot, or human visual validation.

## Immediate next steps

1. **Completed:** audited every tracked and new M7 file, including persistence preflight/restore order, lifecycle wiring, source/cargo/water accounting, route and sprinkler edge tests, responsive UI, and capture/workflow shell handling. The `_smoothstep` discrepancy was resolved: the former helper is removed and its exact clamped smoothstep formula is inlined at the call site. Also decoupled M7 screenshot capture from success of the unrelated main-scene screenshot step.
2. **Completed after the first CI failure fixes:** the validator, all 27 Python tests, GDScript format/lint across 78 files, whitespace check, and workflow YAML/suite/capture/APK-step inspection pass.
3. Commit and push the fixes and evidence updates only to the active branch, then dispatch the official Godot 4.8 workflow on that exact head. Require import, 120-frame smoke, all eleven Godot suites, desktop/compact M7 captures with human visual review, Android debug APK export, and APK structure/signature/package/ABI verification. Fix any remaining failures and rerun on the exact final head; do not cite historical M5/M6 evidence as M7 acceptance.
4. Keep physical Android/touch/safe-area/performance, Compatibility renderer, AAB/release signing, broader source catalogues/parity, offline simulation, and unimplemented Phase 8 requirements explicitly open. Do not claim any milestone or tracker row Complete solely because static checks or CI pass.

## Relevant files

- `scripts/automation/`, `scripts/fishing/`, `scripts/world/island_feature_services.gd`, `scripts/world/island_scene.gd` — runtime, lifecycle, simulation and persistence.
- `scripts/ui/automation_management_panel.gd`, `tests/godot/test_automation_fishing.gd`, `tests/godot/automation_panel_draft_test.gd`, `tests/godot/capture_m7_automation_panel.gd` — UI, integration coverage and screenshot harness.
- `tools/validate_project.py`, `tests/python/test_project_contracts.py`, `.github/workflows/m5-validation.yml` — static and official validation wiring.
- `docs/MILESTONE_7_AUTOMATION_AND_FISHING.md`, `README.md`, `docs/DEVELOPMENT_ROADMAP.md`, `docs/FEATURE_PARITY_TRACKER.md`, `docs/CURRENT_PROJECT_STATE.md` — scope, evidence boundaries and status.
