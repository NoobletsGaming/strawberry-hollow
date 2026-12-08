extends SceneTree
## Synthetic benchmark: the same plant rules (moisture, growth, nectar) written
## four ways in GDScript. Not game code. Run headless in an empty project.

const COUNTS := [100, 1000, 10000, 50000]
const CELL := 8.0
const WORLD := 256.0


class PlantData:
	var moisture := 1.0
	var growth := 0.0
	var nectar := 0.0
	var position := Vector2.ZERO


class PlantNode extends Node3D:
	var moisture := 1.0
	var growth := 0.0
	var nectar := 0.0
	func _process(delta: float) -> void:
		moisture = maxf(0.0, moisture - 0.01 * delta)
		if moisture > 0.2:
			growth = minf(1.0, growth + 0.02 * delta)
		if growth >= 1.0:
			nectar = minf(1.0, nectar + 0.05 * delta)


func _init() -> void:
	call_deferred("_run")


func _median_ms(step: Callable, reps: int) -> float:
	var samples: Array[float] = []
	for r in reps:
		var t := Time.get_ticks_usec()
		step.call()
		samples.append((Time.get_ticks_usec() - t) / 1000.0)
	samples.sort()
	return samples[reps / 2]


func _run() -> void:
	seed(1)
	for n: int in COUNTS:
		var result := {"entities": n}
		var dicts: Array[Dictionary] = []
		var objects: Array[PlantData] = []
		var moisture := PackedFloat32Array()
		var growth := PackedFloat32Array()
		var nectar := PackedFloat32Array()
		var positions := PackedVector2Array()
		moisture.resize(n); growth.resize(n); nectar.resize(n); positions.resize(n)
		var m0 := OS.get_static_memory_usage()
		for i in n:
			dicts.append({"moisture": 1.0, "growth": 0.0, "nectar": 0.0, "position": Vector2.ZERO})
		var m1 := OS.get_static_memory_usage()
		for i in n:
			objects.append(PlantData.new())
		var m2 := OS.get_static_memory_usage()
		for i in n:
			moisture[i] = 1.0
			positions[i] = Vector2(randf() * WORLD, randf() * WORLD)
		result["dict_bytes_each"] = (m1 - m0) / n
		result["object_bytes_each"] = (m2 - m1) / n

		var d := 0.1
		result["dict_tick_ms"] = _median_ms(func() -> void:
			for p in dicts:
				p.moisture = maxf(0.0, p.moisture - 0.01 * d)
				if p.moisture > 0.2:
					p.growth = minf(1.0, p.growth + 0.02 * d)
				if p.growth >= 1.0:
					p.nectar = minf(1.0, p.nectar + 0.05 * d), 21)
		result["object_tick_ms"] = _median_ms(func() -> void:
			for p in objects:
				p.moisture = maxf(0.0, p.moisture - 0.01 * d)
				if p.moisture > 0.2:
					p.growth = minf(1.0, p.growth + 0.02 * d)
				if p.growth >= 1.0:
					p.nectar = minf(1.0, p.nectar + 0.05 * d), 21)
		result["packed_tick_ms"] = _median_ms(func() -> void:
			for i in n:
				var m := maxf(0.0, moisture[i] - 0.01 * d)
				moisture[i] = m
				if m > 0.2:
					growth[i] = minf(1.0, growth[i] + 0.02 * d)
				if growth[i] >= 1.0:
					nectar[i] = minf(1.0, nectar[i] + 0.05 * d), 21)

		# Spatial hash: build once, then 100 "bee looks for a nearby flower" queries.
		var grid := {}
		var t := Time.get_ticks_usec()
		for i in n:
			var key := Vector2i(positions[i] / CELL)
			if not grid.has(key):
				grid[key] = PackedInt32Array()
			grid[key].append(i)
		result["grid_build_ms"] = (Time.get_ticks_usec() - t) / 1000.0
		var asks: Array[Vector2] = []
		for q in 100:
			asks.append(Vector2(randf() * WORLD, randf() * WORLD))
		result["grid_100_queries_ms"] = _median_ms(func() -> void:
			for at in asks:
				var c := Vector2i(at / CELL)
				var best := -1
				var best_d := INF
				for x in range(-1, 2):
					for y in range(-1, 2):
						for i: int in grid.get(c + Vector2i(x, y), PackedInt32Array()):
							var dist := positions[i].distance_squared_to(at)
							if dist < best_d:
								best_d = dist
								best = i, 11)
		result["scan_100_queries_ms"] = _median_ms(func() -> void:
			for at in asks:
				var best := -1
				var best_d := INF
				for i in n:
					var dist := positions[i].distance_squared_to(at)
					if dist < best_d:
						best_d = dist
						best = i, 3)

		# Save / load of the dictionary form as JSON.
		var path := "user://bench.json"
		t = Time.get_ticks_usec()
		var rows := []
		for i in n:
			rows.append([i, moisture[i], growth[i], nectar[i], positions[i].x, positions[i].y])
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(JSON.stringify(rows))
		file.close()
		result["json_save_ms"] = (Time.get_ticks_usec() - t) / 1000.0
		t = Time.get_ticks_usec()
		var back: Array = JSON.parse_string(FileAccess.get_file_as_string(path))
		result["json_load_ms"] = (Time.get_ticks_usec() - t) / 1000.0
		result["json_kb"] = FileAccess.open(path, FileAccess.READ).get_length() / 1024
		assert(back.size() == n)

		# One Node3D per plant, each with its own _process.
		var holder := Node3D.new()
		var m3 := OS.get_static_memory_usage()
		t = Time.get_ticks_usec()
		root.add_child(holder)
		for i in n:
			holder.add_child(PlantNode.new())
		result["node_spawn_ms"] = (Time.get_ticks_usec() - t) / 1000.0
		result["node_bytes_each"] = (OS.get_static_memory_usage() - m3) / n
		for i in 5:
			await process_frame
		var frames: Array[float] = []
		var last := Time.get_ticks_usec()
		for i in 41:
			await process_frame
			var now := Time.get_ticks_usec()
			frames.append((now - last) / 1000.0)
			last = now
		frames.sort()
		result["node_per_frame_ms"] = frames[20]
		holder.queue_free()
		await process_frame
		await process_frame
		print("RESULT ", JSON.stringify(result))
	quit()
