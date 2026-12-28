
extends Control

signal applied(draft: Dictionary)
signal cancelled

const Thumbnail := preload("res://ui/menu/character/chibi_thumbnail.gd")
const FONT: Font = preload("res://ui/menu/berry_journal_font.tres")
const PICNIC_BUTTON_STYLE := preload("res://ui/menu/picnic_button_style.gd")
const BUTTON_CLOTH: Texture2D = preload("res://ui/menu/art/buttons/journal_cloth.png")
const DESIGN_SIZE := Vector2(1280.0, 720.0)
const INK := Color("#62304b")
const BERRY := Color("#a34f70")
const PAPER := Color("#fff2df")
const CREAM := Color("#fff8eb")
const PAPER_EDGE := Color("#d9a892")
const CLOTH_PEACH := Color("#ffcaad")
const CLOTH_LILAC := Color("#dfb8ec")
const CAMERA_FOV := 34.0
const DEFAULT_YAW := -8.0
enum ButtonStyle { PAPER, FABRIC, CARD }

class PreviewIcon extends Control:
	const ICON_WHITE := Color.WHITE
	var icon_kind := ""

	func _draw() -> void:
		var center := size * 0.5
		match icon_kind:
			"rotate_left":
				_draw_rotation_arrow(center, false)
			"rotate_right":
				_draw_rotation_arrow(center, true)
			"full_body":
				_draw_full_body(center)
			"face":
				_draw_face(center)

	func _draw_rotation_arrow(center: Vector2, mirrored: bool) -> void:
		var points := PackedVector2Array()
		for index in range(25):
			var angle := lerpf(deg_to_rad(-135.0), deg_to_rad(135.0), float(index) / 24.0)
			var point := Vector2(cos(angle), sin(angle)) * 13.0
			if mirrored:
				point.x = -point.x
			points.append(center + point)
		draw_polyline(points, ICON_WHITE, 2.7, true)
		var tip := points[points.size() - 1]
		var tangent := (tip - points[points.size() - 2]).normalized()
		var arrow_base := tip - tangent * 7.0
		var normal := Vector2(-tangent.y, tangent.x)
		draw_line(tip, arrow_base + normal * 4.6, ICON_WHITE, 2.7, true)
		draw_line(tip, arrow_base - normal * 4.6, ICON_WHITE, 2.7, true)

	func _draw_full_body(center: Vector2) -> void:
		draw_circle(center + Vector2(0.0, -8.0), 6.4, ICON_WHITE)
		draw_colored_polygon(PackedVector2Array([
			center + Vector2(-4.5, -1.5), center + Vector2(4.5, -1.5),
			center + Vector2(4.0, 7.0), center + Vector2(-4.0, 7.0),
		]), ICON_WHITE)
		draw_line(center + Vector2(-4.0, 0.0), center + Vector2(-9.5, 6.0), ICON_WHITE, 3.0, true)
		draw_line(center + Vector2(4.0, 0.0), center + Vector2(9.5, 6.0), ICON_WHITE, 3.0, true)
		draw_circle(center + Vector2(-9.5, 6.0), 2.0, ICON_WHITE)
		draw_circle(center + Vector2(9.5, 6.0), 2.0, ICON_WHITE)
		draw_line(center + Vector2(-2.0, 6.5), center + Vector2(-3.0, 13.0), ICON_WHITE, 3.2, true)
		draw_line(center + Vector2(2.0, 6.5), center + Vector2(3.0, 13.0), ICON_WHITE, 3.2, true)
		draw_line(center + Vector2(-3.0, 13.0), center + Vector2(-6.0, 13.0), ICON_WHITE, 3.2, true)
		draw_line(center + Vector2(3.0, 13.0), center + Vector2(6.0, 13.0), ICON_WHITE, 3.2, true)

	func _draw_face(center: Vector2) -> void:
		var head := PackedVector2Array([
			center + Vector2(0.0, -12.0), center + Vector2(6.5, -10.0),
			center + Vector2(10.0, -4.0), center + Vector2(9.0, 3.0),
			center + Vector2(5.5, 9.0), center + Vector2(0.0, 11.0),
			center + Vector2(-5.5, 9.0), center + Vector2(-9.0, 3.0),
			center + Vector2(-10.0, -4.0), center + Vector2(-6.5, -10.0),
			center + Vector2(0.0, -12.0),
		])
		draw_polyline(head, ICON_WHITE, 2.2, true)
		draw_polyline(PackedVector2Array([
			center + Vector2(-7.0, -7.0), center + Vector2(-4.0, -11.0),
			center + Vector2(0.0, -12.0), center + Vector2(4.5, -10.5),
			center + Vector2(7.5, -6.5),
		]), ICON_WHITE, 2.2, true)
		draw_circle(center + Vector2(-3.4, -1.0), 1.0, ICON_WHITE)
		draw_circle(center + Vector2(3.4, -1.0), 1.0, ICON_WHITE)
		draw_line(center + Vector2(-1.5, 5.0), center + Vector2(1.5, 5.0), ICON_WHITE, 1.8, true)



