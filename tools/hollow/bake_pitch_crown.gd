extends "res://tools/hollow/bake_cherry.gd"
## Bake the uppermost blossom heads without touching either the close
## sprigs or the running surface of the park.
const BLOOM := preload("res://tools/hollow/street/pitch_crown.gd")

func _pack() -> void:
	var err := _save(BLOOM.new().top(),"pitch_crown")
	print("Upper park branches ",error_string(err))
	quit(err)
