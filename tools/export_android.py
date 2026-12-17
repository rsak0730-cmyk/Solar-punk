#!/usr/bin/env python3
"""Export an isolated Android build with explicit renderer and ABI choices.

The working tree stays on the Mobile renderer and the production ABI. Temporary
project copies isolate the Compatibility renderer and x86_64 emulator QA builds.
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
PRESET_NAMES = {"apk": "Android - ARM64 APK", "aab": "Android - ARM64 AAB"}
RENDERER_SETTINGS = {"mobile": "mobile", "compatibility": "gl_compatibility"}
ANDROID_ARCHITECTURES = ("armeabi-v7a", "arm64-v8a", "x86", "x86_64")
SUPPORTED_ABIS = ("arm64-v8a", "x86_64")
DEFAULT_ABI = "arm64-v8a"


def resolve_artifact_format(configuration: str, requested: str = "") -> str:
    if configuration not in ("debug", "release"):
        raise ValueError(f"Unsupported Android configuration: {configuration}")
    artifact_format = requested or ("aab" if configuration == "release" else "apk")
    if artifact_format not in PRESET_NAMES:
        raise ValueError(f"Unsupported Android artifact format: {artifact_format}")
    return artifact_format


def replace_renderer_setting(project_text: str, renderer: str) -> str:
    if renderer not in RENDERER_SETTINGS:
        raise ValueError(f"Unsupported renderer: {renderer}")
    pattern = re.compile(r'(?m)^renderer/rendering_method\s*=\s*"[^"]+"\s*$')
    replacement = f'renderer/rendering_method="{RENDERER_SETTINGS[renderer]}"'
    updated_text, replacements = pattern.subn(replacement, project_text)
    if replacements != 1:
        raise ValueError(f"Expected exactly one renderer setting, found {replacements}")
    return updated_text


def replace_android_architecture(preset_text: str, abi: str) -> str:
    if abi not in SUPPORTED_ABIS:
        raise ValueError(f"Unsupported Android ABI: {abi}")
    updated_text = preset_text
    for architecture in ANDROID_ARCHITECTURES:
        pattern = re.compile(rf"(?m)^architectures/{re.escape(architecture)}=(?:true|false)$")
        enabled = "true" if architecture == abi else "false"
        updated_text, replacements = pattern.subn(
            f"architectures/{architecture}={enabled}", updated_text
        )
        if replacements != 2:
            raise ValueError(
                f"Expected two Android preset settings for {architecture}, found {replacements}"
            )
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


def export_android(
    renderer: str, configuration: str, artifact_format: str, abi: str, godot: str
) -> int:
    source_project = ROOT / "project.godot"
    source_presets = ROOT / "export_presets.cfg"
    if not source_project.is_file() or not source_presets.is_file():
        print("project.godot or export_presets.cfg was not found.", file=sys.stderr)
        return 2
    try:
        source_text = source_project.read_text(encoding="utf-8")
        preset_text = source_presets.read_text(encoding="utf-8")
        variant_text = replace_renderer_setting(source_text, renderer)
        variant_preset_text = replace_android_architecture(preset_text, abi)
        preset_name = PRESET_NAMES[artifact_format]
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
        import_command = [
            godot,
            "--headless",
            "--editor",
            "--path",
            str(variant_root),
            "--quit",
        ]
        print(f"Importing the isolated {renderer} Android project for {abi}...")
        import_result = subprocess.run(import_command, cwd=variant_root, check=False)
        if import_result.returncode != 0:
            print(
                f"Godot project import failed with exit code {import_result.returncode}.",
                file=sys.stderr,
            )
            return import_result.returncode

        abi_suffix = "" if abi == DEFAULT_ABI else f"-{abi}"
        temporary_output = (
            variant_root
            / "build"
            / "android"
            / f"solarworld-{renderer}{abi_suffix}-{configuration}.{artifact_format}"
        )
        temporary_output.parent.mkdir(parents=True, exist_ok=True)
        export_flag = "--export-debug" if configuration == "debug" else "--export-release"
        command = [godot, "--headless", "--path", str(variant_root), export_flag, preset_name, str(temporary_output)]
        print(
            f"Exporting {renderer} Android {configuration} build for {abi} "
            f"using preset '{preset_name}'..."
        )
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
        print(f"Android {artifact_format.upper()} created at {final_output.relative_to(ROOT)}")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--renderer", choices=sorted(RENDERER_SETTINGS), default="mobile")
    parser.add_argument("--configuration", choices=("debug", "release"), default="debug")
    parser.add_argument(
        "--format",
        choices=sorted(PRESET_NAMES),
        default="",
        help="APK or AAB; defaults to APK for debug and AAB for release",
    )
    parser.add_argument("--abi", choices=SUPPORTED_ABIS, default=DEFAULT_ABI)
    parser.add_argument("--godot", default="", help="Godot 4.8-stable executable (or set GODOT_BIN)")
    args = parser.parse_args()
    godot = _godot_executable(args.godot)
    if godot is None:
        print("Godot was not found. Install the pinned version and pass --godot /path/to/godot.", file=sys.stderr)
        return 2
    artifact_format = resolve_artifact_format(args.configuration, args.format)
    return export_android(
        args.renderer, args.configuration, artifact_format, args.abi, godot
    )


if __name__ == "__main__":
    sys.exit(main())
