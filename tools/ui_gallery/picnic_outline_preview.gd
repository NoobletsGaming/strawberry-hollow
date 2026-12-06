extends Control

## Isolated review sheet for the picnic button frame artwork.
##
## Run with --picnic-preview-capture=<absolute.png> to save one rendered frame
## and exit. Add --picnic-preview-paper for the warm paper backdrop, or
## --picnic-preview-live to make the right column react to hover and focus.

const DARK_BACKDROP := Color("#27232D")
const PAPER_BACKDROP := Color("#DCCFC2")
const DARK_BACKING := Color("#FFF2E2")
const PAPER_BACKING := Color("#FFF4E7")

const DESIGN_SIZE := Vector2(1280.0, 720.0)
const FRAME_SIZES: Array[Vector2] = [Vector2(160.0, 56.0), Vector2(200.0, 80.0), Vector2(290.0, 112.0)]
const FRAME_NAMES: Array[String] = ["small", "medium", "large"]
const COLUMN_FRACTIONS: Array[float] = [0.335, 0.665]
const ROW_FRACTIONS: Array[float] = [0.195, 0.5, 0.805]
const BACKING_INSET := 7.0
const BACKING_RADIUS := 6

var _default_frames: Array[Texture2D] = []
var _highlight_frames: Array[Texture2D] = []
var _interactive_buttons: Array[Button] = []
var _hovering: Array[bool] = [false, false, false]
var _live_mode := false
var _paper_mode := false
var _capture_path := ""
var _center_backing: StyleBoxFlat


func _ready() -> void:
	_read_arguments()
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if not _capture_path.is_empty() and not _capture_path.is_absolute_path():
		push_error("Picnic preview capture path must be absolute: %s" % _capture_path)
		get_tree().quit(1)
		return
	_center_backing = _make_center_backing()
	_center_backing.bg_color = PAPER_BACKING if _paper_mode else DARK_BACKING
	_update_backing_scale()
	if not _load_frames():
		get_tree().quit(1)
		return
	if _live_mode:
		_build_live_targets()
	queue_redraw()
	if not _capture_path.is_empty():
		_capture_and_exit.call_deferred()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_update_backing_scale()
		_layout_live_targets()
		queue_redraw()


func _draw() -> void:
	var viewport_size := get_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return
	var scale_factor := _design_scale(viewport_size)
	var backdrop := PAPER_BACKDROP if _paper_mode else DARK_BACKDROP
	draw_rect(Rect2(Vector2.ZERO, viewport_size), backdrop)
	if _default_frames.size() != FRAME_SIZES.size() or _highlight_frames.size() != FRAME_SIZES.size():
		return
	for row in range(FRAME_SIZES.size()):
		for column in range(2):
			var frame_rect := _frame_rect(row, column, viewport_size, scale_factor)
			var backing_rect := Rect2(
				frame_rect.position + Vector2.ONE * BACKING_INSET * scale_factor,
				frame_rect.size - Vector2.ONE * BACKING_INSET * 2.0 * scale_factor)
			draw_style_box(_center_backing, backing_rect)
			var texture := _default_frames[row]
			if column == 1 and _is_highlighted(row):
				texture = _highlight_frames[row]
			draw_texture_rect(texture, frame_rect, false)


func _read_arguments() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument == "--picnic-preview-paper":
			_paper_mode = true
		elif argument == "--picnic-preview-live":
			_live_mode = true
		elif argument.begins_with("--picnic-preview-capture="):
			_capture_path = argument.trim_prefix("--picnic-preview-capture=")


func _make_center_backing() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = DARK_BACKING
	style.corner_radius_top_left = BACKING_RADIUS
	style.corner_radius_top_right = BACKING_RADIUS
	style.corner_radius_bottom_left = BACKING_RADIUS
	style.corner_radius_bottom_right = BACKING_RADIUS
	return style


func _update_backing_scale() -> void:
	if _center_backing == null:
		return
	var radius := roundi(BACKING_RADIUS * _design_scale(get_rect().size))
	_center_backing.corner_radius_top_left = radius
	_center_backing.corner_radius_top_right = radius
	_center_backing.corner_radius_bottom_left = radius
	_center_backing.corner_radius_bottom_right = radius


