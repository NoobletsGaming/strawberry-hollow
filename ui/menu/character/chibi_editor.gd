extends Control

signal applied(draft: Dictionary)
signal cancelled

const Wardrobe := preload("res://features/runner/appearance/runner_appearance.gd")
const Thumbnail := preload("res://ui/menu/character/chibi_thumbnail.gd")
const CHIBI_MODEL: PackedScene = preload("res://assets/characters/chibi_runner.glb")
const FONT: Font = preload("res://ui/menu/berry_journal_font.tres")
const PICNIC_BUTTON_STYLE := preload("res://ui/menu/picnic_button_style.gd")
const BUTTON_CLOTH: Texture2D = preload("res://ui/menu/art/buttons/journal_cloth.png")
const CHARACTER_ART_DIRECTORY := "res://ui/menu/art/atlas/characters/"

const DESIGN_SIZE := Vector2(1280.0, 720.0)
const INK := Color("#62304b")
const BERRY := Color("#a34f70")
const ROSE := Color("#d49393")
const PAPER := Color("#fff2df")
const CREAM := Color("#fff8eb")
const PAPER_EDGE := Color("#d9a892")
const CLOTH_PEACH := Color("#ffcaad")
const CLOTH_LILAC := Color("#dfb8ec")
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


const PALETTE := [
	{"name": "Cocoa", "color": Color("#855447")},
	{"name": "Caramel", "color": Color("#b87958")},
	{"name": "Auburn", "color": Color("#bd5d49")},
	{"name": "Honey", "color": Color("#e8bd70")},
	{"name": "Lilac", "color": Color("#b38ad0")},
	{"name": "Lagoon", "color": Color("#76c9c4")},
]
const CATEGORIES := ["Hair", "Clothes", "Face", "Accessories"]
const CATEGORY_SLOTS := {
	"Hair": ["hair"],
	"Clothes": ["top", "bottoms", "shoes"],
	"Face": ["face"],
	"Accessories": ["eyewear", "scarf"],
}
const SLOT_LABELS := {
	"hair": "Hair",
	"top": "Top",
	"bottoms": "Bottoms",
	"shoes": "Shoes",
	"face": "Face",
	"eyewear": "Eyewear",
	"scarf": "Scarf",
}
const CAMERA_FOV := 34.0
const DEFAULT_YAW := -8.0

var _record: Dictionary = {}
var _is_new := true
var _catalog: Dictionary = {}
var _base := "chibi"
var _styles: Dictionary = {}
var _colors: Dictionary = {}
var _category := "Hair"
var _slot := "hair"
var _color_channel := "hair"
var _is_face_view := false
var _orbit_dragging := false
var _touch_index := -1
var _preview_refresh_queued := false
var _cancel_action_latched := false
var _model_width := 0.64
var _model_height := 1.2
var _head_bounds := AABB()
var _model_center_y := 0.62

var _name_edit: LineEdit
var _error_label: Label
var _category_tabs: HBoxContainer
var _slot_tabs: HBoxContainer
var _slot_heading: Label
var _options_panel: Control
var _style_cards: HBoxContainer
var _color_heading: Label
var _channel_tabs: HBoxContainer
var _swatches: Array[Button] = []
var _custom_color_button: Button
var _reset_color_button: Button
var _reset_style_button: Button
var _base_buttons: Dictionary = {}
var _preview_viewport: SubViewport
var _preview_container: SubViewportContainer
var _preview_camera: Camera3D
var _preview_model: Node3D
var _preview_skeleton: Skeleton3D
var _preview_animation: AnimationPlayer
var _preview_error: Label
var _color_popup: Panel
var _color_picker: ColorPicker


## Supply the saved look before adding this Control to the scene tree.
## An empty record starts a new look with Chibi as its base.
func configure(record: Dictionary) -> void:
	_record = record.duplicate(true)
	_is_new = record.is_empty()
	_catalog = Wardrobe.load_catalog()
	var presets: Dictionary = _catalog.get("presets", {})
	_base = String(record.get("base", "chibi"))
	if not presets.has(_base):
		_base = "chibi"
	_styles = record.get("styles", {}).duplicate(true)
	_colors = record.get("colors", {}).duplicate(true)
	_category = "Hair"
	_slot = "hair"
	_color_channel = "hair"


