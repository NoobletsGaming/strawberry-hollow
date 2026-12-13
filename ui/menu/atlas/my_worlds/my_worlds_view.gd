extends Control
class_name MyWorldsView
## Local Atlas library presentation. Storage and world loading stay with the host.

signal back_requested
signal retry_requested
signal open_world_requested(world_id: String)
signal create_world_requested(world_name: String, template_size_id: int)
signal rename_world_requested(world_id: String, new_name: String)

enum LibraryState { DISCOVERING, READY, UNAVAILABLE }

class EntrySummary extends RefCounted:
	## Small UI projection; the host maps authoritative loader summaries into this type.
	var world_id: String = ""
	var display_name: String = ""
	var bounds_text: String = ""
	var environment_text: String = ""
	var status_text: String = ""
	var preview_texture: Texture2D
	var can_open: bool = true
	var can_rename: bool = true
	var busy: bool = false


const MENU_THEME: Theme = preload("res://ui/menu/berry_journal_theme.tres")
const BUTTON_STYLE := preload("res://ui/menu/journal/journal_button_style.gd")
const NAME_DIALOG := preload("res://ui/menu/atlas/my_worlds/my_worlds_name_dialog.gd")
const SAFE_AREA := preload("res://ui/layout/safe_area.gd")
const WOODLAND_PREVIEW: Texture2D = preload("res://ui/menu/art/atlas/postcards/first_steps_meadow.png")

const PANEL_MAX_SIZE := Vector2(1160.0, 666.0)
const PANEL_SAFE_MARGIN := 14.0
const FOCUS_BACK := "back"
const FOCUS_CREATE := "create"
const FOCUS_EMPTY_CREATE := "empty_create"
const FOCUS_RETRY := "retry"

var library_state: LibraryState = LibraryState.DISCOVERING
var selected_world_id: String = ""
var _entry_summaries: Array[EntrySummary] = []
var _entries_by_id: Dictionary = {}
var _row_controls: Dictionary = {}
var _template_options: Array[Dictionary] = []
var _status_message := "Looking for your worlds…"
var _launch_error_message := ""
var _pending_focus_key := ""
var _restore_requested_selection := false
var _form_return_focus_key := ""
var _form_world_id := ""
var _interaction_enabled := true
var _launch_pending := false
var _panel_home_position := Vector2.ZERO
var _panel_offscreen_position := Vector2.ZERO
var _panel_sliding_out := false
var _panel_tween: Tween
var _name_dialog: MyWorldsNameDialog

var _background: ColorRect
var _panel: PanelContainer
var _header: HBoxContainer
var _back_button: Button
var _create_button: Button
var _status_label: Label
var _retry_button: Button
var _list_scroll: ScrollContainer
var _scroll_content: VBoxContainer
var _entry_list: VBoxContainer
var _empty_state: VBoxContainer
var _empty_create_button: Button


func _ready() -> void:
	theme = MENU_THEME
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_shell()
	_create_name_dialog()
	_panel.minimum_size_changed.connect(_queue_layout)
	resized.connect(_queue_layout)
	get_viewport().size_changed.connect(_queue_layout)
	visibility_changed.connect(_queue_layout)
	SAFE_AREA.watch(self, _queue_layout)
	_render_state()
	_queue_layout()


func set_library_loading(message: String = "Looking for your worlds…") -> void:
	library_state = LibraryState.DISCOVERING
	_launch_error_message = ""
	_status_message = message.strip_edges()
	if _status_message.is_empty():
		_status_message = "Looking for your worlds…"
	_render_state()


func set_world_entries(entries: Array[EntrySummary]) -> void:
	var focus_key := _focused_control_key()
	if not _restore_requested_selection and not focus_key.is_empty() and not _is_name_dialog_open():
		_pending_focus_key = focus_key

	_entry_summaries.clear()
	_entries_by_id.clear()
	for entry in entries:
		if entry == null or entry.world_id.strip_edges().is_empty():
			continue
		if _entries_by_id.has(entry.world_id):
			continue
		_entry_summaries.append(entry)
		_entries_by_id[entry.world_id] = entry
	if not _entries_by_id.has(selected_world_id):
		selected_world_id = _entry_summaries[0].world_id if not _entry_summaries.is_empty() else ""
	_launch_error_message = ""
	if _restore_requested_selection and not _is_name_dialog_open():
		_pending_focus_key = "entry:%s:play" % selected_world_id if not selected_world_id.is_empty() else ""
		_restore_requested_selection = false
	library_state = LibraryState.READY
	_status_message = ""
	_render_state()
	if not _is_name_dialog_open():
		_restore_focus.call_deferred()


