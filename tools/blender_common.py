"""Small shared helpers for Blender scripts in the Chibi project."""

from pathlib import Path


def resolve_source_root(path, resource_marker):
    """Resolve a source-art checkout, resources directory, or flat root.

    ``resource_marker`` is a path relative to the resources directory that
    identifies the source family expected by the caller. If that marker is
    present beneath ``path/resources``, return that resources directory;
    otherwise preserve ``path`` as a direct resources or flat root.
    """
    root = Path(path).expanduser().resolve()
    resources = root / "resources"
    if (resources / Path(resource_marker)).is_dir():
        return resources
    return root


def iter_action_fcurves(action):
    """Yield f-curves from either a legacy or layered Blender action."""
    if hasattr(action, "fcurves"):
        yield from action.fcurves
        return

    for layer in getattr(action, "layers", []):
        for strip in getattr(layer, "strips", []):
            for bag in getattr(strip, "channelbags", []):
                yield from bag.fcurves
