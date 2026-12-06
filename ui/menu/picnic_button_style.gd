extends RefCounted
class_name PicnicButtonStyle
## Shared picnic-frame chrome for the existing menu buttons.
## The original BaseButton remains responsible for text, hit testing and activation.

enum FrameSize { SMALL, MEDIUM, LARGE }

const DISABLED_LABEL_COLOR := Color("#595959")

const SMALL_DEFAULT: Texture2D = preload("res://ui/menu/art/buttons/picnic/small_default.png")
const SMALL_HIGHLIGHT: Texture2D = preload("res://ui/menu/art/buttons/picnic/small_highlight.png")
const SMALL_DISABLED: Texture2D = preload("res://ui/menu/art/buttons/picnic/small_disabled.png")
const MEDIUM_DEFAULT: Texture2D = preload("res://ui/menu/art/buttons/picnic/medium_default.png")
const MEDIUM_HIGHLIGHT: Texture2D = preload("res://ui/menu/art/buttons/picnic/medium_highlight.png")
const MEDIUM_DISABLED: Texture2D = preload("res://ui/menu/art/buttons/picnic/medium_disabled.png")
const LARGE_DEFAULT: Texture2D = preload("res://ui/menu/art/buttons/picnic/large_default.png")
const LARGE_HIGHLIGHT: Texture2D = preload("res://ui/menu/art/buttons/picnic/large_highlight.png")
const LARGE_DISABLED: Texture2D = preload("res://ui/menu/art/buttons/picnic/large_disabled.png")

const _ART: Dictionary = {
	FrameSize.SMALL: [SMALL_DEFAULT, SMALL_HIGHLIGHT, SMALL_DISABLED],
	FrameSize.MEDIUM: [MEDIUM_DEFAULT, MEDIUM_HIGHLIGHT, MEDIUM_DISABLED],
	FrameSize.LARGE: [LARGE_DEFAULT, LARGE_HIGHLIGHT, LARGE_DISABLED],
}
const _LOGICAL_SIZES: Dictionary = {
	FrameSize.SMALL: Vector2(160.0, 56.0),
	FrameSize.MEDIUM: Vector2(200.0, 80.0),
	FrameSize.LARGE: Vector2(290.0, 112.0),
}

static var _transparent_styleboxes: Dictionary = {}


static func attach(button: BaseButton, frame_size: FrameSize) -> void:
	if not is_instance_valid(button):
		return
	var artwork: Array = _ART.get(frame_size, _ART[FrameSize.MEDIUM])
	var texture_minimum := Vector2.ZERO
	if button is TextureButton:
		texture_minimum = button.get_combined_minimum_size()
	_apply_transparent_button_styles(button)
	if button is TextureButton:
		_clear_texture_button_states(button as TextureButton)
		button.custom_minimum_size = button.custom_minimum_size.max(texture_minimum)

	var existing := button.get_node_or_null("PicnicVisual")
	var visual: PicnicVisual
	if existing is PicnicVisual:
		visual = existing as PicnicVisual
	else:
		if existing != null:
			button.remove_child(existing)
			existing.queue_free()
		visual = PicnicVisual.new()
		visual.name = "PicnicVisual"
		button.add_child(visual)
	var default_texture := artwork[0] as Texture2D
	var highlight_texture := artwork[1] as Texture2D
	var disabled_texture := artwork[2] as Texture2D
	var logical_size: Vector2 = _LOGICAL_SIZES.get(frame_size, _LOGICAL_SIZES[FrameSize.MEDIUM])
	visual.configure(button, default_texture, highlight_texture, disabled_texture, logical_size)
	visual.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visual.offset_left = 0.0
	visual.offset_top = 0.0
	visual.offset_right = 0.0
	visual.offset_bottom = 0.0


static func is_highlighted(button: BaseButton) -> bool:
	if not is_instance_valid(button):
		return false
	var visual := button.get_node_or_null("PicnicVisual") as PicnicVisual
	return visual != null and visual.is_highlighted()