func set_discovery_unavailable(message: String = "Your local worlds could not be read.") -> void:
	library_state = LibraryState.UNAVAILABLE
	if _restore_requested_selection and not _is_name_dialog_open():
		_pending_focus_key = FOCUS_RETRY
		_restore_requested_selection = false
	_status_message = message.strip_edges()
	if _status_message.is_empty():
		_status_message = "Your local worlds could not be read."
	_render_state()
	if not _is_name_dialog_open():
		_restore_focus.call_deferred()


func set_template_options(options: Array[Dictionary]) -> void:
	_template_options.clear()
	for option in options:
		if not option.has("id") or not option.has("label"):
			continue
		var size_id := int(option.get("id", -1))
		if size_id < 0 or _template_option_index(size_id) >= 0:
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
	if is_instance_valid(_name_dialog) and _name_dialog.visible:
		_name_dialog.set_template_options(_template_options)
	if library_state == LibraryState.READY:
		_render_state()
	else:
		_update_create_availability()


func show_create_form() -> void:
	if not _actions_allowed() or library_state != LibraryState.READY or _template_options.is_empty():
		return
	_form_return_focus_key = _focused_control_key()
	if _form_return_focus_key.is_empty():
		_form_return_focus_key = FOCUS_CREATE
	_form_world_id = ""
	_name_dialog.present_create(_template_options)
	_name_dialog.show()
	_name_dialog.focus_initial_control.call_deferred()


func show_rename_form(world_id: String) -> void:
	if not _actions_allowed():
		return
	var entry := _entries_by_id.get(world_id) as EntrySummary
	if entry == null or not entry.can_rename or entry.busy:
		return
	_form_return_focus_key = "entry:%s:rename" % world_id
	_form_world_id = world_id
	_name_dialog.present_rename(entry.display_name)
	_name_dialog.show()
	_name_dialog.focus_initial_control.call_deferred()


func set_name_submission_state(busy: bool, message: String = "") -> void:
	if not is_instance_valid(_name_dialog) or not _name_dialog.visible:
		return
	_name_dialog.set_submission_state(busy, message)


func set_name_limit(maximum_characters: int) -> void:
	if is_instance_valid(_name_dialog):
		_name_dialog.set_name_limit(maximum_characters)


func complete_name_submission(resulting_world_id: String = "") -> void:
	if not is_instance_valid(_name_dialog) or not _name_dialog.visible:
		return
	_name_dialog.hide()
	_name_dialog.set_submission_state(false)
	if not resulting_world_id.is_empty():
		_pending_focus_key = "entry:%s:play" % resulting_world_id
	else:
		_pending_focus_key = _form_return_focus_key
	_form_world_id = ""
	_restore_focus.call_deferred()


func select_world(world_id: String) -> bool:
	if not _entries_by_id.has(world_id):
		return false
	selected_world_id = world_id
	_update_row_styles()
	return true


func prepare_open(world_id: String = "") -> void:
	var requested_id := world_id.strip_edges()
	if not requested_id.is_empty():
		selected_world_id = requested_id
		_pending_focus_key = "entry:%s:play" % requested_id
	else:
		_pending_focus_key = ""
	_restore_requested_selection = true
	_launch_pending = false
	_launch_error_message = ""
	_panel_sliding_out = false
	_kill_panel_tween()
	_queue_layout()


func get_selected_world_name() -> String:
	var entry := _entries_by_id.get(selected_world_id) as EntrySummary
	if entry != null and not entry.display_name.strip_edges().is_empty():
		return entry.display_name.strip_edges()
	return "My Worlds"


func set_interaction_enabled(enabled: bool) -> void:
	_interaction_enabled = enabled
	_apply_action_states()


func set_launch_pending(pending: bool) -> void:
	_launch_pending = pending
	if pending:
		_launch_error_message = ""
	_apply_action_states()


