#!/usr/bin/env python3
"""Export an isolated Android build with an explicit Godot renderer choice.

The working tree stays on the Mobile renderer. A temporary project copy is made
for the Compatibility build because Godot's renderer setting is project-wide.
"""

from __future__ import annotations

import argparse
import os
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PRESET_NAMES = {"debug": "Android - ARM64 APK", "release": "Android - ARM64 AAB"}
RENDERER_SETTINGS = {"mobile": "mobile", "compatibility": "gl_compatibility"}


def replace_renderer_setting(project_text: str, renderer: str) -> str:
    if renderer not in RENDERER_SETTINGS:
        raise ValueError(f"Unsupported renderer: {renderer}")
    pattern = re.compile(r'(?m)^renderer/rendering_method\s*=\s*"[^"]+"\s*$')
    replacement = f'renderer/rendering_method="{RENDERER_SETTINGS[renderer]}"'
    updated_text, replacements = pattern.subn(replacement, project_text)
    if replacements != 1:
        raise ValueError(f"Expected exactly one renderer setting, found {replacements}")
    return updated_text


def replace_compatibility_min_sdk(preset_text: str) -> str:
    pattern = re.compile(r'(?m)^gradle_build/min_sdk="24"$')
    updated_text, replacements = pattern.subn('gradle_build/min_sdk="21"', preset_text)
    if replacements != 2:
        raise ValueError(f"Expected two Android min-SDK settings, found {replacements}")
    return updated_text


def _godot_executable(requested: str) -> str | None:
    candidate = requested or os.environ.get("GODOT_BIN", "")
    if candidate:
        candidate_path = Path(candidate).expanduser()
        if candidate_path.is_file():
            return str(candidate_path.resolve())
        return shutil.which(candidate)
    return shutil.which("godot") or shutil.which("godot4")


def _copy_ignore(_directory: str, names: list[str]) -> set[str]:
    ignored = {".git", ".godot", ".export", "build", ".venv", "__pycache__", ".pytest_cache"}
    return ignored.intersection(names)


def export_android(renderer: str, configuration: str, godot: str) -> int:
    source_project = ROOT / "project.godot"
    source_presets = ROOT / "export_presets.cfg"
    if not source_project.is_file() or not source_presets.is_file():
        print("project.godot or export_presets.cfg was not found.", file=sys.stderr)
        return 2
    try:
        source_text = source_project.read_text(encoding="utf-8")
        preset_text = source_presets.read_text(encoding="utf-8")
        variant_text = replace_renderer_setting(source_text, renderer)
        variant_preset_text = (
            replace_compatibility_min_sdk(preset_text)
            if renderer == "compatibility"
            else preset_text
        )
    except (OSError, ValueError) as error:
        print(f"Could not prepare renderer variant: {error}", file=sys.stderr)
        return 2

    with tempfile.TemporaryDirectory(prefix=f"solarworld-{renderer}-") as temporary_directory:
        variant_root = Path(temporary_directory) / "project"
        try:
            shutil.copytree(ROOT, variant_root, ignore=_copy_ignore)
            (variant_root / "project.godot").write_text(variant_text, encoding="utf-8")
            (variant_root / "export_presets.cfg").write_text(
                variant_preset_text, encoding="utf-8"
            )
        except OSError as error:
            print(f"Could not prepare temporary project copy: {error}", file=sys.stderr)
            return 2
        suffix = "apk" if configuration == "debug" else "aab"
        temporary_output = variant_root / "build" / "android" / f"solarworld-{renderer}-{configuration}.{suffix}"
        temporary_output.parent.mkdir(parents=True, exist_ok=True)
        export_flag = "--export-debug" if configuration == "debug" else "--export-release"
        preset_name = PRESET_NAMES[configuration]
        command = [godot, "--headless", "--path", str(variant_root), export_flag, preset_name, str(temporary_output)]
        print(f"Exporting {renderer} Android {configuration} build using preset '{preset_name}'...")
        result = subprocess.run(command, cwd=variant_root, check=False)
        if result.returncode != 0:
            print(f"Godot export failed with exit code {result.returncode}.", file=sys.stderr)
            return result.returncode
        if not temporary_output.is_file():
            print("Godot returned success but did not create the expected Android artifact.", file=sys.stderr)
            return 1
        final_output = ROOT / "build" / "android" / temporary_output.name
        final_output.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(temporary_output, final_output)
        print(f"Android {suffix.upper()} created at {final_output.relative_to(ROOT)}")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--renderer", choices=sorted(RENDERER_SETTINGS), default="mobile")
    parser.add_argument("--configuration", choices=("debug", "release"), default="debug")
    parser.add_argument("--godot", default="", help="Godot 4.8-stable executable (or set GODOT_BIN)")
    args = parser.parse_args()
    godot = _godot_executable(args.godot)
    if godot is None:
        print("Godot was not found. Install the pinned version and pass --godot /path/to/godot.", file=sys.stderr)
        return 2
    return export_android(args.renderer, args.configuration, godot)


if __name__ == "__main__":
    sys.exit(main())
