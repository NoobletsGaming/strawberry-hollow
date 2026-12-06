extends SceneTree

const STYLE_PATH := "res://features/vegetation/reactive_grass/reactive_grass_style.tscn"
const GRASS := preload("res://addons/simplegrasstextured/grass.gd")


func _initialize() -> void:
	var grass := GRASS.new() as MultiMeshInstance3D
	grass.name = "ReactiveGrassStyle"
	grass.albedo = Color(0.71, 0.83, 0.53)
	grass.alpha_scissor_threshold = 0.5
	grass.light_mode = 1
	grass.scale_h = 0.48
	grass.scale_w = 0.62
	grass.scale_var = -0.25
	grass.grass_strength = 0.55
	grass.interactive = false
	grass.interactive_level_xz = 3.0
	grass.interactive_level_y = 0.45
	var packed := PackedScene.new()
	var error := packed.pack(grass)
	if error == OK:
		error = ResourceSaver.save(packed, STYLE_PATH)
	print("STYLE path=", STYLE_PATH, " saved=", error_string(error))
	grass.free()
	quit(0 if error == OK else 1)
