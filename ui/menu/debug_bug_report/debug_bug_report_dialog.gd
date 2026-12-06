extends PaperDialog
class_name DebugBugReportDialog
## Reporter-specific layout. Capture and persistence stay in DebugBugReporter.

signal save_requested
signal cancel_requested

const JOURNAL_FONT: Font = preload("res://ui/menu/berry_journal_font.tres")
const LADYBUG: Texture2D = preload("res://ui/menu/debug_bug_report/art/ladybug.png")
const PARCHMENT: Texture2D = preload("res://ui/menu/debug_bug_report/art/parchment.png")
const COPY_ICON: Texture2D = preload("res://ui/menu/debug_bug_report/art/copy.png")
const CHECK_ICON: Texture2D = preload("res://ui/menu/debug_bug_report/art/check.png")

var capture_image: Image
var note_edit: TextEdit
var status_label: Label
var save_button: Button
var cancel_button: Button
var done_button: Button
var copy_path_button: Button

var _content_grid: GridContainer
var _status_card: PanelContainer
var _saved_report_path := ""


func _ready() -> void:
	dialog_title = "Report a Bug"
	preferred_width = 1100.0
	preferred_height = 565.0
	fixed_footer = true
	title_icon = LADYBUG
	content_width_will_change.connect(_on_dialog_content_width_will_change)
	super._ready()
	panel.name = "ReportPanel"
	_build_report_content()
	_build_status_card()
	_build_actions()


func _build_report_content() -> void:
	_content_grid = GridContainer.new()
	_content_grid.name = "ReportContent"
	_content_grid.columns = 2
	_content_grid.size_flags_horizontal = SIZE_EXPAND_FILL
	_content_grid.size_flags_vertical = SIZE_EXPAND_FILL
	_content_grid.add_theme_constant_override(&"h_separation", 20)
	_content_grid.add_theme_constant_override(&"v_separation", 14)
	body.add_child(_content_grid)
	body.resized.connect(_update_grid_columns)

	var capture_column := VBoxContainer.new()
	capture_column.name = "CaptureColumn"
	capture_column.size_flags_horizontal = SIZE_EXPAND_FILL
	capture_column.size_flags_vertical = SIZE_EXPAND_FILL
	capture_column.add_theme_constant_override(&"separation", 8)
	_content_grid.add_child(capture_column)
	var capture_heading := _make_section_heading("Screenshot", "CaptureHeading")
	capture_column.add_child(capture_heading)
	var preview_ratio := AspectRatioContainer.new()
	preview_ratio.name = "CaptureAspectRatio"
	# Leave room for the parchment around the 16:9 capture.
	preview_ratio.ratio = 1.7
	preview_ratio.stretch_mode = AspectRatioContainer.STRETCH_FIT
	preview_ratio.alignment_vertical = AspectRatioContainer.ALIGNMENT_BEGIN
	preview_ratio.size_flags_horizontal = SIZE_EXPAND_FILL
	preview_ratio.size_flags_vertical = SIZE_EXPAND_FILL
	capture_column.add_child(preview_ratio)
	var preview_mount := PanelContainer.new()
	preview_mount.name = "CaptureMount"
	preview_mount.custom_minimum_size = Vector2(420, 236)
	preview_mount.size_flags_horizontal = SIZE_EXPAND_FILL
	preview_mount.size_flags_vertical = SIZE_EXPAND_FILL
	preview_mount.add_theme_stylebox_override(&"panel", _make_parchment_style(16.0))
	preview_ratio.add_child(preview_mount)
	var preview := TextureRect.new()
	preview.name = "CapturePreview"
	preview.custom_minimum_size = Vector2(400, 224)
	preview.size_flags_horizontal = SIZE_EXPAND_FILL
	preview.size_flags_vertical = SIZE_EXPAND_FILL
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if capture_image != null and not capture_image.is_empty():
		preview.texture = ImageTexture.create_from_image(capture_image)
	preview_mount.add_child(preview)

	var notes_column := VBoxContainer.new()
	notes_column.name = "ReportNotesColumn"
	notes_column.size_flags_horizontal = SIZE_EXPAND_FILL
	notes_column.size_flags_vertical = SIZE_EXPAND_FILL
	notes_column.add_theme_constant_override(&"separation", 8)
	_content_grid.add_child(notes_column)
	var note_heading := _make_section_heading("What happened?", "ReportDetailsHeading")
	notes_column.add_child(note_heading)
	var notes_paper := PanelContainer.new()
	notes_paper.name = "ReportNotesPaper"
	notes_paper.custom_minimum_size = Vector2(300, 316)
	notes_paper.size_flags_horizontal = SIZE_EXPAND_FILL
	notes_paper.size_flags_vertical = SIZE_EXPAND_FILL
	notes_paper.add_theme_stylebox_override(&"panel", _make_parchment_style(18.0))
	notes_column.add_child(notes_paper)
	note_edit = TextEdit.new()
	note_edit.name = "ReportDetails"
	note_edit.placeholder_text = "Describe what you expected, what happened, and how to reproduce it."
	note_edit.custom_minimum_size = Vector2(280, 280)
	note_edit.size_flags_horizontal = SIZE_EXPAND_FILL
	note_edit.size_flags_vertical = SIZE_EXPAND_FILL
	note_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	note_edit.scroll_fit_content_height = false
	note_edit.theme_type_variation = &"PaperNoteEdit"
	note_edit.add_theme_font_override(&"font", JOURNAL_FONT)
	note_edit.add_theme_font_size_override(&"font_size", 16)
	note_edit.add_theme_color_override(&"font_color", Color("#4f1939"))
	note_edit.add_theme_color_override(&"font_readonly_color", Color("#4f1939"))
	note_edit.add_theme_color_override(&"font_placeholder_color", Color("#80586c"))
	note_edit.add_theme_color_override(&"caret_color", Color("#4f1939"))
	note_edit.accessibility_name = "Report details"
	note_edit.accessibility_description = "Describe what happened and how to reproduce it. The field wraps and scrolls as you type."
	note_edit.add_theme_stylebox_override(&"normal", _make_note_text_style(false))
	note_edit.add_theme_stylebox_override(&"focus", _make_note_text_style(true))
	note_edit.add_theme_stylebox_override(&"read_only", _make_note_text_style(false))
	notes_paper.add_child(note_edit)

	_update_grid_columns()


