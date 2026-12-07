class_name GroveCaptionOverlay
extends CanvasLayer

## Responsive, pause-aware subtitle & non-speech direction cue overlay.
## Displays spoken lines and sound-direction notes safely above the bottom HUD.

const BERRY_JOURNAL_FONT := preload("res://ui/menu/berry_journal_font.tres")
const FADE_SECONDS := 0.35

var _safe_container: Control
var _panel: PanelContainer
var _label: Label
var _active_text := ""
var _active_cue_id: StringName = &""
var _timer := 0.0
var _duration := 0.0


func _init() -> void:
	layer = 5
	process_mode = Node.PROCESS_MODE_PAUSABLE
	visible = false


func _ready() -> void:
	_build_ui()
	_update_layout()
	var vp := get_viewport()
	if vp != null and not vp.size_changed.is_connected(_update_layout):
		vp.size_changed.connect(_update_layout)


func _build_ui() -> void:
	_safe_container = Control.new()
	_safe_container.name = "CaptionSafeArea"
	_safe_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_safe_container)

	_panel = PanelContainer.new()
	_panel.name = "CaptionPill"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.10, 0.08, 0.72)
	style.border_color = Color(0.92, 0.87, 0.74, 0.42)
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	_panel.add_theme_stylebox_override("panel", style)
	_safe_container.add_child(_panel)

	_label = Label.new()
	_label.name = "CaptionText"
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.add_theme_font_override("font", BERRY_JOURNAL_FONT)
	_label.add_theme_font_size_override("font_size", 16)
	_label.add_theme_color_override("font_color", Color(0.98, 0.96, 0.89, 1.0))
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_label)


func _update_layout() -> void:
	if _safe_container == null or _panel == null or _label == null:
		return
	var vp := get_viewport()
	var vp_size := vp.get_visible_rect().size if vp != null else Vector2(1280.0, 720.0)
	if vp_size.x <= 1.0 or vp_size.y <= 1.0:
		vp_size = Vector2(1280.0, 720.0)
	var is_compact_phone := vp_size.y <= 460.0
	var font_sz := 14 if is_compact_phone else 16
	_label.add_theme_font_size_override("font_size", font_sz)

	var max_w := clampf(vp_size.x * 0.56, 260.0, 620.0)
	var box_h := 46.0 if is_compact_phone else 54.0
	var bottom_clearance := 74.0 if is_compact_phone else 86.0
	var top_y := clampf(vp_size.y - bottom_clearance - box_h, vp_size.y * 0.48, vp_size.y - box_h - 12.0)
	var left_x := (vp_size.x - max_w) * 0.5

	_safe_container.position = Vector2(left_x, top_y)
	_safe_container.size = Vector2(max_w, box_h)
	_panel.position = Vector2.ZERO
	_panel.size = Vector2(max_w, box_h)


func show_caption(text: String, duration: float = 2.8, cue_id: StringName = &"") -> void:
	if text.is_empty():
		clear_caption()
		return
	_active_text = text
	_active_cue_id = cue_id
	_duration = maxf(0.4, duration)
	_timer = 0.0
	_update_layout()
	if _label != null:
		_label.text = text
	if _safe_container != null:
		_safe_container.modulate.a = 1.0
	visible = true


func clear_caption() -> void:
	_active_text = ""
	_active_cue_id = &""
	_timer = 0.0
	_duration = 0.0
	visible = false


func _process(delta: float) -> void:
	if not visible or _safe_container == null:
		return
	_timer += delta
	if _timer <= _duration:
		_safe_container.modulate.a = 1.0
		return
	var fade_t := (_timer - _duration) / FADE_SECONDS
	if fade_t >= 1.0:
		clear_caption()
	else:
		_safe_container.modulate.a = 1.0 - fade_t


func is_caption_visible() -> bool:
	return visible and _safe_container != null and _safe_container.modulate.a > 0.02 and not _active_text.is_empty()


func get_active_caption() -> String:
	return _active_text if is_caption_visible() else ""


func get_active_cue_id() -> StringName:
	return _active_cue_id if is_caption_visible() else &""


func get_caption_safe_rect() -> Rect2:
	_update_layout()
	if _safe_container == null:
		return Rect2()
	return Rect2(_safe_container.position, _safe_container.size)
