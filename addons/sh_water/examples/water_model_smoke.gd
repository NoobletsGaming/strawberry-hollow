extends SceneTree
## Runnable in a clean Godot project with only addons/sh_water copied.

const WaterModel := preload("res://addons/sh_water/water_model.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var heights: Array[float] = []
	heights.resize(WaterModel.SAMPLE_COUNT)
	heights.fill(2.0)
	heights[32 * 64 + 32] = 0.0
	var snapshot := {"chunks": {Vector2i.ZERO: {"cell": [0, 0],
		"height_samples_m": heights, "placements": []}}}
	var result := WaterModel.build_patch(snapshot, WaterModel.FILL, Vector2(32, 32))
	if not result.ok:
		printerr("Water model smoke failed: %s (%s)" % [result.code, result.detail])
		quit(1)
		return
	print("sh_water smoke passed with %d changed cell(s)." % result.data.changed_chunks.size())
	quit(0)
