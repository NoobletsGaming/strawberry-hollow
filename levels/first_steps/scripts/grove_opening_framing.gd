class_name GroveOpeningFraming
extends Node

## One-time-per-session opening framing & responsive title-safe overlay at Station B.
## Present only in first_steps_valley.tscn; excluded from grove_neutral_review.tscn.

const STATION_B := Vector3(-12.0, 3.0, 40.0)
const TRIGGER_RADIUS := 3.8
const ASSIST_EXIT_RADIUS := 7.0
const TITLE_HOLD_SECONDS := 3.2
const TITLE_FADE_SECONDS := 1.0
const ASSIST_MAX_SECONDS := 3.8
const SKY_REVEAL_TARGET := Vector3(-6.0, 26.0, -37.0)
const BERRY_JOURNAL_FONT := preload("res://ui/menu/berry_journal_font.tres")

@export var runner_path: NodePath = NodePath("../ChibiRunner")
@export var camera_assist_enabled: bool = true

var _runner: ParkourController
var _camera_ctrl: ChibiCameraController
var _triggered := false
var _assist_active := false
var _assist_timer := 0.0
var _title_timer := 0.0
var _canvas: CanvasLayer
var _safe_container: Control
var _title_panel: PanelContainer


func _ready() -> void:
	_runner = get_node_or_null(runner_path) as ParkourController
	if OS.get_cmdline_user_args().has("--camera-assist=off") \
			or not bool(ProjectSettings.get_setting("chibi/accessibility/camera_assist", true)):
		camera_assist_enabled = false
	_build_title_overlay()


func bind_camera_ctrl(camera_ctrl: ChibiCameraController) -> void:
	_camera_ctrl = camera_ctrl


func _build_title_overlay() -> void:
	_canvas = CanvasLayer.new()
	_canvas.name = "OpeningTitleLayer"
	_canvas.layer = 4
	_canvas.visible = false
	add_child(_canvas)

	_safe_container = Control.new()
	_safe_container.name = "TitleSafeArea"
	_safe_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.add_child(_safe_container)

	_title_panel = PanelContainer.new()
	_title_panel.name = "TitleBanner"
	_title_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.11, 0.14, 0.10, 0.42)
	style.border_color = Color(0.95, 0.88, 0.72, 0.48)
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	style.content_margin_left = 16
	style.content_margin_right = 16
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	_title_panel.add_theme_stylebox_override("panel", style)
	_safe_container.add_child(_title_panel)

	var vbox := VBoxContainer.new()
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_theme_constant_override("separation", 2)
	_title_panel.add_child(vbox)

	var title_lbl := Label.new()
	title_lbl.text = "Strawberry Hollow"
	title_lbl.add_theme_font_override("font", BERRY_JOURNAL_FONT)
	title_lbl.add_theme_font_size_override("font_size", 24)
	title_lbl.add_theme_color_override("font_color", Color(0.98, 0.95, 0.87, 1.0))
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(title_lbl)

	var sub_lbl := Label.new()
	sub_lbl.text = "First Steps Grove"
	sub_lbl.add_theme_font_override("font", BERRY_JOURNAL_FONT)
	sub_lbl.add_theme_font_size_override("font_size", 14)
	sub_lbl.add_theme_color_override("font_color", Color(0.89, 0.84, 0.71, 0.94))
	sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(sub_lbl)

	_update_safe_rect()
	var vp := get_viewport()
	if vp != null and not vp.size_changed.is_connected(_update_safe_rect):
		vp.size_changed.connect(_update_safe_rect)