func _ready() -> void:
	if _catalog.is_empty():
		configure({})
	z_index = 20
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_create_ui()
	_create_color_popup()
	_create_preview_world()
	_refresh_options(false)
	_sync_preview_size()
	_refresh_preview()


## Give the keyboard to the editable name field after the modal is opened.
func focus_initial() -> void:
	if is_instance_valid(_name_edit):
		_name_edit.grab_focus()


## Keep the editor open and show a persistence or validation error.
func show_error(message: String) -> void:
	if not is_instance_valid(_error_label):
		return
	_error_label.text = message
	_error_label.accessibility_name = "Character editor message"
	_error_label.accessibility_description = message
	_error_label.visible = not message.is_empty()


func _input(event: InputEvent) -> void:
	if event.is_action_released("ui_cancel"):
		_cancel_action_latched = false
		return
	if not event.is_action_pressed("ui_cancel") or _cancel_action_latched:
		return
	_cancel_action_latched = true
	get_viewport().set_input_as_handled()
	if is_instance_valid(_color_popup) and _color_popup.visible:
		_color_popup.hide()
	else:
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
	panel.position = Vector2(78.0, 31.0)
	panel.size = Vector2(1124.0, 658.0)
	var paper := _style_box(PAPER, Color("#a55c75"), 30, 3)
	paper.shadow_color = Color("#28132688")
	paper.shadow_size = 15
	paper.shadow_offset = Vector2(0, 7)
	panel.add_theme_stylebox_override("panel", paper)
	add_child(panel)

	var title := _label(panel, "Title", "New Chibi" if _is_new else "Edit Chibi", Rect2(380, 12, 364, 54), 39)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.name = "Title"

	var close := _button(panel, "CloseButton", "×", Rect2(1042, 14, 48, 48), 28, true)
	close.accessibility_name = "Close Chibi editor"
	close.tooltip_text = "Close editor"
	close.pressed.connect(cancelled.emit)

	_label(panel, "NameLabel", "Chibi name", Rect2(40, 70, 290, 25), 18)
	_name_edit = LineEdit.new()
	_name_edit.name = "NameEdit"
	_name_edit.position = Vector2(40, 97)
	_name_edit.size = Vector2(310, 44)
	_name_edit.accessibility_name = "Chibi name"
	_name_edit.accessibility_description = "Enter a name for this saved character."
	_name_edit.placeholder_text = "Name your Chibi"
	_name_edit.text = String(_record.get("name", ""))
	_name_edit.max_length = 32
	_name_edit.add_theme_font_override("font", FONT)
	_name_edit.add_theme_font_size_override("font_size", 21)
	_name_edit.add_theme_color_override("font_color", INK)
	var name_styles := {
		"normal": _style_box(CREAM, Color("#dfb5a3"), 12, 2),
		"focus": _style_box(Color("#fffdf6"), BERRY, 12, 3),
		"read_only": _style_box(PAPER, Color("#dfb5a3"), 12, 2),
	}
	for state: String in name_styles:
		var style: StyleBoxFlat = name_styles[state]
		style.content_margin_left = 14.0
		style.content_margin_right = 14.0
		_name_edit.add_theme_stylebox_override(state, style)
	_name_edit.text_changed.connect(_on_name_changed)
	panel.add_child(_name_edit)

	_label(panel, "BaseCaption", "Starting look", Rect2(391, 73, 128, 28), 18)
	var base_x := 518.0
	for preset: String in ["chibi", "jade", "shaun"]:
		var caption := preset.capitalize()
		var button := _button(panel, "Base" + caption + "Button", caption, Rect2(base_x, 69, 93, 40), 19)
		button.accessibility_name = "Starting look: %s" % caption
		button.accessibility_description = "Use %s as this Chibi's starting look." % caption
		button.pressed.connect(_set_base.bind(preset))
		_base_buttons[preset] = button
		base_x += 101.0
	var restore_base := _button(panel, "RestoreBaseButton", "Restore base", Rect2(831, 69, 142, 40), 16)
	restore_base.accessibility_name = "Restore starting look"
	restore_base.accessibility_description = "Restore this character's appearance to its selected starting look."
	restore_base.tooltip_text = "Restore this look to its starting Chibi"
	restore_base.pressed.connect(_restore_base)
	_update_base_buttons()

	_create_preview_panel(panel)
	_create_options_panel(panel)

	var divider := ColorRect.new()
	divider.name = "FooterDivider"
	divider.position = Vector2(34, 568)
	divider.size = Vector2(1056, 2)
	divider.color = Color("#e7b8a4")
	panel.add_child(divider)

	_error_label = _label(panel, "ErrorLabel", "", Rect2(368, 578, 385, 32), 17, Color("#a33154"))
	_error_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_error_label.visible = false

	var cancel := _button(panel, "CancelButton", "Cancel", Rect2(39, 585, 210, 64), 26,
		false, true)
	cancel.pressed.connect(cancelled.emit)
	var apply := _button(panel, "ApplyButton", "Apply", Rect2(875, 585, 210, 64), 26,
		false, true)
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


