class_name AtlasCloudTransition
extends CanvasLayer

const COVER_DURATION := 0.78
const REVEAL_DURATION := 0.74
const CARD_ART: Texture2D = preload("res://ui/menu/art/atlas/loading/fabric_card.png")
const STRAWBERRY_ART: Texture2D = preload("res://ui/menu/art/atlas/loading/strawberry_marker.png")
const PLUM := Color("60233c")
const RIBBON_CURVE_HEIGHT := 0.26
const RIBBON_SEGMENTS := 64
const DUST_LIFETIME := 0.52
const SWEEP_RATE := 2.8
const MENU_FONT: Font = preload("res://ui/menu/berry_journal_font.tres")
const CLOUD_FIELD_SHADER: Shader = preload("res://ui/menu/atlas/atlas_cloud_transition.gdshader")
const RIBBON_SHADER: Shader = preload("res://ui/menu/atlas/atlas_loading_ribbon.gdshader")


class TransitionCanvas extends Control:
	var transition: Object

	func _draw() -> void:
		if is_instance_valid(transition):
			transition.call("_draw_progress_card", self)


var _cloud_field: ColorRect
var _cloud_material: ShaderMaterial
var _card_art: TextureRect
var _ribbon_surface: ColorRect
var _ribbon_material: ShaderMaterial
var _ribbon: Rect2
var _card_opacity := 0.0
var _loading_card_enabled := true
var _canvas: Control
var _destination_name := ""
var _progress := 0.0
var _display_progress := 0.0
var _dust: Array[Vector2] = []
var _cover_amount := 0.0:
	set(value):
		_cover_amount = clampf(value, 0.0, 1.0)
		_set_cloud_parameters()
		_redraw()
var _is_covered := false
var _is_revealing := false
var _drift_time := 0.0
var _cover_tween: Tween
var _reveal_tween: Tween


func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	_cloud_field = ColorRect.new()
	_cloud_field.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cloud_field.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cloud_material = ShaderMaterial.new()
	_cloud_material.shader = CLOUD_FIELD_SHADER
	_cloud_field.material = _cloud_material
	add_child(_cloud_field)
	_set_cloud_parameters()
	_card_art = TextureRect.new()
	_card_art.texture = CARD_ART
	_card_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_card_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_card_art)
	_ribbon_material = ShaderMaterial.new()
	_ribbon_material.shader = RIBBON_SHADER
	_ribbon_material.set_shader_parameter("fabric", CARD_ART)
	_ribbon_material.set_shader_parameter("curve_height", RIBBON_CURVE_HEIGHT)
	_ribbon_surface = ColorRect.new()
	_ribbon_surface.material = _ribbon_material
	_ribbon_surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ribbon_surface)
	_canvas = TransitionCanvas.new()
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(_canvas as TransitionCanvas).transition = self
	add_child(_canvas)
	_canvas.resized.connect(_layout_loading_card)
	_layout_loading_card()


## Begins closing the cloud banks immediately. Call after adding this layer to the root.
func cover(destination_name: String) -> void:
	_destination_name = destination_name.strip_edges()
	_progress = 0.0
	_display_progress = 0.0
	_dust.clear()
	_is_covered = false
	_is_revealing = false
	if is_instance_valid(_cover_tween) and _cover_tween.is_running():
		_cover_tween.kill()
	if is_instance_valid(_reveal_tween) and _reveal_tween.is_running():
		_reveal_tween.kill()
	_cover_amount = 0.0
	_cover_tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_cover_tween.tween_property(self, "_cover_amount", 1.0, COVER_DURATION)
	_cover_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_cover_tween.finished.connect(_on_cover_finished, CONNECT_ONE_SHOT)


## Supplies actual threaded loading progress. Presentation eases toward this value.
func set_progress(value: float) -> void:
	_progress = maxf(_progress, clampf(value, 0.0, 1.0))
	_redraw()


## Keeps the existing cloud field while removing the loading card for choice overlays.
func set_loading_card_enabled(enabled: bool) -> void:
	_loading_card_enabled = enabled
	_redraw()


## True once the incoming cloud fronts overlap and fully cover the frame.
func is_covered() -> bool:
	return _is_covered


