"""Prepare the Android preset in a disposable, converted game copy."""

import argparse
import os
from pathlib import Path, PurePosixPath
import re


TEXTURE_ROOT = "levels/act_i/sunlit_hollow"
REPLACED_PNGS = [
    f"{TEXTURE_ROOT}/moss/Velvet.png",
    *(
        f"{TEXTURE_ROOT}/surfaces/{surface}_{channel}.png"
        for surface, channels in (
            ("bark", ("B", "ORM")),
            ("litter", ("B", "N", "ORM")),
            ("moss", ("B", "N", "ORM")),
            ("stone", ("B", "N")),
            ("trail", ("B", "N", "ORM")),
        )
        for channel in channels
    ),
]


def stage_file(stage, relative):
    path = stage / relative
    if not path.resolve().is_relative_to(stage) or path.is_symlink():
        raise ValueError(f"Path leaves the staged project or is a link: {relative}")
    return path


def set_setting(section, key, value, newline):
    pattern = rf"(?m)^{re.escape(key)}=[^\r\n]*"
    line = f'{key}="{value}"'
    if re.search(pattern, section):
        return re.sub(pattern, lambda _: line, section, count=1)
    return section.rstrip("\r\n") + newline + line + newline + newline


def get_setting(section, key):
    match = re.search(rf'(?m)^{re.escape(key)}="([^"\r\n]*)"', section)
    if not match:
        raise ValueError(f"Missing setting: {key}")
    return match.group(1)


def add_items(value, items):
    return ",".join(dict.fromkeys([*filter(None, value.split(",")), *items]))


def load_exclusions():
    exclusions = [
        line.strip()
        for line in Path(__file__).with_name("exclude.txt").read_text(encoding="utf-8").splitlines()
        if line.strip() and not line.lstrip().startswith("#")
    ]
    if len(exclusions) != 126 or len(set(exclusions)) != 126:
        raise ValueError("Expected 126 distinct trial exclusions")
    for relative in exclusions:
        parts = PurePosixPath(relative)
        if parts.is_absolute() or ".." in parts.parts or any(c in relative for c in "*?[],\\"):
            raise ValueError(f"Invalid exclusion: {relative}")
    return exclusions


def prepare(stage, trial=False):
    if not stage.is_absolute():
        raise ValueError("The staged game path must be absolute")
    stage = stage.resolve(strict=True)
    expected = os.environ.get("STAGED_GAME_PATH")
    if expected and Path(expected).resolve(strict=True) != stage:
        raise ValueError("STAGED_GAME_PATH does not match the supplied path")
    if not stage_file(stage, ".compact-stage").is_file():
        raise ValueError("Missing .compact-stage marker")
    if not stage_file(stage, "project.godot").is_file():
        raise ValueError("Missing staged Godot project")

    exclusions = load_exclusions()
    for relative in [*exclusions, *REPLACED_PNGS]:
        parts = PurePosixPath(relative)
        if parts.is_absolute() or ".." in parts.parts or any(c in relative for c in "*?[],\\"):
            raise ValueError(f"Invalid exclusion: {relative}")
        if not stage_file(stage, relative).is_file():
            raise ValueError(f"Missing staged source: {relative}")
    for png in REPLACED_PNGS:
        webp = str(PurePosixPath(png).with_suffix(".webp"))
        if not stage_file(stage, webp).is_file():
            raise ValueError(f"Missing converted texture: {webp}")
        imported = stage_file(stage, webp + ".import")
        if not imported.is_file() or 'importer="keep"' not in imported.read_text(encoding="utf-8"):
            raise ValueError(f"Expected a keep import for: {webp}")

    config = stage_file(stage, "export_presets.cfg")
    text = config.read_bytes().decode("utf-8")
    newline = "\r\n" if "\r\n" in text else "\n"
    sections = re.split(r"(?m)(?=^\[)", text)
    matches = [
        (i, re.match(r"\[preset\.(\d+)\]", section))
        for i, section in enumerate(sections)
        if re.match(r"\[preset\.\d+\]", section)
        and re.search(r'(?m)^name="Android"\r?$', section)
        and re.search(r'(?m)^platform="Android"\r?$', section)
    ]
    if len(matches) != 1:
        raise ValueError("Expected one Android preset")
    index, match = matches[0]
    options_header = f"[preset.{match.group(1)}.options]"
    options = [i for i, section in enumerate(sections) if section.startswith(options_header)]
    if len(options) != 1:
        raise ValueError("Missing Android preset options")
    section = sections[index]
    section = set_setting(section, "custom_features", add_items(get_setting(section, "custom_features"), ["compact"]), newline)
    section = set_setting(section, "include_filter", add_items(get_setting(section, "include_filter"), [f"{TEXTURE_ROOT}/*.webp"]), newline)
    section = set_setting(section, "exclude_filter", add_items(get_setting(section, "exclude_filter"), [*exclusions, *REPLACED_PNGS]), newline)
    sections[index] = section
    if trial:
        index = options[0]
        sections[index] = set_setting(sections[index], "package/unique_name", "com.strawberryhollow.chibi.compact", newline)
        sections[index] = set_setting(sections[index], "package/name", "Chibi Compact", newline)
    config.write_bytes("".join(sections).encode("utf-8"))
    print("Prepared the staged Android preset" + (" for the trial" if trial else ""))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("staged_game_path", type=Path)
    parser.add_argument("--trial", action="store_true", help="Use the side-by-side trial package")
    args = parser.parse_args()
    prepare(args.staged_game_path, args.trial)