func _create_options_panel(panel: Panel) -> void:
	var options := Panel.new()
	options.name = "OptionsPanel"
	options.position = Vector2(409, 158)
	options.size = Vector2(677, 398)
	options.add_theme_stylebox_override("panel", _style_box(Color("#fff9ef"), Color("#e3b6a4"), 24, 2))
	panel.add_child(options)
	_options_panel = options

	var tab_rail := Panel.new()
	tab_rail.name = "CategoryTabRail"
	tab_rail.position = Vector2(18, 16)
	tab_rail.size = Vector2(641, 46)
	tab_rail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tab_rail.add_theme_stylebox_override("panel", _style_box(Color("#f4dfcf"), PAPER_EDGE, 18, 1))
	options.add_child(tab_rail)

	_category_tabs = HBoxContainer.new()
	_category_tabs.name = "CategoryTabs"
	_category_tabs.position = tab_rail.position + Vector2(4, 4)
	_category_tabs.size = tab_rail.size - Vector2(8, 8)
	_category_tabs.add_theme_constant_override("separation", 4)
	options.add_child(_category_tabs)
	for category in CATEGORIES:
		var tab := Button.new()
		tab.name = category + "Tab"
		tab.text = category
		tab.accessibility_name = category
		tab.accessibility_description = "Choose the %s appearance category." % category.to_lower()
		tab.custom_minimum_size = Vector2(0, 38)
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		tab.add_theme_font_override("font", FONT)
		tab.add_theme_font_size_override("font_size", 20)
		tab.add_theme_color_override("font_color", INK)
		tab.add_theme_color_override("font_hover_color", INK)
		tab.pressed.connect(_set_category.bind(category))
		_category_tabs.add_child(tab)

	_slot_heading = _label(options, "SlotHeading", "Choose a hair style", Rect2(20, 71, 260, 28), 18)
	_slot_tabs = HBoxContainer.new()
	_slot_tabs.name = "SlotTabs"
	_slot_tabs.position = Vector2(283, 68)
	_slot_tabs.size = Vector2(373, 34)
	_slot_tabs.alignment = BoxContainer.ALIGNMENT_END
	_slot_tabs.add_theme_constant_override("separation", 6)
	options.add_child(_slot_tabs)

	_reset_style_button = _button(options, "ResetStyleButton", "Reset style", Rect2(527, 105, 129, 29), 15)
	_reset_style_button.pressed.connect(_reset_style)

	_style_cards = HBoxContainer.new()
	_style_cards.name = "StyleCards"
	_style_cards.position = Vector2(20, 137)
	_style_cards.size = Vector2(636, 105)
	_style_cards.add_theme_constant_override("separation", 12)
	options.add_child(_style_cards)

	var color_section := Control.new()
	color_section.name = "ColorSection"
	color_section.position = Vector2(20, 253)
	color_section.size = Vector2(636, 126)
	options.add_child(color_section)
	_color_heading = _label(color_section, "ColorHeading", "Hair color", Rect2(0, 0, 210, 25), 18)
	_channel_tabs = HBoxContainer.new()
	_channel_tabs.name = "ChannelTabs"
	_channel_tabs.position = Vector2(0, 31)
	_channel_tabs.size = Vector2(155, 34)
	_channel_tabs.add_theme_constant_override("separation", 4)
	color_section.add_child(_channel_tabs)

	var swatches := HBoxContainer.new()
	swatches.name = "Swatches"
	swatches.position = Vector2(164, 26)
	swatches.size = Vector2(305, 46)
	swatches.add_theme_constant_override("separation", 5)
	color_section.add_child(swatches)
	for index in PALETTE.size():
		var item: Dictionary = PALETTE[index]
		var swatch := Button.new()
		swatch.name = "Swatch" + String(item["name"])
		swatch.custom_minimum_size = Vector2(44, 44)
		swatch.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		swatch.tooltip_text = String(item["name"])
		swatch.accessibility_name = String(item["name"]) + " color"
		swatch.pressed.connect(_apply_swatch.bind(index))
		swatches.add_child(swatch)
		_swatches.append(swatch)

	_custom_color_button = _button(color_section, "CustomColorButton", "Custom", Rect2(478, 28, 98, 42), 16)
	_custom_color_button.accessibility_name = "Choose a custom color"
	_custom_color_button.accessibility_description = "Open the color picker for %s." % _color_channel_label(_color_channel).to_lower()
	_custom_color_button.pressed.connect(_open_color_popup)
	_reset_color_button = _button(color_section, "ResetColorButton", "↺", Rect2(585, 28, 42, 42), 23)
	_reset_color_button.accessibility_name = "Reset color"
	_reset_color_button.tooltip_text = "Reset this color"
	_reset_color_button.pressed.connect(_reset_color)