func show_launch_error(message: String) -> void:
	_launch_error_message = message.strip_edges()
	if _launch_error_message.is_empty():
		_launch_error_message = "Could not open this world. Press Play to try again."
	_render_state()


func slide_right(duration: float = 0.3) -> Tween:
	if not is_instance_valid(_panel):
		return null
	_kill_panel_tween()
	_panel_sliding_out = true
	_panel_offscreen_position = _panel_home_position + Vector2(_panel.size.x + 24.0, 0.0)
	_panel_tween = create_tween()
	_panel_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_panel_tween.tween_property(_panel, "position", _panel_offscreen_position, duration)
	return _panel_tween


func restore_panel(duration: float = 0.2) -> Tween:
	if not is_instance_valid(_panel):
		return null
	_kill_panel_tween()
	_panel_sliding_out = false
	show()
	_panel_tween = create_tween()
	_panel_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_panel_tween.tween_property(_panel, "position", _panel_home_position, duration)
	return _panel_tween


func _kill_panel_tween() -> void:
	if is_instance_valid(_panel_tween) and _panel_tween.is_running():
		_panel_tween.kill()


func focus_back() -> void:
	if is_instance_valid(_back_button) and _back_button.is_visible_in_tree():
		_back_button.grab_focus.call_deferred()


func get_stable_focus_key() -> String:
	var focus_key := _focused_control_key()
	return focus_key if not focus_key.is_empty() else _pending_focus_key


func focus_stable_key(focus_key: String) -> void:
	_pending_focus_key = focus_key
	_restore_focus.call_deferred()


func _build_shell() -> void:
	_background = ColorRect.new()
	_background.name = "LibraryScrim"
	_background.color = Color("#261d37c9")
	_background.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_background)
	_background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_panel = PanelContainer.new()
	_panel.name = "LibraryPanel"
	_panel.add_theme_stylebox_override("panel", _panel_style())
	add_child(_panel)

	var shell := VBoxContainer.new()
	shell.name = "LibraryShell"
	shell.add_theme_constant_override("separation", 10)
	_panel.add_child(shell)

	_header = HBoxContainer.new()
	_header.name = "Header"
	_header.add_theme_constant_override("separation", 16)
	shell.add_child(_header)

	_back_button = _make_button("BackButton", "Back", Vector2(112, 62))
	_back_button.accessibility_description = "Return to the Atlas."
	_register_focus(_back_button, FOCUS_BACK)
	_back_button.pressed.connect(_on_back_pressed)
	_header.add_child(_back_button)

	var title := Label.new()
	title.name = "Title"
	title.text = "My Worlds"
	title.theme_type_variation = &"PageTitle"
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.accessibility_name = "My Worlds"
	_header.add_child(title)

	_create_button = _make_button("CreateWorldButton", "Create a World", Vector2(214, 68))
	_create_button.accessibility_description = "Create an independent world from a woodland template."
	_register_focus(_create_button, FOCUS_CREATE)
	_create_button.pressed.connect(show_create_form)
	_header.add_child(_create_button)

	_status_label = Label.new()
	_status_label.name = "LibraryStatus"
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_status_label.custom_minimum_size.y = 28
	_status_label.add_theme_font_size_override(&"font_size", 17)
	_status_label.accessibility_name = "Local worlds status"
	shell.add_child(_status_label)

	_retry_button = _make_button("RetryButton", "Try again", Vector2(170, 68))
	_retry_button.accessibility_description = "Scan your local worlds again."
	_register_focus(_retry_button, FOCUS_RETRY)
	_retry_button.pressed.connect(retry_requested.emit)
	_retry_button.hide()
	var retry_row := CenterContainer.new()
	retry_row.name = "RetryRow"
	retry_row.add_child(_retry_button)
	shell.add_child(retry_row)

	_list_scroll = ScrollContainer.new()
	_list_scroll.name = "WorldListScroll"
	_list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_list_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_list_scroll.follow_focus = true
	_list_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	shell.add_child(_list_scroll)
	_scroll_content = VBoxContainer.new()
	_scroll_content.name = "WorldListContent"
	_scroll_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll_content.add_theme_constant_override("separation", 12)
	_list_scroll.add_child(_scroll_content)

	_entry_list = VBoxContainer.new()
	_entry_list.name = "WorldEntries"
	_entry_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_entry_list.add_theme_constant_override("separation", 12)
	_scroll_content.add_child(_entry_list)

	_empty_state = VBoxContainer.new()
	_empty_state.name = "EmptyWorldsState"
	_empty_state.alignment = BoxContainer.ALIGNMENT_CENTER
	_empty_state.add_theme_constant_override("separation", 12)
	_empty_state.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_empty_state.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_empty_state.hide()
	_scroll_content.add_child(_empty_state)
	var empty_title := Label.new()
	empty_title.name = "EmptyTitle"
	empty_title.text = "Your local atlas is ready."
	empty_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	empty_title.add_theme_font_size_override("font_size", 25)
	_empty_state.add_child(empty_title)
	var empty_description := Label.new()
	empty_description.name = "EmptyDescription"
	empty_description.text = "Create a woodland world and it will be here next time, even offline."
	empty_description.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	empty_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	empty_description.add_theme_font_size_override("font_size", 17)
	_empty_state.add_child(empty_description)
	_empty_create_button = _make_button("EmptyCreateButton", "Create your first world", Vector2(240, 70))
	_empty_create_button.accessibility_description = "Choose a woodland template and name your first world."
	_register_focus(_empty_create_button, FOCUS_EMPTY_CREATE)
	_empty_create_button.pressed.connect(show_create_form)
	_empty_state.add_child(_empty_create_button)

	var footer := Label.new()
	footer.name = "OfflineNote"
	footer.text = "Saved on this device · Available offline"
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.add_theme_color_override("font_color", Color("#754d6b"))
	footer.add_theme_font_size_override("font_size", 14)
	shell.add_child(footer)