var _record: Dictionary = {}
var _is_new := true
var _base := "chibi"
var _styles: Dictionary = {}
var _colors: Dictionary = {}
var _is_face_view := false
var _orbit_dragging := false
var _touch_index := -1
var _cancel_action_latched := false
var _model_width := 0.64
var _model_height := 1.2
var _head_bounds := AABB()
var _model_center_y := 0.62
var _name_edit: LineEdit
var _error_label: Label
var _preview_viewport: SubViewport
var _preview_container: SubViewportContainer
var _preview_camera: Camera3D
var _preview_model: Node3D
var _preview_error: Label

func configure(record: Dictionary) -> void:
	_record = record.duplicate(true)
	_is_new = record.is_empty()
	_base = String(record.get("base", "chibi"))
	_styles = record.get("styles", {}).duplicate(true)
	_colors = record.get("colors", {}).duplicate(true)

func _ready() -> void:
	z_index = 20
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_create_ui()
	_create_preview_world()
	_sync_preview_size()

func focus_initial() -> void:
	if is_instance_valid(_name_edit):
		_name_edit.grab_focus()

func show_error(message: String) -> void:
	if is_instance_valid(_error_label):
		_error_label.text = message
		_error_label.accessibility_description = message
		_error_label.visible = not message.is_empty()

func _input(event: InputEvent) -> void:
	if event.is_action_released("ui_cancel"):
		_cancel_action_latched = false
		return
	if event.is_action_pressed("ui_cancel") and not _cancel_action_latched:
		_cancel_action_latched = true
		get_viewport().set_input_as_handled()
		cancelled.emit()

