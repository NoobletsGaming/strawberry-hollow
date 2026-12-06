@tool
extends EditorPlugin

const BASE_PATHS = [
	"res://addons/scene_builder/",
	"res://addons/scene_builder/addons/scene_builder/"
]
const BalanceRopeDraw := preload("res://addons/scene_builder/scene_builder_balance_rope.gd")

var scene_builder_dock : SceneBuilderDock
var scene_builder_commands : SceneBuilderCommands
var scene_builder_config : SceneBuilderConfig
var _rope_draw: BalanceRopeDraw

func _enter_tree() -> void:
	var base_path = _find_valid_base_path()
	if not base_path:
		printerr("SceneBuilder addon files not found in expected locations.")
		return

	if not _load_or_create_components(base_path):
		return

	scene_builder_dock.update_config(scene_builder_config)
	scene_builder_commands.update_config(scene_builder_config)
	
	add_child(scene_builder_commands)
	add_child(scene_builder_dock)
	var dock := scene_builder_dock.scene_builder_dock
	if dock != null:
		_rope_draw = BalanceRopeDraw.new()
		var draw_button: Button = dock.get_node("%DrawBalanceRope")
		var draw_status: Label = dock.get_node("%BalanceRopeStatus")
		_rope_draw.setup(draw_button, draw_status, get_undo_redo())
		draw_button.toggled.connect(_toggle_rope_draw)
		scene_changed.connect(_on_rope_scene_changed)
		set_input_event_forwarding_always_enabled()


func _toggle_rope_draw(enabled: bool) -> void:
	if enabled:
		scene_builder_dock.end_placement_mode()
		_rope_draw.begin(get_editor_interface().get_edited_scene_root() as Node3D)
	else:
		_rope_draw.cancel()


func _on_rope_scene_changed(_root: Node) -> void:
	_rope_draw.cancel()

func _find_valid_base_path() -> String:
	for path in BASE_PATHS:
		if ResourceLoader.exists(path + "scene_builder_dock.gd") and \
		   ResourceLoader.exists(path + "scene_builder_commands.gd") and \
		   ResourceLoader.exists(path + "scene_builder_config.gd"):
			return path
	return ""

func _load_or_create_components(base_path: String) -> bool:
	scene_builder_dock = load(base_path + "scene_builder_dock.gd").new()
	scene_builder_commands = load(base_path + "scene_builder_commands.gd").new()
	
	var config_path = base_path + "scene_builder_config.tres"
	var config_script = load(base_path + "scene_builder_config.gd")
	
	if ResourceLoader.exists(config_path):
		print("[SceneBuilderPlugin] Configuration file found")
		scene_builder_config = load(config_path)
	else:
		scene_builder_config = config_script.new()
		var err = ResourceSaver.save(scene_builder_config, config_path)
		print("[SceneBuilderPlugin] Configuration file not found, a new one has been saved to: ", config_path)
		if err != OK:
			printerr("[SceneBuilderPlugin] Failed to save new config file")
			return false
	return true

func _exit_tree():
	if _rope_draw != null:
		scene_changed.disconnect(_on_rope_scene_changed)
		_rope_draw.cancel()
		_rope_draw = null
	if scene_builder_commands:
		scene_builder_commands.queue_free()
	if scene_builder_dock:
		scene_builder_dock.queue_free()

func _handles(object):
	return object is Node3D

func _forward_3d_gui_input(camera : Camera3D, event : InputEvent) -> AfterGUIInput:
	if _rope_draw != null and _rope_draw.active:
		if scene_builder_dock.placement_mode_enabled:
			_rope_draw.cancel()
		else:
			return _rope_draw.forward_input(camera, event)
	if not is_instance_valid(scene_builder_dock):
		return AFTER_GUI_INPUT_PASS
	return scene_builder_dock.forward_3d_gui_input(camera, event)