func _build_status_card() -> void:
	_status_card = PanelContainer.new()
	_status_card.name = "SaveStatusCard"
	_status_card.custom_minimum_size = Vector2(280, 0)
	_status_card.size_flags_horizontal = SIZE_EXPAND_FILL
	_status_card.add_theme_stylebox_override(&"panel", _make_status_style(false))
	_status_card.hide()
	footer_leading.add_child(_status_card)
	var contents := HBoxContainer.new()
	contents.name = "SaveStatusContents"
	contents.add_theme_constant_override(&"separation", 9)
	_status_card.add_child(contents)

	copy_path_button = Button.new()
	copy_path_button.name = "CopyReportPath"
	copy_path_button.custom_minimum_size = Vector2(40, 40)
	copy_path_button.add_theme_constant_override(&"icon_max_width", 20)
	copy_path_button.expand_icon = true
	copy_path_button.size_flags_vertical = SIZE_SHRINK_CENTER
	copy_path_button.icon = COPY_ICON
	copy_path_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	copy_path_button.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	for state in [&"icon_normal_color", &"icon_hover_color", &"icon_pressed_color", &"icon_hover_pressed_color", &"icon_focus_color"]:
		copy_path_button.add_theme_color_override(state, Color("#344529"))
	copy_path_button.tooltip_text = "Copy"
	copy_path_button.accessibility_name = "Copy report folder path"
	copy_path_button.accessibility_description = "Copy the complete saved bug report folder path to the clipboard."
	copy_path_button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	copy_path_button.add_theme_stylebox_override(&"normal", _make_copy_button_style(Color("#fbfbf3")))
	copy_path_button.add_theme_stylebox_override(&"hover", _make_copy_button_style(Color("#e2ead5")))
	copy_path_button.add_theme_stylebox_override(&"pressed", _make_copy_button_style(Color("#d5dfc8")))
	copy_path_button.add_theme_stylebox_override(&"focus", _make_copy_focus_style())
	copy_path_button.pressed.connect(_copy_report_path)
	contents.add_child(copy_path_button)

	status_label = Label.new()
	status_label.name = "SaveStatus"
	status_label.size_flags_horizontal = SIZE_EXPAND_FILL
	status_label.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	status_label.add_theme_font_size_override(&"font_size", 14)
	status_label.add_theme_color_override(&"font_color", Color("#344529"))
	status_label.accessibility_name = "Report status"
	contents.add_child(status_label)


func _build_actions() -> void:
	cancel_button = add_action("CancelReport", "Cancel")
	cancel_button.pressed.connect(cancel_requested.emit)
	save_button = add_action("SaveReport", "Save Report")
	_style_primary_action(save_button)
	save_button.pressed.connect(save_requested.emit)
	done_button = add_action("DoneReport", "Done")
	_style_primary_action(done_button)
	done_button.hide()
	done_button.pressed.connect(cancel_requested.emit)
	trap_focus([note_edit, cancel_button, save_button])


func _make_section_heading(caption: String, control_name: String) -> Label:
	var heading := Label.new()
	heading.name = control_name
	heading.text = caption
	heading.theme_type_variation = &"SectionHeading"
	heading.add_theme_font_override(&"font", JOURNAL_FONT)
	heading.add_theme_font_size_override(&"font_size", 19)
	return heading


func show_save_error(message: String) -> void:
	_status_card.add_theme_stylebox_override(&"panel", _make_status_style(true))
	status_label.add_theme_color_override(&"font_color", Color("#6d283b"))
	status_label.text = "%s\nYour report is still open. You can retry Save Report." % message
	status_label.accessibility_description = status_label.text
	copy_path_button.hide()
	_status_card.show()