func _create_ui() -> void:
	var scrim := ColorRect.new()
	scrim.name = "Scrim"
	scrim.color = Color("#241421b8")
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.gui_input.connect(_on_scrim_input)
	add_child(scrim)
	var panel := Panel.new()
	panel.name = "Panel"
	panel.position = Vector2(78, 31)
	panel.size = Vector2(1124, 658)
	var paper := _style_box(PAPER, Color("#a55c75"), 30, 3)
	paper.shadow_color = Color("#28132688")
	paper.shadow_size = 15
	paper.shadow_offset = Vector2(0, 7)
	panel.add_theme_stylebox_override("panel", paper)
	add_child(panel)
	var title := _label(panel, "Title", "New Chibi" if _is_new else "Edit Chibi", Rect2(380, 12, 364, 54), 39)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var close := _button(panel, "CloseButton", "×", Rect2(1042, 14, 48, 48), 28)
	close.accessibility_name = "Close Chibi editor"
	close.tooltip_text = "Close editor"
	close.pressed.connect(cancelled.emit)
	_create_preview_panel(panel)
	var form := Panel.new()
	form.name = "CharacterDetails"
	form.position = Vector2(420, 158)
	form.size = Vector2(666, 398)
	form.add_theme_stylebox_override("panel", _style_box(CREAM, PAPER_EDGE, 24, 2))
	panel.add_child(form)
	_label(form, "Heading", "Character details", Rect2(30, 24, 580, 44), 30)
	_label(form, "NameLabel", "Chibi name", Rect2(30, 89, 560, 28), 20)
	_name_edit = LineEdit.new()
	_name_edit.name = "NameEdit"
	_name_edit.position = form.position + Vector2(30, 121)
	_name_edit.size = Vector2(602, 50)
	_name_edit.accessibility_name = "Chibi name"
	_name_edit.accessibility_description = "Enter a name for this saved character."
	_name_edit.placeholder_text = "Name your Chibi"
	_name_edit.text = String(_record.get("name", ""))
	_name_edit.max_length = 32
	_name_edit.add_theme_font_override("font", FONT)
	_name_edit.add_theme_font_size_override("font_size", 22)
	_name_edit.add_theme_color_override("font_color", INK)
	_name_edit.add_theme_color_override("font_placeholder_color", Color("#795567"))
	_name_edit.add_theme_stylebox_override("normal", _style_box(Color("#fffdf6"), PAPER_EDGE, 12, 2))
	_name_edit.add_theme_stylebox_override("focus", _style_box(Color.TRANSPARENT, BERRY, 12, 3))
	_name_edit.text_changed.connect(_on_name_changed)
	panel.add_child(_name_edit)
	var note := "A new Chibi starts her own adventure." if _is_new else "Changing her name keeps her adventure and gear."
	_label(form, "Details", note, Rect2(30, 202, 600, 96), 22).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var divider := ColorRect.new()
	divider.name = "FooterDivider"
	divider.position = Vector2(34, 568)
	divider.size = Vector2(1056, 2)
	divider.color = Color("#e7b8a4")
	panel.add_child(divider)
	_error_label = _label(panel, "ErrorLabel", "", Rect2(300, 578, 520, 50), 17, Color("#a33154"))
	_error_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_error_label.visible = false
	var cancel := _button(panel, "CancelButton", "Cancel", Rect2(39, 585, 210, 64), 26, false, true)
	cancel.pressed.connect(cancelled.emit)
	var apply := _button(panel, "ApplyButton", "Create" if _is_new else "Save", Rect2(875, 585, 210, 64), 26, false, true)
	apply.pressed.connect(_on_apply_pressed)

func _create_preview_panel(panel: Panel) -> void:
	var frame := Panel.new()
	frame.name = "PreviewFrame"
	frame.position = Vector2(38, 158)
	frame.size = Vector2(344, 398)
	frame.add_theme_stylebox_override("panel", _style_box(Color("#e7e7c8"), Color("#ddae9c"), 26, 2))
	panel.add_child(frame)

	_preview_container = SubViewportContainer.new()
	_preview_container.name = "PreviewContainer"
	_preview_container.position = Vector2(10, 10)
	_preview_container.size = Vector2(324, 320)
	_preview_container.stretch = false
	_preview_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(_preview_container)

	_preview_viewport = SubViewport.new()
	_preview_viewport.name = "PreviewViewport"
	_preview_viewport.own_world_3d = true
	_preview_viewport.transparent_bg = true
	_preview_viewport.msaa_3d = Viewport.MSAA_2X
	_preview_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_preview_container.add_child(_preview_viewport)

	var orbit_surface := Control.new()
	orbit_surface.name = "OrbitSurface"
	orbit_surface.accessibility_name = "Character preview"
	orbit_surface.accessibility_description = "Drag to rotate the character. Use the left and right buttons to rotate with keyboard or controller."
	orbit_surface.position = Vector2(10, 10)
	orbit_surface.size = Vector2(324, 320)
	orbit_surface.mouse_filter = Control.MOUSE_FILTER_STOP
	orbit_surface.focus_mode = Control.FOCUS_NONE
	orbit_surface.gui_input.connect(_on_orbit_input)
	frame.add_child(orbit_surface)

	var left := _button(frame, "RotateLeftButton", "", Rect2(12, 150, 48, 48), 25)
	left.accessibility_name = "Turn Chibi left"
	left.accessibility_description = "Turn the character preview 45 degrees left."
	left.tooltip_text = "Turn Chibi left"
	_add_preview_icon(left, "rotate_left")
	left.pressed.connect(_rotate_model.bind(-45.0))
	var right := _button(frame, "RotateRightButton", "", Rect2(284, 150, 48, 48), 25)
	right.accessibility_name = "Turn Chibi right"
	right.accessibility_description = "Turn the character preview 45 degrees right."
	right.tooltip_text = "Turn Chibi right"
	_add_preview_icon(right, "rotate_right")
	right.pressed.connect(_rotate_model.bind(45.0))

	var full_body := _button(frame, "FullBodyButton", "", Rect2(113, 338, 56, 44), 18)
	full_body.accessibility_name = "Full-body preview"
	full_body.accessibility_description = "Show the character's full outfit."
	full_body.tooltip_text = "Full-body view"
	_add_preview_icon(full_body, "full_body")
	var face := _button(frame, "FaceViewButton", "", Rect2(175, 338, 56, 44), 18)
	face.accessibility_name = "Face preview"
	face.accessibility_description = "Show a close-up of the character's face."
	face.tooltip_text = "Face close-up"
	_add_preview_icon(face, "face")
	full_body.pressed.connect(_set_face_view.bind(false))
	face.pressed.connect(_set_face_view.bind(true))
	full_body.set_meta("preview_mode", "body")
	face.set_meta("preview_mode", "face")
	_update_preview_mode_buttons()

	_preview_error = _label(frame, "PreviewErrorLabel", "Preview unavailable", Rect2(20, 252, 304, 42), 16, Color("#a33154"))
	_preview_error.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_preview_error.visible = false

	_preview_container.resized.connect(_sync_preview_size)
	frame.visibility_changed.connect(_sync_preview_render_mode)