func _create_color_popup() -> void:
	_color_popup = Panel.new()
	_color_popup.name = "ColorPopup"
	_color_popup.size = Vector2(324, 392)
	_color_popup.z_index = 30
	_color_popup.visible = false
	_color_popup.add_theme_stylebox_override("panel", _style_box(PAPER, Color("#a55c75"), 20, 2))
	_color_picker = ColorPicker.new()
	_color_picker.name = "ColorPicker"
	_color_picker.accessibility_name = "Custom color picker"
	_color_picker.accessibility_description = "Choose a custom color for the selected appearance channel."
	_color_picker.position = Vector2(12, 12)
	_color_picker.size = Vector2(300, 368)
	_color_picker.color_changed.connect(_on_custom_color_changed)
	_color_popup.add_child(_color_picker)
	add_child(_color_popup)
	_color_popup.visibility_changed.connect(_on_color_popup_visibility_changed)


func _create_preview_world() -> void:
	var world_root := Node3D.new()
	world_root.name = "PreviewWorld"
	_preview_viewport.add_child(world_root)

	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0, 0, 0, 0)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#fff0df")
	environment.ambient_light_energy = 0.72
	var world_environment := WorldEnvironment.new()
	world_environment.name = "PreviewEnvironment"
	world_environment.environment = environment
	world_root.add_child(world_environment)

	var key_light := DirectionalLight3D.new()
	key_light.name = "WarmKeyLight"
	key_light.light_color = Color("#fff0df")
	key_light.light_energy = 1.05
	key_light.rotation_degrees = Vector3(-34.0, -26.0, 0.0)
	key_light.shadow_enabled = false
	world_root.add_child(key_light)
	var fill_light := DirectionalLight3D.new()
	fill_light.name = "PeachFillLight"
	fill_light.light_color = Color("#dfeefa")
	fill_light.light_energy = 0.42
	fill_light.rotation_degrees = Vector3(-15.0, 145.0, 0.0)
	fill_light.shadow_enabled = false
	world_root.add_child(fill_light)

	_preview_camera = Camera3D.new()
	_preview_camera.name = "PreviewCamera"
	_preview_camera.fov = CAMERA_FOV
	_preview_camera.keep_aspect = Camera3D.KEEP_HEIGHT
	_preview_camera.near = 0.05
	_preview_camera.far = 20.0
	_preview_camera.current = true
	world_root.add_child(_preview_camera)

	_preview_model = CHIBI_MODEL.instantiate() as Node3D
	if _preview_model == null:
		_preview_error.visible = true
		return
	_preview_model.name = "ChibiModel"
	_preview_model.rotation_degrees.y = DEFAULT_YAW
	world_root.add_child(_preview_model)
	_preview_skeleton = _find_skeleton(_preview_model)
	var mesh := _find_mesh(_preview_model)
	if mesh != null and mesh.mesh != null:
		var bounds := mesh.get_aabb()
		_model_width = maxf(bounds.size.x, 0.3)
		_model_height = maxf(bounds.size.y, 0.8)
		_model_center_y = bounds.position.y + bounds.size.y * 0.53
	_preview_animation = _find_animation_player(_preview_model)
	if _preview_animation != null and _preview_animation.has_animation("Anim_Chibi_Idle"):
		_preview_animation.speed_scale = 0.58
		_preview_animation.play("Anim_Chibi_Idle", 0.18)
	if _preview_skeleton == null:
		_preview_error.visible = true
		return


