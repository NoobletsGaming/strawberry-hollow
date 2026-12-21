extends Button
class_name InventorySlotButton
## Shared presentation for inventory stacks and numbered shortcuts.

const STYLE := preload("res://ui/menu/journal/journal_button_style.gd")
const UNAVAILABLE_SHADER := preload("res://ui/hud/unavailable_item.gdshader")
static var _unavailable_material: ShaderMaterial
var slot_number := 0
var selected := false
var assignment_target := false
var _item_icon: TextureRect
var _count: Label
var _number: Label
var _target_outline: Panel


func _ready() -> void:
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	add_theme_font_size_override(&"font_size", 11)
	_item_icon = TextureRect.new()
	_item_icon.name = "ItemIcon"
	_item_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_item_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_item_icon.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_item_icon)
	_item_icon.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_item_icon.offset_left = 5.0
	_item_icon.offset_right = -5.0
	_item_icon.offset_top = 5.0
	_item_icon.offset_bottom = -17.0

	_count = _make_label("Quantity" if slot_number > 0 else "StackCount", 11)
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_count.set_anchors_and_offsets_preset(PRESET_BOTTOM_RIGHT)
	_count.offset_left = -47.0
	_count.offset_right = -4.0
	_count.offset_top = -16.0
	_count.offset_bottom = -1.0
	_count.add_theme_color_override(&"font_outline_color", Color("#fff4e6"))
	_count.add_theme_constant_override(&"outline_size", 2)
	if slot_number > 0:
		_number = _make_label("SlotNumber", 11)
		_number.text = str(slot_number)
		_number.position = Vector2(6, 2)
	STYLE.apply(self, STYLE.Role.SLOT)
	if slot_number > 0:
		_target_outline = Panel.new()
		_target_outline.name = "AssignmentTargetOutline"
		_target_outline.mouse_filter = MOUSE_FILTER_IGNORE
		_target_outline.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		_target_outline.add_theme_stylebox_override("panel", _target_style())
		_target_outline.visible = assignment_target
		add_child(_target_outline)
	display_item("", null, 0)


func display_item(title: String, texture: Texture2D, count: int) -> void:
	_item_icon.texture = texture
	_count.text = "×%d" % count if not title.is_empty() else ""
	if texture != null:
		text = ""
	elif not title.is_empty():
		text = title.left(6)
	else:
		text = "Empty" if slot_number > 0 else ""
	var label := "Empty" if title.is_empty() else "%s, quantity %d" % [title, count]
	accessibility_name = "Shortcut %d, %s" % [slot_number, label] if slot_number > 0 else label


func set_selected_marker(value: bool) -> void:
	if selected != value:
		selected = value
		STYLE.apply(self, STYLE.Role.SLOT, selected)
	_sync_accessibility_description()


func set_assignment_target_marker(value: bool) -> void:
	assignment_target = value
	if _target_outline != null:
		_target_outline.visible = assignment_target
	_sync_accessibility_description()


func display_shortcut(inventory: PlayerInventory, hotbar: PlayerHotbar, index: int) -> void:
	var item_id: StringName = hotbar.slots[index] if hotbar != null and index >= 0 and index < hotbar.slots.size() else &""
	var definition: ItemDefinition = inventory.get_definition(item_id) if inventory != null and item_id != &"" else null
	var title := definition.display_name if definition != null else String(item_id)
	var count := inventory.get_quantity(item_id) if inventory != null and item_id != &"" else 0
	display_item(title, definition.icon if definition != null else null, count)
	if _item_icon != null:
		if not item_id.is_empty() and count == 0:
			if _unavailable_material == null:
				_unavailable_material = ShaderMaterial.new()
				_unavailable_material.shader = UNAVAILABLE_SHADER
			_item_icon.material = _unavailable_material
		else:
			_item_icon.material = null
	set_selected_marker(hotbar != null and hotbar.selected_slot == index)
	if not item_id.is_empty() and count == 0:
		accessibility_description = "Unavailable, no items remaining"
	if slot_number == 0:
		set_assignment_target_marker(false)


func _make_label(node_name: String, font_size: int) -> Label:
	var label := Label.new()
	label.name = node_name
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.add_theme_font_override(&"font", STYLE.FONT)
	label.add_theme_color_override(&"font_color", STYLE.INK)
	label.add_theme_font_size_override(&"font_size", font_size)
	add_child(label)
	return label


func _sync_accessibility_description() -> void:
	var states := PackedStringArray()
	if selected:
		states.append("Selected item stack" if slot_number == 0 else "Active shortcut")
	if assignment_target:
		states.append("Assignment target")
	accessibility_description = ", ".join(states)


func _target_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0)
	style.border_color = Color("#d28b40")
	style.set_border_width_all(3)
	style.set_corner_radius_all(10)
	return style