func _create_preview_world() -> void:
	var world_root := Node3D.new()
	world_root.name = "PreviewWorld"
	_preview_viewport.add_child(world_root)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color(0, 0, 0, 0)
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color("#fff0df")
	environment.environment.ambient_light_energy = 0.72
	world_root.add_child(environment)
	var key := DirectionalLight3D.new()
	key.light_color = Color("#fff0df")
	key.light_energy = 1.05
	key.rotation_degrees = Vector3(-34, -26, 0)
	world_root.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.light_color = Color("#dfeefa")
	fill.light_energy = 0.42
	fill.rotation_degrees = Vector3(-15, 145, 0)
	world_root.add_child(fill)
	_preview_camera = Camera3D.new()
	_preview_camera.name = "PreviewCamera"
	_preview_camera.fov = CAMERA_FOV
	_preview_camera.keep_aspect = Camera3D.KEEP_HEIGHT
	_preview_camera.near = 0.05
	_preview_camera.far = 20.0
	world_root.add_child(_preview_camera)
	_preview_camera.make_current()
	_preview_model = Thumbnail.visual_model()
	if _preview_model == null:
		_preview_error.visible = true
		return
	_preview_model.name = "ChibiModel"
	world_root.add_child(_preview_model)
	var bounds := AABB()
	var model_inverse := _preview_model.global_transform.affine_inverse()
	for part: MeshInstance3D in _preview_model.find_children("*", "MeshInstance3D", true, false):
		if part.mesh == null or not part.is_visible_in_tree():
			continue
		var part_bounds := (model_inverse * part.global_transform) * part.get_aabb()
		bounds = bounds.merge(part_bounds) if bounds.has_surface() else part_bounds
	if bounds.has_surface():
		_model_width = maxf(bounds.size.x, 0.3)
		_model_height = maxf(bounds.size.y, 0.8)
		_model_center_y = bounds.position.y + bounds.size.y * 0.53
		var head_height := bounds.size.y * 0.47
		_head_bounds = AABB(Vector3(-head_height * 0.45, bounds.end.y - head_height, -head_height * 0.45),
			Vector3(head_height * 0.9, head_height, head_height * 0.9))
	_preview_model.rotation_degrees.y = DEFAULT_YAW
	Thumbnail.pose_visual(_preview_model)

func _sync_preview_size() -> void:
	if not is_inside_tree() or not is_instance_valid(_preview_viewport) or not is_instance_valid(_preview_container):
		return
	_preview_viewport.size = Vector2i(maxi(roundi(_preview_container.size.x), 1), maxi(roundi(_preview_container.size.y), 1))
	_sync_camera()