func _refresh_options(refresh_preview: bool = true) -> void:
	if not is_inside_tree() or not is_instance_valid(_category_tabs):
		return
	var restore_focus_name := ""
	var focus_owner: Control = get_viewport().gui_get_focus_owner()
	if is_instance_valid(focus_owner):
		for container in [_slot_tabs, _style_cards, _channel_tabs]:
			if container.is_ancestor_of(focus_owner):
				restore_focus_name = focus_owner.name
				break
	for tab in _category_tabs.get_children():
		var category_name := String(tab.name).trim_suffix("Tab")
		_apply_button_style(tab as Button, category_name == _category, ButtonStyle.FABRIC)
	_clear_container(_slot_tabs)
	var slots: Array = CATEGORY_SLOTS.get(_category, ["hair"])
	if not slots.has(_slot):
		_slot = String(slots[0])
	var slot_label := String(SLOT_LABELS.get(_slot, _slot)).to_lower()
	match _slot:
		"eyewear":
			_slot_heading.text = "Choose an eyewear style"
		"bottoms", "shoes":
			_slot_heading.text = "Choose " + slot_label
		_:
			_slot_heading.text = "Choose a %s style" % slot_label
	_slot_tabs.visible = slots.size() > 1
	for slot_name in slots:
		var slot := String(slot_name)
		var tab := _button(_slot_tabs, "Slot" + slot.capitalize() + "Tab", String(SLOT_LABELS.get(slot, slot)), Rect2(), 15)
		tab.custom_minimum_size = Vector2(92, 32)
		tab.size_flags_horizontal = Control.SIZE_SHRINK_END
		tab.pressed.connect(_set_slot.bind(slot))
		_apply_button_style(tab, slot == _slot, ButtonStyle.FABRIC)

	_clear_container(_style_cards)
	var style_values: Array = _catalog.get("styles", {}).get(_slot, [])
	if style_values.is_empty():
		style_values = ["chibi", "jade", "shaun"]
	var card_count := style_values.size()
	var compare_parts := _slot == "face" or _category in ["Clothes", "Accessories"]
	var portrait_bottom := 109 if compare_parts else 71
	if _category == "Clothes":
		portrait_bottom = 127
	var card_height := portrait_bottom + 29
	_style_cards.size.y = card_height + (2 if compare_parts else 5)
	var color_section := _options_panel.get_node("ColorSection") as Control
	color_section.position.y = 252 + (portrait_bottom - 71) if compare_parts else 253
	color_section.size.y = 80 if _category == "Clothes" else 126
	var look := Wardrobe.resolve_look(_catalog, _base, _styles) if _slot == "face" else {}
	for style_value in style_values:
		var style_name := String(style_value)
		var button := Button.new()
		button.name = "Style" + style_name.capitalize()
		var style_label := "No scarf" if _slot == "scarf" and style_name == "hidden" else style_name.replace("_", " ").capitalize()
		button.custom_minimum_size = Vector2(0, card_height)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.size_flags_stretch_ratio = 1.0
		button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		button.add_theme_font_override("font", FONT)
		button.add_theme_font_size_override("font_size", 23)
		button.add_theme_color_override("font_color", INK)
		button.add_theme_color_override("font_hover_color", INK)
		_style_cards.add_child(button)
		var thumbnail_path := "" if compare_parts else _style_thumbnail_path(_slot, style_name)
		if compare_parts or not thumbnail_path.is_empty():
			button.accessibility_name = style_label
			var thumbnail := TextureRect.new()
			thumbnail.name = "Thumbnail"
			if not compare_parts:
				thumbnail.texture = load(thumbnail_path) as Texture2D
			thumbnail.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			thumbnail.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			thumbnail.mouse_filter = Control.MOUSE_FILTER_IGNORE
			thumbnail.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
			thumbnail.offset_left = 7
			thumbnail.offset_top = 4
			thumbnail.offset_right = -7
			thumbnail.offset_bottom = portrait_bottom
			button.add_child(thumbnail)
			if _slot == "face":
				Thumbnail.load_face_comparison_into(thumbnail, style_name, look["hair"], str(_colors.get("hair", "")))
			var caption := Label.new()
			caption.name = "StyleLabel"
			caption.text = style_label
			caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
			caption.add_theme_font_override("font", FONT)
			caption.add_theme_font_size_override("font_size", 18)
			caption.add_theme_color_override("font_color", INK)
			caption.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
			caption.offset_left = 4
			caption.offset_top = portrait_bottom + 1
			caption.offset_right = -4
			caption.offset_bottom = card_height
			button.add_child(caption)
		else:
			button.text = style_label
		button.pressed.connect(_set_style.bind(style_name))
		button.set_meta("wardrobe_style", style_name)
		if card_count > 3:
			button.add_theme_font_size_override("font_size", 19)
	_refresh_outfit_thumbnails()

	var channels := _channels_for_active_slot()
	_color_channel = _color_channel if channels.has(_color_channel) else String(channels[0])
	_clear_container(_channel_tabs)
	_channel_tabs.visible = channels.size() > 1
	for channel_value in channels:
		var channel := String(channel_value)
		var tab_name := _channel_label(channel)
		var tab := _button(_channel_tabs, "Channel" + channel.replace(".", "_").capitalize() + "Tab", tab_name, Rect2(), 13)
		tab.custom_minimum_size = Vector2(68, 30)
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.set_meta("color_channel", channel)
		tab.pressed.connect(_set_color_channel.bind(channel))
		_apply_button_style(tab, channel == _color_channel, ButtonStyle.FABRIC)
	_color_heading.text = _color_channel_label(_color_channel)
	_refresh_style_selection()
	_refresh_color_selection()
	if refresh_preview:
		_request_preview_refresh()
	if not restore_focus_name.is_empty():
		call_deferred("_restore_option_focus", restore_focus_name)


