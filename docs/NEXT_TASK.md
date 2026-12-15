# Next Task: Human Review of M5 Farming and Animals

**Current bounded state:** M5 is implemented as an original SolarWorld farming/animal prototype on `arena/426bb461-solar-punk`. The repository exposes only the root README commit at `0c14e8777b8b470557aa50ef6add98656f507c67`; no M1–M4 commit history was recovered. This full-project baseline records the source snapshot without reconstructing missing milestones (see [`REPOSITORY_BASELINE.md`](REPOSITORY_BASELINE.md)). M5 adds soil/crop systems, manual watering and raincatch storage, harvest pickups, basket storage, a Mossback Forager behavior/care loop, one Forager Meal recipe, island persistence, and keyboard/mobile Farm-panel entry points. **M5 is not accepted; the implementation is at human review. Do not start M6.**

## Validation evidence and remaining gates

- Re-run during baseline preparation: `python3 tools/validate_project.py`, all 25 Python tests, `gdformat --check` (51 files unchanged), `gdlint`, `git diff --check`, and `git diff --cached --check` pass. Whitespace checks cover the final staged baseline path set.
- Historical validation records report a custom Godot `4.8.stable.custom_build` editor import, 120-frame smoke, and seven-suite pass: building/crafting, farming/animals, graphics quality, inventory, player gameplay, SaveManager, and world foundation. The temporary editor/source tree is absent from the current environment, so those Godot checks were not rerun for the baseline snapshot.
- The custom editor was built from Godot 4.8-stable source because the official release download failed with curl exit 35 (`SSL_ERROR_SYSCALL`). It was not an official release/export binary. Its import reportedly emitted nonfatal fontconfig-disabled system-font diagnostics.
- Android export/device acceptance, rendered visual review, physical touch/safe-area behavior, Mobile/Vulkan rendering and performance remain unverified. No APK/AAB was generated. No parity row is Complete.

See [`MILESTONE_5.md`](MILESTONE_5.md), [`CURRENT_PROJECT_STATE.md`](CURRENT_PROJECT_STATE.md), [`DEVELOPMENT_ROADMAP.md`](DEVELOPMENT_ROADMAP.md), [`FEATURE_PARITY_TRACKER.md`](FEATURE_PARITY_TRACKER.md), [`KNOWN_ISSUES.md`](KNOWN_ISSUES.md), [`BUILD_ENVIRONMENT.md`](BUILD_ENVIRONMENT.md), and [`REPOSITORY_BASELINE.md`](REPOSITORY_BASELINE.md) for scope and evidence.

## Review boundaries

Review stable plot/animal IDs and payload validation; starter-kit accounting; crop growth, watering and harvest conservation; safe plot/animal/building placement; animal invitation and care; cistern/basket inventory behavior; Farm-panel keyboard/mobile routing; island runtime restore defaults for M2/M3/M4 data; and the bounded prototype catalogues. Current source catalogues and detailed reference behavior remain pending. M5 does not include survival stats, weather/offline growth, automated irrigation, a cooking station, additional species, Android acceptance or complete parity.

## After review

Wait for the user's review and decision. Apply only requested M5 corrections on this same branch. Update the validation record if any code or test changes are made. **Do not begin M6 or unrelated gameplay systems without explicit user approval.**
