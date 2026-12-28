extends Control

signal character_selected(id: String)
signal dismissed
signal new_character_requested
signal edit_character_requested(id: String)

const Wardrobe := preload("res://features/runner/appearance/runner_appearance.gd")
const Thumbnail := preload("res://ui/menu/character/chibi_thumbnail.gd")
const FONT := preload("res://ui/menu/berry_journal_font.tres")
const EDIT_CRAYON := preload("res://ui/menu/art/atlas/edit-crayon.svg")
const INK := Color("#62304b")
const PAPER := Color("#fff2df")
const CARD_SIZE := Vector2(210, 305)

var _custom_records: Array[Dictionary] = []
var _cards: Array[Button] = []
var _selection_by_id: Dictionary = {}
var _edit_by_id: Dictionary = {}
var _custom_previews: Array[Dictionary] = []
var _card_scroll: ScrollContainer
var _card_strip: HBoxContainer
var _new_chibi_card: Button
var _close: Button
var _error_label: Label
var _story_hint: Label


static func style(fill: Color, border: Color, radius: int, thickness: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_corner_radius_all(radius)
	box.set_border_width_all(thickness)
	return box


func configure(records: Array) -> void:
	_custom_records.clear()
	var presets: Dictionary = Wardrobe.load_catalog().get("presets", {})
	var seen: Dictionary = {}
	for raw_record: Variant in records:
		if not raw_record is Dictionary:
			continue
		var record: Dictionary = (raw_record as Dictionary).duplicate(true)
		var id := str(record.get("id", ""))
		if id.is_empty() or seen.has(id):
			continue
		seen[id] = true
		if presets.has(id):
			continue
		var base := str(record.get("base", "chibi"))
		if not presets.has(base):
			base = "chibi"
		record["id"] = id
		record["name"] = str(record.get("name", id))
		if str(record["name"]).strip_edges().is_empty():
			record["name"] = id
		record["base"] = base
		var raw_styles: Variant = record.get("styles", {})
		record["styles"] = (raw_styles as Dictionary).duplicate(true) if raw_styles is Dictionary else {}
		var raw_colors: Variant = record.get("colors", {})
		record["colors"] = (raw_colors as Dictionary).duplicate(true) if raw_colors is Dictionary else {}
		_custom_records.append(record)


func _ready() -> void:
	z_index = 20
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var scrim := ColorRect.new()
	scrim.color = Color("#291727aa")
	add_child(scrim)
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.gui_input.connect(_on_scrim_input)

	var panel := Panel.new()
	panel.position = Vector2(169, 135)
	panel.size = Vector2(942, 450)
	add_child(panel)
	var paper := style(PAPER, Color("#a25b71"), 26, 3)
	paper.shadow_color = Color("#28132670")
	paper.shadow_size = 13
	paper.shadow_offset = Vector2(0, 6)
	panel.add_theme_stylebox_override("panel", paper)
	# WardrobeFlow and Postcard share the Atlas canvas. A standalone picker
	# or a different destination keeps the ordinary character selection.
	var postcard := get_node_or_null(^"../../Postcard")
	if postcard and postcard.get("story_portraits") == true:
		_label(panel, "Choose a Chibi", Rect2(30, 8, 882, 52), 36)
		_story_hint = _label(panel, "Each Chibi keeps a separate adventure. In Hollow, you play as Chibi.",
			Rect2(30, 59, 882, 36), 25)
		_story_hint.name = "StoryHint"
	else:
		_label(panel, "Choose a Chibi", Rect2(30, 21, 882, 52), 36)

	_error_label = Label.new()
	_error_label.name = "PickerMessage"
	_error_label.position = Vector2(30, 65)
	_error_label.size = Vector2(820, 27)
	_error_label.visible = false
	_error_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_error_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_error_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_error_label.add_theme_font_override("font", FONT)
	_error_label.add_theme_font_size_override("font_size", 17)
	_error_label.add_theme_color_override("font_color", Color("#9c354f"))
	_error_label.accessibility_name = "Character picker message"
	_error_label.accessibility_description = "Character picker message"
	panel.add_child(_error_label)

	_close = Button.new()
	_close.text = "×"
	_close.accessibility_name = "Close character picker"
	_close.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_close.position = Vector2(872, 16)
	_close.size = Vector2(48, 48)
	_close.add_theme_font_size_override("font_size", 30)
	_close.add_theme_color_override("font_color", INK)
	_close.add_theme_color_override("font_hover_color", INK)
	_close.add_theme_stylebox_override("normal", style(Color("#f8dfce"), Color("#deab9d"), 22, 1))
	_close.add_theme_stylebox_override("hover", style(Color("#fff8eb"), Color("#a25b71"), 22, 2))
	_close.add_theme_stylebox_override("focus", style(Color.TRANSPARENT, INK, 22, 3))
	_close.tooltip_text = "Close character picker"
	_close.pressed.connect(dismissed.emit)
	panel.add_child(_close)

	_card_scroll = ScrollContainer.new()
	_card_scroll.name = "CharacterCardsScroll"
	_card_scroll.position = Vector2(30, 100)
	_card_scroll.size = Vector2(882, 334)
	_card_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_card_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_card_scroll.scroll_deadzone = 8
	_card_scroll.follow_focus = false
	_card_scroll.mouse_default_cursor_shape = Control.CURSOR_ARROW
	panel.add_child(_card_scroll)
	_card_strip = HBoxContainer.new()
	_card_strip.name = "CharacterCards"
	_card_strip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_card_strip.alignment = BoxContainer.ALIGNMENT_CENTER
	_card_strip.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_card_strip.add_theme_constant_override("separation", 14)
	_card_scroll.add_child(_card_strip)
	_style_scrollbar(_card_scroll.get_h_scroll_bar())
	_card_scroll.get_h_scroll_bar().value_changed.connect(_on_card_scroll_value_changed)

	var presets: Dictionary = Wardrobe.load_catalog().get("presets", {})
	var identity := get_node_or_null("/root/AdventureIdentity")
	var selected := Wardrobe.selected_preset()
	for id: String in presets:
		# Keep existing adventures available without offering old presets to new players.
		var existing: bool = identity != null and identity.has_method("has_character") and identity.call("has_character", id)
		if id == "chibi" or id == selected or existing:
			_add_preset_card(id, presets[id].get("label", id.capitalize()))
	for record in _custom_records:
		_add_custom_card(record)
	_add_new_chibi_card()
	_link_cards()
	call_deferred("_refresh_visible_custom_previews")


func focus_current() -> void:
	focus_character(Wardrobe.selected_preset())


func focus_character(id: String) -> void:
	if id.is_empty():
		_new_chibi_card.grab_focus()
		return
	var card := _selection_by_id.get(id) as Button
	if card != null:
		card.grab_focus()
	else:
		_close.grab_focus()


func show_error(message: String) -> void:
	_error_label.text = message
	_error_label.accessibility_description = message
	_error_label.visible = not message.strip_edges().is_empty()
	if _story_hint:
		_story_hint.visible = not _error_label.visible


func get_character_select_button(id: String) -> Button:
	return _selection_by_id.get(id) as Button


func get_character_edit_button(id: String) -> Button:
	return _edit_by_id.get(id) as Button


func _add_preset_card(id: String, caption: String) -> void:
	var card := _make_character_card(id, caption, Wardrobe.selected_preset() == id, false)
	var art := _add_card_art(card)
	_card_strip.add_child(card)
	Thumbnail.load_into(art, {}, false)
	_register_card(card, id, false)


func _add_custom_card(record: Dictionary) -> void:
	var id: String = record["id"]
	var caption: String = record["name"]
	var card_root := Control.new()
	card_root.name = "CustomCard_" + _node_token(id)
	card_root.custom_minimum_size = CARD_SIZE
	card_root.size = CARD_SIZE
	card_root.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	card_root.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	card_root.clip_contents = true
	var card := _make_character_card(id, caption, Wardrobe.selected_preset() == id, true)
	card_root.add_child(card)
	var art := _add_card_art(card)
	var edit := _make_edit_button(id, caption)
	card_root.add_child(edit)
	_card_strip.add_child(card_root)
	_register_card(card, id, true, card_root)
	_edit_by_id[id] = edit
	edit.focus_entered.connect(_on_card_choice_focus_entered.bind(card_root))
	_custom_previews.append({"card": card_root, "texture": art, "record": record})


func _make_character_card(id: String, caption: String, selected: bool, is_custom: bool) -> Button:
	var card := Button.new()
	card.name = ("CustomSelect_" if is_custom else "PresetSelect_") + _node_token(id)
	card.set_meta("character_id", id)
	card.accessibility_name = caption
	if _story_hint:
		card.accessibility_description = ("Current adventure. " if selected else "Open this adventure. ") + "You play as Chibi."
	else:
		card.accessibility_description = "Select %s for play." % caption
		if selected:
			card.accessibility_description = "Currently selected. Select %s for play." % caption
	card.custom_minimum_size = CARD_SIZE
	card.size = CARD_SIZE
	card.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	card.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	card.add_theme_stylebox_override("normal", style(Color("#f7e1d5") if selected else Color("#fff9ed"), Color("#a25b71") if selected else Color("#e3b5a6"), 18, 2))
	card.add_theme_stylebox_override("hover", style(Color("#fcebdc"), Color("#a25b71"), 18, 2))
	card.add_theme_stylebox_override("pressed", style(Color("#f4d4ce"), Color("#a25b71"), 18, 2))
	card.add_theme_stylebox_override("focus", style(Color.TRANSPARENT, INK, 18, 3))
	card.add_theme_stylebox_override("disabled", style(Color("#f8e9d9"), Color("#e3b5a6"), 18, 2))
	return card


func _add_card_art(card: Button) -> TextureRect:
	var art := TextureRect.new()
	art.position = Vector2(8, 7)
	art.size = Vector2(194, 245)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	card.add_child(art)
	return art


func _make_edit_button(id: String, caption: String) -> Button:
	var edit := Button.new()
	edit.name = "CustomEdit_" + _node_token(id)
	edit.icon = EDIT_CRAYON
	edit.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	edit.accessibility_name = "Edit %s" % caption
	edit.accessibility_description = "Edit this portrait and keep its adventure." if _story_hint else "Edit this saved Chibi."
	edit.tooltip_text = edit.accessibility_name
	edit.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var name_rect := _custom_name_rect(caption)
	edit.position = Vector2(name_rect.end.x + 3, 250)
	edit.size = Vector2(48, 48)
	edit.z_index = 1
	edit.add_theme_constant_override("icon_max_width", 26)
	edit.add_theme_stylebox_override("normal", style(Color.TRANSPARENT, Color.TRANSPARENT, 14, 0))
	edit.add_theme_stylebox_override("hover", style(Color("#fff8eb"), Color("#a25b71"), 14, 2))
	edit.add_theme_stylebox_override("pressed", style(Color("#f4d4ce"), Color("#a25b71"), 14, 2))
	edit.add_theme_stylebox_override("focus", style(Color.TRANSPARENT, INK, 14, 3))
	edit.pressed.connect(edit_character_requested.emit.bind(id))
	return edit


func _register_card(card: Button, id: String, is_custom: bool, scroll_card: Control = null) -> void:
	var label_rect := _custom_name_rect(card.accessibility_name) if is_custom else Rect2(5, 251, 200, 45)
	var font_size := 20 if is_custom else 25
	var name_label := _label(card, card.accessibility_name, label_rect, font_size)
	if is_custom:
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_label.size = label_rect.size
	name_label.add_theme_color_override("font_color", INK)
	card.pressed.connect(character_selected.emit.bind(id))
	card.focus_entered.connect(_on_card_choice_focus_entered.bind(scroll_card if scroll_card != null else card))
	_cards.append(card)
	_selection_by_id[id] = card


func _custom_name_rect(caption: String) -> Rect2:
	var text_width := ceilf(FONT.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x)
	text_width = clampf(text_width, 24, CARD_SIZE.x - 61)
	return Rect2((CARD_SIZE.x - text_width - 45) * 0.5, 251, text_width, 45)


func _add_new_chibi_card() -> void:
	var card := Button.new()
	card.name = "NewChibi"
	card.set_meta("is_new_chibi", true)
	card.accessibility_name = "New Chibi"
	card.accessibility_description = "Create a portrait for a new adventure." if _story_hint else "Create a new saved Chibi character."
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	card.custom_minimum_size = CARD_SIZE
	card.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	card.add_theme_stylebox_override("normal", style(Color("#f8e9d9"), Color("#e3b5a6"), 18, 2))
	card.add_theme_stylebox_override("hover", style(Color("#fcebdc"), Color("#a25b71"), 18, 2))
	card.add_theme_stylebox_override("pressed", style(Color("#f4d4ce"), Color("#a25b71"), 18, 2))
	card.add_theme_stylebox_override("focus", style(Color.TRANSPARENT, INK, 18, 3))
	card.add_theme_stylebox_override("disabled", style(Color("#f8e9d9"), Color("#e3b5a6"), 18, 2))
	card.pressed.connect(new_character_requested.emit)
	_card_strip.add_child(card)
	card.focus_entered.connect(_on_card_choice_focus_entered.bind(card))
	_new_chibi_card = card
	_label(card, "+", Rect2(0, 65, CARD_SIZE.x, 125), 82, Color("#ae7484"))
	_label(card, "New Chibi", Rect2(5, 251, 200, 45), 25, Color("#946b78"))


func _style_scrollbar(bar: HScrollBar) -> void:
	var trough := style(Color("#f2d8ca"), Color("#d7a497"), 9, 1)
	trough.set_content_margin(SIDE_TOP, 10)
	trough.set_content_margin(SIDE_BOTTOM, 10)
	bar.add_theme_stylebox_override("scroll", trough)
	bar.add_theme_stylebox_override("scroll_focus", trough)
	var grip := StyleBoxTexture.new()
	grip.texture = preload("res://ui/menu/art/atlas/character-scroll-grip.svg")
	grip.set_texture_margin(SIDE_LEFT, 10)
	grip.set_texture_margin(SIDE_RIGHT, 10)
	grip.set_content_margin(SIDE_TOP, 10)
	grip.set_content_margin(SIDE_BOTTOM, 10)
	bar.add_theme_stylebox_override("grabber", grip)
	var hover := grip.duplicate() as StyleBoxTexture
	hover.modulate_color = Color("#ffe1ea")
	bar.add_theme_stylebox_override("grabber_highlight", hover)
	var pressed := grip.duplicate() as StyleBoxTexture
	pressed.modulate_color = Color("#e8bcca")
	bar.add_theme_stylebox_override("grabber_pressed", pressed)


func _link_cards() -> void:
	var focus_order: Array[Control] = []
	for card in _cards:
		focus_order.append(card)
		var id: String = card.get_meta("character_id", "")
		if _edit_by_id.has(id):
			focus_order.append(_edit_by_id[id])
	focus_order.append(_new_chibi_card)
	focus_order.append(_close)
	for index in focus_order.size():
		var control := focus_order[index]
		var previous := focus_order[posmod(index - 1, focus_order.size())]
		var next := focus_order[(index + 1) % focus_order.size()]
		control.focus_previous = control.get_path_to(previous)
		control.focus_next = control.get_path_to(next)
		control.focus_neighbor_left = control.get_path_to(previous)
		control.focus_neighbor_right = control.get_path_to(next)
		control.focus_neighbor_top = control.get_path_to(_close)
		control.focus_neighbor_bottom = control.get_path_to(focus_order[0] if control == _close else control)


func _on_card_choice_focus_entered(card: Control) -> void:
	call_deferred("_reveal_focused_card", card)
	call_deferred("_refresh_visible_custom_previews")


func _reveal_focused_card(card: Control) -> void:
	if not is_instance_valid(card) or not is_instance_valid(_card_scroll):
		return
	var current_left := float(_card_scroll.scroll_horizontal)
	var card_left := card.position.x
	var card_right := card_left + card.size.x
	var visible_right := current_left + _card_scroll.size.x
	if card_left < current_left:
		_card_scroll.scroll_horizontal = int(card_left)
	elif card_right > visible_right:
		_card_scroll.scroll_horizontal = int(card_right - _card_scroll.size.x)
	call_deferred("_refresh_visible_custom_previews")


func _on_card_scroll_value_changed(_value: float) -> void:
	_refresh_visible_custom_previews()


func _refresh_visible_custom_previews() -> void:
	if not is_instance_valid(_card_scroll):
		return
	var left := float(_card_scroll.scroll_horizontal)
	var right := left + _card_scroll.size.x
	for entry in _custom_previews:
		var card: Control = entry["card"]
		if card.position.x + CARD_SIZE.x <= left or card.position.x >= right:
			continue
		Thumbnail.load_into(entry["texture"], entry["record"], false)


func _node_token(value: String) -> String:
	var token := ""
	for character in value.to_lower():
		if (character >= "a" and character <= "z") or (character >= "0" and character <= "9") or character == "_":
			token += character
		else:
			token += "_"
	return token if not token.is_empty() else "unnamed"


func _label(parent: Control, caption: String, rect: Rect2, font_size: int, color := INK) -> Label:
	var label := Label.new()
	label.text = caption
	label.position = rect.position
	label.size = rect.size
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


func _on_scrim_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed and not event.canceled:
		dismissed.emit()
