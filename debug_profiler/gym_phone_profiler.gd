extends Node

## Temporary: opens the Rooftop Gym, switches one part off at a time and times
## each. Never merge. Runs on Android, or on desktop with `-- --profile-gym`.

const GYM := "res://levels/rooftop_gym/rooftop_parkour_gym.tscn"
const SETTLE := 1.2
const MEASURE := 3.5

var _label: Label
var _rows: PackedStringArray = []
var _vp: RID
var _step := 0


func _ready() -> void:
	if not (OS.has_feature("android") or "--profile-gym" in OS.get_cmdline_user_args()):
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	var layer := CanvasLayer.new()
	layer.name = "ProfilerOverlay"
	layer.layer = 120
	add_child(layer)
	_label = Label.new()
	_label.position = Vector2(150, 90)
	_label.add_theme_font_size_override("font_size", 22)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 8)
	layer.add_child(_label)
	DisplayServer.screen_set_keep_on(true)
	_run.call_deferred()


func _run() -> void:
	_label.text = "Gym profiler: loading. Please don't touch the screen."
	await get_tree().create_timer(2.0).timeout
	get_tree().change_scene_to_file(GYM)
	await get_tree().create_timer(12.0).timeout
	var gym := get_tree().current_scene
	var root := get_tree().root
	_vp = root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_vp, true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	print("GYMPROF|info|%s|%s|window %s|scale %s|msaa %d|quality %d" % [
		OS.get_model_name(), RenderingServer.get_video_adapter_name(), root.size,
		root.scaling_3d_scale, root.msaa_3d, GameSettings.quality])
	var world_sky: Node = gym.get_node("WorldSky")
	var env: Environment = (gym.get_node("WorldEnvironment") as WorldEnvironment).environment
	var sun: DirectionalLight3D = gym.get_node("SunLight")
	var tower: Node3D = gym.get_node("ClimbTower")
	var player: Node3D = gym.get_node("Player")
	var background := env.background_mode
	var ambient := env.ambient_light_source
	var reflected := env.reflected_light_source
	var sky := env.sky
	var sky_material: ShaderMaterial = sky.sky_material
	var live_shader := sky_material.shader
	# Reading TIME anywhere makes Godot rebuild the sky light every frame.
	var still_shader := Shader.new()
	still_shader.code = live_shader.code.replace("use_engine_time ? TIME : cloud_time", "cloud_time")
	print("GYMPROF|still shader made|", still_shader.code != live_shader.code)

	await _measure("baseline")
	world_sky.process_mode = Node.PROCESS_MODE_DISABLED
	sky_material.shader = still_shader
	await _measure("sky updates off")
	env.background_mode = Environment.BG_COLOR
	env.sky = null
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	await _measure("sky removed")
	env.sky = sky
	env.background_mode = background
	env.ambient_light_source = ambient
	env.reflected_light_source = reflected
	sky_material.shader = live_shader
	world_sky.process_mode = Node.PROCESS_MODE_INHERIT
	sun.shadow_enabled = false
	await _measure("shadows off")
	sun.shadow_enabled = true
	tower.visible = false
	await _measure("tower hidden")
	tower.visible = true
	await _measure("baseline")
	player.visible = false
	await _measure("character hidden")
	player.visible = true
	player.process_mode = Node.PROCESS_MODE_DISABLED
	await _measure("character frozen")
	player.process_mode = Node.PROCESS_MODE_INHERIT
	var hidden: Array[CanvasLayer] = []
	for layer: CanvasLayer in root.find_children("*", "CanvasLayer", true, false):
		if layer.visible and layer.name != "ProfilerOverlay":
			layer.visible = false
			hidden.append(layer)
	await _measure("buttons and menus hidden")
	for layer in hidden:
		layer.visible = true
	root.scaling_3d_scale = 0.5
	await _measure("half resolution")
	root.scaling_3d_scale = 1.0
	root.disable_3d = true
	await _measure("no 3D at all")
	root.disable_3d = false
	await _measure("baseline")
	GameSettings.quality = 0
	GameSettings.call("_apply_graphics")
	await _measure("Low")
	world_sky.process_mode = Node.PROCESS_MODE_DISABLED
	sky_material.shader = still_shader
	await _measure("Low + sky updates off")
	tower.visible = false
	await _measure("Low + sky updates off + tower hidden")
	print("GYMPROF|done")
	_label.text = "Finished. You can close this app.\n" + "\n".join(_rows)


func _measure(title: String) -> void:
	_step += 1
	_label.text = "Gym profiler %d of 15: %s\nPlease don't touch the screen." % [_step, title]
	await get_tree().create_timer(SETTLE).timeout
	print("GYMPROF|start|", title)
	var frames: Array[float] = []
	var gpu: Array[float] = []
	var cpu: Array[float] = []
	var last := Time.get_ticks_usec()
	var end := last + int(MEASURE * 1000000.0)
	while last < end:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		frames.append((now - last) / 1000.0)
		last = now
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(_vp))
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(_vp) + RenderingServer.get_frame_setup_time_cpu())
	print("GYMPROF|result|%s|frame %.1f|gpu %.1f|render cpu %.1f|process %.1f|physics %.1f|draws %d|triangles %d|n %d" % [
		title, _median(frames), _median(gpu), _median(cpu),
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), frames.size()])
	_rows.append("%s: %.0f ms, graphics %.0f ms" % [title, _median(frames), _median(gpu)])


func _median(values: Array[float]) -> float:
	var sorted := values.duplicate()
	sorted.sort()
	return sorted[sorted.size() / 2]
