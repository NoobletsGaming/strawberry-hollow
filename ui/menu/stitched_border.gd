extends Control
class_name StitchedBorder
## A paint-only child of an existing button. The button keeps input and accessibility.

enum Profile { BOOK_TAB, FABRIC, PATCH, RIBBON, CATEGORY, AUDIO_PATCH, BACK_RIBBON, BACK_PATCH, PLAIN }
enum InputMode { KEYBOARD, POINTER, TOUCH }

const STITCH_THEME: Theme = preload("res://ui/menu/berry_journal_theme.tres")
const BAKED_THREAD: Shader = preload("res://ui/menu/stitched_art.gdshader")
const NAVIGATION := [&"ui_up", &"ui_down", &"ui_left", &"ui_right",
	&"ui_focus_next", &"ui_focus_prev", &"ui_accept"]

var _button: BaseButton
var _profile: Profile
var _source: Texture2D
var _region: Rect2
var _input_mode := InputMode.KEYBOARD
var _curve := Curve2D.new()


static func attach(button: BaseButton, profile: Profile, source: Texture2D = null,
		region: Rect2 = Rect2()) -> StitchedBorder:
	var border := button.get_node_or_null("StitchedBorder") as StitchedBorder
	if border != null:
		return border
	border = StitchedBorder.new()
	border.name = "StitchedBorder"
	border._configure(button, profile, source, region)
	button.add_child(border)
	border.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return border


func _configure(button: BaseButton, profile: Profile, source: Texture2D,
		region: Rect2) -> void:
	_button = button
	_profile = profile
	_source = source
	_region = region
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	theme = STITCH_THEME
	if OS.has_feature("mobile") or OS.get_cmdline_user_args().has("--mobile-menu"):
		_input_mode = InputMode.TOUCH
	if source != null:
		if not _region.has_area():
			_region.size = source.get_size()
		var ink := ShaderMaterial.new()
		ink.shader = BAKED_THREAD
		var dimensions := source.get_size()
		ink.set_shader_parameter("region_uv", Vector4(_region.position.x / dimensions.x,
			_region.position.y / dimensions.y, _region.size.x / dimensions.x,
			_region.size.y / dimensions.y))
		ink.set_shader_parameter("source_size", _region.size)
		ink.set_shader_parameter("profile", int(_profile))
		material = ink


func _ready() -> void:
	resized.connect(_refresh)
	theme_changed.connect(_refresh)
	for state_changed in [_button.focus_entered, _button.focus_exited, _button.mouse_entered,
			_button.mouse_exited, _button.button_down, _button.button_up]:
		state_changed.connect(queue_redraw)
	_refresh()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var next := _input_mode
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		next = InputMode.TOUCH
	elif event is InputEventMouse and event.device != InputEvent.DEVICE_ID_EMULATION:
		next = InputMode.POINTER
	elif (event is InputEventKey or event is InputEventJoypadButton
			or event is InputEventJoypadMotion or event is InputEventAction):
		for action in NAVIGATION:
			if event.is_action_pressed(action):
				next = InputMode.KEYBOARD
				break
	if next != _input_mode:
		_input_mode = next
		queue_redraw()


func is_highlighted() -> bool:
	if _button.disabled:
		return false
	return ((_input_mode == InputMode.KEYBOARD and _button.has_focus())
		or (_input_mode == InputMode.POINTER and _button.is_hovered()))


func _thread_color() -> Color:
	if _button.disabled:
		return get_theme_color(&"disabled", &"Stitch")
	var thread := get_theme_color(&"highlight" if is_highlighted() else &"resting", &"Stitch")
	return thread.darkened(0.15) if _button.get_draw_mode() in [
		BaseButton.DRAW_PRESSED, BaseButton.DRAW_HOVER_PRESSED] else thread


func _refresh() -> void:
	if _source == null:
		_build_curve()
	queue_redraw()


func _draw() -> void:
	if not Rect2(Vector2.ZERO, size).has_area():
		return
	if _source != null:
		var bounds := Rect2(Vector2.ZERO, size)
		if _button is TextureButton and _button.stretch_mode == TextureButton.STRETCH_KEEP_ASPECT_CENTERED:
			var fitted := _region.size * minf(size.x / _region.size.x, size.y / _region.size.y)
			bounds = Rect2((size - fitted) * 0.5, fitted)
		(material as ShaderMaterial).set_shader_parameter("thread", _thread_color())
		draw_texture_rect_region(_source, bounds, _region)
		return
	if _curve.point_count == 0:
		return
	var width := float(get_theme_constant(&"stroke_width", &"Stitch"))
	var thread := _thread_color()
	if _profile == Profile.PLAIN:
		if is_highlighted():
			draw_polyline(_curve.get_baked_points(), thread, width, true)
		return
	var length := _curve.get_baked_length()
	var count := maxi(1, roundi(length / maxi(1, get_theme_constant(&"pitch", &"Stitch"))))
	var pitch := length / count
	var fraction := get_theme_constant(&"dash_percent", &"Stitch") * 0.01
	var shadow := get_theme_color(&"shadow", &"Stitch")
	for index in count:
		var points := PackedVector2Array()
		for step in 4:
			var distance := pitch * (index + 0.5 + (step / 3.0 - 0.5) * fraction)
			points.append(_curve.sample_baked(distance))
		if _profile != Profile.BOOK_TAB:
			draw_polyline(points, shadow, width + 1.2, true)
		draw_polyline(points, thread, width, true)


func _build_curve() -> void:
	_curve.clear_points()
	var book_tab := _profile == Profile.BOOK_TAB
	var inset := float(get_theme_constant(&"book_inset" if book_tab else &"fabric_inset", &"Stitch"))
	if minf(size.x, size.y) <= inset * 2.0:
		return
	var radius := minf(minf(size.x, size.y) * 0.5 - inset,
		get_theme_constant(&"book_radius" if book_tab else &"fabric_radius", &"Stitch"))
	var rect := Rect2(Vector2.ONE * inset, size - Vector2.ONE * inset * 2.0)
	var centers := [rect.position + Vector2.ONE * radius,
		Vector2(rect.end.x - radius, rect.position.y + radius),
		rect.end - Vector2.ONE * radius,
		Vector2(rect.position.x + radius, rect.end.y - radius)]
	if book_tab:
		_curve.add_point(Vector2(inset, size.y))
	for corner in (2 if book_tab else 4):
		for step in 7:
			var angle := PI + corner * PI * 0.5 + step * PI / 12.0
			_curve.add_point(centers[corner] + Vector2.from_angle(angle) * radius)
	if book_tab:
		_curve.add_point(Vector2(size.x - inset, size.y))
	else:
		_curve.add_point(_curve.get_point_position(0))