func show_save_success(report_path: String) -> void:
	_saved_report_path = report_path
	_status_card.add_theme_stylebox_override(&"panel", _make_status_style(false))
	status_label.add_theme_color_override(&"font_color", Color("#344529"))
	status_label.text = "Report saved\n%s" % report_path
	status_label.tooltip_text = report_path
	status_label.accessibility_description = "Report saved. Folder path: %s" % report_path
	copy_path_button.icon = COPY_ICON
	copy_path_button.tooltip_text = "Copy"
	copy_path_button.accessibility_description = "Copy the complete saved bug report folder path to the clipboard."
	copy_path_button.show()
	_status_card.show()
	note_edit.editable = false
	note_edit.focus_mode = Control.FOCUS_NONE
	save_button.hide()
	cancel_button.hide()
	done_button.show()
	trap_focus([copy_path_button, done_button])
	done_button.grab_focus.call_deferred()


func _copy_report_path() -> void:
	if _saved_report_path.is_empty():
		return
	DisplayServer.clipboard_set(_saved_report_path)
	copy_path_button.icon = CHECK_ICON
	copy_path_button.tooltip_text = "Copied"
	copy_path_button.accessibility_description = "The complete report folder path has been copied to the clipboard."


func _update_grid_columns() -> void:
	if _content_grid == null or body == null:
		return
	_set_grid_columns_for_width(body.size.x)


func _on_dialog_content_width_will_change(content_width: float) -> void:
	_set_grid_columns_for_width(content_width)


func _set_grid_columns_for_width(content_width: float) -> void:
	if _content_grid == null:
		return
	var columns := 2 if content_width >= 760.0 else 1
	if _content_grid.columns != columns:
		_content_grid.columns = columns


func _make_parchment_style(content_inset: float) -> StyleBoxTexture:
	var style := StyleBoxTexture.new()
	style.texture = PARCHMENT
	style.draw_center = true
	style.set_texture_margin(SIDE_LEFT, 20.0)
	style.set_texture_margin(SIDE_TOP, 20.0)
	style.set_texture_margin(SIDE_RIGHT, 20.0)
	style.set_texture_margin(SIDE_BOTTOM, 20.0)
	style.set_content_margin(SIDE_LEFT, content_inset)
	style.set_content_margin(SIDE_TOP, content_inset)
	style.set_content_margin(SIDE_RIGHT, content_inset)
	style.set_content_margin(SIDE_BOTTOM, content_inset)
	return style


func _make_note_text_style(focused: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color.TRANSPARENT
	style.set_content_margin_all(12.0)
	if focused:
		style.draw_center = false
		style.border_color = Color("#9c427e")
		style.set_border_width_all(2)
		style.set_corner_radius_all(5)
	return style


func _make_status_style(is_error: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#fff0e8") if is_error else Color("#eef2e3")
	style.border_color = Color("#ad6c73") if is_error else Color("#8d9b74")
	style.set_border_width_all(1)
	style.set_corner_radius_all(12)
	style.set_content_margin(SIDE_LEFT, 9.0)
	style.set_content_margin(SIDE_TOP, 7.0)
	style.set_content_margin(SIDE_RIGHT, 9.0)
	style.set_content_margin(SIDE_BOTTOM, 7.0)
	return style


func _make_copy_button_style(fill: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = Color("#8d9b74")
	style.set_border_width_all(1)
	style.set_corner_radius_all(7)
	return style


func _make_copy_focus_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color.TRANSPARENT
	style.border_color = Color("#795c9f")
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	return style


func _style_primary_action(button: Button) -> void:
	var normal := _make_action_style(Color("#795c9f"), Color("#612c4a"))
	var hover := _make_action_style(Color("#82476a"), Color("#612c4a"))
	var pressed := _make_action_style(Color("#68457e"), Color("#4f1939"))
	button.add_theme_stylebox_override(&"normal", normal)
	button.add_theme_stylebox_override(&"hover", hover)
	button.add_theme_stylebox_override(&"pressed", pressed)
	button.add_theme_stylebox_override(&"hover_pressed", pressed)
	button.add_theme_color_override(&"font_color", Color("#fff7e9"))
	button.add_theme_color_override(&"font_hover_color", Color("#fff7e9"))
	button.add_theme_color_override(&"font_pressed_color", Color("#fff7e9"))
	button.add_theme_color_override(&"font_focus_color", Color("#fff7e9"))


func _make_action_style(fill: Color, edge: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = edge
	style.set_border_width_all(1)
	style.set_corner_radius_all(14)
	style.set_content_margin(SIDE_LEFT, 12.0)
	style.set_content_margin(SIDE_TOP, 7.0)
	style.set_content_margin(SIDE_RIGHT, 12.0)
	style.set_content_margin(SIDE_BOTTOM, 7.0)
	return style