func _create_name_dialog() -> void:
	_name_dialog = NAME_DIALOG.new() as MyWorldsNameDialog
	_name_dialog.name = "NameDialog"
	_name_dialog.submitted.connect(_on_name_submitted)
	_name_dialog.cancel_requested.connect(_close_name_form)
	add_child(_name_dialog)
	_name_dialog.hide()


func _render_state() -> void:
	if not is_instance_valid(_status_label):
		return
	_retry_button.hide()
	_entry_list.hide()
	_empty_state.hide()
	_create_button.hide()
	_list_scroll.hide()
	_status_label.show()
	_status_label.text = ""
	_status_label.add_theme_color_override("font_color", Color("#68445e"))
	match library_state:
		LibraryState.DISCOVERING:
			_status_label.text = _status_message
			_status_label.add_theme_color_override("font_color", Color("#68445e"))
		LibraryState.UNAVAILABLE:
			_status_label.text = "%s\nYour other Atlas destinations are still available." % _status_message
			_status_label.add_theme_color_override("font_color", Color("#a33154"))
			_retry_button.show()
		LibraryState.READY:
			_list_scroll.show()
			if _entry_summaries.is_empty():
				_empty_state.show()
				if _template_options.is_empty():
					_status_label.text = "The woodland template is unavailable right now."
					_status_label.add_theme_color_override("font_color", Color("#a33154"))
			else:
				_create_button.show()
				if _template_options.is_empty():
					_status_label.text = "The woodland template is unavailable right now."
					_status_label.add_theme_color_override("font_color", Color("#a33154"))
				else:
					_status_label.text = ""
				_render_entries()
	_update_create_availability()
	if not _launch_error_message.is_empty():
		_status_label.show()
		_status_label.text = _launch_error_message
		_status_label.add_theme_color_override("font_color", Color("#a33154"))


func _render_entries() -> void:
	_entry_list.show()
	_empty_state.hide()
	for child in _entry_list.get_children():
		_entry_list.remove_child(child)
		child.queue_free()
	_row_controls.clear()
	for entry in _entry_summaries:
		_entry_list.add_child(_make_entry_row(entry))
	_update_create_availability()
	_update_row_styles()


