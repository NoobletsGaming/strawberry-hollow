extends PaperDialog
class_name MyWorldsNameDialog
## Name and starter-size form for the My Worlds view.

signal submitted(world_name: String, template_size_id: int)
signal cancel_requested

enum Mode { CREATE, RENAME }

const WOODLAND_PREVIEW: Texture2D = preload("res://ui/menu/art/atlas/postcards/first_steps_meadow.png")

var _mode := Mode.CREATE
var _template_options: Array[Dictionary] = []
var _selected_size_id := -1
var _submission_busy := false
var _max_name_length := 0

var _heading: Label
var _instructions: Label
var _name_edit: LineEdit
var _status_label: Label
var _template_section: VBoxContainer
var _choice_container: HFlowContainer
var _option_buttons: Dictionary = {}
var _selected_description: Label
var _preview: TextureRect
var _cancel_button: Button
var _submit_button: Button


func _ready() -> void:
	dialog_title = "World name"
	preferred_width = 760.0
	super._ready()
	_heading = find_child("DialogTitle", true, false) as Label
	_build_form()
	hide()


func present_create(options: Array[Dictionary]) -> void:
	_mode = Mode.CREATE
	if _heading != null:
		_heading.text = "Create a world"
	_instructions.text = "Name your world and choose its starting size."
	_name_edit.text = ""
	_name_edit.placeholder_text = "My woodland"
	_template_section.show()
	set_template_options(options)
	_submit_button.text = "Create world"
	_set_status("")
	set_submission_state(false)
	_queue_layout()


func present_rename(current_name: String) -> void:
	_mode = Mode.RENAME
	if _heading != null:
		_heading.text = "Rename world"
	_instructions.text = "Change this world's display name."
	_name_edit.text = current_name
	_name_edit.placeholder_text = "World name"
	_template_section.hide()
	_submit_button.text = "Save name"
	_set_status("")
	set_submission_state(false)
	_queue_layout()


func set_template_options(options: Array[Dictionary]) -> void:
	_template_options.clear()
	_option_buttons.clear()
	for child in _choice_container.get_children():
		_choice_container.remove_child(child)
		child.queue_free()
	for option in options:
		if not option.has("id") or not option.has("label"):
			continue
		var size_id := int(option.get("id", -1))
		if size_id < 0 or _template_options.any(func(current: Dictionary) -> bool: return int(current.get("id", -1)) == size_id):
			continue
		_template_options.append({
			"id": size_id,
			"label": str(option.get("label", "")).strip_edges(),
			"description": str(option.get("description", "")).strip_edges(),
			"width_m": int(option.get("width_m", 0)),
			"depth_m": int(option.get("depth_m", 0)),
			"is_default": bool(option.get("is_default", false)),
			"preview_texture": option.get("preview_texture") as Texture2D,
		})
	for option in _template_options:
		var choice := Button.new()
		choice.name = "TemplateSize_%d" % int(option["id"])
		choice.text = str(option["label"])
		choice.custom_minimum_size = Vector2(210, 68)
		choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		choice.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		choice.accessibility_name = str(option["label"])
		choice.accessibility_description = str(option["description"])
		BUTTON_STYLE.apply(choice, BUTTON_STYLE.Role.ACTION)
		choice.pressed.connect(_select_template_size.bind(int(option["id"])))
		_choice_container.add_child(choice)
		_option_buttons[int(option["id"])] = choice
	if _template_options.is_empty():
		_selected_size_id = -1
		_selected_description.text = "No woodland template is available right now."
		_preview.texture = null
	else:
		var default_option: Dictionary = _template_options[0]
		for option in _template_options:
			if bool(option.get("is_default", false)):
				default_option = option
				break
		_select_template_size(int(default_option["id"]))
	_update_controls()
	_update_focus_order()
	_queue_layout()


func set_submission_state(busy: bool, message: String = "") -> void:
	_submission_busy = busy
	_set_status("Saving…" if busy and message.strip_edges().is_empty() else message)
	_update_controls()
	_update_focus_order()
	if not busy and not message.strip_edges().is_empty():
		_name_edit.grab_focus.call_deferred()
		_name_edit.select_all.call_deferred()
	_queue_layout()


func set_name_limit(maximum_characters: int) -> void:
	_max_name_length = maxi(0, maximum_characters)
	_name_edit.max_length = _max_name_length


func is_submission_busy() -> bool:
	return _submission_busy


func focus_initial_control() -> void:
	if not is_inside_tree() or not is_visible_in_tree():
		return
	if _name_edit.editable:
		_name_edit.grab_focus()
		_name_edit.caret_column = _name_edit.text.length()