static func _apply_transparent_button_styles(button: BaseButton) -> void:
	var states: Array[StringName] = [&"focus"]
	if button is Button:
		states = [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled", &"focus"]
	for state: StringName in states:
		var source := button.get_theme_stylebox(state)
		var margins := Vector4(
			source.get_content_margin(SIDE_LEFT) if source != null else 0.0,
			source.get_content_margin(SIDE_TOP) if source != null else 0.0,
			source.get_content_margin(SIDE_RIGHT) if source != null else 0.0,
			source.get_content_margin(SIDE_BOTTOM) if source != null else 0.0)
		if not _transparent_styleboxes.has(margins):
			var empty := StyleBoxEmpty.new()
			empty.set_content_margin(SIDE_LEFT, margins.x)
			empty.set_content_margin(SIDE_TOP, margins.y)
			empty.set_content_margin(SIDE_RIGHT, margins.z)
			empty.set_content_margin(SIDE_BOTTOM, margins.w)
			_transparent_styleboxes[margins] = empty
		var transparent := _transparent_styleboxes[margins] as StyleBox
		button.add_theme_stylebox_override(state, transparent)


static func _clear_texture_button_states(button: TextureButton) -> void:
	button.texture_normal = null
	button.texture_hover = null
	button.texture_pressed = null
	button.texture_disabled = null
	button.texture_focused = null


class PicnicVisual extends Control:
	enum InputMode { KEYBOARD, POINTER, TOUCH }

	const NAVIGATION_ACTIONS: Array[StringName] = [
		&"ui_up", &"ui_down", &"ui_left", &"ui_right",
		&"ui_focus_next", &"ui_focus_prev", &"ui_accept",
	]
	enum BackingState { DEFAULT, HIGHLIGHT, DISABLED }

	const DEFAULT_BACKING_COLOR := Color("#fff0eb")
	const HIGHLIGHT_BACKING_COLOR := Color("#fff4e7")
	const DISABLED_BACKING_COLOR := Color("#e8e8e8")
	const BACKING_INSET := 7.0
	const BACKING_RADIUS := 6.0
	const PRESSED_TINT := Color("#e5cfe0")

	static var _backing_styleboxes: Dictionary = {}

	var _button: BaseButton
	var _default_texture: Texture2D
	var _highlight_texture: Texture2D
	var _disabled_texture: Texture2D
	var _logical_size := Vector2.ZERO
	var _input_mode := InputMode.KEYBOARD
	var _input_mode_initialized := false
	var _last_draw_mode := -1
	var _last_disabled := false


	func configure(button: BaseButton, default_texture: Texture2D, highlight_texture: Texture2D,
			disabled_texture: Texture2D, logical_size: Vector2) -> void:
		if _button != button:
			if _button != null and is_instance_valid(_button):
				_button.focus_entered.disconnect(_refresh)
				_button.focus_exited.disconnect(_refresh)
				_button.mouse_entered.disconnect(_refresh)
				_button.mouse_exited.disconnect(_refresh)
				_button.button_down.disconnect(_refresh)
				_button.button_up.disconnect(_refresh)
				_button.draw.disconnect(_sync_parent_state)
			_button = button
			_button.focus_entered.connect(_refresh)
			_button.focus_exited.connect(_refresh)
			_button.mouse_entered.connect(_refresh)
			_button.mouse_exited.connect(_refresh)
			_button.button_down.connect(_refresh)
			_button.button_up.connect(_refresh)
			_button.draw.connect(_sync_parent_state)
		_default_texture = default_texture
		_highlight_texture = highlight_texture
		_disabled_texture = disabled_texture
		_logical_size = logical_size
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		focus_mode = Control.FOCUS_NONE
		show_behind_parent = true
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		if not _input_mode_initialized:
			if OS.has_feature("mobile") or OS.get_cmdline_user_args().has("--mobile-menu"):
				_input_mode = InputMode.TOUCH
			_input_mode_initialized = true
		_sync_parent_state()
		queue_redraw()


	func _ready() -> void:
		resized.connect(queue_redraw)


	func _input(event: InputEvent) -> void:
		if not is_visible_in_tree():
			return
		var next_mode := _input_mode
		if event is InputEventScreenTouch or event is InputEventScreenDrag:
			next_mode = InputMode.TOUCH
		elif event is InputEventMouse and event.device != InputEvent.DEVICE_ID_EMULATION:
			next_mode = InputMode.POINTER
		elif event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion or event is InputEventAction:
			for action in NAVIGATION_ACTIONS:
				if event.is_action_pressed(action):
					next_mode = InputMode.KEYBOARD
					break
		if next_mode != _input_mode:
			_input_mode = next_mode
			queue_redraw()


	func is_highlighted() -> bool:
		if _button == null or not is_instance_valid(_button) or _button.disabled:
			return false
		return ((_input_mode == InputMode.KEYBOARD and _button.has_focus())
			or (_input_mode == InputMode.POINTER and _button.is_hovered()))


	func _refresh() -> void:
		queue_redraw()


	func _sync_parent_state() -> void:
		if _button == null or not is_instance_valid(_button):
			return
		var next_draw_mode := _button.get_draw_mode()
		var next_disabled := _button.disabled
		if next_draw_mode != _last_draw_mode or next_disabled != _last_disabled:
			_last_draw_mode = next_draw_mode
			_last_disabled = next_disabled
			queue_redraw()


	func _draw() -> void:
		if _button == null or not is_instance_valid(_button) or _default_texture == null:
			return
		if _logical_size.x <= 0.0 or _logical_size.y <= 0.0 or size.x <= 0.0 or size.y <= 0.0:
			return
		var scale_factor := minf(size.x / _logical_size.x, size.y / _logical_size.y)
		var fitted_size := _logical_size * scale_factor
		var frame_rect := Rect2((size - fitted_size) * 0.5, fitted_size)
		var disabled := _button.disabled
		var highlighted := is_highlighted()
		var backing_state := BackingState.DEFAULT
		if disabled:
			backing_state = BackingState.DISABLED
		elif highlighted:
			backing_state = BackingState.HIGHLIGHT
		var inset := BACKING_INSET * scale_factor
		var backing_rect := Rect2(frame_rect.position + Vector2.ONE * inset,
			frame_rect.size - Vector2.ONE * inset * 2.0)
		if backing_rect.size.x > 0.0 and backing_rect.size.y > 0.0:
			draw_style_box(_backing_style(maxi(0, roundi(BACKING_RADIUS * scale_factor)), backing_state), backing_rect)

		var texture := _default_texture
		if disabled:
			texture = _disabled_texture
		elif highlighted:
			texture = _highlight_texture
		var tint := Color.WHITE
		if not disabled and _button.get_draw_mode() in [BaseButton.DRAW_PRESSED, BaseButton.DRAW_HOVER_PRESSED]:
			tint = PRESSED_TINT
		draw_texture_rect(texture, frame_rect, false, tint)


	static func _backing_style(radius: int, state: BackingState) -> StyleBoxFlat:
		var key := Vector2i(radius, state)
		if not _backing_styleboxes.has(key):
			var style := StyleBoxFlat.new()
			match state:
				BackingState.DEFAULT:
					style.bg_color = DEFAULT_BACKING_COLOR
				BackingState.HIGHLIGHT:
					style.bg_color = HIGHLIGHT_BACKING_COLOR
				BackingState.DISABLED:
					style.bg_color = DISABLED_BACKING_COLOR
			style.set_corner_radius_all(radius)
			for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
				style.set_content_margin(side, 0.0)
			_backing_styleboxes[key] = style
		return _backing_styleboxes[key] as StyleBoxFlat
