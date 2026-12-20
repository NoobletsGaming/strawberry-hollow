class_name ArrangeSign
extends Node3D

## A waymark with a paintbrush badge. Standing on its approach pad offers one
## contextual press (`pick_up`), or a tap on the prompt, that asks the level to
## start arranging.

signal activated

const FONT := preload("res://ui/menu/berry_journal_font.tres")

## Where to stand, relative to the sign, in world axes.
@export var pad_offset := Vector3(-0.7, 0.0, 0.0)
@export var pad_radius := 0.75
@export var prompt_text := "Arrange bedroom & garden"

var runner: Node3D
var enabled := true:
	set(value):
		enabled = value
		if not enabled:
			_set_in_range(false)

var _in_range := false
var _prompt: CanvasLayer
var _label: Label
var _hint: HudInputHint
var _panel: PanelContainer
@onready var _body: StaticBody3D = $Body


func _ready() -> void:
	_prompt = CanvasLayer.new()
	_prompt.layer = 10
	_prompt.visible = false
	add_child(_prompt)
	var panel := PanelContainer.new()
	_panel = panel
	var style := StyleBoxFlat.new()
	style.bg_color = Color("f6ecd6")
	style.border_color = Color("7a5334")
	style.set_border_width_all(3)
	style.set_corner_radius_all(14)
	style.content_margin_left = 22.0
	style.content_margin_right = 22.0
	style.content_margin_top = 10.0
	style.content_margin_bottom = 10.0
	panel.add_theme_stylebox_override("panel", style)
	var label := Label.new()
	_label = label
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", 24)
	label.add_theme_color_override("font_color", Color("4a2f22"))
	panel.add_child(label)
	_prompt.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 110)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hint = HudInputHint.new()
	add_child(_hint)
	_hint.mode_changed.connect(_label_prompt)
	_label_prompt()


## The key or button that matches what the player is using.
func _label_prompt() -> void:
	var key := _hint.for_device("E", "West", "Tap")
	_label.text = "%s   %s" % [key, prompt_text]


func is_in_range() -> bool:
	return _in_range


func _physics_process(_delta: float) -> void:
	_set_in_range(enabled and is_instance_valid(runner) and _can_reach())


func _can_reach() -> bool:
	var actor := runner as ParkourController
	var player := runner as ChibiPlayer
	var runner_position := runner.global_position
	if actor != null:
		runner_position = actor.get_read_view().get_world_position()
	elif player != null:
		runner_position = player.get_read_view().get_world_position()
	var offset := runner_position - (global_position + pad_offset)
	if absf(offset.y) > 0.8 or Vector2(offset.x, offset.z).length() > pad_radius:
		return false
	var height := Vector3.UP * 0.6
	var query := PhysicsRayQueryParameters3D.create(runner_position + height, global_position + height, 1)
	query.exclude = [_body.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _set_in_range(value: bool) -> void:
	_in_range = value
	if _panel != null:
		if value:
			_panel.add_to_group(&"touch_prompts")
		elif _panel.is_in_group(&"touch_prompts"):
			_panel.remove_from_group(&"touch_prompts")
	if _prompt != null:
		_prompt.visible = value


## The touch controls leave this spot alone while the prompt is in the group.
func _input(event: InputEvent) -> void:
	var touch := event as InputEventScreenTouch
	if touch == null or not touch.pressed or touch.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if _in_range and _panel.get_global_rect().grow(16.0).has_point(touch.position):
		get_viewport().set_input_as_handled()
		_set_in_range(false)
		activated.emit()


func _unhandled_input(event: InputEvent) -> void:
	if _in_range and event.is_action_pressed(&"pick_up") and not event.is_echo():
		get_viewport().set_input_as_handled()
		_set_in_range(false)
		activated.emit()
