class_name FoliageStrokeIntent
extends RefCounted
## Typed, data-only paint or erase request for one world-space path.

enum Operation { PAINT, ERASE, UPDATE }

var operation := Operation.PAINT
var points: Array[Vector3] = []
var recipe: Dictionary = {}
var brush_radius_m := 6.0
var spacing_m := 1.8
var density := 1
var feathered := true
var seed := 1
var stroke_id := ""
var grass_mode := false
var grass_density := 56
var grass_player := true
var grass_wind := true
var grass_patch_seed := -1


func _init(
	value_operation: int = Operation.PAINT,
	value_points: Array[Vector3] = [],
	value_recipe: Dictionary = {},
	value_radius_m: float = 6.0,
	value_spacing_m: float = 1.8,
	value_density: int = 1,
	value_feathered: bool = true,
	value_seed: int = 1,
	value_stroke_id: String = ""
) -> void:
	operation = value_operation
	points = value_points.duplicate()
	recipe = value_recipe.duplicate(true)
	brush_radius_m = value_radius_m
	spacing_m = value_spacing_m
	density = value_density
	feathered = value_feathered
	seed = value_seed
	stroke_id = value_stroke_id