func _load_frames() -> bool:
	for frame_name in FRAME_NAMES:
		var default_texture := _load_frame("%s_default.png" % frame_name)
		var highlight_texture := _load_frame("%s_highlight.png" % frame_name)
		if default_texture == null or highlight_texture == null:
			return false
		_default_frames.append(default_texture)
		_highlight_frames.append(highlight_texture)
	return true


func _load_frame(filename: String) -> Texture2D:
	var image := Image.new()
	var path := "res://tools/ui_gallery/picnic_outlines/%s" % filename
	var error := image.load(path)
	if error != OK or image.is_empty():
		push_error("Could not load picnic preview artwork: %s (error %d)" % [path, error])
		return null
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


func _design_scale(viewport_size: Vector2) -> float:
	return minf(viewport_size.x / DESIGN_SIZE.x, viewport_size.y / DESIGN_SIZE.y)


func _frame_rect(row: int, column: int, viewport_size: Vector2,
		scale_factor: float) -> Rect2:
	var size := FRAME_SIZES[row] * scale_factor
	var center := Vector2(
		viewport_size.x * COLUMN_FRACTIONS[column],
		viewport_size.y * ROW_FRACTIONS[row])
	return Rect2(center - size * 0.5, size)


func _build_live_targets() -> void:
	var empty_style := StyleBoxEmpty.new()
	for row in range(FRAME_SIZES.size()):
		var target := Button.new()
		target.name = "LiveTarget_%s" % FRAME_NAMES[row]
		target.text = ""
		target.flat = true
		target.focus_mode = Control.FOCUS_ALL
		target.mouse_filter = Control.MOUSE_FILTER_STOP
		for style_name in [&"normal", &"hover", &"pressed", &"focus", &"disabled"]:
			target.add_theme_stylebox_override(style_name, empty_style)
		target.mouse_entered.connect(_set_hover.bind(row, true))
		target.mouse_exited.connect(_set_hover.bind(row, false))
		target.focus_entered.connect(_refresh_live_state)
		target.focus_exited.connect(_refresh_live_state)
		add_child(target)
		_interactive_buttons.append(target)
	for row in range(_interactive_buttons.size()):
		var previous := posmod(row - 1, _interactive_buttons.size())
		var next := posmod(row + 1, _interactive_buttons.size())
		_interactive_buttons[row].focus_neighbor_top = _interactive_buttons[row].get_path_to(_interactive_buttons[previous])
		_interactive_buttons[row].focus_neighbor_bottom = _interactive_buttons[row].get_path_to(_interactive_buttons[next])
	_layout_live_targets()
	if not _interactive_buttons.is_empty():
		_interactive_buttons[0].grab_focus.call_deferred()


func _layout_live_targets() -> void:
	if _interactive_buttons.is_empty():
		return
	var viewport_size := get_rect().size
	var scale_factor := _design_scale(viewport_size)
	for row in range(_interactive_buttons.size()):
		var rect := _frame_rect(row, 1, viewport_size, scale_factor)
		_interactive_buttons[row].position = rect.position
		_interactive_buttons[row].size = rect.size


func _set_hover(row: int, is_hovering: bool) -> void:
	_hovering[row] = is_hovering
	queue_redraw()


func _refresh_live_state() -> void:
	queue_redraw()


func _is_highlighted(row: int) -> bool:
	if not _live_mode:
		return true
	var focused := row < _interactive_buttons.size() and _interactive_buttons[row].has_focus()
	return _hovering[row] or focused


func _capture_and_exit() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("Picnic preview captures require a rendered display driver.")
		get_tree().quit(1)
		return
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	if image == null or image.is_empty():
		push_error("Picnic preview viewport did not return a rendered image.")
		get_tree().quit(1)
		return
	var directory_error := DirAccess.make_dir_recursive_absolute(_capture_path.get_base_dir())
	if directory_error != OK:
		push_error("Could not create picnic preview capture directory: %s" % _capture_path.get_base_dir())
		get_tree().quit(1)
		return
	var save_error := image.save_png(_capture_path)
	if save_error != OK:
		push_error("Could not save picnic preview capture: %s (error %d)" % [_capture_path, save_error])
		get_tree().quit(1)
		return
	print("PICNIC PREVIEW CAPTURE: %s (%d × %d)" % [_capture_path, image.get_width(), image.get_height()])
	get_tree().quit()
