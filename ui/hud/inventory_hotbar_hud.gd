class_name InventoryHotbarHUD
extends Control

## Safe-area anchored view of the runner-owned hotbar.

var inventory: PlayerInventory
var hotbar: PlayerHotbar
var _buttons: Array[InventorySlotButton] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for slot in PlayerHotbar.SLOT_COUNT:
		var button := InventorySlotButton.new()
		button.name = "HotbarSlot%d" % (slot + 1)
		button.slot_number = slot + 1
		button.pressed.connect(select_slot.bind(slot))
		add_child(button)
		_buttons.append(button)
	layout_slots()
	refresh()


func bind_data(player_inventory: PlayerInventory, player_hotbar: PlayerHotbar) -> void:
	if hotbar != null and hotbar.changed.is_connected(refresh):
		hotbar.changed.disconnect(refresh)
	if hotbar != null and hotbar.selection_changed.is_connected(_on_selection_changed):
		hotbar.selection_changed.disconnect(_on_selection_changed)
	if inventory != null and inventory.changed.is_connected(refresh):
		inventory.changed.disconnect(refresh)
	inventory = player_inventory
	hotbar = player_hotbar
	if hotbar != null:
		hotbar.changed.connect(refresh)
		hotbar.selection_changed.connect(_on_selection_changed)
	if inventory != null:
		inventory.changed.connect(refresh)
	refresh()


func layout_slots(bounds: Rect2 = Rect2()) -> void:
	if _buttons.is_empty():
		return
	if not bounds.has_area():
		bounds = get_viewport_rect()
	var scale_factor := clampf(minf(bounds.size.x / 760.0, bounds.size.y / 420.0), 0.82, 1.0)
	var slot_size := Vector2(58.0, 58.0) * scale_factor
	var gap := 7.0 * scale_factor
	var width := PlayerHotbar.SLOT_COUNT * slot_size.x + (PlayerHotbar.SLOT_COUNT - 1) * gap
	position = Vector2(bounds.get_center().x - width * 0.5, bounds.end.y - slot_size.y - 14.0 * scale_factor)
	size = Vector2(width, slot_size.y)
	for slot in _buttons.size():
		_buttons[slot].position = Vector2(slot * (slot_size.x + gap), 0.0)
		_buttons[slot].size = slot_size


## Return the visible shortcut button under a viewport-space touch point.
## The gaps between buttons stay inert.
func slot_at(point: Vector2) -> int:
	if not is_visible_in_tree():
		return -1
	for slot in _buttons.size():
		var button := _buttons[slot]
		if not button.disabled and button.is_visible_in_tree() and button.get_global_rect().has_point(point):
			return slot
	return -1


func refresh() -> void:
	for slot in _buttons.size():
		var button := _buttons[slot]
		button.display_shortcut(inventory, hotbar, slot)
		button.disabled = hotbar == null or not hotbar.is_usable(slot)
		button.tooltip_text = button.accessibility_name


func select_slot(slot: int) -> void:
	if hotbar != null:
		hotbar.select(slot)


func _on_selection_changed(_slot: int, _item_id: StringName) -> void:
	refresh()
