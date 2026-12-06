extends PanelContainer

signal back_requested

const MENU_THEME := preload("res://ui/menu/berry_journal_theme.tres")
const BUTTON_STYLE := preload("res://ui/menu/journal/journal_button_style.gd")
const BERRY := preload("res://features/items/inventory/strawberry.tres")
const PEBBLE := preload("res://features/items/inventory/river_pebble.tres")

var _inventory := PlayerInventory.new()
var _hotbar := PlayerHotbar.new()
var _picked := BERRY.id
var _gear: Array[InventorySlotButton] = []
var _live: Array[InventorySlotButton] = []
var _sample_items: Array[InventorySlotButton] = []
var _columns: BoxContainer
var _compact: CheckButton
var _hint: HudInputHint
var _hint_label: Label


func _ready() -> void:
	theme = MENU_THEME
	theme_type_variation = &"PaperDialog"
	_inventory.try_add(BERRY, 4)
	_inventory.try_add(PEBBLE, 23)
	_hotbar.bind_inventory(_inventory)
	_hotbar.assign(0, BERRY.id)
	_hotbar.assign(1, PEBBLE.id)
	_hotbar.changed.connect(_refresh_slots)
	_hotbar.selection_changed.connect(_on_slot_selected)
	_hint = HudInputHint.new()
	add_child(_hint)
	_hint.mode_changed.connect(_refresh_hint)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override(&"separation", 18)
	add_child(layout)
	var header := HFlowContainer.new()
	header.add_theme_constant_override(&"h_separation", 14)
	layout.add_child(header)
	var title := _label(header, "Gear and gameplay HUD", &"PageTitle")
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	_compact = CheckButton.new()
	_compact.text = "Compact layout"
	for state in [&"font_pressed_color", &"font_hover_pressed_color"]:
		_compact.add_theme_color_override(state, BUTTON_STYLE.INK)
	header.add_child(_compact)
	_compact.toggled.connect(_on_compact_changed)
	var back := _action(header, "Back to gallery")
	back.pressed.connect(back_requested.emit)

	var scroll := ScrollContainer.new()
	scroll.name = "ExamplesScroll"
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	layout.add_child(scroll)
	_columns = BoxContainer.new()
	_columns.size_flags_horizontal = SIZE_EXPAND_FILL
	_columns.add_theme_constant_override(&"separation", 22)
	scroll.add_child(_columns)
	_build_slots(_column())
	_build_feedback(_column())
	resized.connect(_update_columns)
	_update_columns()
	_refresh_slots()
	_refresh_hint()
	back.grab_focus.call_deferred()


func _column() -> VBoxContainer:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = SIZE_EXPAND_FILL
	column.add_theme_constant_override(&"separation", 10)
	_columns.add_child(column)
	return column


func _build_slots(column: VBoxContainer) -> void:
	_label(column, "Gear shortcuts", &"SectionHeading")
	_label(column, "Choose an item, then press a shortcut to assign or clear it.")
	var samples := _row(column)
	for item: ItemDefinition in [BERRY, PEBBLE]:
		var slot := _slot(samples, 0, Vector2(64, 48))
		slot.display_item(item.display_name, item.icon, _inventory.get_quantity(item.id))
		slot.pressed.connect(_pick.bind(item.id))
		_sample_items.append(slot)
	var gear := _row(column)
	for index in PlayerHotbar.SLOT_COUNT:
		var slot := _slot(gear, index + 1, Vector2(98, 48))
		slot.pressed.connect(_assign.bind(index))
		_gear.append(slot)

	_label(column, "Gameplay hotbar", &"SectionHeading")
	var hotbar := _row(column)
	for index in PlayerHotbar.SLOT_COUNT:
		var slot := _slot(hotbar, index + 1, Vector2(58, 58))
		slot.pressed.connect(_activate.bind(index))
		_live.append(slot)
	var disabled := _slot(hotbar, 0, Vector2(58, 58))
	disabled.display_item("Locked", null, 0)
	disabled.text = "Locked"
	disabled.get_node("StackCount").hide()
	disabled.disabled = true
	disabled.focus_mode = FOCUS_NONE

	_label(column, "Input hints", &"SectionHeading")
	_hint_label = _label(column, "")
	_label(column, "Keyboard: Pick up · E")
	_label(column, "Controller: Pick up · South button")
	_label(column, "Touch: Pick up")


func _build_feedback(column: VBoxContainer) -> void:
	_label(column, "Checkpoint and pickup feedback", &"SectionHeading")
	var checkpoint := _card(column)
	_label(checkpoint, "Checkpoint · Creek Lookout")
	var retry := _action(checkpoint, "Retry")
	retry.pressed.connect(_reset_checkpoint)
	var pickup := _card(column)
	_label(pickup, "+1 River Pebble")
	_label(column, "Network and failure", &"SectionHeading")
	var loading := _card(column)
	_label(loading, "Reconnecting to the host")
	var loading_meter := PaperProgress.new()
	loading_meter.loading_palette = true
	loading.add_child(loading_meter)
	loading_meter.report(62, 100)
	var failed := _card(column)
	_label(failed, "Could not reach the host. Check the IP and local network.").add_theme_color_override(
		&"font_color", PaperStatusCard.status_color(true))


func _row(parent: Control) -> HFlowContainer:
	var row := HFlowContainer.new()
	row.add_theme_constant_override(&"h_separation", 8)
	parent.add_child(row)
	return row


func _card(parent: Control) -> VBoxContainer:
	var card := PaperStatusCard.new()
	parent.add_child(card)
	var contents := VBoxContainer.new()
	contents.add_theme_constant_override(&"separation", 8)
	card.add_child(contents)
	return contents


func _label(parent: Control, caption: String, variant: StringName = &"Caption") -> Label:
	var label := Label.new()
	label.text = caption
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.theme_type_variation = variant
	parent.add_child(label)
	return label


func _slot(parent: Control, number: int, minimum: Vector2) -> InventorySlotButton:
	var slot := InventorySlotButton.new()
	slot.slot_number = number
	slot.custom_minimum_size = minimum
	parent.add_child(slot)
	return slot


func _action(parent: Control, caption: String) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size = Vector2(142, 42)
	button.size_flags_horizontal = SIZE_SHRINK_BEGIN
	parent.add_child(button)
	PaperStatusCard.style_action(button, 16)
	return button


func _pick(item: StringName) -> void:
	_picked = item
	_refresh_slots()


func _assign(index: int) -> void:
	if _hotbar.slots[index] == _picked:
		_hotbar.clear(index)
	else:
		_hotbar.assign(index, _picked)


func _activate(index: int) -> void:
	_hotbar.select(index)


func _on_slot_selected(_index: int, _item: StringName) -> void:
	_refresh_slots()


func _refresh_slots() -> void:
	_sample_items[0].set_selected_marker(_picked == BERRY.id)
	_sample_items[1].set_selected_marker(_picked == PEBBLE.id)
	for index in _gear.size():
		_gear[index].display_shortcut(_inventory, _hotbar, index)
		_live[index].display_shortcut(_inventory, _hotbar, index)


func _refresh_hint() -> void:
	_hint_label.text = "Active hint: " + _hint.caption("Pick up", "E", "South button")


func _on_compact_changed(_enabled: bool) -> void:
	_update_columns()


func _update_columns() -> void:
	_columns.vertical = size.x < 780.0 or _compact.button_pressed


func _reset_checkpoint() -> void:
	_hint_label.text = "Checkpoint ready · Creek Lookout"
