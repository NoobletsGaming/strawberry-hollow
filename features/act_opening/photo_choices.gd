extends Control
## A page from the family album. Selection previews the pose before the shutter.

const POSES := [&"smile", &"bunny", &"silly"]
const PERFORMANCE := preload("res://features/act_opening/photo_performance.gd")
const PAPER := Color("f7e8c5")
const INK := Color("543726")
const HONEY := Color("efbd65")
const LORA := preload("res://assets/fonts/lora/Lora.ttf")

class PaperPanel extends PanelContainer:
	func _draw() -> void:
		var ink := Color("a77d4d")
		# A ruled margin, punched binding and two pencil marks at the corner.
		draw_line(Vector2(10, 14), Vector2(10, size.y - 14), Color("cfad78"), 1.0, true)
		for y: float in [25.0, size.y * 0.5, size.y - 25.0]:
			draw_circle(Vector2(6, y), 2.1, Color("a68355"), true, -1, true)
		draw_line(Vector2(19, size.y - 9), Vector2(size.x - 15, size.y - 9), Color("dfc493"), 1.0, true)
		for i in 5:
			var p := Vector2(size.x - 32 + i * 3, 10)
			draw_line(p, p + Vector2(2, 5 if i % 2 else 7), ink, 1.0, true)

class PoseButton extends Button:
	var pose_index := 0

	func _ellipse(center: Vector2, radius: Vector2, angle: float, color: Color, width: float) -> void:
		var points := PackedVector2Array()
		for i in 33:
			var a := TAU * float(i) / 32.0
			points.append(center + (Vector2(cos(a), sin(a)) * radius).rotated(angle))
		draw_polyline(points, color, width, true)

	func _draw() -> void:
		var ink := Color("68452d")
		var c := Vector2(24, size.y * 0.5 + 2)
		_ellipse(c, Vector2(9, 9), 0, ink, 1.5)
		if pose_index == 1:
			_ellipse(c + Vector2(-4, -11), Vector2(2.5, 6), -0.35, ink, 1.3)
			_ellipse(c + Vector2(4, -11), Vector2(2.5, 6), 0.35, ink, 1.3)
		draw_circle(c + Vector2(-3, -2), 1.15, ink, true, -1, true)
		if pose_index == 2:
			draw_line(c + Vector2(2, -2), c + Vector2(5, -1), ink, 1.5, true)
		else:
			draw_circle(c + Vector2(3, -2), 1.15, ink, true, -1, true)
		draw_arc(c + Vector2(0, 0), 4, 0.15, PI - 0.15, 12, ink, 1.4, true)
		if pose_index == 2:
			draw_line(c + Vector2(0, 4), c + Vector2(2, 7), ink, 1.2, true)
		if button_pressed:
			var at := Vector2(size.x - 16, size.y * 0.5)
			draw_line(at + Vector2(-5, 0), at + Vector2(-1, 4), ink, 1.7, true)
			draw_line(at + Vector2(-1, 4), at + Vector2(6, -5), ink, 1.7, true)

var opening: Node
var _hint: Label
var _panel: PaperPanel
var _pose_buttons: Array[PoseButton] = []
var _join: Button
var _cancel: Button
var _selected := 0
var _preview_active := false
var _before := Transform3D.IDENTITY
var _camera_before := Transform3D.IDENTITY
var _fov_before := 40.0
var _selected_label: Label

