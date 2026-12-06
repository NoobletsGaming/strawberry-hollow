extends Control
class_name PaperDialog
## Shared modal surface. The host routes Back and owns actions and focus restoration.

const MENU_THEME: Theme = preload("res://ui/menu/berry_journal_theme.tres")
const BUTTON_STYLE := preload("res://ui/menu/journal/journal_button_style.gd")
const SAFE_AREA := preload("res://ui/layout/safe_area.gd")

signal content_width_will_change(content_width: float)

var dialog_title := ""
var preferred_width := 620.0
var preferred_height := 0.0
var fixed_footer := false
var title_icon: Texture2D
var scrim_color := Color("#271527bc")

var panel: PanelContainer
var body: VBoxContainer
var actions: Container
var footer_leading: HBoxContainer
var fixed_footer_row: BoxContainer
var body_scroll: ScrollContainer

var _contents: VBoxContainer


func _ready() -> void:
	theme = MENU_THEME
	mouse_filter = MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	z_index = 1000
	var scrim := ColorRect.new()
	scrim.color = scrim_color
	scrim.mouse_filter = MOUSE_FILTER_STOP
	add_child(scrim)
	scrim.set_anchors_and_offsets_preset(PRESET_FULL_RECT)

	panel = PanelContainer.new()
	panel.theme_type_variation = &"PaperDialog"
	add_child(panel)
	if fixed_footer:
		_build_fixed_footer_layout()
	else:
		_build_scrolling_layout()
	_contents.minimum_size_changed.connect(_queue_layout)
	resized.connect(_queue_layout)
	visibility_changed.connect(_queue_layout)
	SAFE_AREA.watch(self, _queue_layout)
	_queue_layout()


func _build_scrolling_layout() -> void:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	panel.add_child(scroll)
	_contents = VBoxContainer.new()
	_contents.size_flags_horizontal = SIZE_EXPAND_FILL
	_contents.add_theme_constant_override(&"separation", 16)
	scroll.add_child(_contents)
	var heading := _make_title_label()
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_contents.add_child(heading)
	body = VBoxContainer.new()
	body.add_theme_constant_override(&"separation", 10)
	_contents.add_child(body)
	actions = _make_actions()
	_contents.add_child(actions)


func _build_fixed_footer_layout() -> void:
	_contents = VBoxContainer.new()
	_contents.name = "DialogShell"
	_contents.size_flags_horizontal = SIZE_EXPAND_FILL
	_contents.size_flags_vertical = SIZE_EXPAND_FILL
	_contents.add_theme_constant_override(&"separation", 12)
	panel.add_child(_contents)

	if title_icon != null:
		var title_row := HBoxContainer.new()
		title_row.name = "DialogTitleRow"
		title_row.alignment = BoxContainer.ALIGNMENT_CENTER
		title_row.add_theme_constant_override(&"separation", 10)
		var icon := TextureRect.new()
		icon.name = "DialogTitleIcon"
		icon.custom_minimum_size = Vector2(34, 34)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = MOUSE_FILTER_IGNORE
		icon.texture = title_icon
		title_row.add_child(icon)
		var heading := _make_title_label()
		heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title_row.add_child(heading)
		_contents.add_child(title_row)
	else:
		var heading := _make_title_label()
		heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_contents.add_child(heading)

	body_scroll = ScrollContainer.new()
	body_scroll.name = "DialogBodyScroll"
	body_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	body_scroll.follow_focus = true
	body_scroll.size_flags_horizontal = SIZE_EXPAND_FILL
	body_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	_contents.add_child(body_scroll)
	body = VBoxContainer.new()
	body.name = "DialogBody"
	body.size_flags_horizontal = SIZE_EXPAND_FILL
	body.size_flags_vertical = SIZE_EXPAND_FILL
	body.add_theme_constant_override(&"separation", 10)
	body_scroll.add_child(body)

	_contents.add_child(HSeparator.new())
	fixed_footer_row = BoxContainer.new()
	fixed_footer_row.name = "ReportFooter"
	fixed_footer_row.size_flags_horizontal = SIZE_EXPAND_FILL
	fixed_footer_row.add_theme_constant_override(&"separation", 12)
	_contents.add_child(fixed_footer_row)
	footer_leading = HBoxContainer.new()
	footer_leading.name = "FooterLeading"
	footer_leading.size_flags_horizontal = SIZE_EXPAND_FILL
	footer_leading.size_flags_vertical = SIZE_SHRINK_CENTER
	footer_leading.add_theme_constant_override(&"separation", 8)
	fixed_footer_row.add_child(footer_leading)
	actions = _make_fixed_actions()
	actions.size_flags_horizontal = SIZE_SHRINK_END
	actions.size_flags_vertical = SIZE_SHRINK_CENTER
	fixed_footer_row.add_child(actions)


func _make_title_label() -> Label:
	var heading := Label.new()
	heading.name = "DialogTitle"
	heading.text = dialog_title
	heading.theme_type_variation = &"PageTitle"
	return heading


func _make_actions() -> HFlowContainer:
	var action_row := HFlowContainer.new()
	action_row.name = "DialogActions"
	action_row.alignment = FlowContainer.ALIGNMENT_END
	action_row.add_theme_constant_override(&"h_separation", 10)
	action_row.add_theme_constant_override(&"v_separation", 8)
	return action_row


func _make_fixed_actions() -> HBoxContainer:
	var action_row := HBoxContainer.new()
	action_row.name = "DialogActions"
	action_row.alignment = BoxContainer.ALIGNMENT_END
	action_row.add_theme_constant_override(&"separation", 10)
	return action_row


func add_action(control_name: String, caption: String) -> Button:
	var button := Button.new()
	button.name = control_name
	button.text = caption
	button.custom_minimum_size = Vector2(168, 48)
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	button.add_theme_font_size_override(&"font_size", 18)
	actions.add_child(button)
	BUTTON_STYLE.apply(button, BUTTON_STYLE.Role.ACTION)
	return button


func trap_focus(controls: Array[Control]) -> void:
	if controls.is_empty():
		return
	for index in controls.size():
		var control := controls[index]
		var previous := control.get_path_to(controls[posmod(index - 1, controls.size())])
		var next := control.get_path_to(controls[(index + 1) % controls.size()])
		control.focus_previous = previous
		control.focus_next = next
		control.focus_neighbor_top = previous
		control.focus_neighbor_bottom = next
		control.focus_neighbor_left = previous
		control.focus_neighbor_right = next


func _queue_layout() -> void:
	if is_visible_in_tree():
		_layout.call_deferred()


func _layout() -> void:
	if not is_inside_tree():
		return
	var to_local := get_global_transform_with_canvas().affine_inverse()
	var bounds := (to_local * SAFE_AREA.view_bounds(get_viewport())).intersection(Rect2(Vector2.ZERO, size))
	var padded := bounds.grow(-16.0)
	if not padded.has_area():
		return
	var dialog_width := minf(preferred_width, padded.size.x)
	var desired_height := _contents.get_combined_minimum_size().y + 47.0
	if fixed_footer and preferred_height > 0.0:
		desired_height = preferred_height
	var dialog_height := minf(desired_height, padded.size.y)
	if fixed_footer_row != null:
		var inner_width := dialog_width - 60.0
		fixed_footer_row.vertical = inner_width < 620.0
		content_width_will_change.emit(inner_width)
	panel.size = Vector2(dialog_width, dialog_height)
	panel.position = padded.get_center() - panel.size * 0.5
