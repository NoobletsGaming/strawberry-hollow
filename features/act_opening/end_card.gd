extends CanvasLayer
## A separate, replaceable page after the story has faded to black.

signal atlas_requested

@export var title_text := "Our story is still growing."
@export var note_text := "Act I  •  In development"
@export var icon: Texture2D = preload("res://features/act_opening/end_card_icon.svg")
@export var support_url := ""

const CLOUDS := preload("res://ui/menu/atlas/atlas_cloud_transition.gdshader")

var armed := false
var _held: Dictionary = {}
var _fresh_touches: Dictionary = {}
var _quiet_frames := 0
var _activated := false
var _root: Control
var _icon: TextureRect
var _title: Label
var _note: Label
var _atlas: Button
var _support: Button
var _cloud_material: ShaderMaterial
var _drift := 0.0

func _ready() -> void:
	layer = 80
	_root = Control.new()
	_root.name = "EndCard"
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	var clouds := ColorRect.new()
	clouds.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	clouds.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cloud_material = ShaderMaterial.new()
	_cloud_material.shader = CLOUDS
	_cloud_material.set_shader_parameter("cover_amount", 1.0)
	_cloud_material.set_shader_parameter("lilac_shadow", Vector3(0.37, 0.27, 0.53))
	_cloud_material.set_shader_parameter("blush_shadow", Vector3(0.64, 0.43, 0.68))
	_cloud_material.set_shader_parameter("warm_cream", Vector3(0.87, 0.73, 0.90))
	_cloud_material.set_shader_parameter("halo_shadow", Vector3(0.50, 0.36, 0.65))
	_cloud_material.set_shader_parameter("halo_light", Vector3(0.77, 0.58, 0.82))
	clouds.material = _cloud_material
	_root.add_child(clouds)
	clouds.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	_root.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := VBoxContainer.new()
	panel.add_theme_constant_override("separation", 15)
	center.add_child(panel)
	_icon = TextureRect.new()
	_icon.texture = icon
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.custom_minimum_size = Vector2(100, 100)
	_icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	panel.add_child(_icon)
	_title = Label.new()
	_title.text = title_text
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 32)
	_title.add_theme_color_override("font_color", Color("fff1da"))
	_title.add_theme_color_override("font_shadow_color", Color("493455"))
	_title.add_theme_constant_override("shadow_offset_y", 2)
	panel.add_child(_title)
	_note = Label.new()
	_note.text = note_text
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note.add_theme_font_size_override("font_size", 17)
	_note.add_theme_color_override("font_color", Color("f4dfed"))
	panel.add_child(_note)
	_atlas = Button.new()
	_atlas.text = "Return to Atlas"
	_atlas.custom_minimum_size = Vector2(180, 48)
	_atlas.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_atlas.focus_mode = Control.FOCUS_NONE
	_atlas.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	_atlas.pressed.connect(_on_atlas)
	panel.add_child(_atlas)
	_support = Button.new()
	_support.text = "Support the project"
	_support.focus_mode = Control.FOCUS_NONE
	_support.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	_support.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_support.pressed.connect(_on_support)
	panel.add_child(_support)
	hide_card()

func show_card() -> void:
	armed = false
	_activated = false
	_quiet_frames = 0
	_fresh_touches.clear()
	_drift = 0.0
	_icon.texture = icon
	_title.text = title_text
	_note.text = note_text
	support_visibility()
	_root.show()

func support_visibility() -> void:
	_support.visible = support_url.begins_with("https://")

func hide_card() -> void:
	armed = false
	if is_instance_valid(_root):
		_root.hide()

func _process(delta: float) -> void:
	if not is_instance_valid(_root) or not _root.visible:
		return
	_drift += delta
	_cloud_material.set_shader_parameter("drift_time", _drift)
	if not armed:
		if _held.is_empty() and not Input.is_anything_pressed():
			_quiet_frames += 1
			# Allow buffered input to reach _input before accepting a press.
			if _quiet_frames >= 3:
				armed = true
		else:
			_quiet_frames = 0

func _input(event: InputEvent) -> void:
	var key := _input_key(event)
	if not key.is_empty():
		var pressed := false
		if event is InputEventKey:
			pressed = event.pressed
		elif event is InputEventMouseButton:
			pressed = event.pressed
		elif event is InputEventJoypadButton:
			pressed = event.pressed
		elif event is InputEventScreenTouch:
			pressed = event.pressed and not event.canceled
		elif event is InputEventAction:
			pressed = event.pressed
		elif event is InputEventJoypadMotion:
			pressed = absf(event.axis_value) > 0.35
		if pressed:
			_held[key] = true
		else:
			_held.erase(key)
		_quiet_frames = 0
	if not is_instance_valid(_root) or not _root.visible:
		return
	if not armed:
		get_viewport().set_input_as_handled()
		return
	# Raw touch events need not be emulated as mouse events. Mark the event
	# handled before a callback can remove the scene from the tree.
	if event is InputEventScreenTouch:
		get_viewport().set_input_as_handled()
		if event.pressed and not event.canceled:
			if _atlas.get_global_rect().has_point(event.position):
				_fresh_touches[event.index] = true
			elif _support.visible and _support.get_global_rect().has_point(event.position):
				_fresh_touches[event.index] = false
		else:
			var had_press := _fresh_touches.has(event.index)
			var atlas_touch := bool(_fresh_touches.get(event.index, false))
			_fresh_touches.erase(event.index)
			if had_press and not event.canceled:
				if atlas_touch and _atlas.get_global_rect().has_point(event.position):
					_on_atlas()
				elif not atlas_touch and _support.get_global_rect().has_point(event.position):
					_on_support()
	elif event is InputEventKey or event is InputEventJoypadButton or event is InputEventAction:
		if event.is_action_pressed("ui_accept") and not event.is_echo():
			get_viewport().set_input_as_handled()
			_on_atlas()

func _input_key(event: InputEvent) -> String:
	if event is InputEventKey:
		return "key:%s" % (event.physical_keycode if event.physical_keycode != 0 else event.keycode)
	if event is InputEventMouseButton:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN,
				MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]:
			return ""
		return "mouse:%s" % event.button_index
	if event is InputEventJoypadButton:
		return "joy:%s:%s" % [event.device, event.button_index]
	if event is InputEventJoypadMotion:
		return "axis:%s:%s" % [event.device, event.axis]
	if event is InputEventScreenTouch:
		return "touch:%s" % event.index
	if event is InputEventAction:
		return "action:%s" % event.action
	return ""

func _on_atlas() -> void:
	if armed and not _activated:
		_activated = true
		atlas_requested.emit()

func _on_support() -> void:
	if armed and support_url.begins_with("https://"):
		OS.shell_open(support_url)
