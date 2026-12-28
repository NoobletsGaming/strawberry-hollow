"""Validate output paths for the historical Blender exporter."""

from pathlib import Path


def checked_output_root(output: Path | None, game_root: Path) -> Path:
    if output is None:
        raise ValueError("Pass an explicit --output-root outside all game checkouts.")
    root = output.expanduser().resolve()
    game = game_root.resolve()
    if root == game or game in root.parents or root in game.parents:
        raise ValueError(f"Output must be separate from the game checkout: {root}")
    if any((parent / "project.godot").is_file() for parent in (root, *root.parents)):
        raise ValueError(f"Output is inside a Godot project: {root}")
    return root


def checked_output_path(path: Path, root: Path, game_root: Path) -> Path:
    root = checked_output_root(root, game_root)
    resolved = path.expanduser().resolve()
    if resolved != root and root not in resolved.parents:
        raise ValueError(f"Output path escapes the separate output root: {resolved}")
    if any((parent / "project.godot").is_file() for parent in (resolved, *resolved.parents)):
        raise ValueError(f"Output path is inside a Godot project: {resolved}")
    return resolved
