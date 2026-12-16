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
- If Godot is not installed locally, use the pinned official-Godot CI workflow when available. Do not substitute browser WASM, unverified bindings, or another engine for an editor/export executable. If the official route also fails, preserve its exact error and keep the runtime gate blocked.

## Current handoff

Read [`CURRENT_PROJECT_STATE.md`](CURRENT_PROJECT_STATE.md), [`KNOWN_ISSUES.md`](KNOWN_ISSUES.md), [`NEXT_TASK.md`](NEXT_TASK.md), [`REPOSITORY_BASELINE.md`](REPOSITORY_BASELINE.md), and the relevant milestone records. M5/M6 exact-head results validate only their historical heads. The bounded M7 Automation & Fishing prototype and responsive panel refinement passed the official Godot 4.8, eleven-suite, desktop/compact capture and Android debug-APK CI gates on code head `6d359e0` (run [49804602176](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49804602176)); human visual sign-off on the refreshed M7 captures was approved by the user on 2026-12-16. No local Godot executable is available. Keep provisional catalogue/rule choices distinct from source-parity claims, preserve physical-device, Compatibility/release and other open gaps, keep parity rows incomplete, and keep M8/Phase 9 out of scope.
