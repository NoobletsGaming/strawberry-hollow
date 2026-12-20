extends Node3D
## Game adapter around the reusable Chibi player and the practice course.

const DESTINATION_ID: StringName = &"character_practice"
const TITLE_SCENE_PATH := "res://ui/menu/main_menu.tscn"
const MainMenuScript := preload("res://ui/menu/scripts/main_menu.gd")
const MenuTouchPointer := preload("res://ui/hud/menu_touch_pointer.gd")

signal return_to_atlas_requested(destination_id: StringName)

## Node paths let another authored practice course reuse the same input, pause,
## reset, and Atlas-return adapter without changing the small Character Practice
## fixture's existing scene layout.
@export var destination_id: StringName = DESTINATION_ID
@export var player_path := NodePath("Playground/Player")
@export var touch_controls_path := NodePath("PracticeHUD/TouchControls")
@export var playground_hud_path := NodePath("Playground/HUD")

@onready var player: ChibiPlayer = get_node_or_null(player_path) as ChibiPlayer
@onready var touch_controls: CharacterPracticeTouchControls = get_node_or_null(
	touch_controls_path
) as CharacterPracticeTouchControls

var _touch_layout := false
var _game_paused := false
var _tree_was_paused := false
var _pause_layer: CanvasLayer
var _pause_root: Control
var _resume_button: Button
var _pause_touch_pointer = MenuTouchPointer.new()
var _touch_jump_held := false
var _touch_slide_held := false
var _expressions: CanvasLayer


func _enter_tree() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_touch_layout = OS.has_feature("mobile") or OS.get_cmdline_user_args().has("--mobile-menu")
	# Configure before the nested player scene captures the pointer in _ready.
	var nested_player := get_node_or_null(player_path)
	if nested_player != null:
		nested_player.set("capture_pointer_on_ready", not _touch_layout)


func _ready() -> void:
	if is_instance_valid(player):
		player.add_to_group(&"chibi_input")
	var settings := get_node_or_null("/root/GameSettings")
	if settings != null and is_instance_valid(player):
		player.set_camera_settings(float(settings.get("sensitivity")), bool(settings.get("invert_y")))
	_build_pause_menu()
	touch_controls.move_changed.connect(_on_touch_move_changed)
	touch_controls.look_delta.connect(_on_touch_look_delta)
	touch_controls.jump_changed.connect(_on_touch_jump_changed)
	touch_controls.slide_changed.connect(_on_touch_slide_changed)
	touch_controls.reset_pressed.connect(reset_player)
	touch_controls.pause_pressed.connect(toggle_pause)
	touch_controls.set_touch_enabled(_touch_layout)
	var playground_hud := get_node_or_null(playground_hud_path) as CanvasLayer \
		if not playground_hud_path.is_empty() else null
	if playground_hud != null:
		playground_hud.visible = false
	if not _touch_layout:
		_build_desktop_hints()
	if player != null:
		player.reset_player()
		player.set_controls_enabled(false)
		player.set_controls_enabled(true)
		_expressions = preload("res://features/character_practice/practice_expression_host.gd").new()
		_expressions.name = "PracticeExpressions"
		_expressions.layer = 34
		_expressions.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(_expressions)
		_expressions.call("bind_session", self, player, touch_controls)


func _exit_tree() -> void:
	if _game_paused and is_inside_tree():
		get_tree().paused = _tree_was_paused
	if is_instance_valid(player):
		player.set_controls_enabled(false)
	if is_instance_valid(touch_controls):
		touch_controls.set_touch_enabled(false)