func _make_entry_row(entry: EntrySummary) -> Control:
	var card := PanelContainer.new()
	card.name = "World_%s" % entry.world_id.to_pascal_case()
	card.custom_minimum_size.y = 164
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", _card_style(entry.world_id == selected_world_id))
	var padding := MarginContainer.new()
	padding.add_theme_constant_override("margin_left", 12)
	padding.add_theme_constant_override("margin_top", 10)
	padding.add_theme_constant_override("margin_right", 12)
	padding.add_theme_constant_override("margin_bottom", 10)
	card.add_child(padding)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	padding.add_child(row)

	if entry.can_open:
		var preview := TextureRect.new()
		preview.name = "Preview"
		preview.custom_minimum_size = Vector2(164, 94)
		preview.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		preview.texture = entry.preview_texture if entry.preview_texture != null else WOODLAND_PREVIEW
		preview.accessibility_name = "World preview"
		preview.accessibility_description = (
			"Illustrative Woodland artwork." if entry.preview_texture == null
			else "Preview for %s." % entry.display_name
		)
		preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(preview)
	else:
		var neutral_preview := PanelContainer.new()
		neutral_preview.name = "PreviewUnavailable"
		neutral_preview.custom_minimum_size = Vector2(164, 94)
		neutral_preview.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		neutral_preview.add_theme_stylebox_override("panel", _neutral_preview_style())
		var preview_label := Label.new()
		preview_label.text = "Preview unavailable"
		preview_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		preview_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		preview_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		preview_label.add_theme_font_size_override("font_size", 15)
		preview_label.accessibility_name = "Preview unavailable"
		neutral_preview.add_child(preview_label)
		row.add_child(neutral_preview)

	var info := VBoxContainer.new()
	info.name = "WorldInfo"
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.size_flags_vertical = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 4)
	row.add_child(info)
	var title := Label.new()
	title.name = "WorldName"
	title.text = entry.display_name.strip_edges() if not entry.display_name.strip_edges().is_empty() else "Unnamed world"
	title.add_theme_font_size_override("font_size", 22)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.accessibility_name = title.text
	info.add_child(title)
	var detail_parts: Array[String] = []
	if not entry.bounds_text.strip_edges().is_empty():
		detail_parts.append(entry.bounds_text.strip_edges())
	if not entry.environment_text.strip_edges().is_empty():
		detail_parts.append(entry.environment_text.strip_edges())
	if not detail_parts.is_empty():
		var details := Label.new()
		details.name = "WorldDetails"
		details.text = " · ".join(detail_parts)
		details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		details.add_theme_font_size_override("font_size", 15)
		details.add_theme_color_override("font_color", Color("#76566f"))
		info.add_child(details)
	var status_text := ""
	if entry.busy:
		status_text = entry.status_text if not entry.status_text.is_empty() else "Working…"
	elif not entry.status_text.strip_edges().is_empty():
		status_text = entry.status_text.strip_edges()
	elif not entry.can_open:
		status_text = "This world is unavailable"
	if not status_text.is_empty():
		var status := Label.new()
		status.name = "WorldStatus"
		status.text = status_text
		status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		status.add_theme_font_size_override("font_size", 15)
		status.add_theme_color_override("font_color", Color("#805852") if entry.can_open else Color("#a33154"))
		status.accessibility_name = "World status"
		info.add_child(status)

	var actions := VBoxContainer.new()
	actions.name = "WorldActions"
	actions.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	actions.custom_minimum_size.x = 150
	actions.add_theme_constant_override("separation", 6)
	row.add_child(actions)
	var play_button := _make_button("PlayButton", "Play", Vector2(148, 72))
	play_button.accessibility_name = "Play %s" % title.text
	play_button.accessibility_description = "Play this local world using its saved revision."
	play_button.disabled = not _actions_allowed() or not entry.can_open or entry.busy
	var play_key := "entry:%s:play" % entry.world_id
	_register_focus(play_button, play_key, entry.world_id)
	play_button.pressed.connect(_on_open_world_pressed.bind(entry.world_id))
	actions.add_child(play_button)
	var rename_button := _make_button("RenameButton", "Rename", Vector2(148, 64))
	rename_button.accessibility_name = "Rename %s" % title.text
	rename_button.accessibility_description = "Change this world's display name without changing its identity."
	rename_button.disabled = not _actions_allowed() or not entry.can_rename or entry.busy
	var rename_key := "entry:%s:rename" % entry.world_id
	_register_focus(rename_button, rename_key, entry.world_id)
	rename_button.pressed.connect(show_rename_form.bind(entry.world_id))
	actions.add_child(rename_button)
	_row_controls[entry.world_id] = {
		"card": card,
		"play": play_button,
		"rename": rename_button,
	}
	return card


