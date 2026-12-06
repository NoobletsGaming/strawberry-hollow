extends SceneTree

const TERRAIN := preload("res://levels/first_steps/terrain/creek_terrain.tscn")
const INTERACTIVE_MEADOW := 4
const CORE := Rect2i(-23, -9, 5, 3)
const REGION := Vector2i(-1, -1)


func _initialize() -> void:
	call_deferred("_seed")


func _seed() -> void:
	if not OS.get_cmdline_user_args().has("--seed-creek-meadow"):
		push_error("Pass -- --seed-creek-meadow to write the creek region.")
		quit(1)
		return
	var camera := Camera3D.new()
	root.add_child(camera)
	var terrain := TERRAIN.instantiate() as Terrain3D
	root.add_child(terrain)
	await physics_frame
	var data := terrain.data
	for z in range(CORE.position.y, CORE.end.y):
		for x in range(CORE.position.x, CORE.end.x):
			var position := Vector3(x, 0.0, z)
			data.set_control_auto(position, false)
			data.set_control_base_id(position, INTERACTIVE_MEADOW)
			data.set_control_overlay_id(position, INTERACTIVE_MEADOW)
			data.set_control_blend(position, 0.0)
	data.set_region_modified(REGION, true)
	data.save_region(REGION, terrain.data_directory)
	print("SEEDED ", CORE.size.x * CORE.size.y, " Interactive Meadow control points in ", REGION)
	quit()
