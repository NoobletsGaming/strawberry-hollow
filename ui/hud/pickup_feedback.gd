class_name PickupFeedback
extends Control

## Compact pickup cue and post-commit feedback for the gameplay HUD.

const SAFE_AREA_SCRIPT := preload("res://ui/layout/safe_area.gd")
const JOURNAL_FONT: Font = preload("res://ui/menu/berry_journal_font.tres")
const PaperStatusCard := preload("res://ui/hud/paper_status_card.gd")

const ACCEPTED_SECONDS := 1.8
const REJECTED_SECONDS := 2.4

var _input_hint: HudInputHint
var _inventory: PlayerInventory
var _card: PaperStatusCard
var _icon: TextureRect
var _label: Label
var _available := false
var _touch_controls_visible := false
var _enabled := true
var _touch_action_rect := Rect2()
var _item_name := ""
var _item_icon: Texture2D
var _toast_text := ""
var _toast_icon: Texture2D
var _toast_failed := false
var _toast_time := 0.0
var _safe_bounds := Rect2()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_input_hint = HudInputHint.new()
	_input_hint.name = "PickupInputHint"
	add_child(_input_hint)
	_input_hint.mode_changed.connect(_refresh)
	_build_card()
	get_viewport().size_changed.connect(_layout)
	_layout()
	_refresh()


func bind_inventory(inventory: PlayerInventory) -> void:
	if _inventory != null and _inventory.item_accepted.is_connected(_on_item_accepted):
		_inventory.item_accepted.disconnect(_on_item_accepted)
	_inventory = inventory
	if _inventory != null and not _inventory.item_accepted.is_connected(_on_item_accepted):
		_inventory.item_accepted.connect(_on_item_accepted)


func set_pickup_available(available: bool, item_icon: Texture2D, item_name: String) -> void:
	if _available == available and _item_icon == item_icon and _item_name == item_name:
		return
	_available = available
	_item_icon = item_icon
	_item_name = item_name
	_refresh()


func set_touch_controls_visible(visible: bool) -> void:
	if _touch_controls_visible == visible:
		return
	_touch_controls_visible = visible
	_refresh()


func set_enabled(enabled: bool) -> void:
	if _enabled == enabled:
		return
	_enabled = enabled
	_refresh()


func set_touch_action_rect(rect: Rect2) -> void:
	if _touch_action_rect == rect:
		return
	_touch_action_rect = rect
	if is_node_ready():
		_layout()


func set_safe_bounds(bounds: Rect2) -> void:
	_safe_bounds = bounds if bounds.has_area() else Rect2()
	if is_node_ready():
		_layout()


func show_rejected(message: String) -> void:
	_toast_text = message.strip_edges()
	_toast_icon = null
	_toast_failed = true
	_toast_time = REJECTED_SECONDS
	_refresh()


func _process(delta: float) -> void:
	if _toast_time <= 0.0:
		return
	_toast_time = maxf(0.0, _toast_time - maxf(delta, 0.0))
	if _toast_time <= 0.0:
		_toast_text = ""
		_toast_icon = null
		_toast_failed = false
		_refresh()


func _build_card() -> void:
	_card = PaperStatusCard.new()
	_card.name = "PickupFeedbackCard"
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_card)
	var row := HBoxContainer.new()
	row.name = "PickupFeedbackContents"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)
	_card.add_child(row)
	_icon = TextureRect.new()
	_icon.name = "PickupFeedbackIcon"
	_icon.custom_minimum_size = Vector2(34.0, 34.0)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_icon)
	var text_column := HBoxContainer.new()
	text_column.name = "PickupFeedbackTextColumn"
	text_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(text_column)
	_label = Label.new()
	_label.name = "PickupFeedbackText"
	_label.add_theme_font_override("font", JOURNAL_FONT)
	_label.add_theme_font_size_override("font_size", 16)
	_label.add_theme_color_override("font_color", Color("#302b3d"))
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_column.add_child(_label)
	_card.hide()


func _layout() -> void:
	if _card == null:
		return
	var viewport := _safe_bounds if _safe_bounds.has_area() else SAFE_AREA_SCRIPT.view_bounds(get_viewport())
	var scale := clampf(minf(viewport.size.x / 760.0, viewport.size.y / 450.0), 0.78, 1.0)
	var width := minf(340.0 * scale, maxf(220.0, viewport.size.x - 32.0))
	var height := 52.0 * scale
	position = Vector2.ZERO
	size = get_viewport_rect().size
	var card_position := Vector2(viewport.get_center().x - width * 0.5, viewport.end.y - 260.0 * scale)
	var card_rect := Rect2(card_position, Vector2(width, height))
	if _touch_controls_visible and _touch_action_rect.has_area() and card_rect.intersects(_touch_action_rect):
		card_position.y = _touch_action_rect.position.y - height - 8.0 * scale
	_card.position = card_position
	_card.size = Vector2(width, height)
	_icon.custom_minimum_size = Vector2.ONE * 32.0 * scale
	_label.add_theme_font_size_override("font_size", roundi(16.0 * scale))


func _refresh() -> void:
	if _card == null or _label == null:
		return
	if not _enabled:
		_card.hide()
		return
	if _toast_time > 0.0 and not _toast_text.is_empty():
		_show_card(_toast_text, _toast_icon, _toast_failed)
		return
	var mode_is_touch := _input_hint != null and _input_hint.mode == HudInputHint.Mode.TOUCH
	if not _available or (_touch_controls_visible and mode_is_touch):
		_card.hide()
		return
	var prompt := _input_hint.mapped_caption("Pick up", &"pick_up")
	if not _item_name.is_empty():
		prompt += " · " + _item_name
	_show_card(prompt, _item_icon, false)


func _show_card(message: String, icon: Texture2D, failed: bool) -> void:
	_label.text = message
	_label.add_theme_color_override("font_color", PaperStatusCard.status_color(failed) if failed else Color("#302b3d"))
	_icon.texture = icon
	_icon.visible = icon != null
	_card.set_emphasis(false)
	_card.show()
	_layout()


func _on_item_accepted(item_id: StringName, accepted_count: int) -> void:
	if accepted_count <= 0:
		return
	var definition := _inventory.get_definition(item_id) if _inventory != null else null
	var item_name := definition.display_name if definition != null else String(item_id).replace("_", " ").capitalize()
	_toast_text = "+%d %s" % [accepted_count, item_name]
	_toast_icon = definition.icon if definition != null else null
	_toast_failed = false
	_toast_time = ACCEPTED_SECONDS
	_refresh()