func is_progress_complete() -> bool:
	return _display_progress >= 1.0


## Parts the clouds and resolves after the final transparent frame is drawn.
func reveal() -> void:
	_is_revealing = true
	_is_covered = false
	if is_instance_valid(_cover_tween) and _cover_tween.is_running():
		_cover_tween.kill()
	if is_instance_valid(_reveal_tween) and _reveal_tween.is_running():
		_reveal_tween.kill()
	_reveal_tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_reveal_tween.tween_property(self, "_cover_amount", 0.0, REVEAL_DURATION)
	_reveal_tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	await _reveal_tween.finished
	_cover_amount = 0.0
	_progress = 0.0
	_display_progress = 0.0
	_dust.clear()
	_is_revealing = false
	_redraw()


func _process(delta: float) -> void:
	if _cover_amount > 0.0:
		_drift_time += delta
		_update_loading_trail(delta)
		_set_cloud_parameters()
		_redraw()


func _on_cover_finished() -> void:
	if not _is_revealing:
		_cover_amount = 1.0
		_is_covered = true
		_redraw()


func _update_loading_trail(delta: float) -> void:
	while not _dust.is_empty() and _drift_time - _dust[0].y >= DUST_LIFETIME:
		_dust.pop_front()
	if _cover_amount < 0.27 or _is_revealing:
		return
	var next_progress := move_toward(_display_progress, _progress, delta * SWEEP_RATE)
	var next_sample := floori(_display_progress * RIBBON_SEGMENTS) + 1
	var last_sample := floori(next_progress * RIBBON_SEGMENTS)
	for sample in range(next_sample, last_sample + 1):
		var position := float(sample - 1) / RIBBON_SEGMENTS
		_dust.append(Vector2(position, _drift_time))
	_display_progress = next_progress


func _redraw() -> void:
	if is_instance_valid(_canvas):
		_card_opacity = smoothstep(0.13, 0.52, _cover_amount)
		_card_art.visible = _loading_card_enabled and _card_opacity > 0.0
		_card_art.modulate.a = _card_opacity
		_ribbon_surface.visible = _loading_card_enabled and _card_art.visible
		_ribbon_material.set_shader_parameter("opacity", _card_opacity)
		_ribbon_material.set_shader_parameter("progress", _display_progress)
		_canvas.queue_redraw()


func _set_cloud_parameters() -> void:
	if not is_instance_valid(_cloud_material):
		return
	_cloud_material.set_shader_parameter("cover_amount", _cover_amount)
	_cloud_material.set_shader_parameter("drift_time", _drift_time)


func _layout_loading_card() -> void:
	var viewport_size := _canvas.size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return
	var card_width := minf(880.0, minf(viewport_size.x * 0.87, viewport_size.y * 1.46))
	var card_size := Vector2(card_width, card_width * 0.40)
	var origin := (viewport_size - card_size) * 0.5
	_card_art.position = origin
	_card_art.size = card_size
	var inset := card_width * 0.105
	_ribbon = Rect2(Vector2(origin.x + inset, origin.y + card_size.y * 0.775),
			Vector2(card_width - inset * 2.0, card_width * 0.039))
	var surface_bounds := _ribbon.grow(_ribbon.size.y)
	_ribbon_surface.position = surface_bounds.position
	_ribbon_surface.size = surface_bounds.size
	_ribbon_material.set_shader_parameter("ribbon_aspect", _ribbon.size.x / _ribbon.size.y)
	_redraw()


