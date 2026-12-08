extends SceneTree
## Read-only baseline: loads each playable level, counts nodes, samples monitors.

var levels: PackedStringArray


func _init() -> void:
	levels = OS.get_cmdline_user_args()
	call_deferred("_run")


func _count(node: Node, totals: Dictionary) -> void:
	totals.nodes += 1
	var script: Script = node.get_script()
	if script != null:
		totals.scripted += 1
	if node.is_processing():
		totals.process += 1
	if node.is_physics_processing():
		totals.physics += 1
	for child in node.get_children(true):
		_count(child, totals)


func _run() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for path in levels:
		var t0 := Time.get_ticks_usec()
		var packed: PackedScene = load(path)
		var t1 := Time.get_ticks_usec()
		var level := packed.instantiate()
		root.add_child(level)
		current_scene = level
		var t2 := Time.get_ticks_usec()
		for i in 240:
			await process_frame
		var totals := {"nodes": 0, "scripted": 0, "process": 0, "physics": 0}
		_count(level, totals)
		var frames: Array[float] = []
		var cpu := 0.0
		var phys := 0.0
		var last := Time.get_ticks_usec()
		for i in 600:
			await process_frame
			var now := Time.get_ticks_usec()
			frames.append((now - last) / 1000.0)
			last = now
			cpu += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
			phys += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		frames.sort()
		print("RESULT ", JSON.stringify({
			"level": path,
			"load_ms": (t1 - t0) / 1000.0,
			"instantiate_ready_ms": (t2 - t1) / 1000.0,
			"totals": totals,
			"frame_ms_median": frames[300],
			"frame_ms_p99": frames[594],
			"frame_ms_max": frames[599],
			"process_ms_avg": cpu / 600.0,
			"physics_ms_avg": phys / 600.0,
			"static_mem_mb": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
			"video_mem_mb": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
			"draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		}))
		level.queue_free()
		for i in 30:
			await process_frame
	quit()