func setup(owner: Node, overlay: CanvasLayer) -> void:
	opening = owner
	name = "ArrivalPhotoChoices"
	process_priority = 110
	overlay.add_child(self)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint = Label.new()
	_hint.name = "ArrivalThought"
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint.add_theme_font_size_override("font_size", 17)
	_hint.add_theme_color_override("font_color", Color("fff0cf"))
	_hint.add_theme_color_override("font_shadow_color", Color("493b31"))
	_hint.add_theme_constant_override("shadow_offset_x", 2)
	_hint.add_theme_constant_override("shadow_offset_y", 2)
	add_child(_hint)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_hint.offset_left = -420
	_hint.offset_right = -20
	_hint.offset_top = 78
	_hint.offset_bottom = 124
	_panel = PaperPanel.new()
	_panel.name = "PosePicker"
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var paper := StyleBoxFlat.new()
	paper.bg_color = PAPER
	paper.border_color = INK
	paper.set_border_width_all(2)
	paper.set_corner_radius_all(12)
	paper.shadow_color = Color(0.21, 0.13, 0.08, 0.28)
	paper.shadow_size = 7
	paper.shadow_offset = Vector2(2, 3)
	paper.content_margin_left = 20
	paper.content_margin_right = 16
	paper.content_margin_top = 16
	paper.content_margin_bottom = 16
	_panel.add_theme_stylebox_override("panel", paper)
	add_child(_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 5)
	_panel.add_child(column)
	var kicker := Label.new()
	kicker.text = "FAMILY ALBUM"
	kicker.add_theme_font_size_override("font_size", 12)
	kicker.add_theme_color_override("font_color", Color("91632c"))
	column.add_child(kicker)
	var title := Label.new()
	title.text = "Photo poses"
	title.add_theme_font_override("font", LORA)
	title.add_theme_font_size_override("font_size", 23)
	title.add_theme_color_override("font_color", INK)
	column.add_child(title)
	_selected_label = Label.new()
	_selected_label.text = "Choose a pose to preview"
	_selected_label.add_theme_font_size_override("font_size", 14)
	_selected_label.add_theme_color_override("font_color", Color("765334"))
	column.add_child(_selected_label)
	for i in POSES.size():
		var button := PoseButton.new()
		button.pose_index = i
		button.text = ["Smile together", "Bunny ears", "Silly face"][i]
		button.accessibility_name = button.text
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.toggle_mode = true
		button.custom_minimum_size.y = 39
		_style_button(button, true, false)
		button.pressed.connect(_select.bind(i))
		column.add_child(button)
		_pose_buttons.append(button)
	_join = Button.new()
	_join.text = "Join the photo"
	_join.custom_minimum_size.y = 40
	_style_button(_join, false, true)
	_join.pressed.connect(_join_photo)
	column.add_child(_join)
	_cancel = Button.new()
	_cancel.text = "Keep exploring"
	_cancel.custom_minimum_size.y = 34
	_style_button(_cancel, false, false)
	_cancel.pressed.connect(cancel_picker)
	column.add_child(_cancel)
	_wire_focus()
	resized.connect(_layout)
	_layout()
	_panel.hide()
	_hint.hide()

func _box(fill: Color, edge: Color, margin: float) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = edge
	box.set_border_width_all(1)
	box.set_corner_radius_all(7)
	box.content_margin_left = margin
	box.content_margin_right = 20
	box.content_margin_top = 4
	box.content_margin_bottom = 4
	return box

func _style_button(button: Button, icon: bool, primary: bool) -> void:
	var left := 48.0 if icon else 12.0
	var normal := HONEY if primary else Color("f4dfb2")
	button.add_theme_stylebox_override("normal", _box(normal, Color("aa8251"), left))
	button.add_theme_stylebox_override("hover", _box(Color("f6cf84"), Color("875c34"), left))
	button.add_theme_stylebox_override("pressed", _box(Color("e9b85e"), INK, left))
	button.add_theme_stylebox_override("hover_pressed", _box(Color("efc472"), INK, left))
	var focus := _box(Color(0, 0, 0, 0), Color("664128"), left)
	focus.draw_center = false
	focus.set_border_width_all(2)
	button.add_theme_stylebox_override("focus", focus)
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(key, INK)
	button.add_theme_font_size_override("font_size", 16)

func _wire_focus() -> void:
	var controls: Array[Control] = []
	for button in _pose_buttons:
		controls.append(button)
	controls.append(_join)
	controls.append(_cancel)
	for i in controls.size():
		var control := controls[i]
		control.focus_neighbor_top = control.get_path_to(controls[posmod(i - 1, controls.size())])
		control.focus_neighbor_bottom = control.get_path_to(controls[(i + 1) % controls.size()])
		control.focus_next = control.focus_neighbor_bottom
		control.focus_previous = control.focus_neighbor_top

func _layout() -> void:
	if not is_instance_valid(_panel):
		return
	var area := size
	var height := minf(338.0, maxf(270.0, area.y - 24.0))
	if area.x < area.y * 1.1:
		_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		_panel.offset_left = 12
		_panel.offset_right = -12
		_panel.offset_top = -height - 12
		_panel.offset_bottom = -12
	else:
		var width := clampf(area.x * 0.27, 244.0, 326.0)
		_panel.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
		_panel.offset_left = -width - 18
		_panel.offset_right = -18
		_panel.offset_top = -height * 0.5
		_panel.offset_bottom = height * 0.5
	if _preview_active:
		_preview_camera()

func _process(_delta: float) -> void:
	if not is_instance_valid(opening) or not is_instance_valid(_hint):
		return
	_hint.visible = opening.phase == &"wait" and not _preview_active
	if _hint.visible:
		if opening.photo_ready:
			_hint.text = "Choose a pose for the photo" if opening.can_join_photo() else "Mum is waving me over to the photo!"
		else:
			_hint.text = "I can play while they unpack."
	if _preview_active:
		if opening.phase != &"wait":
			_end_preview(false)
		else:
			_render_preview()

func previewing() -> bool:
	return _preview_active

func feet_before_preview() -> Vector3:
	return _before.origin if _preview_active else opening.player_position()

