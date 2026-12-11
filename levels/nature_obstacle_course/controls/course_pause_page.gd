extends Control
## Bridges course-owned controls into PauseJournal without extending the
## generic page content or styling for other levels.

var panel: PanelContainer
var previous_button: Button
var next_button: Button
var reset_button: Button
var return_button: Button


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func bind_controls(
	target_panel: PanelContainer,
	target_previous: Button,
	target_next: Button,
	target_reset: Button,
	target_return: Button
) -> void:
	panel = target_panel
	previous_button = target_previous
	next_button = target_next
	reset_button = target_reset
	return_button = target_return
	if panel != null and panel.get_parent() != self:
		var prior_parent := panel.get_parent()
		if prior_parent != null:
			prior_parent.remove_child(panel)
		add_child(panel)
	configure_course_page(OS.has_feature("mobile") or OS.get_cmdline_user_args().has("--mobile-menu"))


func configure_course_page(mobile: bool) -> void:
	if not is_instance_valid(panel):
		return
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.anchor_left = 0.51 if mobile else 0.50
	panel.anchor_right = 0.94 if mobile else 0.875
	panel.anchor_top = 0.14
	panel.anchor_bottom = 0.82
	panel.offset_left = 6.0 if mobile else 12.0
	panel.offset_right = -6.0 if mobile else -12.0
	panel.offset_top = 0.0
	panel.offset_bottom = 0.0
	var column := panel.get_node_or_null("PanelMargin/CourseControlsColumn") as VBoxContainer
	if column != null:
		column.add_theme_constant_override("separation", 4 if mobile else 6)
	var heading := panel.find_child("CourseControlsHeading", true, false) as Label
	var checkpoint := panel.find_child("CheckpointLabel", true, false) as Label
	var instructions := panel.find_child("CarryInstructions", true, false) as Label
	var hint := panel.find_child("ShortcutHint", true, false) as Label
	if heading != null:
		heading.add_theme_font_size_override("font_size", 17 if mobile else 23)
	if checkpoint != null:
		checkpoint.add_theme_font_size_override("font_size", 14 if mobile else 18)
	if instructions != null:
		instructions.add_theme_font_size_override("font_size", 12 if mobile else 13)
	if hint != null:
		hint.add_theme_font_size_override("font_size", 10 if mobile else 11)
	for button in [previous_button, next_button]:
		if button != null:
			button.custom_minimum_size.y = 48.0 if mobile else 44.0
			button.add_theme_font_size_override("font_size", 14 if mobile else 15)
	for button in [reset_button, return_button]:
		if button != null:
			button.custom_minimum_size.y = 48.0 if mobile else 50.0
			button.add_theme_font_size_override("font_size", 14 if mobile else 16)


func get_entry_focus() -> Control:
	return previous_button if is_instance_valid(previous_button) else null


func get_exit_focus() -> Control:
	return return_button if is_instance_valid(return_button) else null


func get_focus_controls() -> Array[Control]:
	var result: Array[Control] = []
	for control in [previous_button, next_button, reset_button, return_button]:
		if is_instance_valid(control):
			result.append(control)
	return result
