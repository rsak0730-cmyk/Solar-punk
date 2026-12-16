# Next Task: Validate M6 Renewable Energy

**Current bounded state:** M6 implementation is in progress on `arena/426bb461-solar-punk`, based on `0c14e8777b8b470557aa50ef6add98656f507c67`. Renewable structures, a deterministic environment, island-local power dispatch, battery storage, Smart Workbench gating, persistence, HUD and visual-link toggle are wired into the project. M6 is **not accepted**; its Godot tests, screenshot and APK path have not run on this branch. Do not start M7.

The M5 baseline's separate exact-head official workflow run [49722818418](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/49722818418) passed seven Godot suites, screenshot capture, Android debug APK export and APK verification; its three 1280×720 M5 screenshots were reviewed. This is historical M5 evidence only. See [`MILESTONE_5.md`](MILESTONE_5.md) and [`MILESTONE_6_RENEWABLE_ENERGY.md`](MILESTONE_6_RENEWABLE_ENERGY.md).

## Finish in this order

1. **Completed on the current worktree:** project validation, all 26 Python tests, `gdformat --check` across 64 GDScript files, `gdlint`, `git diff --check`, a trailing-whitespace scan across 143 text files, and 86 relative Markdown links. Rerun after any later source or documentation edits.
2. Run the pinned `.github/workflows/m5-validation.yml` on the exact M6 branch head. Require official Godot 4.8 import, main-scene smoke, all ten Godot suites (`building_crafting`, `farming_animals`, `graphics_quality_manager`, `inventory_system`, `player_gameplay`, `save_manager`, `world_foundation`, `energy_systems`, `energy_dispatch`, `energy_management_panel`), and Android debug APK verification to pass.
3. Inspect the generated rendered screenshots, especially `m6-energy-panel.png`, before making any visual/usability claim. Treat screenshot capture failure as a diagnostic to investigate; it does not erase the headless results or substitute for them.
4. Record exact current-head run/artifact evidence and remaining source/device gaps in `CURRENT_PROJECT_STATE.md`, `MILESTONE_6_RENEWABLE_ENERGY.md`, the roadmap and tracker. Fix validated M6 defects only; leave hydropower, cabled logic, enabled chest/range behaviors, physical-device gates and unresolved reference catalogues explicit.

## Stop boundary

M6 acceptance requires the official runtime/suite/screenshot/APK gates on the current commit and review of the energy screenshot. Physical Android, renderer/device performance, release AAB/signing and complete source parity are separate open gates. Stop after M6; **do not begin M7 or unrelated systems**.