func _sync_camera() -> void:
	if not is_inside_tree() or not is_instance_valid(_preview_camera) or not is_instance_valid(_preview_viewport):
		return
	var aspect := float(maxi(_preview_viewport.size.x, 1)) / float(maxi(_preview_viewport.size.y, 1))
	if _is_face_view and _head_bounds.has_volume():
		# Fit the head's orbit around the model axis so turning never changes the zoom.
		var radius := 0.0
		for index in 8:
			var corner := _head_bounds.get_endpoint(index)
			radius = maxf(radius, Vector2(corner.x, corner.z).length())
		_preview_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		_preview_camera.size = maxf(_head_bounds.size.y, 2.0 * radius / aspect) * 1.10
		var center_y := _head_bounds.get_center().y
		_preview_camera.position = Vector3(0.0, center_y, 2.0)
		_preview_camera.rotation = Vector3.ZERO
		return
	_preview_camera.projection = Camera3D.PROJECTION_PERSPECTIVE
	var vertical_half_angle := deg_to_rad(_preview_camera.fov * 0.5)
	var horizontal_half_angle := atan(tan(vertical_half_angle) * aspect)
	var height_distance := _model_height * 1.24 / (2.0 * tan(vertical_half_angle))
	var width_distance := _model_width * 1.24 / (2.0 * tan(horizontal_half_angle))
	var distance := maxf(height_distance, width_distance)
	var target := Vector3(0.0, _model_center_y, 0.0)
	_preview_camera.position = target + Vector3(0.1, 0.02, distance)
	_preview_camera.look_at(target, Vector3.UP)


func _sync_preview_render_mode() -> void:
	if is_instance_valid(_preview_viewport):
		_preview_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS if is_visible_in_tree() else SubViewport.UPDATE_DISABLED


func _set_face_view(face_view: bool) -> void:
	_is_face_view = face_view
	_update_preview_mode_buttons()
	_sync_camera()


func _update_preview_mode_buttons() -> void:
	var frame := get_node_or_null("Panel/PreviewFrame") as Control
	if frame == null:
		return
	var full_body := frame.get_node_or_null("FullBodyButton") as Button
	var face := frame.get_node_or_null("FaceViewButton") as Button
	if full_body != null:
		_apply_button_style(full_body, not _is_face_view, ButtonStyle.FABRIC)
		full_body.accessibility_description = "Current preview: full body." if not _is_face_view else "Show the character's full outfit."
	if face != null:
		_apply_button_style(face, _is_face_view, ButtonStyle.FABRIC)
		face.accessibility_description = "Current preview: face close-up." if _is_face_view else "Show a close-up of the character's face."


func _add_preview_icon(button: Button, icon_kind: String) -> void:
	var icon := PreviewIcon.new()
	icon.name = "PreviewIcon"
	icon.icon_kind = icon_kind
	icon.modulate = INK
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	button.add_child(icon)


func _rotate_model(degrees: float) -> void:
	if is_instance_valid(_preview_model):
		_preview_model.rotation_degrees.y = wrapf(_preview_model.rotation_degrees.y + degrees, -180.0, 180.0)


func _on_orbit_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed and _touch_index == -1:
			_touch_index = event.index
			_orbit_dragging = false
		elif event.index == _touch_index:
			_touch_index = -1
		else:
			return
	elif event is InputEventScreenDrag and event.index == _touch_index:
		_rotate_model(event.relative.x * 0.65)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if _touch_index != -1:
			return
		_orbit_dragging = event.pressed
	elif event is InputEventMouseMotion and _touch_index == -1:
		if _orbit_dragging and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			_rotate_model(event.relative.x * 0.65)
		else:
			_orbit_dragging = false
	else:
		return
	orbit_accept_event()


func orbit_accept_event() -> void:
	accept_event()


func _on_scrim_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed and not event.canceled:
		cancelled.emit()


func _on_name_changed(_new_text: String) -> void:
	if is_instance_valid(_error_label) and _error_label.visible:
		_error_label.hide()


