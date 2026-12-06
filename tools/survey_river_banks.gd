extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var packed := load("res://levels/first_steps/terrain/creek_terrain.tscn") as PackedScene
	var terrain := packed.instantiate()
	root.add_child(terrain)
	await process_frame
	var data: Object = terrain.get("data")
	var cases := [
		{"name": "NorthwestInlet", "point": Vector2(-62.0, -58.0), "before": Vector2(-67.0, -62.5), "after": Vector2(-57.0, -53.5), "surface": 4.52},
		{"name": "NorthwestRun01", "point": Vector2(-57.0, -53.5), "before": Vector2(-62.0, -58.0), "after": Vector2(-52.0, -48.0), "surface": 4.52},
		{"name": "PoolExit", "point": Vector2(-2.0, -22.5), "before": Vector2(-8.5, -17.5), "after": Vector2(1.0, -23.2), "surface": 1.1},
		{"name": "BendThroat", "point": Vector2(1.0, -23.2), "before": Vector2(-2.0, -22.5), "after": Vector2(4.4, -22.35), "surface": 1.1},
	]
	for entry in cases:
		var point: Vector2 = entry["point"]
		var tangent: Vector2 = entry["after"] - entry["before"]
		var normal := Vector2(tangent.y, -tangent.x).normalized()
		print("CASE|%s|center=%.3f" % [entry["name"], data.call("get_surface_height", Vector3(point.x, 0.0, point.y))])
		for width_i in range(1, 15):
			var width := float(width_i) * 0.5
			var left := point + normal * width
			var right := point - normal * width
			var lh := float(data.call("get_surface_height", Vector3(left.x, 0.0, left.y)))
			var rh := float(data.call("get_surface_height", Vector3(right.x, 0.0, right.y)))
			print("WIDTH|%s|%.1f|L %.2f|R %.2f|wet=%s" % [entry["name"], width, lh, rh, str(lh < entry["surface"] + 0.04 or rh < entry["surface"] + 0.04)])
	quit()