func _update_safe_rect() -> void:
	if _safe_container == null or _title_panel == null:
		return
	var vp := get_viewport()
	var vp_size := vp.get_visible_rect().size if vp != null else Vector2(1280.0, 720.0)
	if vp_size.x <= 1.0 or vp_size.y <= 1.0:
		vp_size = Vector2(1280.0, 720.0)
	var margin_x := clampf(vp_size.x * 0.055, 18.0, 76.0)
	var margin_y := clampf(vp_size.y * 0.075, 18.0, 64.0)
	# Keep overlay strictly inside upper-left sky quadrant, safely clear of bottom touch/HUD controls.
	var max_w := clampf(vp_size.x * 0.44, 190.0, 340.0)
	var max_h := clampf(vp_size.y * 0.24, 62.0, 108.0)
	_safe_container.position = Vector2(margin_x, margin_y)
	_safe_container.size = Vector2(minf(max_w, vp_size.x - margin_x * 2.0), minf(max_h, vp_size.y * 0.36))
	_title_panel.position = Vector2.ZERO
	_title_panel.custom_minimum_size = Vector2(minf(240.0, _safe_container.size.x), 56.0)
	_title_panel.size = Vector2(_safe_container.size.x, minf(76.0, _safe_container.size.y))


func _input(event: InputEvent) -> void:
	if not _assist_active:
		return
	if event is InputEventMouseMotion and (event as InputEventMouseMotion).relative.length_squared() > 2.0:
		release_framing_assist()


func _physics_process(delta: float) -> void:
	if _runner == null:
		_runner = get_node_or_null(runner_path) as ParkourController
		if _runner == null:
			return

	var runner_read_view := _runner.get_read_view()
	var runner_position := runner_read_view.get_world_position()
	var dist := runner_position.distance_to(STATION_B)
	if not _triggered and dist <= TRIGGER_RADIUS:
		_triggered = true
		_assist_active = camera_assist_enabled
		_assist_timer = 0.0
		_title_timer = 0.0
		_update_safe_rect()
		if _canvas != null:
			_canvas.visible = true
			_safe_container.modulate.a = 1.0

	if _assist_active:
		_assist_timer += delta
		var look_active := _runner.chibi_input != null and _runner.chibi_input.look_delta.length_squared() > 0.0001
		if look_active or dist > ASSIST_EXIT_RADIUS or _assist_timer >= ASSIST_MAX_SECONDS:
			release_framing_assist()
		elif is_instance_valid(_camera_ctrl):
			var to_tree := SKY_REVEAL_TARGET - runner_position
			var flat := Vector2(to_tree.x, to_tree.z)
			if flat.length_squared() > 1.0:
				var desired_yaw := atan2(-flat.x, -flat.y)
				var desired_pitch := clampf(atan2(to_tree.y, flat.length()) * 0.25 - 0.10, -0.35, 0.16)
				_camera_ctrl.yaw = lerp_angle(_camera_ctrl.yaw, desired_yaw, clampf(delta * 1.35, 0.0, 0.12))
				_camera_ctrl.pitch = lerpf(_camera_ctrl.pitch, desired_pitch, clampf(delta * 1.35, 0.0, 0.12))

	if _triggered and _canvas != null and _canvas.visible:
		_title_timer += delta
		if _title_timer > TITLE_HOLD_SECONDS:
			var t := (_title_timer - TITLE_HOLD_SECONDS) / TITLE_FADE_SECONDS
			if t >= 1.0:
				_canvas.visible = false
				_safe_container.modulate.a = 0.0
			else:
				_safe_container.modulate.a = 1.0 - t


func set_camera_assist_enabled(enabled: bool) -> void:
	camera_assist_enabled = enabled
	if not camera_assist_enabled:
		release_framing_assist()


func is_camera_assist_enabled() -> bool:
	return camera_assist_enabled


func release_framing_assist() -> void:
	_assist_active = false


func has_triggered_opening() -> bool:
	return _triggered


func is_framing_assist_active() -> bool:
	return _assist_active


func is_title_safe_visible() -> bool:
	return _canvas != null and _canvas.visible and _safe_container != null and _safe_container.modulate.a > 0.02


func get_title_safe_rect() -> Rect2:
	_update_safe_rect()
	if _safe_container == null:
		return Rect2()
	return Rect2(_safe_container.position, _safe_container.size)
