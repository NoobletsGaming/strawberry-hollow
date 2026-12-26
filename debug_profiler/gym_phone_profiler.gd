extends Node

## Temporary: opens the Rooftop Gym and compares the old and new sky from the
## same view. Never merge. Runs on Android, or with `-- --profile-gym`.

const GYM := "res://levels/rooftop_gym/rooftop_parkour_gym.tscn"
const SETTLE := 1.2
const MEASURE := 4.0
const OLD_SKY := 2
const NEW_SKY := 0

var _label: Label
var _rows: PackedStringArray = []
var _vp: RID
var _step := 0
var _blocker: Node


func _ready() -> void:
	if not (OS.has_feature("android") or "--profile-gym" in OS.get_cmdline_user_args()):
		set_process(false)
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
	_blocker = preload("res://debug_profiler/touch_blocker.gd").new()
	get_tree().root.add_child.call_deferred(_blocker)
	_run.call_deferred()


## Input reaches the last node first, so keep the blocker behind every scene.
func _process(_delta: float) -> void:
	if is_instance_valid(_blocker) and _blocker.is_inside_tree():
		get_tree().root.move_child(_blocker, -1)


func _run() -> void:
	_label.text = "Gym profiler: loading. Touches are ignored until it finishes."
	await get_tree().create_timer(2.0).timeout
	var first_quality: int = GameSettings.quality
	get_tree().change_scene_to_file(GYM)
	await get_tree().create_timer(14.0).timeout
	var gym := get_tree().current_scene
	var root := get_tree().root
	_vp = root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_vp, true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var sky: WorldSky = gym.get_node("WorldSky")
	var env: Environment = (gym.get_node("WorldEnvironment") as WorldEnvironment).environment
	var tower: Node3D = gym.get_node("ClimbTower")
	var player: Node3D = gym.get_node("Player")

	_quality(0)
	await _measure("Low, new sky")
	sky.use_quality(OLD_SKY)
	await _measure("Low, old sky")
	sky.use_quality(NEW_SKY)
	await _measure("Low, new sky")
	var kept := env.sky
	env.background_mode = Environment.BG_COLOR
	env.sky = null
	await _measure("Low, no sky")
	env.sky = kept
	env.background_mode = Environment.BG_SKY
	tower.visible = false
	await _measure("Low, new sky, no tower")
	tower.visible = true
	player.visible = false
	await _measure("Low, new sky, no character")
	player.visible = true
	player.process_mode = Node.PROCESS_MODE_DISABLED
	await _measure("Low, new sky, character frozen")
	player.process_mode = Node.PROCESS_MODE_INHERIT
	root.scaling_3d_scale = 0.5
	await _measure("Low, new sky, half resolution")
	_quality(2)
	await _measure("High, old sky")
	sky.use_quality(NEW_SKY)
	await _measure("High, new sky")
	_quality(0)
	sky.use_quality(OLD_SKY)
	await _measure("Low, old sky")
	sky.use_quality(NEW_SKY)
	await _measure("Low, new sky")

	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
	var text := "First start quality: %s\n%s" % [GameSettings.QUALITY_LABELS[first_quality], "\n".join(_rows)]
	var file := FileAccess.open("user://gymprof.txt", FileAccess.WRITE)
	file.store_string(text + "\nGYMPROF done\n")
	file.close()
	print("GYMPROF done\n", text)
	_label.text = "Finished. You can play now.\n" + text
	_blocker.queue_free()
	await get_tree().create_timer(30.0).timeout
	_label.text = ""


func _quality(value: int) -> void:
	GameSettings.quality = value
	GameSettings.call("_apply_graphics")
	(get_tree().current_scene.get_node("WorldSky") as WorldSky).use_quality(value)


func _measure(title: String) -> void:
	_step += 1
	_label.text = "Gym profiler %d of 12: %s\nTouches are ignored until it finishes." % [_step, title]
	await get_tree().create_timer(SETTLE).timeout
	var frames: Array[float] = []
	var gpu: Array[float] = []
	var last := Time.get_ticks_usec()
	var end := last + int(MEASURE * 1000000.0)
	while last < end:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		frames.append((now - last) / 1000.0)
		last = now
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(_vp))
	var frame := _median(frames)
	_rows.append("%s: %.0f ms (%.1f fps), graphics %.0f ms" % [title, frame, 1000.0 / frame, _median(gpu)])


func _median(values: Array[float]) -> float:
	var sorted := values.duplicate()
	sorted.sort()
	return sorted[sorted.size() / 2]
