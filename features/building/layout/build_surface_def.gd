class_name BuildSurfaceDef
extends Resource

## A flat place that holds things: a level's floor, or the top of an item.

## Stable within its owner. Saved layouts refer to it.
@export var id: StringName
## What may rest here, matched against an item's `fits_on`.
@export var kind: StringName
## Used in player-facing text: "Keep the whole book on the desk".
@export var label := ""
## Height above the owner's base.
@export var height := 0.0
## Usable X/Z outline, in the owner's own axes.
@export var area := Rect2()
## The usable top is the oval inside `area`, such as a round stool.
@export var rounded := false
## A fixed mount holding one item at the middle of `area`: a peg or a hollow.
@export var socket := false
## The mount also decides which way the item faces.
@export var fixed_facing := false
## Room above an enclosed shelf. Zero means open sky.
@export var clearance := 0.0
