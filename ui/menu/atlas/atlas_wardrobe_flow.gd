extends Control

## Owns the Atlas-only picker/editor sequence and its accepted wardrobe changes.

signal dismissed
signal character_changed

const CharacterPicker := preload("res://ui/menu/atlas/atlas_character_picker.gd")
const CharacterEditor := preload("res://ui/menu/character/chibi_editor.gd")
const Wardrobe := preload("res://features/runner/appearance/runner_appearance.gd")
const SettingsStore := preload("res://settings/game_settings.gd")

var _settings: SettingsStore
var _character_picker: CharacterPicker
var _character_editor: CharacterEditor
var _is_open := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func begin(settings: SettingsStore) -> void:
	if _is_open:
		return
	_settings = settings
	_is_open = true
	_show_character_picker(Wardrobe.selected_preset())


func _show_character_picker(focus_id: String) -> void:
	var picker = CharacterPicker.new()
	picker.name = "CharacterPicker"
	picker.configure(_settings.get_custom_chibis())
	picker.character_selected.connect(_choose_character)
	picker.dismissed.connect(_dismiss)
	picker.new_character_requested.connect(_open_character_editor.bind(""))
	picker.edit_character_requested.connect(_open_character_editor)
	add_child(picker)
	_character_picker = picker
	picker.focus_character(focus_id)


func _choose_character(id: String) -> void:
	if not _settings.select_chibi(id):
		_character_picker.show_error("Could not select this Chibi. Try again.")
		return
	var identity := get_node_or_null(^"/root/AdventureIdentity")
	if identity != null and not identity.select_character(id):
		_character_picker.show_error("Could not open this adventure. Try again.")
		return
	Wardrobe.session_preset = id
	character_changed.emit()
	_dismiss()


func _open_character_editor(id: String) -> void:
	var record := Wardrobe.saved_character(id)
	if not id.is_empty() and record.is_empty():
		return
	_dispose_modal(_character_picker)
	_character_picker = null
	var editor = CharacterEditor.new()
	editor.name = "ChibiEditor"
	editor.configure(record)
	editor.applied.connect(_apply_character_draft)
	editor.cancelled.connect(_return_to_character_picker.bind(id))
	add_child(editor)
	_character_editor = editor
	editor.focus_initial()


func _apply_character_draft(draft: Dictionary) -> void:
	var saved: Dictionary = _settings.save_custom_chibi(draft, true)
	if saved.is_empty():
		_character_editor.show_error("Could not save this Chibi. Try again.")
		return
	var id := str(saved["id"])
	var identity := get_node_or_null(^"/root/AdventureIdentity")
	if identity != null and not identity.select_character(id):
		_character_editor.show_error("Could not open this adventure. Try again.")
		return
	Wardrobe.session_preset = id
	character_changed.emit()
	_return_to_character_picker(id)


func _return_to_character_picker(focus_id: String) -> void:
	if not is_instance_valid(_character_editor):
		return
	_dispose_modal(_character_editor)
	_character_editor = null
	_show_character_picker(focus_id)


func _dispose_modal(modal: Control) -> void:
	if not is_instance_valid(modal):
		return
	modal.hide()
	remove_child(modal)
	modal.queue_free()


func _dismiss() -> void:
	if not _is_open:
		return
	_is_open = false
	dismissed.emit()


func _input(event: InputEvent) -> void:
	if not _is_open or not is_instance_valid(_character_picker):
		return
	if event.is_action_pressed(&"ui_cancel") and not event.is_echo():
		get_viewport().set_input_as_handled()
		_dismiss()
