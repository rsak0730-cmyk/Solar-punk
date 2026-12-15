# Repository Baseline and History Recovery

**Recovery record:** 2026-12-14 (UTC). This document is part of the complete project snapshot established on the active Arena branch.

**Repository:** [`https://github.com/rsak0730-cmyk/Solar-punk`](https://github.com/rsak0730-cmyk/Solar-punk)

**Branch:** `arena/426bb461-solar-punk`

**Baseline parent:** `0c14e8777b8b470557aa50ef6add98656f507c67` (`Initial commit`, no parents)

## History recovery result

The configured `origin` points to the repository above. At recovery time, local Git history and the public GitHub repository exposed only the root `Initial commit`, whose tree contains just `README.md`. The repository's default branch is `main` at the same commit; no other branches, tags, pull requests, or pull refs containing SolarWorld project history were available.

GitHub lookups did not find the previously cited M3 SHA `ecd44f6ad4adbce665a54f699d70af7376f1ab75`, or the requested `1ed19af` and `7310cb5` commits. The M3 record still preserves the prior reported SHA as an unverified historical claim; it is not treated as a recovered commit. No prior M1–M4 commit history has been fabricated or recreated.

The current project files existed in the worktree, but before this snapshot they were absent from the index: status showed one modified README and 203 untracked paths. The local object database held unreachable blobs matching the worktree files, but no unreachable trees or commits. Blob objects alone do not establish prior commits, paths, chronology, or milestone boundaries.

This baseline records the reviewed current project snapshot, including its M1–M4 foundation and M5 implementation. It is **not** a reconstruction of the missing M1–M4 commit chain. Shared subsystem files cannot be compared to a verified pre-M5 tree in this repository.

## Snapshot contents and exclusions

The reviewed project snapshot contains **206 project files** across the following paths: `.gitattributes`, `.gitignore`, `README.md`, `addons/`, `assets/`, `data/`, `docs/`, `export_presets.cfg`, `gdlintrc`, `project.godot`, `requirements-dev.txt`, `scenes/`, `scripts/`, `shaders/`, `tests/`, and `tools/`. It includes authored Godot scenes/scripts/resources, all **51 `.uid` files**, the SVG icon and its `.import` settings, project/export configuration, all 21 documentation files, Python/GDScript tests, and `.gitkeep` directory markers. `.gitignore` and `.gitattributes` are included intentionally. The exact path-by-path list and exclusion patterns are in [`BASELINE_FILE_MANIFEST.md`](BASELINE_FILE_MANIFEST.md).

The 11 asset-directory files consist of empty authored-directory markers plus one original 1,236-byte SVG icon and its 1,164-byte Godot `.import` metadata. Required `.uid` and `.import` identity/import metadata is retained even though its cache destination points into the ignored `.godot/` directory. No authored binary/model/audio/texture assets are present; no project file exceeds 1 MiB.

Excluded from the project baseline are Git's administrative `.git/` data (preserved separately in the recovery archives), the recovery archives themselves, generated Godot/editor/import caches (`.godot/`, `.export/`), build/export output (`build/`, APK/AAB), local Python environments/caches, IDE state, and signing credentials. The reviewed workspace contained none of those generated caches, local environments, credential files, or export artifacts. Filename and text scans found no private-key blocks, GitHub/AWS tokens, or secret-like assignments; the only credential-pattern matches were `.gitignore` rules that intentionally exclude keystores and export credentials. No filenames resembling signing keys/certificates were present. The recovery archive is locally ignored through `.git/info/exclude`; that local rule is Git metadata and is not a project file.

## M5 and parity boundary

M5 remains **unaccepted**. The snapshot records implementation and validation evidence only. It does not mark M5 accepted, claim source-complete parity, or authorize M6. Continue only within M5; no feature-parity row is Complete solely because code or tests exist.

## Validation evidence boundary

The project validator, 25 Python tests, GDScript formatter and linter were rerun during baseline preparation. Previous records report that a custom headless Godot 4.8 source build passed import, a 120-frame smoke and all seven Godot suites. That temporary binary and source tree are no longer present, so the Godot results are historical evidence and were not rerun during this baseline preparation. Official export templates, Android export/device testing, rendered visual review and physical-touch verification remain unavailable or not run.

The earlier temporary Godot source-tree translation restoration is likewise not a current verified project file state: the referenced temporary paths and `.po` files were absent during the recovery check. See `BUILD_ENVIRONMENT.md` for the limitation.

## M5 validation follow-up — 2026-12-14

After this baseline-recovery checkpoint, a separate SCons-built headless editor from the GitHub-verified Godot `4.8-stable` source commit passed project import, a 120-frame main-scene smoke, and all seven GDScript suites in the audit checkout. Fresh project validation, 25 Python tests, GDScript format check (51 unchanged files), and lint also passed. This is a **custom source build**, not the official release binary; official editor/templates/manifest and their SHA-512 verification remain blocked. Rendered visual, Android export/device, and physical-touch QA remain undone. See [`BUILD_ENVIRONMENT.md`](BUILD_ENVIRONMENT.md), [`MILESTONE_5.md`](MILESTONE_5.md), and [`NEXT_TASK.md`](NEXT_TASK.md). M5 remains unaccepted; do not start M6.
