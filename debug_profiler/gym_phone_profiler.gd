extends Node

## Temporary, never merge: runs measuring scripts copied into the app's own
## folder, so one phone build can run many profiles.

const PROBE := "user://probe.gd"

var status: Label
var blocker: Node
var panel: CanvasLayer


func _ready() -> void:
	if not (OS.has_feature("android") or "--profile-gym" in OS.get_cmdline_user_args()):
		set_process(false)
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	panel = preload("res://debug_profiler/phone_test_panel.gd").new()
	panel.name = "PhoneTestPanel"
	add_child(panel)
	var layer := CanvasLayer.new()
	layer.name = "ProfilerOverlay"
	layer.layer = 120
	add_child(layer)
	status = Label.new()
	status.position = Vector2(150, 90)
	status.add_theme_font_size_override("font_size", 16)
	status.add_theme_color_override("font_outline_color", Color.BLACK)
	status.add_theme_constant_override("outline_size", 8)
	layer.add_child(status)
	DisplayServer.screen_set_keep_on(true)
	_poll.call_deferred()


## Input reaches the last node first, so keep the blocker behind every scene.
func _process(_delta: float) -> void:
	if is_instance_valid(blocker) and blocker.is_inside_tree():
		get_tree().root.move_child(blocker, -1)


func block_touches(on: bool) -> void:
	if on and not is_instance_valid(blocker):
		blocker = preload("res://debug_profiler/touch_blocker.gd").new()
		get_tree().root.add_child(blocker)
	elif not on and is_instance_valid(blocker):
		blocker.queue_free()


func _poll() -> void:
	while true:
		await get_tree().create_timer(1.0).timeout
		if not FileAccess.file_exists(PROBE):
			continue
		var script := GDScript.new()
		script.source_code = FileAccess.get_file_as_string(PROBE)
		DirAccess.remove_absolute(PROBE)
		if script.reload() != OK:
			status.text = "Profiler: the script has an error."
			continue
		var probe: Node = script.new()
		probe.process_mode = Node.PROCESS_MODE_ALWAYS
		probe.set("host", self)
		add_child(probe)
		await probe.run()
		probe.queue_free()