func _on_name_submitted(name: String, size_id: int) -> void:
	if _form_world_id.is_empty():
		create_world_requested.emit(name, size_id)
	else:
		rename_world_requested.emit(_form_world_id, name)


func _close_name_form() -> void:
	if is_instance_valid(_name_dialog):
		_name_dialog.hide()
		_name_dialog.set_submission_state(false)
	_form_world_id = ""
	_pending_focus_key = _form_return_focus_key
	_restore_focus.call_deferred()


func _on_back_pressed() -> void:
	if not _interaction_enabled or _launch_pending:
		get_viewport().set_input_as_handled()
		return
	if _is_name_dialog_open():
		if _name_dialog.is_submission_busy():
			get_viewport().set_input_as_handled()
			return
		_close_name_form()
	else:
		back_requested.emit()


func _on_open_world_pressed(world_id: String) -> void:
	if not _actions_allowed() or not _entries_by_id.has(world_id):
		return
	var entry := _entries_by_id[world_id] as EntrySummary
	if entry == null or not entry.can_open or entry.busy:
		return
	select_world(world_id)
	open_world_requested.emit(world_id)


func _update_create_availability() -> void:
	_apply_action_states()


func _actions_allowed() -> bool:
	return _interaction_enabled and not _launch_pending


func _apply_action_states() -> void:
	if not is_instance_valid(_create_button):
		return
	var create_available := library_state == LibraryState.READY and not _template_options.is_empty()
	_create_button.disabled = not _actions_allowed() or not create_available
	if is_instance_valid(_empty_create_button):
		_empty_create_button.disabled = not _actions_allowed() or not create_available
	if is_instance_valid(_retry_button):
		_retry_button.disabled = not _actions_allowed()
	for world_id in _row_controls:
		var entry := _entries_by_id.get(world_id) as EntrySummary
		if entry == null:
			continue
		var controls: Dictionary = _row_controls[world_id]
		var play_button := controls.get("play") as Button
		var rename_button := controls.get("rename") as Button
		if play_button != null:
			play_button.disabled = not _actions_allowed() or not entry.can_open or entry.busy
		if rename_button != null:
			rename_button.disabled = not _actions_allowed() or not entry.can_rename or entry.busy


func _update_row_styles() -> void:
	for world_id in _row_controls:
		var controls: Dictionary = _row_controls[world_id]
		var card := controls["card"] as PanelContainer
		card.add_theme_stylebox_override("panel", _card_style(world_id == selected_world_id))
		var play_button := controls["play"] as Button
		var rename_button := controls["rename"] as Button
		BUTTON_STYLE.apply(play_button, BUTTON_STYLE.Role.ACTION, world_id == selected_world_id)
		BUTTON_STYLE.apply(rename_button, BUTTON_STYLE.Role.ACTION, world_id == selected_world_id)


func _register_focus(control: Control, focus_key: String, world_id: String = "") -> void:
	control.set_meta("my_worlds_focus_key", focus_key)
	if not world_id.is_empty():
		control.focus_entered.connect(select_world.bind(world_id))


func _focused_control_key() -> String:
	if not is_inside_tree():
		return ""
	var owner := get_viewport().gui_get_focus_owner()
	if owner == null or not is_instance_valid(owner) or not owner.has_meta("my_worlds_focus_key"):
		return ""
	return str(owner.get_meta("my_worlds_focus_key"))


func _restore_focus() -> void:
	if not is_inside_tree() or _is_name_dialog_open():
		return
	var focus_key := _pending_focus_key
	var target := _control_for_focus_key(focus_key)
	if target == null and focus_key.begins_with("entry:"):
		var parts := focus_key.split(":")
		if parts.size() == 3 and not _row_controls.has(parts[1]):
			return
	if not _can_take_focus(target):
		target = _fallback_focus_target()
	if _can_take_focus(target):
		_pending_focus_key = ""
		target.grab_focus()


