extends CanvasLayer
## Course-only controls. Checkpoint and return actions live in a journal page;
## the Place action appears in normal play only at the marked target.

const BUTTON_STYLE := preload("res://ui/menu/journal/journal_button_style.gd")
const PICNIC_BUTTON_STYLE := preload("res://ui/menu/picnic_button_style.gd")
const COURSE_PAUSE_PAGE_SCRIPT := preload("res://levels/nature_obstacle_course/controls/course_pause_page.gd")
const INK := Color("#4f1939")

var course: Node
var runner: ParkourController
var checkpoint_label: Label
var place_touch_button: Button
var return_to_atlas_button: Button
var previous_checkpoint_button: Button
var next_checkpoint_button: Button
var reset_button: Button

var _pause_panel: PanelContainer
var _availability_label: Label


func bind(course_root: Node, target_runner: ParkourController) -> void:
	course = course_root
	runner = target_runner


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 24
	_build_controls()
	_pause_panel.hide()


func _process(_delta: float) -> void:
	refresh()


func take_pause_page() -> Control:
	if not is_instance_valid(_pause_panel):
		return null
	var parent := _pause_panel.get_parent()
	if parent != null:
		parent.remove_child(_pause_panel)
	_pause_panel.show()
	var page := COURSE_PAUSE_PAGE_SCRIPT.new() as Control
	page.name = "NatureCoursePageContent"
	page.call("bind_controls", _pause_panel, previous_checkpoint_button,
		next_checkpoint_button, reset_button, return_to_atlas_button)
	return page


func refresh() -> void:
	if not is_instance_valid(course):
		return
	var count := int(course.call("get_checkpoint_count"))
	var index := int(course.call("get_selected_checkpoint_index"))
	var label := str(course.call("get_checkpoint_label", index))
	if is_instance_valid(checkpoint_label):
		checkpoint_label.text = "Checkpoint %d/%d · %s" % [index + 1, count, label]
	if is_instance_valid(previous_checkpoint_button):
		previous_checkpoint_button.disabled = count < 2
	if is_instance_valid(next_checkpoint_button):
		next_checkpoint_button.disabled = count < 2
	var place_available := bool(course.call("can_place_carried_item"))
	if is_instance_valid(place_touch_button):
		place_touch_button.visible = place_available and not _is_pause_open()
	if is_instance_valid(_availability_label):
		_availability_label.text = "At the stand: Place (F / R3 / touch)." \
			if place_available else "Pick up (E / X), then carry the pebble to the marked stand."


func _build_controls() -> void:
	var root_control := Control.new()
	root_control.name = "ControlsRoot"
	root_control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root_control)

	_pause_panel = PanelContainer.new()
	_pause_panel.name = "CoursePausePanel"
	_pause_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_pause_panel.offset_left = -358.0
	_pause_panel.offset_right = -16.0
	_pause_panel.offset_top = 18.0
	_pause_panel.offset_bottom = 385.0
	# Let the controls sit directly on the journal paper instead of adding a
	# second card over the book art.
	_pause_panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_pause_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_pause_panel.process_mode = Node.PROCESS_MODE_ALWAYS
	root_control.add_child(_pause_panel)

	var margin := MarginContainer.new()
	margin.name = "PanelMargin"
	margin.add_theme_constant_override("margin_left", 5)
	margin.add_theme_constant_override("margin_right", 5)
	margin.add_theme_constant_override("margin_top", 4)
	margin.add_theme_constant_override("margin_bottom", 4)
	_pause_panel.add_child(margin)

	var column := VBoxContainer.new()
	column.name = "CourseControlsColumn"
	column.add_theme_constant_override("separation", 5)
	margin.add_child(column)

	var heading := _new_label("CourseControlsHeading", "NATURE COURSE", 19)
	column.add_child(heading)
	checkpoint_label = _new_label("CheckpointLabel", "Checkpoint", 16)
	checkpoint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(checkpoint_label)

	var checkpoint_row := HBoxContainer.new()
	checkpoint_row.name = "CheckpointButtons"
	checkpoint_row.add_theme_constant_override("separation", 6)
	column.add_child(checkpoint_row)
	previous_checkpoint_button = _new_button("PreviousCheckpointButton", "Previous")
	previous_checkpoint_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	previous_checkpoint_button.pressed.connect(_cycle_checkpoint.bind(-1))
	checkpoint_row.add_child(previous_checkpoint_button)
	next_checkpoint_button = _new_button("NextCheckpointButton", "Next")
	next_checkpoint_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	next_checkpoint_button.pressed.connect(_cycle_checkpoint.bind(1))
	checkpoint_row.add_child(next_checkpoint_button)

	reset_button = _new_button("ResetButton", "Reset to checkpoint")
	reset_button.pressed.connect(_reset_selected_checkpoint)
	column.add_child(reset_button)

	_availability_label = _new_label(
		"CarryInstructions",
		"Pick up (E / X), then carry the pebble to the marked stand.",
		12
	)
	_availability_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(_availability_label)

	return_to_atlas_button = _new_button("ReturnToAtlasButton", "Return to Atlas")
	return_to_atlas_button.custom_minimum_size.y = 48.0
	BUTTON_STYLE.apply(
		return_to_atlas_button,
		BUTTON_STYLE.Role.RESUME,
		false,
		PICNIC_BUTTON_STYLE.FrameSize.SMALL
	)
	return_to_atlas_button.pressed.connect(_return_to_atlas)
	column.add_child(return_to_atlas_button)

	var shortcut_hint := _new_label(
		"ShortcutHint",
		"Checkpoint [ / ] or L1 / R1 · Reset R or L3 · Use the Return button",
		11
	)
	shortcut_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(shortcut_hint)

	place_touch_button = _new_button("PlaceTouchButton", "Place pebble")
	place_touch_button.anchor_left = 1.0
	place_touch_button.anchor_right = 1.0
	place_touch_button.anchor_top = 0.57
	place_touch_button.anchor_bottom = 0.57
	place_touch_button.offset_left = -210.0
	place_touch_button.offset_right = -20.0
	place_touch_button.offset_top = -28.0
	place_touch_button.offset_bottom = 28.0
	place_touch_button.accessibility_description = "Place the carried river pebble at the marked stand."
	place_touch_button.pressed.connect(_place_carried_item)
	root_control.add_child(place_touch_button)