func _draw_progress_card(canvas: Control) -> void:
	var visibility := _card_opacity if _loading_card_enabled else 0.0
	if visibility <= 0.0:
		return
	var origin := _card_art.position
	var card_size := _card_art.size
	var card_width := card_size.x
	var text_width := _ribbon.size.x
	var text_x := _ribbon.position.x
	var title := _destination_name if not _destination_name.is_empty() else "Finding the way"
	var title_size := maxi(14, roundi(card_width * 0.079))
	while title_size > 14 and MENU_FONT.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1.0, title_size).x > text_width:
		title_size -= 1
	var ink := Color(PLUM, visibility)
	canvas.draw_string(MENU_FONT, Vector2(text_x, origin.y + card_size.y * 0.365), title,
			HORIZONTAL_ALIGNMENT_LEFT, text_width, title_size, ink)
	var label_y := origin.y + card_size.y * 0.59
	var label_size := maxi(10, roundi(card_width * 0.043))
	var status := "Almost there" if _display_progress >= 0.70 else "On our way"
	canvas.draw_string(MENU_FONT, Vector2(text_x, label_y), status,
			HORIZONTAL_ALIGNMENT_LEFT, text_width, label_size, ink)
	var percentage := PaperProgress.percent_text(_display_progress)
	canvas.draw_string(MENU_FONT, Vector2(text_x, label_y), percentage,
			HORIZONTAL_ALIGNMENT_RIGHT, text_width, label_size, ink)

	_draw_ribbon_details(canvas, _ribbon, visibility)
	var marker_center := _ribbon_point(_ribbon, _display_progress) - Vector2(0, _ribbon.size.y * 0.28)
	var marker_size := Vector2.ONE * card_width * 0.102
	canvas.draw_texture_rect(STRAWBERRY_ART, Rect2(marker_center - marker_size * 0.5, marker_size),
			false, Color(Color.WHITE, visibility))


func _ribbon_point(ribbon: Rect2, fraction: float) -> Vector2:
	return ribbon.position + Vector2(ribbon.size.x * fraction,
			-sin(fraction * TAU) * ribbon.size.y * RIBBON_CURVE_HEIGHT)


func _draw_ribbon_details(canvas: Control, ribbon: Rect2, opacity: float) -> void:
	for stitch in range(1, 28):
		var start := (float(stitch) - 0.4) / 28.0
		var end := start + 0.019
		_draw_stitch(canvas, ribbon, start, end, Color("c6977d"), opacity)
		if start < _display_progress:
			_draw_stitch(canvas, ribbon, start, minf(end, _display_progress), Color("ffe394"), opacity)
	for glint: float in [0.15, 0.38, 0.60, 0.82]:
		if glint < _display_progress:
			var twinkle := 0.22 + 0.14 * sin(_drift_time * 4.0 + glint * 16.0)
			_draw_sparkle(canvas, _ribbon_point(ribbon, glint), ribbon.size.y * 0.105, opacity * twinkle)
	for mote in _dust:
		var age := clampf((_drift_time - mote.y) / DUST_LIFETIME, 0.0, 1.0)
		var seed := mote.x * RIBBON_SEGMENTS
		var rise := (0.16 + fposmod(seed * 0.48, 0.56) + age * 0.64) * ribbon.size.y
		var origin := _ribbon_point(ribbon, mote.x) - Vector2(age * ribbon.size.y * 0.45, rise)
		var strength := opacity * (1.0 - age) * (1.0 - age)
		var radius := ribbon.size.y * (0.05 + fposmod(seed * 0.037, 0.15))
		_draw_sparkle(canvas, origin, radius, strength)


func _draw_stitch(canvas: Control, ribbon: Rect2, start: float, end: float, tint: Color, opacity: float) -> void:
	var a := _ribbon_point(ribbon, start)
	var b := _ribbon_point(ribbon, end)
	var weight := maxf(1.0, ribbon.size.y * 0.115)
	var shade := Vector2(0, weight * 0.3)
	canvas.draw_line(a + shade, b + shade, Color(tint.darkened(0.34), opacity), weight, true)
	canvas.draw_line(a, b, Color(tint, opacity), weight, true)
	canvas.draw_circle(a, weight * 0.5, Color(tint, opacity), true, -1.0, true)
	canvas.draw_circle(b, weight * 0.5, Color(tint, opacity), true, -1.0, true)


func _draw_sparkle(canvas: Control, center: Vector2, radius: float, strength: float) -> void:
	canvas.draw_circle(center, radius * 2.0, Color(1.0, 0.65, 0.43, strength * 0.14), true, -1.0, true)
	var points := PackedVector2Array()
	for tip in range(8):
		var distance := radius if tip % 2 == 0 else radius * 0.30
		points.append(center + Vector2.from_angle(tip * PI / 4.0) * distance)
	canvas.draw_colored_polygon(points, Color(1.0, 0.92, 0.69, strength))