func _clear_container(container: Control) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()


func _restore_option_focus(node_name: String) -> void:
	if not is_inside_tree() or not is_instance_valid(_options_panel):
		return
	var target := _options_panel.find_child(node_name, true, false) as Control
	if target != null and target.is_visible_in_tree():
		target.grab_focus()


func _channels_for_active_slot() -> Array:
	match _category:
		"Hair":
			return ["hair"]
		"Clothes":
			return [_slot, _slot + ".accent"]
		"Face":
			return ["skin", "eyes"]
		"Accessories":
			return [_slot]
	return [_slot]


func _style_thumbnail_path(slot: String, style_name: String) -> String:
	var presets: Dictionary = _catalog.get("presets", {})
	if style_name in ["none", "hidden"] or not presets.has(style_name):
		return ""
	var view := "standing"
	if slot == "hair":
		view = "hair"
	return CHARACTER_ART_DIRECTORY + style_name + "-" + view + ".png"


func _set_category(category: String) -> void:
	_category = category
	var slots: Array = CATEGORY_SLOTS.get(_category, ["hair"])
	_slot = String(slots[0])
	_color_channel = String(_channels_for_active_slot()[0])
	call_deferred("_refresh_options")


func _set_slot(slot: String) -> void:
	_slot = slot
	_color_channel = String(_channels_for_active_slot()[0])
	call_deferred("_refresh_options")