func open_picker() -> void:
	if _preview_active or opening.phase != &"wait" or not opening.photo_ready or not opening.can_join_photo():
		return
	_before = opening.runner.global_transform
	_camera_before = opening.photo_camera.global_transform
	_fov_before = opening.photo_camera.fov
	_preview_active = true
	opening._disable_runner()
	_panel.show()
	_hint.hide()
	opening._request.hide()
	_select(maxi(0, POSES.find(opening.photo_pose)))
	_preview_camera()
	_render_preview()
	_pose_buttons[_selected].grab_focus()

func _preview_camera() -> void:
	PERFORMANCE.frame_camera(opening.photo_camera, size)

func _render_preview() -> void:
	var runner: Node3D = opening.runner
	opening.stage.photo_pose = opening.photo_pose
	opening.stage.animate(opening.elapsed, &"photo", 0, 2.3, 99.0)
	opening._place_scripted_runner(opening.PHOTO_MARK, Vector3(0, 0, 9), 0.05)
	PERFORMANCE.apply_face(runner, opening.photo_pose)
	PERFORMANCE.pose_hands(opening.player_skeleton(), opening.photo_camera, opening.photo_pose, 1.0)

func _select(index: int) -> void:
	_selected = clampi(index, 0, POSES.size() - 1)
	opening.photo_pose = POSES[_selected]
	for i in _pose_buttons.size():
		_pose_buttons[i].button_pressed = i == _selected
		_pose_buttons[i].queue_redraw()

func _end_preview(resume: bool) -> void:
	if not _preview_active:
		return
	_preview_active = false
	PERFORMANCE.clear_face(opening.runner)
	_panel.hide()
	opening.runner.global_transform = _before
	opening.runner.reset_physics_interpolation()
	opening.photo_camera.global_transform = _camera_before
	opening.photo_camera.fov = _fov_before
	opening.stage.animate(opening.elapsed, &"wait", opening.request_count, opening.phase_time,
		opening.elapsed - opening._last_request)
	if resume:
		opening._enable_runner()
		opening.gameplay_camera.make_current()
		opening._request.show()

func cancel_picker() -> void:
	_end_preview(true)

func reset_picker() -> void:
	if _preview_active:
		_end_preview(false)
	if is_instance_valid(_panel):
		_panel.hide()
	if is_instance_valid(_hint):
		_hint.hide()
	_selected = 0

func _join_photo() -> void:
	_end_preview(false)
	opening.request_photo_join()
	if opening.phase == &"wait":
		opening._enable_runner()
		opening._request.show()

func _touches(control: Control, point: Vector2) -> bool:
	if not is_instance_valid(control) or not control.is_visible_in_tree():
		return false
	var local := control.get_global_transform_with_canvas().affine_inverse() * point
	return Rect2(Vector2.ZERO, control.size).has_point(local)

func _pad_accept(event: InputEventJoypadButton) -> bool:
	if event.is_action_pressed("ui_cancel"):
		return false
	if event.is_action_pressed("ui_accept"):
		return true
	# Godot's default UI bindings can contain only keys. Offer the usual
	# controller button only until a controller binding has been configured.
	if event.button_index != JOY_BUTTON_A:
		return false
	for binding: InputEvent in InputMap.action_get_events("ui_accept"):
		if binding is InputEventJoypadButton or binding is InputEventJoypadMotion:
			return false
	return true

func _input(event: InputEvent) -> void:
	if not _preview_active:
		return
	# Some gamepads deliver their accept button outside the GUI event path.
	# Activate the focused sheet control here so both paths use the same action.
	if event is InputEventJoypadButton and event.pressed \
			and _pad_accept(event):
		var focus := get_viewport().gui_get_focus_owner()
		if focus == _join or focus == _cancel or focus in _pose_buttons:
			get_viewport().set_input_as_handled()
			if focus == _join:
				_join_photo()
			elif focus == _cancel:
				cancel_picker()
			else:
				_select(_pose_buttons.find(focus))
		return
	# The game keeps mouse emulation off on touch screens. Handle the sheet's
	# buttons directly, just as the nearby interaction buttons do.
	if event is InputEventScreenTouch and event.pressed and not event.canceled:
		for i in _pose_buttons.size():
			if _touches(_pose_buttons[i], event.position):
				get_viewport().set_input_as_handled()
				_select(i)
				return
		if _touches(_join, event.position):
			get_viewport().set_input_as_handled()
			_join_photo()
		elif _touches(_cancel, event.position):
			get_viewport().set_input_as_handled()
			cancel_picker()
	elif event.is_action_pressed("ui_cancel") or (event is InputEventKey and event.pressed \
			and not event.echo and event.keycode == KEY_ESCAPE):
		get_viewport().set_input_as_handled()
		cancel_picker()
	elif event is InputEventKey and event.pressed and not event.echo \
			and event.keycode >= KEY_1 and event.keycode <= KEY_3:
		get_viewport().set_input_as_handled()
		_select(event.keycode - KEY_1)
		_pose_buttons[_selected].grab_focus()
