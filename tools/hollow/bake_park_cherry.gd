extends "res://tools/hollow/bake_cherry.gd"
## Build in the editor sandbox, never during the walk.
const BEND := preload("res://tools/hollow/street/park_cherry.gd")

func _pack() -> void:
	var bake := BEND.new()
	var plant := bake.flowering()
	if bake.heart.missed:
		plant.free()
		quit(FAILED)
		return
	var err := _save(plant, "park_cherry")
	print("Blossoming cherry ", error_string(err))
	quit(err)
