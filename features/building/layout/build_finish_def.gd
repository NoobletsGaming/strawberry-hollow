class_name BuildFinishDef
extends Resource

## One colour or version of an item. The first finish of an item is its default.

## Stable. Saved layouts refer to it.
@export var id: StringName
@export var label := ""
@export var swatch := Color.WHITE
## Paint the art with the swatch colour. Off leaves the art as it comes.
@export var recolour := false
## Paint only the material with this name; empty paints every material.
@export var material_name := ""