func _build_form() -> void:
	var intro := Label.new()
	intro.name = "NameInstructions"
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intro.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	intro.add_theme_font_size_override("font_size", 16)
	body.add_child(intro)
	_instructions = intro

	_name_edit = LineEdit.new()
	_name_edit.name = "WorldNameInput"
	_name_edit.theme_type_variation = &"PaperInput"
	_name_edit.custom_minimum_size.y = 68
	_name_edit.add_theme_font_size_override("font_size", 20)
	_name_edit.clear_button_enabled = true
	_name_edit.accessibility_name = "World name"
	_name_edit.accessibility_description = "Enter the display name for this local world."
	_name_edit.text_submitted.connect(_on_name_submitted)
	body.add_child(_name_edit)

	_template_section = VBoxContainer.new()
	_template_section.name = "TemplateChoiceSection"
	_template_section.add_theme_constant_override("separation", 8)
	body.add_child(_template_section)
	var template_label := Label.new()
	template_label.name = "TemplateName"
	template_label.text = "Woodland Starter"
	template_label.add_theme_font_size_override("font_size", 21)
	template_label.accessibility_name = "Woodland Starter"
	_template_section.add_child(template_label)
	var size_label := Label.new()
	size_label.text = "Starting size"
	size_label.add_theme_font_size_override("font_size", 17)
	_template_section.add_child(size_label)
	var choices := HFlowContainer.new()
	choices.name = "TemplateSizeChoices"
	choices.add_theme_constant_override("h_separation", 8)
	choices.add_theme_constant_override("v_separation", 8)
	_template_section.add_child(choices)
	_choice_container = choices
	_preview = TextureRect.new()
	_preview.name = "TemplatePreview"
	_preview.custom_minimum_size = Vector2(176, 108)
	_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_preview.texture = WOODLAND_PREVIEW
	_preview.accessibility_name = "Illustrative woodland template artwork"
	_preview.accessibility_description = "Illustrative Woodland artwork."
	_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_template_section.add_child(_preview)
	_selected_description = Label.new()
	_selected_description.name = "TemplateDescription"
	_selected_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_selected_description.add_theme_font_size_override("font_size", 15)
	_template_section.add_child(_selected_description)

	_status_label = Label.new()
	_status_label.name = "FormStatus"
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.add_theme_font_size_override("font_size", 16)
	_status_label.add_theme_color_override("font_color", Color("#a33154"))
	_status_label.accessibility_name = "Name form status"
	_status_label.hide()
	body.add_child(_status_label)

	_cancel_button = add_action("CancelButton", "Cancel")
	_cancel_button.custom_minimum_size = Vector2(142, 64)
	_cancel_button.accessibility_description = "Close this form and return to My Worlds."
	_cancel_button.pressed.connect(cancel_requested.emit)
	_submit_button = add_action("SubmitButton", "Create world")
	_submit_button.custom_minimum_size = Vector2(190, 68)
	_submit_button.accessibility_description = "Submit the world name and selected starting size."
	_submit_button.pressed.connect(_submit)
	_update_focus_order()


func _select_template_size(size_id: int) -> void:
	var option: Dictionary = {}
	for candidate in _template_options:
		if int(candidate.get("id", -1)) == size_id:
			option = candidate
			break
	if option.is_empty():
		return
	_selected_size_id = size_id
	var preview_texture := option.get("preview_texture") as Texture2D
	_preview.texture = preview_texture if preview_texture != null else WOODLAND_PREVIEW
	_preview.accessibility_description = "Illustrative Woodland artwork."
	var description_parts: Array[String] = []
	var width_m := int(option.get("width_m", 0))
	var depth_m := int(option.get("depth_m", 0))
	if width_m > 0 and depth_m > 0:
		description_parts.append("%d × %d m" % [width_m, depth_m])
	if not str(option.get("description", "")).strip_edges().is_empty():
		description_parts.append(str(option.get("description", "")).strip_edges())
	_selected_description.text = " · ".join(description_parts)
	for option_id in _option_buttons:
		var button := _option_buttons[option_id] as Button
		BUTTON_STYLE.apply(button, BUTTON_STYLE.Role.ACTION, int(option_id) == _selected_size_id)
	_update_controls()


func _submit() -> void:
	if _submission_busy or _submit_button.disabled:
		return
	var world_name := _name_edit.text.strip_edges()
	if world_name.is_empty():
		set_submission_state(false, "Enter a name for this world.")
		return
	if _mode == Mode.CREATE and _selected_size_id < 0:
		set_submission_state(false, "A woodland template is not available right now.")
		return
	_submission_busy = true
	_set_status("Saving…")
	_update_controls()
	_update_focus_order()
	submitted.emit(world_name, _selected_size_id if _mode == Mode.CREATE else -1)


func _set_status(message: String) -> void:
	_status_label.text = message.strip_edges()
	_status_label.visible = not _status_label.text.is_empty()
	_status_label.accessibility_description = _status_label.text


func _update_controls() -> void:
	if _name_edit == null:
		return
	_name_edit.editable = not _submission_busy
	for size_id in _option_buttons:
		var button := _option_buttons[size_id] as Button
		button.disabled = _submission_busy
	_submit_button.disabled = _submission_busy \
		or (_mode == Mode.CREATE and _selected_size_id < 0)
	_cancel_button.disabled = _submission_busy
	_submit_button.accessibility_description = (
		"Working. Please wait for this local world operation to finish." if _submission_busy
		else "Submit the world name and selected starting size."
	)


func _update_focus_order() -> void:
	if _name_edit == null or _submit_button == null:
		return
	var focusables: Array[Control] = [_name_edit]
	if _mode == Mode.CREATE:
		for size_id in _template_options:
			var button := _option_buttons.get(int(size_id.get("id", -1))) as Button
			if button != null and not button.disabled:
				focusables.append(button)
	if not _cancel_button.disabled:
		focusables.append(_cancel_button)
	if not _submit_button.disabled:
		focusables.append(_submit_button)
	if focusables.is_empty():
		return
	trap_focus(focusables)


func _on_name_submitted(_value: String) -> void:
	_submit()
