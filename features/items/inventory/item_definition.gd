class_name ItemDefinition
extends Resource

## Stable designer-authored identity and reusable presentation for a carried item.

@export var id: StringName
@export var display_name: String = ""
@export var icon: Texture2D
@export var carry_scene: PackedScene
@export_range(1, 999, 1) var max_stack: int = 99


func is_valid() -> bool:
	return not id.is_empty() and max_stack > 0
