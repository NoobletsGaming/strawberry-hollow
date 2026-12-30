extends "res://tools/hollow/bake_cherry.gd"
## Native, shared mesh for the viewing side of the park cherry.
const PARK := preload("res://tools/hollow/street/park_bough.gd")

func _pack() -> void:
	var err := _save(PARK.new().on_path(),"park_bough")
	print("Bough across the playing field ",error_string(err))
	quit(err)
