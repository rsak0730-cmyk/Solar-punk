# Current Project State

Last updated: **2026-12-14**. M6 renewable-energy implementation is active on branch `arena/426bb461-solar-punk`, based on `main` commit `0c14e8777b8b470557aa50ef6add98656f507c67`. The exact-head M6 workflow passed official Godot import and smoke, but its ten-suite step failed with exit code 4; M6 is **not yet accepted**. Do not start M7.

## Evidence boundary

- M5 was validated separately on exact baseline `78e882fe6ba2cd20c037651d069f94ed00c50fe8`. GitHub Actions run [49722818418](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49722818418) passed the seven existing Godot suites, rendered screenshot capture, Android debug APK export, and APK verification after an earlier Gradle Kotlin-plugin resolution failure. The three 1280×720 M5 screenshots were reviewed. This is historical M5 evidence, **not** M6 validation.
- The first exact-head M6 workflow run [49749888156](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49749888156) on `d0499d78402fe3d6075ad4ce8c442dc2a4c386ed` passed official Godot 4.8 import and the 120-frame main-scene smoke, but the combined ten-suite step failed with exit code 4. The old fail-fast step did not surface the failing suite; screenshot and APK steps were skipped. No M6 suite, screenshot or APK pass is claimed. The workflow now reports per-suite diagnostics for the next run.
- There is no local `godot`/`godot4` executable. Use the pinned official Godot 4.8-stable and Android tooling; a successful suite/screenshot/APK run is still required.
- M6 formatter/linter, Python/static checks, `git diff --check`, official Godot import/smoke/suites, screenshot review and APK verification are tracked as separate gates. Do not infer rendered correctness, Android-device behavior, or parity completion from source presence.

## M4–M5 foundation retained

- The project remains an original Android-first, offline single-player SolarWorld. The repository's recoverable Git history starts at `0c14e8777b8b470557aa50ef6add98656f507c67`; it does not reconstruct missing M1–M4 commits.
- M4 provides four original building definitions, free/grid placement, validation, costs/refunds, dismantling, two recipes, atomic inventory transactions and active-island structure persistence.
- M5 adds a bounded original prototype: two soil/crop definitions, farm plots, planting/growth/watering/harvest pickups, a raincatch cistern, basket storage/starter kit, one Mossback Forager care/invitation/truffle loop, save state and keyboard/mobile Farm panel.
- The M5 CI result does not cover physical Android touch/safe areas, device performance, release AAB/signing, or source-complete parity. These remain open release gates.

## M6 renewable-energy implementation

- Five original energy-enabled structures are registered in the nine-building catalogue: Solar Panel, Wind Turbine, Battery Bank, Wireless Power Relay and Smart Workbench. A Conductive Coil item/recipe powers the relay crafting loop.
- `RenewableEnvironment` provides island-seeded weather/wind and a 600-second day; `IslandEnergyRuntime` computes solar/wind output, wireless topology, deterministic consumer dispatch, battery limits/efficiency, device status and energy serialization.
- The Smart Workbench is a real power-gated consumer. Craft selection and confirmation recheck power; loss before confirmation is designed to preserve inventory. The implementation does not yet include nearby enabled-chest toggles, placement/range previews, hydropower, cabled connectors or logic devices.
- Island energy schema 1 is nested under the existing island `energy` runtime key. Battery records and environment state are preflight-validated; old snapshots with no energy state receive defaults. The SaveManager envelope and gameplay snapshot schema are unchanged.
- The HUD adds live generation/consumption/storage/network/weather/device information and an optional wireless-link visualization. A responsive energy management panel has focused text/UI tests.
- New M6 suites cover environment, generation, storage, atomic/multi-consumer dispatch, relay connectivity, persistence/malformed restore, powered crafting and HUD state. The exact-head workflow attempted the suite step but exited 4 before exposing a per-suite result; screenshot capture did not run. No M6 suite pass or rendered screenshot is claimed.

## Current validation status

| Gate | Current status |
|---|---|
| Project validator and Python contracts | **PASS** — `tools/validate_project.py` and all 26 Python tests on the current worktree. |
| GDScript format/lint | **PASS** — 64 files unchanged by `gdformat --check`; `gdlint` reports no problems. |
| Whitespace and resources | **PASS** — validator resolves project resources; `git diff --check`, trailing-whitespace scan across 143 text files, and relative Markdown-link scan (86 links) are clean. |
| Godot 4.8 editor import and 120-frame main-scene smoke | **PASS** on M6 commit `d0499d7` in run [49749888156](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49749888156). |
| Godot regression suites | **FAILED / unresolved** — the combined ten-suite step exited 4; the failing suite was not exposed. The diagnostic workflow rerun must identify and resolve it; no M6 suite pass is recorded. |
| M6 rendered screenshot | **Pending** — workflow stopped at the suite failure, so no current-head screenshots were generated or reviewed. |
| Android debug APK | M5 exact-head workflow passed; M6 export/verification was skipped after the suite failure. |
| Physical Android, Compatibility renderer, AAB/release signing, touch/safe-area, performance/thermal/battery | **Open; not covered by the M5 or M6 headless/CI gates.** |
| Feature parity | No feature row or roadmap phase is marked Complete. Current reference catalogues and platform scope remain open. |

See [`MILESTONE_6_RENEWABLE_ENERGY.md`](MILESTONE_6_RENEWABLE_ENERGY.md), [`DEVELOPMENT_ROADMAP.md`](DEVELOPMENT_ROADMAP.md), [`FEATURE_PARITY_TRACKER.md`](FEATURE_PARITY_TRACKER.md), [`BUILD_ENVIRONMENT.md`](BUILD_ENVIRONMENT.md), and [`NEXT_TASK.md`](NEXT_TASK.md).
