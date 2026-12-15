# Next Task: Human Review of M5 Farming and Animals

**Current bounded state:** M5 is implemented as an original SolarWorld farming/animal prototype on `arena/426bb461-solar-punk`. The original checkout was shallow at root commit `0c14e8777b8b470557aa50ef6add98656f507c67` and lacked the remote baseline object, while a separate bare clone verified remote commit `c87ee82defe637c2301642826f813d0b32ab7e3a` and tree `ff387391637ec43b1370862fd558112c63c79378`. The original checkout and recovery archive were preserved; the history discrepancy was not integrated. Commit `f618821fa9c0f1c0f4b4ad119a2282b58a555e6f` remains unavailable and was not recreated. This full-project baseline records a source snapshot without reconstructing missing milestones (see [`REPOSITORY_BASELINE.md`](REPOSITORY_BASELINE.md)). M5 adds soil/crop systems, manual watering and raincatch storage, harvest pickups, basket storage, a Mossback Forager behavior/care loop, one Forager Meal recipe, island persistence, and keyboard/mobile Farm-panel entry points. **M5 is not accepted; the implementation is at human review. Do not start M6.**

## Validation evidence and remaining gates

- The latest prior baseline-preparation report records `python3 tools/validate_project.py`, all 25 Python tests, `gdformat --check` (51 files unchanged), and `gdlint` as passing. These are historical engine-independent results; they were not rerun during this documentation-only recovery and do not replace Godot runtime checks.
- Read-only GitHub metadata verified the official Godot `4.8-stable` release. Official asset downloads were blocked by outbound restrictions and ended with EOF after redirecting to a disallowed release-asset host; the official download-endpoint probe returned curl exit 35 (`SSL_ERROR_SYSCALL`). SourceForge was not contacted because it is outside the allowlist; no request was sent. No mirror archive or manifest was downloaded, and the SHA-512 manifest was never independently verified.
- No fresh M5 editor import, main-scene smoke, or GDScript runtime suite was run in this recovery. Earlier custom-headless results remain historical only, not official-release evidence. Android export/device acceptance, rendered visual review, physical touch/safe-area behavior, Mobile/Vulkan rendering and performance remain unverified. No APK/AAB was generated. No parity row is Complete.
- This six-file documentation update is uncommitted and unpushed, pending human review of the exact diff. Do not commit or push it before approval.

See [`MILESTONE_5.md`](MILESTONE_5.md), [`CURRENT_PROJECT_STATE.md`](CURRENT_PROJECT_STATE.md), [`DEVELOPMENT_ROADMAP.md`](DEVELOPMENT_ROADMAP.md), [`FEATURE_PARITY_TRACKER.md`](FEATURE_PARITY_TRACKER.md), [`KNOWN_ISSUES.md`](KNOWN_ISSUES.md), [`BUILD_ENVIRONMENT.md`](BUILD_ENVIRONMENT.md), and [`REPOSITORY_BASELINE.md`](REPOSITORY_BASELINE.md) for scope and evidence.

## Review boundaries

Review stable plot/animal IDs and payload validation; starter-kit accounting; crop growth, watering and harvest conservation; safe plot/animal/building placement; animal invitation and care; cistern/basket inventory behavior; Farm-panel keyboard/mobile routing; island runtime restore defaults for M2/M3/M4 data; and the bounded prototype catalogues. Current source catalogues and detailed reference behavior remain pending. M5 does not include survival stats, weather/offline growth, automated irrigation, a cooking station, additional species, Android acceptance or complete parity.

## After review

Wait for the user's review and decision. Apply only requested M5 corrections on this same branch. Update the validation record if any code or test changes are made. **Do not begin M6 or unrelated gameplay systems without explicit user approval.**