func _control_for_focus_key(focus_key: String) -> Control:
	match focus_key:
		FOCUS_BACK:
			return _back_button
		FOCUS_CREATE:
			return _create_button
		FOCUS_EMPTY_CREATE:
			return _empty_create_button
		FOCUS_RETRY:
			return _retry_button
	if focus_key.begins_with("entry:"):
		var parts := focus_key.split(":")
		if parts.size() == 3 and _row_controls.has(parts[1]):
			var controls: Dictionary = _row_controls[parts[1]]
			return controls.get(parts[2]) as Control
	return null


func _fallback_focus_target() -> Control:
	if not selected_world_id.is_empty() and _row_controls.has(selected_world_id):
		var controls: Dictionary = _row_controls[selected_world_id]
		var play_button := controls["play"] as Button
		if _can_take_focus(play_button):
			return play_button
		var rename_button := controls["rename"] as Button
		if _can_take_focus(rename_button):
			return rename_button
	if library_state == LibraryState.UNAVAILABLE:
		return _retry_button
	if _entry_summaries.is_empty() and _can_take_focus(_empty_create_button):
		return _empty_create_button
	if _can_take_focus(_create_button):
		return _create_button
	return _back_button


func _can_take_focus(control: Control) -> bool:
	return is_instance_valid(control) and control.is_inside_tree() and control.is_visible_in_tree() \
		and control.focus_mode != Control.FOCUS_NONE and not control.is_queued_for_deletion() \
		and not (control is BaseButton and control.disabled)


func _make_button(control_name: String, caption: String, minimum_size: Vector2) -> Button:
	var button := Button.new()
	button.name = control_name
	button.text = caption
	button.custom_minimum_size = minimum_size
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size", 17)
	BUTTON_STYLE.apply(button, BUTTON_STYLE.Role.ACTION)
	return button


func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#fff8ec")
	style.border_color = Color("#b97886")
	style.set_border_width_all(3)
	style.set_corner_radius_all(22)
	style.content_margin_left = 20
	style.content_margin_top = 16
	style.content_margin_right = 20
	style.content_margin_bottom = 14
	return style


func _neutral_preview_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#ece8e1")
	style.border_color = Color("#d4c9bf")
	style.set_border_width_all(1)
	style.set_corner_radius_all(12)
	return style


func _card_style(selected: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("#fffaf1") if not selected else Color("#f1e4f5")
	style.border_color = Color("#d0aa94") if not selected else Color("#795c9f")
	style.set_border_width_all(2 if selected else 1)
	style.set_corner_radius_all(15)
	return style


func _template_option_index(size_id: int) -> int:
	for index in _template_options.size():
		if int(_template_options[index].get("id", -1)) == size_id:
			return index
	return -1


func _is_name_dialog_open() -> bool:
	return is_instance_valid(_name_dialog) and _name_dialog.visible


func _queue_layout() -> void:
	if is_visible_in_tree():
		_layout.call_deferred()


func _layout() -> void:
	if not is_inside_tree():
		return
	var local_transform := get_global_transform_with_canvas().affine_inverse()
	var safe_bounds := (local_transform * SAFE_AREA.view_bounds(get_viewport())).intersection(Rect2(Vector2.ZERO, size))
	var padded := safe_bounds.grow(-PANEL_SAFE_MARGIN)
	if not padded.has_area():
		return
	_panel.size = Vector2(minf(PANEL_MAX_SIZE.x, padded.size.x), minf(PANEL_MAX_SIZE.y, padded.size.y))
	_panel_home_position = padded.get_center() - _panel.size * 0.5
	_panel_offscreen_position = _panel_home_position + Vector2(_panel.size.x + 24.0, 0.0)
	_panel.position = _panel_offscreen_position if _panel_sliding_out else _panel_home_position


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if not event.is_action_pressed(&"ui_cancel") or event.is_echo():
		return
	if not _interaction_enabled or _launch_pending:
		get_viewport().set_input_as_handled()
		return
	if _is_name_dialog_open():
		if _name_dialog.is_submission_busy():
			get_viewport().set_input_as_handled()
			return
		_close_name_form()
	else:
		back_requested.emit()
	get_viewport().set_input_as_handled()