func _input(event: InputEvent) -> void:
	if is_instance_valid(_expressions) and bool(_expressions.call("is_system_back_guarded")) \
			and (event.is_action_pressed(&"ui_cancel") or (event is InputEventJoypadButton \
			and event.pressed and event.button_index == JOY_BUTTON_B)):
		get_viewport().set_input_as_handled()
		return
	if _game_paused and (event is InputEventScreenTouch or event is InputEventScreenDrag):
		_pause_touch_pointer.forward(get_viewport(), event)
		return
	if event is InputEventKey:
		var key_event := event as InputEventKey
		if key_event.pressed and not key_event.echo and key_event.keycode == KEY_ESCAPE:
			toggle_pause()
			get_viewport().set_input_as_handled()
			return
	if event is InputEventJoypadButton:
		var button_event := event as InputEventJoypadButton
		if button_event.pressed and button_event.button_index == JOY_BUTTON_START:
			toggle_pause()
			get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if _blocks_pause_input():
			return
		if is_instance_valid(_expressions) and (bool(_expressions.call("handle_expression_system_back")) \
				or bool(_expressions.call("is_system_back_guarded"))):
			return
		if not _game_paused:
			pause_game()
		get_viewport().set_input_as_handled()


## Hosted courses can reserve Back for a modal surface.
func _blocks_pause_input() -> bool:
	return false


func toggle_pause() -> void:
	if _game_paused:
		resume_game()
	else:
		pause_game()


func pause_game() -> void:
	if _game_paused:
		return
	_game_paused = true
	_tree_was_paused = get_tree().paused
	if is_instance_valid(player):
		player.set_controls_enabled(false)
	if is_instance_valid(touch_controls):
		touch_controls.set_touch_enabled(false)
	_pause_root.show()
	_resume_button.grab_focus()
	get_tree().paused = true


func resume_game() -> void:
	if not _game_paused:
		return
	_game_paused = false
	get_tree().paused = _tree_was_paused
	_pause_root.hide()
	if is_instance_valid(player):
		player.set_controls_enabled(true)
	if is_instance_valid(touch_controls):
		touch_controls.set_touch_enabled(_touch_layout)


func reset_player() -> void:
	if is_instance_valid(player):
		player.call("reset_player")


func return_to_atlas() -> void:
	if _game_paused:
		_game_paused = false
		get_tree().paused = _tree_was_paused
	if is_instance_valid(player):
		player.set_controls_enabled(false)
	if is_instance_valid(touch_controls):
		touch_controls.set_touch_enabled(false)
	return_to_atlas_requested.emit(destination_id)
	MainMenuScript.request_atlas_return(destination_id)
	var error := get_tree().change_scene_to_file(TITLE_SCENE_PATH)
	if error != OK:
		push_error("Character Practice could not return to the Atlas: %s" % error_string(error))


func is_game_paused() -> bool:
	return _game_paused


func _on_touch_move_changed(direction: Vector2) -> void:
	if is_instance_valid(player):
		player.set_touch_move(direction)


func _on_touch_look_delta(pixel_delta: Vector2) -> void:
	if is_instance_valid(player):
		player.look_by(pixel_delta)


func _on_touch_jump_changed(pressed: bool) -> void:
	_touch_jump_held = pressed
	_set_touch_actions()


func _on_touch_slide_changed(pressed: bool) -> void:
	_touch_slide_held = pressed
	_set_touch_actions()


func _set_touch_actions() -> void:
	if is_instance_valid(player):
		player.set_touch_actions(_touch_jump_held, _touch_slide_held)