func _new_label(node_name: String, value: String, font_size: int) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", INK)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _new_button(node_name: String, value: String) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = value
	button.custom_minimum_size = Vector2(0.0, 42.0)
	button.focus_mode = Control.FOCUS_ALL
	button.add_theme_font_size_override("font_size", 14)
	BUTTON_STYLE.apply(button, BUTTON_STYLE.Role.ACTION)
	return button


func _is_pause_open() -> bool:
	return is_instance_valid(runner) and is_instance_valid(runner.touch_hud) \
		and runner.touch_hud.menu_open


func _input(event: InputEvent) -> void:
	if not is_instance_valid(course):
		return
	var pause_open := _is_pause_open()
	if event is InputEventKey:
		var key_event := event as InputEventKey
		if not key_event.pressed or key_event.echo or key_event.shift_pressed \
				or key_event.alt_pressed or key_event.ctrl_pressed or key_event.meta_pressed:
			return
		var key := key_event.physical_keycode if key_event.physical_keycode != KEY_NONE else key_event.keycode
		if key == KEY_F and not pause_open and bool(course.call("can_place_carried_item")):
			_place_carried_item()
			get_viewport().set_input_as_handled()
			return
		if not pause_open:
			return
		match key:
			KEY_BRACKETLEFT:
				_cycle_checkpoint(-1)
				get_viewport().set_input_as_handled()
			KEY_BRACKETRIGHT:
				_cycle_checkpoint(1)
				get_viewport().set_input_as_handled()
			KEY_R:
				_reset_selected_checkpoint()
				get_viewport().set_input_as_handled()
		return
	if event is InputEventJoypadButton:
		var button_event := event as InputEventJoypadButton
		if not button_event.pressed:
			return
		if button_event.button_index == JOY_BUTTON_RIGHT_STICK and not pause_open \
				and bool(course.call("can_place_carried_item")):
			_place_carried_item()
			get_viewport().set_input_as_handled()
			return
		if not pause_open:
			return
		match button_event.button_index:
			JOY_BUTTON_LEFT_SHOULDER:
				_cycle_checkpoint(-1)
				get_viewport().set_input_as_handled()
			JOY_BUTTON_RIGHT_SHOULDER:
				_cycle_checkpoint(1)
				get_viewport().set_input_as_handled()
			JOY_BUTTON_LEFT_STICK:
				_reset_selected_checkpoint()
				get_viewport().set_input_as_handled()


func _cycle_checkpoint(direction: int) -> void:
	if not is_instance_valid(course):
		return
	var count := int(course.call("get_checkpoint_count"))
	if count <= 0:
		return
	var current := int(course.call("get_selected_checkpoint_index"))
	var next_index := posmod(current + direction, count)
	course.call("restart_from_checkpoint", next_index)
	refresh()


func _reset_selected_checkpoint() -> void:
	if is_instance_valid(course):
		course.call("restart_from_checkpoint")
	refresh()


func _place_carried_item() -> void:
	if is_instance_valid(course):
		course.call("try_place_carried_item")
	refresh()


func _return_to_atlas() -> void:
	if is_instance_valid(course):
		course.call("return_to_atlas")
