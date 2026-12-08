class_name BuildItemDef
extends Resource

## One placeable thing. Rules read these numbers and never the model, so real art
## can replace the stand-in scene without changing how the item behaves.

## Stable. Saved layouts refer to it.
@export var id: StringName
@export var display_name := ""
## Lower-case word for messages: "The book doesn't go on the grass".
@export var noun := ""
## Catalogue tab: furniture, small, textiles or garden.
@export var category: StringName
## Base-centred art, facing +Z.
@export var scene: PackedScene
## Width (X), height (Y), depth (Z) in metres.
@export var size := Vector3.ONE
## The part that must rest on furniture, when a handle or rim reaches further.
## Zero means the whole width and depth.
@export var base := Vector2.ZERO
## Surface kinds this item may rest on.
@export var fits_on: Array[StringName] = []
## Surfaces it offers to other items.
@export var surfaces: Array[BuildSurfaceDef] = []
## How tall it is to the pointer. Zero means its full height; a tray uses its
## base so that things inside the rim can still be clicked.
@export var pick_height := 0.0
## A backrest this deep, at the back, rises from `pick_height` to full height.
@export var back_depth := 0.0
## Blocks Chibi when it stands on the floor or ground.
@export var solid_on_foot := false
## Lies flat under furniture, such as a rug.
@export var overlay := false
## The most of this item that may stand on one another. Zero means no limit.
@export var stack_limit := 0
@export var finishes: Array[BuildFinishDef] = []
