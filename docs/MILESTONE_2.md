# Milestone 2 — Engine-verified inventory and save contract

**Status:** This broader inventory/save-contract proposal was not run as a standalone milestone. The user-authorized M2 Playable World Foundation is recorded in [`PLAYABLE_WORLD_FOUNDATION.md`](PLAYABLE_WORLD_FOUNDATION.md); M3 subsequently integrated the scoped owner-bound inventory and resource/pickup save state. The original broader migration, UI and Android gates below remain incomplete. This document preserves the proposal and is not the current M2/M3 status or authorization for additional work before M3 review.

**Purpose:** After Milestone 1's runtime and Android validation gate passes, turn the existing item/inventory draft into a tested, owner-bound data contract that round-trips through the existing local `SaveManager`. This is a foundation milestone only. It does not start the exploration or other gameplay loops.

**Scope authority:** [`TECHNICAL_SPECIFICATION.md`](TECHNICAL_SPECIFICATION.md), Phase 1 and Phase 2 of [`DEVELOPMENT_ROADMAP.md`](DEVELOPMENT_ROADMAP.md), and `INV-01` / `SAV-01` / `SAV-02` in [`FEATURE_PARITY_TRACKER.md`](FEATURE_PARITY_TRACKER.md). Source-catalogue gaps do not block the generic data contract, but no historical item, crop, animal, recipe, generator or airship detail may be treated as current content.

## Original entry gate and dependencies

The proposal below originally gated its broader inventory/save-contract work on Phase 1. That official release/device gate remains **blocked**. The separately authorized Playable World Foundation (M2) and Player Gameplay/World Interaction (M3) slices were implemented and headless-tested without treating Phase 1 as passed; their current evidence and remaining test gaps are recorded in [`CURRENT_PROJECT_STATE.md`](CURRENT_PROJECT_STATE.md).

The original prerequisites for this broader proposal were:

1. Godot **4.8-stable** and matching export templates are installed and pinned. A clean editor import and foundation-scene startup succeed; the existing save-manager and graphics-quality GDScript tests run in the engine.
2. The Phase 1 Android baseline is exercised on the declared test-device range: build/install Mobile and Compatibility variants separately; verify offline cold launch, suspend/resume, save/load, orientation and required permissions; record actual devices, OS/API, renderer and results. No compatibility claim may be inferred from export settings or static tests. If devices/tooling are unavailable, the official Phase 1 release gate remains blocked rather than being marked complete.
3. Engine-independent checks pass: `python3 tools/validate_project.py`, the Python test suite, `gdformat --check scripts tests/godot`, `gdlint scripts tests/godot`, and `git diff --check`.

The dependency order is:

```text
Phase 1 runtime + Android gate
  └─ M2.1 stable item definitions and registry
       └─ M2.2 inventory operation/ownership invariants
            └─ M2.3 SaveManager snapshot/restore adapter
                 └─ M2.4 Godot integration and regression tests
                      └─ M2.5 evidence review and milestone sign-off
```

The current `ItemDefinition`, `InventorySystem`, two sample `.tres` resources and authored Godot test script are inputs to this work. Their static parsing/formatting is not proof that the Godot engine accepts or executes them.

## Tasks and acceptance tests

| Task | Work | Depends on | Acceptance tests / evidence |
|---|---|---|---|
| **M2.1 — Stable item-definition contract** | Validate namespaced stable IDs, display/category fields, stack bounds and optional equipment-slot declarations. Register definitions deterministically; reject invalid or duplicate IDs without replacing a valid definition. Keep sample resources original and minimal; do not build a reference-game catalogue. | Phase 1 gate | In Godot, load both sample resources; test empty/invalid ID, blank display/category, out-of-range stack size, duplicate ID and stable lookup. Confirm saves refer to stable item IDs, never scene-tree paths or load-order indexes. |
| **M2.2 — Inventory operations and ownership invariants** | Harden the existing add/remove, metadata matching, partial-capacity reporting, split/merge/swap, inter-inventory transfer, equipment and capacity behavior. Preserve atomic failure semantics and emit change notifications only after state is consistent. | M2.1 | Deterministic Godot tests assert stack limits, exact metadata identity, no negative counts, no item duplication/loss, safe partial results, invalid-operation rollback, owner isolation, valid equipment-slot handling and replacement rollback when there is no room. |
| **M2.3 — SaveManager adapter and schema boundary** | Add a small state adapter that includes the inventory's versioned snapshot in the existing SaveManager dictionary, binds inventory changes to `mark_dirty()`, and restores only after the save envelope has loaded. Preserve the SaveManager envelope/version; keep the inventory schema independently versioned. Define a migration fixture before changing the inventory schema. | M2.1, M2.2, existing SAV-01 | Use a temporary `user://` test storage root. Save and reload an inventory with multiple stacks, metadata and equipment; assert identical owner, capacity and counts. Reject unknown schema/item IDs, owner mismatch, bad quantities, invalid metadata and malformed snapshots without mutating live inventory. Exercise SaveManager load failure/backup recovery with no item loss or duplicate restoration. |
| **M2.4 — Engine test and regression gate** | Run the authored inventory script in Godot, add the SaveManager integration tests, and retain coverage for existing foundation systems. Fix engine/runtime failures before any status update. | M2.3 | `godot --headless --editor --path . --quit`; `godot --headless --path . -s res://tests/godot/test_save_manager.gd`; `godot --headless --path . -s res://tests/godot/test_graphics_quality_manager.gd`; `godot --headless --path . -s res://tests/godot/test_inventory_system.gd` plus the new save-integration test. All exit successfully in pinned Godot 4.8. Re-run Python, format/lint and project checks. |
| **M2.5 — Evidence and status review** | Record engine version, test logs, failures fixed, save-schema decisions and unresolved integration work. Update tracker status only to match the tested scope. | M2.4 | Attach reproducible test commands/results to the milestone report. `INV-01` remains **In progress**: UI, containers, gathering/crafting/building integration, overflow policy at gameplay boundaries and broader SaveManager registration remain outside M2. No feature becomes Complete from this milestone alone. |

## Explicitly out of scope

- Inventory UI, player-facing menus, storage containers, workstations or airship chests.
- Gathering, crafting, construction, farming, animals, energy, automation, world generation, travel, market progression, audio, localization delivery or multiplayer.
- Android compatibility claims based on static checks, an APK build alone, or a different device/rendering configuration.
- Importing or reproducing proprietary assets, item names, recipes, maps, progression or other content. Current exact catalogues remain reference-pending.

## Original proposal exit decision

This broader M2 proposal is not signed off by the scoped M2/M3 gameplay work. Its original exit criteria require the Phase 1 gate to be recorded as passed, the pinned Godot and SaveManager tests to pass, inventory mutations to preserve exact ownership/count invariants, and device evidence to be reported separately from engine-independent checks. The Phase 1 release/device gate remains **Blocked**; do not treat this proposal as the current handoff or mark `INV-01`, `SAV-01` or `SAV-02` Complete.