func _on_apply_pressed() -> void:
	var name := _name_edit.text.strip_edges()
	if name.is_empty():
		show_error("Enter a name for this Chibi.")
		_name_edit.grab_focus()
		return
	var draft := {
		"id": String(_record.get("id", "")),
		"name": name,
		"base": _base,
		"styles": _styles.duplicate(true),
		"colors": _colors.duplicate(true),
	}
	applied.emit(draft)


func _button(parent: Control, node_name: String, caption: String, rect: Rect2, font_size: int,
		selected := false, picnic_frame: bool = false) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = caption
	button.position = rect.position
	button.size = rect.size
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", FONT)
	button.add_theme_font_size_override("font_size", font_size)
	button.add_theme_color_override("font_color", INK)
	button.add_theme_color_override("font_hover_color", INK)
	button.add_theme_color_override("font_pressed_color", INK)
	if picnic_frame:
		parent.add_child(button)
		PICNIC_BUTTON_STYLE.attach(button, PICNIC_BUTTON_STYLE.FrameSize.SMALL)
	else:
		_apply_button_style(button, selected)
		parent.add_child(button)
	return button


func _apply_button_style(button: Button, selected: bool, style: ButtonStyle = ButtonStyle.PAPER) -> void:
	if style == ButtonStyle.FABRIC:
		_apply_fabric_button_style(button, selected)
		return
	var radius := 14 if style != ButtonStyle.PAPER else 11
	var fill := Color("#fae7d6")
	if selected:
		fill = Color("#f6e2d4")
	elif style == ButtonStyle.CARD:
		fill = CREAM
	var edge := BERRY if selected else PAPER_EDGE
	var normal := _style_box(fill, edge, radius, 2 if selected else 1)
	if style == ButtonStyle.PAPER:
		normal.shadow_color = Color("#68364b2e")
		normal.shadow_size = 2
		normal.shadow_offset = Vector2(0, 2)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", _style_box(fill.lightened(0.08), BERRY, radius, 2))
	button.add_theme_stylebox_override("pressed", _style_box(fill.darkened(0.09), BERRY, radius, 2))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	StitchedBorder.attach(button, StitchedBorder.Profile.PLAIN)
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(state, INK)


func _apply_fabric_button_style(button: Button, selected: bool) -> void:
	var cloth := StyleBoxTexture.new()
	cloth.texture = BUTTON_CLOTH
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		cloth.set_texture_margin(side, 12.0)
		cloth.set_content_margin(side, 0.0)
	cloth.modulate_color = CLOTH_LILAC if selected else CLOTH_PEACH
	var pressed := cloth.duplicate() as StyleBoxTexture
	pressed.modulate_color = cloth.modulate_color.darkened(0.08)
	button.add_theme_stylebox_override("normal", cloth)
	button.add_theme_stylebox_override("hover", cloth)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	if not button.has_meta("fabric_selected"):
		button.draw.connect(_draw_fabric_flourishes.bind(button))
		StitchedBorder.attach(button, StitchedBorder.Profile.FABRIC)
	button.set_meta("fabric_selected", selected)
	button.queue_redraw()


func _draw_fabric_flourishes(button: Button) -> void:
	var has_room := button.size.x - button.get_minimum_size().x >= 55.0
	if button.get_meta("fabric_selected") and has_room and not button.text.is_empty():
		var middle := button.size.y * 0.5
		for side in [-1.0, 1.0]:
			var x: float = button.size.x * 0.5 + side * (button.size.x * 0.5 - 17.0)
			for dy in [-7.0, 0.0, 7.0]:
				button.draw_line(Vector2(x, middle + dy * 0.55),
					Vector2(x + side * 5.0, middle + dy), Color("#b34d84"), 2.5, true)


func _label(parent: Control, node_name: String, caption: String, rect: Rect2, font_size: int, color := INK) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = caption
	label.position = rect.position
	label.size = rect.size
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
	return label


func _style_box(fill: Color, border: Color, radius: int, border_width: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_corner_radius_all(radius)
	box.set_border_width_all(border_width)
	return box
