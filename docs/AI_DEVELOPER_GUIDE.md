# AI Developer Guide

## Non-negotiable workflow

- Work on the current Arena branch only. Preserve repository structure, working code, documentation and history. Do not reset/recreate the project or discard changes.
- Implement one bounded milestone at a time. Do not begin the next milestone before the current one is reviewed.
- Inspect existing code and acceptance criteria before changes. Use built-in Godot capabilities unless a dependency is justified and inspected.
- Use original code and art or assets with compatible, recorded licenses. Keep single-player offline; multiplayer is a later phase.
- Add meaningful tests. Report static checks, Python tests, Godot import/runtime tests, export tests and real-device tests as distinct evidence levels. Never imply an unrun test passed.
- Update `docs/FEATURE_PARITY_TRACKER.md` conservatively; only mark **Complete** after its defined acceptance criteria pass.
- At milestone end, run available checks, examine the entire diff/status, fix actionable issues, update the permanent state documents, and commit only verified work. Report the commit hash and remaining blockers.

## Project guardrails

- Engine pin is Godot 4.8-stable (see `tools/versions.env`); Android ARM64/offline single-player is the first-release direction. Mobile/Vulkan is the normal renderer; Compatibility is an isolated fallback export path. Do not claim Android support from a desktop/static check.
- Keep new systems modular and reusable. Preserve graphics-tier/adaptive manager and local saves. Avoid networking, gameplay dependencies, proprietary reference content, and unrelated subsystems.
- `docs/TECHNICAL_SPECIFICATION.md`, `docs/FEATURE_PARITY_TRACKER.md`, `docs/DEVELOPMENT_ROADMAP.md`, `docs/BUILD_ENVIRONMENT.md` and milestone records are the sources of project scope and tooling requirements. `docs/CURRENT_PROJECT_STATE.md`, `docs/KNOWN_ISSUES.md`, `docs/ARCHITECTURE_DECISIONS.md` and `docs/NEXT_TASK.md` are continuity records that must agree with actual repo/test evidence.
- If Godot is not installed, investigate only supported, safe ways to recover the pinned runtime. Do not substitute browser WASM, unverified bindings, or another engine for an editor/export executable. Preserve the exact download error and report the runtime gate blocked.

## Current handoff

Read [`CURRENT_PROJECT_STATE.md`](CURRENT_PROJECT_STATE.md), [`KNOWN_ISSUES.md`](KNOWN_ISSUES.md), [`NEXT_TASK.md`](NEXT_TASK.md), [`REPOSITORY_BASELINE.md`](REPOSITORY_BASELINE.md), and the relevant milestone records. M5's bounded farming/animal implementation is at the human-review boundary on the active branch; it is not accepted. Baseline revalidation passes static project validation, all 25 Python tests, GDScript formatting and lint. Earlier records report custom-headless Godot 4.8 import, smoke and seven-suite passes, but that temporary editor/source tree is absent now and those Godot tests were not rerun during baseline recovery. Do not infer official release, visual, Android or device acceptance from the historical headless results. Official templates and visual/Android/device gates remain unavailable. Preserve those evidence boundaries, keep parity rows incomplete, and do not start M6 before explicit review approval.