func _set_color_channel(channel: String) -> void:
	_color_channel = channel
	for tab in _channel_tabs.get_children():
		var tab_channel := String(tab.get_meta("color_channel", ""))
		_apply_button_style(tab as Button, tab_channel == _color_channel, ButtonStyle.FABRIC)
	_color_heading.text = _color_channel_label(_color_channel)
	_refresh_color_selection()


func _set_base(preset: String) -> void:
	if preset == _base:
		return
	_base = preset
	_styles.clear()
	_colors.clear()
	_update_base_buttons()
	_refresh_options()


func _update_base_buttons() -> void:
	for preset in _base_buttons:
		var button: Button = _base_buttons[preset]
		var selected := String(preset) == _base
		button.accessibility_description = (
			"Current starting look." if selected else "Use %s as this Chibi's starting look." % String(preset).capitalize()
		)
		_apply_button_style(button, selected, ButtonStyle.FABRIC)


func _set_style(style_name: String) -> void:
	_styles[_slot] = style_name
	_refresh_style_selection()
	_request_preview_refresh()


func _reset_style() -> void:
	_styles.erase(_slot)
	_refresh_style_selection()
	_request_preview_refresh()


func _restore_base() -> void:
	_styles.clear()
	_colors.clear()
	_refresh_options()


func _apply_swatch(index: int) -> void:
	if index < 0 or index >= PALETTE.size():
		return
	var item: Dictionary = PALETTE[index]
	_colors[_color_channel] = (item["color"] as Color).to_html(false)
	_refresh_color_selection()
	_refresh_outfit_thumbnails()
	_request_preview_refresh()


func _reset_color() -> void:
	_colors.erase(_color_channel)
	_refresh_color_selection()
	_refresh_outfit_thumbnails()
	_request_preview_refresh()


func _open_color_popup() -> void:
	_color_picker.color = _current_channel_color()
	var anchor := _custom_color_button.global_position + Vector2(0, _custom_color_button.size.y + 8)
	var popup_position := get_global_transform_with_canvas().affine_inverse() * anchor
	popup_position.x = clampf(popup_position.x, 8, DESIGN_SIZE.x - _color_popup.size.x - 8)
	popup_position.y = clampf(popup_position.y, 8, DESIGN_SIZE.y - _color_popup.size.y - 8)
	_color_popup.position = popup_position
	_color_popup.show()


func _on_custom_color_changed(color: Color) -> void:
	_colors[_color_channel] = color.to_html(false)
	_refresh_color_selection()
	_request_preview_refresh()


func _on_color_popup_visibility_changed() -> void:
	if not _color_popup.visible:
		_refresh_outfit_thumbnails()


func _refresh_outfit_thumbnails() -> void:
	if _category not in ["Clothes", "Accessories"] or not is_instance_valid(_style_cards):
		return
	var look := Wardrobe.resolve_look(_catalog, _base, _styles)
	for card in _style_cards.get_children():
		var thumbnail := card.get_node_or_null("Thumbnail") as TextureRect
		if thumbnail == null:
			continue
		var style: String = card.get_meta("wardrobe_style")
		if _category == "Clothes":
			Thumbnail.load_clothing_comparison_into(thumbnail, look, _colors, _slot, style)
		else:
			Thumbnail.load_accessory_comparison_into(thumbnail, look, _colors, _slot, style)


func _current_channel_color() -> Color:
	var raw: Variant = _colors.get(_color_channel)
	if raw is Color:
		return raw as Color
	if raw is String:
		return Color.from_string(raw, PALETTE[0]["color"])
	return PALETTE[0]["color"]


