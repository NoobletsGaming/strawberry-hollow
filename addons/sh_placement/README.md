# sh_placement

`sh_placement` supplies reusable placement selection, transform math, typed
tool intents, and a disposable preview node. It is a first-party Godot addon
with no Chibi, level, UI, save, catalog, or rendering-plugin dependency.

## Use

Create a selection and compute a snapped transform with built-in Godot types:

```gdscript
var selection := ShPlacementSelection.new()
selection.select(&"placement-uuid")
var position := ShPlacementTransform.snap_position(
	Vector3(1.14, 0.0, -2.21), Vector3(0.5, 0.0, 0.5)
)
var rotation := ShPlacementTransform.rotate_y(Quaternion.IDENTITY, 15.0)
```

Show one candidate scene through a non-interactive preview host. The caller
resolves the trusted `PackedScene`, owns the parent node, and clears the
preview when the candidate is applied or cancelled:

```gdscript
var preview := ShPlacementPreview.new()
world_root.add_child(preview)
preview.show_scene(scene, Transform3D(Basis(rotation), position))
preview.set_valid(false) # red tint when the host rejects the candidate
preview.clear()
```

## Public API

### `ShPlacementTransform`

- `snap_position(position, step, origin = Vector3.ZERO) -> Vector3` snaps each
  axis whose step is positive.
- `rotate_y(rotation, degrees) -> Quaternion` rotates around world up.
- `scale_from_original(original, percent, minimum_percent = 1.0,
  maximum_percent = 10000.0) -> Vector3` applies a percentage of the authored
  scale, clamped to the requested range.
- `translate_group(transforms, offset) -> Array[Transform3D]` shifts a group.
- `align_group(transforms, axis, mode = &"first") -> Array[Transform3D]`
  aligns `x`, `y`, or `z` using `first`, `last`, `min`, `max`, or `center`.
- `space_group(transforms, axis) -> Array[Transform3D]` distributes the inner
  transforms evenly between the two endpoints on the chosen axis.

### `ShPlacementSelection`

- Signal `changed(placement_ids)` emits a copied `Array[StringName]` after a
  selection change.
- `ids()`, `is_empty()`, `size()`, and `contains(id)` inspect the current
  stable-ID selection.
- `set_ids(ids)`, `select(id, additive = false)`, `toggle(id)`,
  `remove(ids)`, and `clear()` update it. Empty and duplicate IDs are ignored.

### `ShPlacementPreview`

This `Node3D` owns at most one disposable instance. Its `show_scene(scene,
transform, valid = true) -> bool` method builds a translucent overlay and turns
off processing and collision for the preview tree. `set_preview_transform(transform)`
updates it, `set_valid(valid)` changes the tint, and `clear()` releases it.

### `ShPlacementOperation`

Typed data-only intents with `PLACE`, `TRANSFORM`, `DELETE`, `DUPLICATE`,
`ALIGN`, and `SPACE` kinds. Static constructors are `place(asset_id,
world_position, rotation = Quaternion.IDENTITY, scale_percent = 100,
grid_step = Vector3.ZERO)`, `transform_group(ids, offset = Vector3.ZERO,
degrees = 0, scale_percent = -1, set_rotation = false, grid_step = Vector3.ZERO)`,
`delete(ids)`, `duplicate(ids, offset)`, `align(ids, axis, mode)`, and
`space(ids, axis)`. A negative transform scale means leave scale unchanged;
otherwise the percentage is relative to the asset's authored size. The addon
treats asset IDs as opaque names; the host must resolve them through its own
trusted catalog.

## Boundaries and persistence

The addon does not authorize or commit edits, inspect world files, load resource
paths from an intent, or write files. A game adapter validates its typed
operation, resolves scenes from a trusted catalog, and routes accepted edits
through its shared transaction and history owner. No subclass callbacks are
required.

The sample scene and the clean-project portability proof live under
`tests/sh_placement/`, outside addon runtime content.