func _build_pause_menu() -> void:
	_pause_layer = CanvasLayer.new()
	_pause_layer.name = "PauseMenu"
	_pause_layer.layer = 40
	_pause_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_pause_layer)

	_pause_root = Control.new()
	_pause_root.name = "PauseRoot"
	_pause_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pause_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_pause_root.visible = false
	_pause_layer.add_child(_pause_root)

	var scrim := ColorRect.new()
	scrim.name = "Scrim"
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.color = Color(0.08, 0.13, 0.12, 0.76)
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	_pause_root.add_child(scrim)

	var center := CenterContainer.new()
	center.name = "Center"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pause_root.add_child(center)

	var panel := PanelContainer.new()
	panel.name = "Panel"
	panel.custom_minimum_size = Vector2(360.0, 370.0 if _touch_layout else 310.0)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color("e6d8c3")
	panel_style.border_color = Color("715a4a")
	panel_style.set_border_width_all(2)
	panel_style.set_corner_radius_all(18)
	panel_style.content_margin_left = 24.0
	panel_style.content_margin_top = 24.0
	panel_style.content_margin_right = 24.0
	panel_style.content_margin_bottom = 24.0
	panel.add_theme_stylebox_override("panel", panel_style)
	center.add_child(panel)

	var column := VBoxContainer.new()
	column.name = "Actions"
	column.add_theme_constant_override("separation", 12)
	panel.add_child(column)

	var title := Label.new()
	title.text = "Taking a breather"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.accessibility_name = "Paused"
	title.add_theme_color_override("font_color", Color("302b3d"))
	title.add_theme_font_size_override("font_size", 25 if _touch_layout else 27)
	column.add_child(title)

	var hint := Label.new()
	hint.text = "Tap Resume to continue" if _touch_layout else "Escape or Start to resume"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.accessibility_name = "Pause menu help"
	hint.add_theme_color_override("font_color", Color("574e5d"))
	column.add_child(hint)

	_resume_button = _make_pause_button("Resume")
	_resume_button.pressed.connect(resume_game)
	column.add_child(_resume_button)
	var reset_button := _make_pause_button("Reset practice")
	reset_button.pressed.connect(func() -> void:
		reset_player()
		resume_game()
	)
	column.add_child(reset_button)
	var return_button := _make_pause_button("Return to Atlas")
	return_button.pressed.connect(return_to_atlas)
	column.add_child(return_button)


func _build_desktop_hints() -> void:
	var panel := PanelContainer.new()
	panel.name = "DesktopHints"
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = 22.0
	panel.offset_top = -150.0
	panel.offset_right = 670.0
	panel.offset_bottom = -20.0
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.20, 0.17, 0.91)
	style.border_color = Color(0.96, 0.88, 0.71, 0.86)
	style.set_border_width_all(1)
	style.set_corner_radius_all(15)
	style.content_margin_left = 15.0
	style.content_margin_top = 8.0
	style.content_margin_right = 15.0
	style.content_margin_bottom = 8.0
	panel.add_theme_stylebox_override("panel", style)
	$PracticeHUD.add_child(panel)
	var hints := Label.new()
	hints.name = "Hints"
	hints.text = "MOVE   WASD / left stick       SHIFT   walk\nJUMP   Space / A       SLIDE / ROLL   C / Ctrl\nMOUSE / RIGHT STICK   steer       W   follow camera\nZOOM   wheel / scroll / pinch       ALT   temporary cursor\nESC / START   pause       RESET   R / Back"
	hints.add_theme_color_override("font_color", Color(0.97, 0.91, 0.75, 1.0))
	hints.add_theme_font_size_override("font_size", 16)
	hints.accessibility_name = "Character Practice keyboard and gamepad controls"
	panel.add_child(hints)


func _make_pause_button(label: String) -> Button:
	var button := Button.new()
	button.text = label
	button.custom_minimum_size = Vector2(0.0, 70.0 if _touch_layout else 44.0)
	button.focus_mode = Control.FOCUS_ALL
	button.accessibility_name = label
	button.add_theme_color_override("font_color", Color("302b3d"))
	button.add_theme_color_override("font_hover_color", Color("201d2a"))
	button.add_theme_font_size_override("font_size", 20 if _touch_layout else 18)
	button.add_theme_stylebox_override("normal", _pause_button_style(
		Color("f8eddd"), Color("715a4a"), 1
	))
	button.add_theme_stylebox_override("hover", _pause_button_style(
		Color("fff5da"), Color("715a4a"), 2
	))
	button.add_theme_stylebox_override("pressed", _pause_button_style(
		Color("d6e8d9"), Color("245b50"), 2
	))
	button.add_theme_stylebox_override("focus", _pause_button_style(
		Color("fff9e9"), Color("12685c"), 4
	))
	return button


func _pause_button_style(background: Color, border: Color, border_width: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(11)
	style.content_margin_left = 16.0
	style.content_margin_top = 8.0
	style.content_margin_right = 16.0
	style.content_margin_bottom = 8.0
	return style