func _refresh_color_selection() -> void:
	if not is_instance_valid(_custom_color_button):
		return
	var channel_label := _color_channel_label(_color_channel).to_lower()
	var custom_color := _current_channel_color().to_html(false).to_upper()
	_custom_color_button.accessibility_description = "Current %s color %s. Open the custom color picker." % [channel_label, custom_color]
	var raw: Variant = _colors.get(_color_channel)
	for index in _swatches.size():
		var item: Dictionary = PALETTE[index]
		var selected := false
		if raw is Color:
			selected = (raw as Color).is_equal_approx(item["color"])
		elif raw is String:
			selected = Color.from_string(raw, Color.WHITE).is_equal_approx(item["color"])
		var swatch := _swatches[index]
		var color: Color = item["color"]
		var outline := BERRY if selected else Color("#e3b6a4")
		swatch.add_theme_stylebox_override("normal", _style_box(color, outline, 24, 3 if selected else 1))
		swatch.add_theme_stylebox_override("hover", _style_box(color.lightened(0.08), BERRY, 24, 3))
		swatch.add_theme_stylebox_override("pressed", _style_box(color.darkened(0.08), BERRY, 24, 3))
		swatch.add_theme_stylebox_override("focus", _style_box(Color.TRANSPARENT, INK, 24, 3))
		swatch.accessibility_description = (
			"Selected %s for %s." % [item["name"], _color_channel_label(_color_channel).to_lower()]
			if selected else "Choose %s for %s." % [item["name"], _color_channel_label(_color_channel).to_lower()]
		)
	_custom_color_button.tooltip_text = _current_channel_color().to_html(false).to_upper()


func _refresh_style_selection() -> void:
	if not is_instance_valid(_style_cards):
		return
	var resolved: Dictionary = Wardrobe.resolve_look(_catalog, _base, _styles)
	var selected_style := String(resolved.get(_slot, "chibi"))
	for child in _style_cards.get_children():
		var style_name := String(child.get_meta("wardrobe_style", ""))
		var selected := style_name == selected_style
		var style_button := child as Button
		var slot_label := String(SLOT_LABELS.get(_slot, _slot)).to_lower()
		style_button.accessibility_description = (
			"Current %s style." % slot_label
			if selected else "Choose this %s style." % slot_label
		)
		_apply_button_style(style_button, selected, ButtonStyle.CARD)
	_apply_button_style(_reset_style_button, not _styles.has(_slot))


func _refresh_preview() -> void:
	_preview_refresh_queued = false
	if not is_inside_tree() or not is_instance_valid(_preview_model) or not is_instance_valid(_preview_skeleton):
		return
	var appearance: Node3D = Wardrobe.apply(_preview_model, _preview_skeleton, _base, _styles, _colors)
	if appearance == null:
		_preview_error.visible = true
		return
	var head_bounds := AABB()
	for part: MeshInstance3D in appearance.get_children():
		if not part.visible or part.get_meta("wardrobe_slot") not in ["face", "hair", "eyewear"]:
			continue
		var part_bounds := part.transform * part.get_aabb()
		head_bounds = head_bounds.merge(part_bounds) if head_bounds.has_volume() else part_bounds
	_head_bounds = head_bounds
	_preview_error.visible = false
	_sync_camera()


func _request_preview_refresh() -> void:
	if _preview_refresh_queued or not is_instance_valid(_preview_model):
		return
	_preview_refresh_queued = true
	call_deferred("_refresh_preview")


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


func _channel_label(channel: String) -> String:
	if channel.ends_with(".accent"):
		return "Trim"
	match channel:
		"skin":
			return "Skin"
		"eyes":
			return "Eyes"
		"top":
			return "Main"
		"bottoms":
			return "Main"
		"shoes":
			return "Main"
		_:
			return String(SLOT_LABELS.get(channel, channel)).capitalize()


func _color_channel_label(channel: String) -> String:
	return "%s color" % _channel_label(channel)


func _find_mesh(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D:
		return node as MeshInstance3D
	for child in node.get_children():
		var found := _find_mesh(child)
		if found != null:
			return found
	return null


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null


func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found := _find_animation_player(child)
		if found != null:
			return found
	return null
