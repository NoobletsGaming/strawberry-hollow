class_name BuildItemDef
extends Resource

## One placeable thing. Rules read these numbers and never the model, so real art
## can replace the stand-in scene without changing how the item behaves.

## Stable. Saved layouts refer to it.
@export var id: StringName
@export var display_name := ""
## Lower-case word for messages: "A book can't go on the grass".
@export var noun := ""
## Base-centred art, facing +Z.
@export var scene: PackedScene
## Width (X), height (Y), depth (Z) in metres. The base is the contact footprint.
@export var size := Vector3.ONE
## Surface kinds this item may rest on.
@export var fits_on: Array[StringName] = []
## Surfaces it offers to other items.
@export var surfaces: Array[BuildSurfaceDef] = []
## How tall it is to the pointer. Zero means its full height; a tray uses its
## base so that things inside the rim can still be clicked.
@export var pick_height := 0.0
## Blocks Chibi when it stands on the floor or ground.
@export var solid_on_foot := false
