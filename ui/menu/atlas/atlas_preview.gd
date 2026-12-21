extends Control

const LAN_ACCESS := preload("res://ui/menu/lan_ui_access.gd")

signal back_requested
signal launch_requested(scene_path: String)
signal world_launch_requested(pin: Dictionary, destination_id: StringName)
signal join_requested(address: String)
signal join_cancelled
signal continue_guest_requested
signal my_worlds_opened(selected_world_id: String)

const DESIGN_SIZE := Vector2(1280.0, 720.0)
const MAP_DESIGN_SIZE := Vector2(1550.0, 720.0)
const WORLD_SIZE := Vector2(1550.0, 720.0)
const MAP_SCROLL_MIN_X := 0.0
const SIDE_POSTCARD_WIDTH := 330.0
const SIDE_LAYOUT_MIN_WIDTH := 1100.0
const BOTTOM_POSTCARD_GAP := 10.0
const BOTTOM_POSTCARD_HEIGHT_FRACTION := 0.39
const SafeArea := preload("res://ui/layout/safe_area.gd")
const INITIAL_MAP_SCROLL_X := 600.0
const MAP_PAN_STEP := 160.0
const DRAG_THRESHOLD := 12.0
const MAP_ZOOM_MIN := 1.0
const MAP_ZOOM_MAX := 1.6
const ZOOM_FINE_STEP := 0.01
const WHEEL_ZOOM_STEP := 1.08
const WHEEL_ZOOM_EASE_SECONDS := 0.12
const MAP_REVEAL_MARGIN := 22.0
const MIN_PINCH_DISTANCE := 8.0
const ZOOM_CONTROL_SIZE := Vector2(48.0, 146.0)
const ZOOM_CONTROL_GAP := 12.0
const SLIDER_THUMB: Texture2D = preload("res://ui/menu/art/mobile_options/slider_thumb.png")
const JOURNAL_FONT: Font = preload("res://ui/menu/berry_journal_font.tres")
const CATALOG = preload("res://ui/menu/atlas/atlas_catalog.gd")
const PIN_SCENE := preload("res://ui/menu/atlas/atlas_map_pin.tscn")
const POSTCARD_SCENE_PATH := "res://ui/menu/atlas/atlas_postcard.tscn"
const AtlasWardrobeFlow := preload("res://ui/menu/atlas/atlas_wardrobe_flow.gd")
const SettingsStore := preload("res://settings/game_settings.gd")
const JoinDialog := preload("res://ui/menu/atlas/atlas_join_dialog.gd")
const MyWorldsViewScene: PackedScene = preload("res://ui/menu/atlas/my_worlds/my_worlds_view.tscn")
const BUTTON_STYLE := preload("res://ui/menu/journal/journal_button_style.gd")

@export_file("*.json") var catalog_path: String = CATALOG.DEFAULT_PATH

@onready var design_canvas: Control = $DesignCanvas
@onready var map_viewport: Control = $DesignCanvas/MapViewport
@onready var landscape: Sprite2D = $DesignCanvas/Landscape
@onready var world_map: Control = $DesignCanvas/MapViewport/WorldMap
@onready var back_button: TextureButton = $DesignCanvas/BackButton
@onready var _my_worlds_button: Button = $DesignCanvas/MyWorldsButton
@onready var drag_hint: TextureRect = $DesignCanvas/DragHint
@onready var _zoom_control: Panel = $DesignCanvas/MapZoomControl
@onready var _zoom_slider: VSlider = $DesignCanvas/MapZoomControl/MapZoomSlider
@onready var _zoom_label: Label = $DesignCanvas/MapZoomControl/ZoomLabel
@onready var _zoom_focus_outline: Panel = $DesignCanvas/MapZoomControl/MapZoomSlider/FocusOutline
@onready var _settings := get_node("/root/GameSettings") as SettingsStore

var selected_destination_id: StringName = &""
var destination_order: Array[StringName] = []
var map_scroll_min_x: float:
	get:
		return MAP_SCROLL_MIN_X
var map_scroll_max_x: float:
	get:
		return _map_scroll_max_x
var map_scroll_x: float:
	get:
		return _map_scroll_x
var map_scroll_min_y: float:
	get:
		return 0.0
var map_scroll_max_y: float:
	get:
		return _map_scroll_max_y
var map_scroll_y: float:
	get:
		return _map_scroll_y
var map_zoom: float:
	get:
		return _map_zoom
var map_zoom_target: float:
	get:
		return _wheel_zoom_target if _wheel_zoom_active else _map_zoom

var _map_scroll_x := INITIAL_MAP_SCROLL_X
var _map_scroll_max_x := 600.0
var _map_scroll_y := 0.0
var _map_scroll_max_y := 0.0
var _map_scale := 1.0
var _map_zoom := 1.0
var _wheel_zoom_target := 1.0
var _wheel_zoom_start := 1.0
var _wheel_zoom_elapsed := 0.0
var _wheel_zoom_direction := 0
var _wheel_zoom_active := false
var _wheel_zoom_anchor_world := Vector2.ZERO
var _wheel_zoom_anchor_view := Vector2.ZERO
var _layout_scale := 1.0
var _safe_bounds := Rect2()
var _map_bounds := Rect2()
var _last_safe_layout_bounds := Rect2()
var _layout_initialized := false
var _postcard_home_position := Vector2.ZERO
var _postcard_offscreen_position := Vector2.ZERO
var _postcard_sliding_out := false
var _bottom_postcard := false
var catalog := CATALOG.new()
var _postcard: Control
var _pin_nodes: Dictionary = {}
var _pin_tips_world: Dictionary = {}
var _postcard_motion: Tween
var _my_worlds_view: MyWorldsView
var _pointer_down := false
var _pointer_dragging := false
var _slider_pointer_down := false
var _pointer_press_local := Vector2.ZERO
var _scroll_at_pointer_press := INITIAL_MAP_SCROLL_X
var _scroll_y_at_pointer_press := 0.0
var _interaction_enabled := true
var _raw_touches: Dictionary = {}
var _pinch_active := false
var _pinch_pair_ids := Vector2i(-1, -1)
var _pinch_previous_midpoint := Vector2.ZERO
var _pinch_previous_distance := 0.0
var _pinch_has_distance_baseline := false
var _android_map_touch := preload("res://ui/hud/android_map_touch.gd").new()
var _wardrobe_flow: AtlasWardrobeFlow
var _portrait_button: BaseButton
var _join_dialog: Control
var _join_connection_state: StringName = &"disconnected"
var _join_connection_reason: StringName = &""
var _has_guest_session := false
var _last_join_address := ""
var _region_transfer_mode := false
var _session_notice_panel: PanelContainer
var _session_notice_label: Label
var _session_notice_time := 0.0

var is_bottom_postcard: bool:
	get:
		return _bottom_postcard


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_setup_zoom_control()
	back_button.accessibility_name = "Back"
	back_button.accessibility_description = "Return to the title screen."
	back_button.tooltip_text = "Back to title"
	drag_hint.set("accessibility_name", "Drag to explore")
	drag_hint.set("accessibility_description", "Drag or swipe across the map to explore the illustrated world.")
	back_button.pressed.connect(_on_back_pressed)
	StitchedBorder.attach(back_button, StitchedBorder.Profile.BACK_RIBBON, back_button.texture_normal)
	_my_worlds_button.accessibility_name = "My Worlds"
	_my_worlds_button.accessibility_description = "Open your saved local worlds."
	_my_worlds_button.tooltip_text = "My Worlds"
	_my_worlds_button.add_theme_font_size_override("font_size", 18)
	BUTTON_STYLE.apply(_my_worlds_button, BUTTON_STYLE.Role.ACTION)
	_my_worlds_button.pressed.connect(_on_my_worlds_button_pressed)
	get_viewport().size_changed.connect(_fit_design_canvas)
	resized.connect(_fit_design_canvas)
	SafeArea.watch(self, _fit_design_canvas)
	catalog.read_catalog(catalog_path)
	_setup_postcard()
	_setup_my_worlds_view()
	_setup_pins()
	if destination_order.is_empty():
		if is_instance_valid(_postcard):
			_postcard.hide()
	else:
		var initial_id: StringName = catalog.default_id
		if not _pin_nodes.has(initial_id):
			initial_id = destination_order[0]
		_set_selected_destination(initial_id)
	_update_focus_links()
	map_viewport.focus_mode = Control.FOCUS_ALL
	_fit_design_canvas()
	_apply_map_scroll()


func _setup_zoom_control() -> void:
	_zoom_control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_zoom_control.z_index = 10
	_zoom_control.add_theme_stylebox_override("panel", _make_zoom_style(
		Color("#fff3de"), Color("#d89980"), 1, 9
	))
	var plus_label := _zoom_control.get_node("ZoomInLabel") as Label
	var minus_label := _zoom_control.get_node("ZoomOutLabel") as Label
	for label in [plus_label, minus_label, _zoom_label]:
		label.add_theme_font_override("font", JOURNAL_FONT)
		label.add_theme_color_override("font_color", Color("#642044"))
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plus_label.add_theme_font_size_override("font_size", 19)
	minus_label.add_theme_font_size_override("font_size", 19)
	_zoom_label.add_theme_font_size_override("font_size", 13)

	_zoom_slider.min_value = MAP_ZOOM_MIN
	_zoom_slider.max_value = MAP_ZOOM_MAX
	_zoom_slider.step = 0.01
	_zoom_slider.value = MAP_ZOOM_MIN
	_zoom_slider.focus_mode = Control.FOCUS_ALL
	_zoom_slider.mouse_filter = Control.MOUSE_FILTER_STOP
	_zoom_slider.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_zoom_slider.accessibility_name = "Map zoom"
	_zoom_slider.accessibility_description = "Zoom from 100 to 160 percent."
	_zoom_slider.tooltip_text = "Map zoom · 100% to 160%"
	_zoom_slider.add_theme_stylebox_override("slider", _make_zoom_style(
		Color("#fae2cb"), Color("#d89980"), 1, 9
	))
	_zoom_slider.add_theme_stylebox_override("grabber_area", _make_zoom_style(
		Color("#dc8f9e"), Color.TRANSPARENT, 0, 9
	))
	_zoom_slider.add_theme_stylebox_override("grabber_area_highlight", _make_zoom_style(
		Color("#e83f5b"), Color.TRANSPARENT, 0, 9
	))
	var thumb_image := SLIDER_THUMB.get_image()
	thumb_image.resize(30, 30, Image.INTERPOLATE_LANCZOS)
	var thumb_texture := ImageTexture.create_from_image(thumb_image)
	for icon in [&"grabber", &"grabber_highlight", &"grabber_disabled"]:
		_zoom_slider.add_theme_icon_override(icon, thumb_texture)
	_zoom_slider.value_changed.connect(_on_zoom_slider_changed)
	_zoom_focus_outline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_zoom_focus_outline.add_theme_stylebox_override("panel", _make_zoom_style(
		Color.TRANSPARENT, Color("#fff8e8"), 2, 10
	))
	_zoom_slider.focus_entered.connect(_zoom_focus_outline.show)
	_zoom_slider.focus_exited.connect(_zoom_focus_outline.hide)
	_update_zoom_controls()


func _make_zoom_style(background: Color, border: Color, border_width: int, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(radius)
	return style


func _process(delta: float) -> void:
	_advance_wheel_zoom(delta)
	if _session_notice_time <= 0.0:
		return
	_session_notice_time -= delta
	if _session_notice_time <= 0.0 and is_instance_valid(_session_notice_panel):
		_session_notice_panel.queue_free()
		_session_notice_panel = null
		_session_notice_label = null


func _advance_wheel_zoom(delta: float) -> void:
	if not _wheel_zoom_active:
		return
	_wheel_zoom_elapsed = minf(_wheel_zoom_elapsed + delta, WHEEL_ZOOM_EASE_SECONDS)
	var progress := _wheel_zoom_elapsed / WHEEL_ZOOM_EASE_SECONDS
	var eased_progress := 1.0 - pow(1.0 - progress, 3.0)
	var zoom := lerpf(_wheel_zoom_start, _wheel_zoom_target, eased_progress)
	_set_map_zoom_around_world(zoom, _wheel_zoom_anchor_world, _wheel_zoom_anchor_view)
	if progress >= 1.0:
		_wheel_zoom_active = false
		_wheel_zoom_direction = 0
		_wheel_zoom_target = _map_zoom


func _cancel_wheel_zoom() -> void:
	_wheel_zoom_active = false
	_wheel_zoom_direction = 0
	_wheel_zoom_target = _map_zoom


func show_session_notice(message: String, duration: float = 7.0) -> void:
	var clean_message := message.strip_edges()
	if clean_message.is_empty():
		return
	if not is_instance_valid(_session_notice_panel):
		_session_notice_panel = PanelContainer.new()
		_session_notice_panel.name = "LanSessionNotice"
		_session_notice_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_session_notice_panel.z_index = 20
		var panel_style := StyleBoxFlat.new()
		panel_style.bg_color = Color("fff3de")
		panel_style.border_color = Color("b45c75")
		panel_style.set_border_width_all(2)
		panel_style.set_corner_radius_all(14)
		panel_style.content_margin_left = 15.0
		panel_style.content_margin_top = 9.0
		panel_style.content_margin_right = 15.0
		panel_style.content_margin_bottom = 9.0
		_session_notice_panel.add_theme_stylebox_override("panel", panel_style)
		var label := Label.new()
		label.name = "Message"
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.add_theme_font_override("font", preload("res://ui/menu/berry_journal_font.tres"))
		label.add_theme_font_size_override("font_size", 16)
		label.add_theme_color_override("font_color", Color("642044"))
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_session_notice_panel.add_child(label)
		_session_notice_label = label
		add_child(_session_notice_panel)
	_session_notice_label.text = clean_message
	_layout_session_notice()
	_session_notice_time = maxf(duration, 0.5)


func _layout_session_notice() -> void:
	if not is_instance_valid(_session_notice_panel):
		return
	var bounds := get_viewport().get_visible_rect()
	var width := minf(580.0, maxf(240.0, bounds.size.x - 32.0))
	_session_notice_panel.position = Vector2((bounds.size.x - width) * 0.5, 18.0)
	_session_notice_panel.size = Vector2(width, 54.0)


func set_region_transfer_mode(active: bool) -> void:
	if active and is_my_worlds_open():
		_close_my_worlds()
	_region_transfer_mode = active
	back_button.accessibility_name = "Back to game" if active else "Back"
	back_button.accessibility_description = "Cancel the destination choice and return to the current region." if active else "Return to the title screen."
	back_button.tooltip_text = "Back to game" if active else "Back to title"
	if is_instance_valid(_postcard) and _postcard.has_method("set_region_transfer_mode"):
		_postcard.call("set_region_transfer_mode", active)
		# Re-evaluate the current destination as well as later selections.
		var record: Variant = catalog.destinations.get(selected_destination_id)
		if record is Dictionary:
			_postcard.call("present", record)
	_my_worlds_button.visible = not active
	_update_focus_links()
	if _interaction_enabled:
		set_interaction_enabled(true)


func _setup_my_worlds_view() -> void:
	if is_instance_valid(_my_worlds_view):
		return
	_my_worlds_view = MyWorldsViewScene.instantiate() as MyWorldsView
	if _my_worlds_view == null:
		push_error("Could not instantiate the My Worlds view.")
		return
	_my_worlds_view.name = "MyWorldsView"
	_my_worlds_view.z_index = 50
	_my_worlds_view.hide()
	add_child(_my_worlds_view)
	_my_worlds_view.back_requested.connect(_close_my_worlds)


func get_my_worlds_view() -> MyWorldsView:
	if not is_instance_valid(_my_worlds_view):
		_setup_my_worlds_view()
	return _my_worlds_view


func open_my_worlds(selected_world_id: String = "") -> void:
	if _region_transfer_mode or is_instance_valid(_join_dialog) or is_instance_valid(_wardrobe_flow):
		return
	var view := get_my_worlds_view()
	if view == null:
		return
	var restore_id := selected_world_id.strip_edges()
	if restore_id.is_empty():
		restore_id = view.selected_world_id
	view.prepare_open(restore_id)
	view.show()
	cancel_touch_gesture()
	_cancel_wheel_zoom()
	_slider_pointer_down = false
	set_interaction_enabled(_interaction_enabled)
	view.focus_back()
	my_worlds_opened.emit(restore_id)


func is_my_worlds_open() -> bool:
	return is_instance_valid(_my_worlds_view) and _my_worlds_view.is_visible_in_tree()


func _close_my_worlds() -> void:
	if not is_my_worlds_open():
		return
	_my_worlds_view.hide()
	set_interaction_enabled(_interaction_enabled)
	_update_focus_links()
	if _interaction_enabled and _my_worlds_button.is_visible_in_tree():
		_my_worlds_button.grab_focus.call_deferred()


func _on_my_worlds_button_pressed() -> void:
	open_my_worlds()


func _setup_postcard() -> void:
	var packed_scene := load(POSTCARD_SCENE_PATH) as PackedScene
	if packed_scene == null:
		push_error("Missing atlas postcard scene: %s" % POSTCARD_SCENE_PATH)
		return
	_postcard = packed_scene.instantiate() as Control
	_postcard.name = "Postcard"
	design_canvas.add_child(_postcard)
	if _postcard.has_signal("launch_requested"):
		_postcard.connect("launch_requested", _on_postcard_launch_requested)
	if _postcard.has_signal("join_requested"):
		_postcard.connect("join_requested", _open_join_dialog)
	if _postcard.has_signal("continue_guest_requested"):
		_postcard.connect("continue_guest_requested", continue_guest_requested.emit)
	_portrait_button = _postcard.get_node("CharacterPortrait") as BaseButton
	_postcard.connect("character_picker_requested", _open_character_picker)


func _open_character_picker() -> void:
	if not _interaction_enabled or is_instance_valid(_wardrobe_flow):
		return
	_pointer_down = false
	_pointer_dragging = false
	set_interaction_enabled(false)
	_wardrobe_flow = AtlasWardrobeFlow.new()
	_wardrobe_flow.name = "WardrobeFlow"
	_wardrobe_flow.character_changed.connect(_on_wardrobe_character_changed)
	_wardrobe_flow.dismissed.connect(_close_wardrobe_flow)
	design_canvas.add_child(_wardrobe_flow)
	_layout_modal(_wardrobe_flow)
	_wardrobe_flow.begin(_settings)


func _on_wardrobe_character_changed() -> void:
	if is_instance_valid(_postcard):
		_postcard.call("refresh_character_portrait")


func _close_wardrobe_flow() -> void:
	if not is_instance_valid(_wardrobe_flow):
		return
	var flow := _wardrobe_flow
	_wardrobe_flow = null
	_dispose_modal(flow)
	set_interaction_enabled(true)
	if is_instance_valid(_portrait_button):
		_portrait_button.grab_focus()


func set_join_connection_state(state: StringName, reason: StringName = &"", has_guest_session: bool = false) -> void:
	_join_connection_state = state
	_join_connection_reason = reason
	_has_guest_session = has_guest_session
	if is_instance_valid(_postcard):
		_postcard.call("set_join_connection_state", state, reason, has_guest_session)
	if is_instance_valid(_join_dialog):
		_join_dialog.call("set_connection_state", state, reason)
	if _interaction_enabled:
		_update_focus_links()
	else:
		set_interaction_enabled(false)


func set_last_join_address(address: String) -> void:
	_last_join_address = address.strip_edges()


func launch_selected_destination() -> void:
	if is_my_worlds_open() or not _launch_is_enabled():
		return
	if is_instance_valid(_join_dialog):
		_dispose_join_dialog()
	set_interaction_enabled(true)
	var join_button := _postcard.get_node_or_null("JoinByIPButton") as Control if is_instance_valid(_postcard) else null
	if join_button != null and join_button.is_visible_in_tree() and join_button.focus_mode != Control.FOCUS_NONE:
		join_button.grab_focus()
	_on_postcard_launch_requested()


func _open_join_dialog() -> void:
	if not LAN_ACCESS.enabled(self) or not _interaction_enabled or is_my_worlds_open() or _region_transfer_mode or not _launch_is_enabled() \
			or is_instance_valid(_join_dialog):
		return
	_pointer_down = false
	_pointer_dragging = false
	_cancel_pressed_pins()
	set_interaction_enabled(false)
	_join_dialog = JoinDialog.new()
	_join_dialog.name = "JoinByIPDialog"
	_join_dialog.connect("join_requested", _on_join_dialog_requested)
	_join_dialog.connect("cancel_requested", _close_join_dialog)
	add_child(_join_dialog)
	var reason := _join_connection_reason
	if reason.is_empty() and _has_guest_session and _join_connection_state == &"disconnected":
		reason = &"host_unavailable"
	_join_dialog.call("present", _last_join_address, _join_connection_state, reason)


func _on_join_dialog_requested(address: String) -> void:
	if LAN_ACCESS.enabled(self):
		join_requested.emit(address)


func _close_join_dialog() -> void:
	if not is_instance_valid(_join_dialog):
		return
	_dispose_join_dialog()
	join_cancelled.emit()
	set_interaction_enabled(true)
	var join_button := _postcard.get_node_or_null("JoinByIPButton") as Control if is_instance_valid(_postcard) else null
	if join_button != null and join_button.is_visible_in_tree() and join_button.focus_mode != Control.FOCUS_NONE:
		join_button.grab_focus.call_deferred()
	else:
		focus_back()


func _dispose_join_dialog() -> void:
	if not is_instance_valid(_join_dialog):
		return
	var dialog := _join_dialog
	_join_dialog = null
	dialog.hide()
	remove_child(dialog)
	dialog.queue_free()


func _dispose_modal(modal: Control) -> void:
	modal.hide()
	design_canvas.remove_child(modal)
	modal.queue_free()


func _setup_pins() -> void:
	for raw_id in catalog.destinations.keys():
		var id := StringName(raw_id)
		var record: Dictionary = catalog.destinations[id]
		var pin := PIN_SCENE.instantiate() as Button
		pin.name = String(id).to_pascal_case() + "Pin"
		pin.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		world_map.add_child(pin)
		pin.call("configure", record)
		var position: Array = record["position"]
		var tip_world := Vector2(float(position[0]), float(position[1]))
		var tip_offset: Vector2 = pin.get("tip_offset")
		pin.position = tip_world - tip_offset
		pin.connect("destination_activated", _on_pin_activated)
		pin.focus_entered.connect(_on_pin_focus_entered.bind(id))
		_pin_nodes[id] = pin
		_pin_tips_world[id] = tip_world
		destination_order.append(id)


func _fit_design_canvas() -> void:
	if not is_node_ready():
		return
	var viewport_bounds := get_viewport().get_visible_rect()
	if viewport_bounds.size.x <= 0.0 or viewport_bounds.size.y <= 0.0:
		return
	_safe_bounds = SafeArea.view_bounds(get_viewport())
	_layout_scale = viewport_bounds.size.y / DESIGN_SIZE.y
	var safe_local := Rect2(
		(_safe_bounds.position - viewport_bounds.position) / _layout_scale,
		_safe_bounds.size / _layout_scale
	)
	var geometry_changed := not _layout_initialized or safe_local != _last_safe_layout_bounds
	if not geometry_changed:
		design_canvas.position = viewport_bounds.position
		design_canvas.size = viewport_bounds.size / _layout_scale
		design_canvas.scale = Vector2.ONE * _layout_scale
		_layout_zoom_control()
		_layout_my_worlds_button(safe_local)
		_layout_session_notice()
		return
	_cancel_wheel_zoom()
	if _pinch_active or not _raw_touches.is_empty():
		_clear_touch_tracking()
	if _pointer_down:
		_cancel_pressed_pins()
		_pointer_down = false
		_pointer_dragging = false
	if is_instance_valid(_postcard_motion) and _postcard_motion.is_running():
		_postcard_motion.kill()
	var previous_map_bounds := _map_bounds
	var previous_map_scale := _effective_map_scale()
	var previous_map_center_x := _map_scroll_x
	var previous_map_center_y := _map_scroll_y
	if _layout_initialized and previous_map_scale > 0.0:
		previous_map_center_x += previous_map_bounds.size.x / (2.0 * previous_map_scale)
		previous_map_center_y += (
			previous_map_bounds.size.y * 0.5 - _vertical_map_offset(previous_map_scale, previous_map_bounds)
		) / previous_map_scale
	var selected_pin_was_visible := _selected_pin_intersects_map()
	var selected_pin_was_focused := _selected_pin_has_focus()
	design_canvas.position = viewport_bounds.position
	design_canvas.size = viewport_bounds.size / _layout_scale
	design_canvas.scale = Vector2.ONE * _layout_scale

	var postcard_scale := minf(1.0, safe_local.size.y / DESIGN_SIZE.y)
	var postcard_width := SIDE_POSTCARD_WIDTH * postcard_scale
	_bottom_postcard = safe_local.size.x < SIDE_LAYOUT_MIN_WIDTH or safe_local.size.x - postcard_width < 760.0
	if _bottom_postcard:
		_layout_bottom_postcard(safe_local)
	else:
		_layout_side_postcard(safe_local, postcard_scale)
	_map_scale = minf(1.0, _map_bounds.size.y / MAP_DESIGN_SIZE.y)
	_layout_zoom_control()
	_layout_my_worlds_button(safe_local)
	var display_scale := _effective_map_scale()
	var map_geometry_changed := not _layout_initialized or previous_map_bounds != _map_bounds \
		or not is_equal_approx(previous_map_scale, display_scale)
	_update_map_scroll_limits()
	if _layout_initialized and map_geometry_changed:
		var vertical_offset := _vertical_map_offset(display_scale, _map_bounds)
		_map_scroll_x = previous_map_center_x - _map_bounds.size.x / (2.0 * display_scale)
		_map_scroll_y = previous_map_center_y - (_map_bounds.size.y * 0.5 - vertical_offset) / display_scale
	_set_map_scroll_position(_map_scroll_x, _map_scroll_y)
	if map_geometry_changed and (not _layout_initialized or selected_pin_was_visible or selected_pin_was_focused):
		_reveal_focused_pin(selected_destination_id)
	_layout_modal(_wardrobe_flow)
	_update_focus_links()
	_last_safe_layout_bounds = safe_local
	_layout_initialized = true


func _layout_side_postcard(safe_local: Rect2, postcard_scale: float) -> void:
	_postcard.call("set_bottom_layout", false)
	var displayed_width := SIDE_POSTCARD_WIDTH * postcard_scale
	_map_bounds = Rect2(safe_local.position, Vector2(safe_local.size.x - displayed_width, safe_local.size.y))
	map_viewport.position = _map_bounds.position
	map_viewport.size = _map_bounds.size
	_postcard.scale = Vector2.ONE * postcard_scale
	_postcard.size = Vector2(SIDE_POSTCARD_WIDTH, DESIGN_SIZE.y)
	_postcard_home_position = Vector2(_map_bounds.end.x, safe_local.position.y + (safe_local.size.y - DESIGN_SIZE.y * postcard_scale) * 0.5)
	_postcard_offscreen_position = _postcard_home_position + Vector2(displayed_width + 24.0, 0.0)
	_postcard.position = _postcard_offscreen_position if _postcard_sliding_out else _postcard_home_position
	_map_scale = minf(1.0, _map_bounds.size.y / MAP_DESIGN_SIZE.y)
	back_button.scale = Vector2.ONE * minf(1.0, safe_local.size.y / DESIGN_SIZE.y)
	back_button.position = safe_local.position + Vector2(0.0, 10.0)
	drag_hint.scale = Vector2.ONE * _map_scale
	drag_hint.position = _map_bounds.position + Vector2(5.0, _map_bounds.size.y - 77.0 * _map_scale)


func _layout_bottom_postcard(safe_local: Rect2) -> void:
	var postcard_height := clampf(safe_local.size.y * BOTTOM_POSTCARD_HEIGHT_FRACTION, 240.0, 300.0)
	var map_height := maxf(280.0, safe_local.size.y - postcard_height - BOTTOM_POSTCARD_GAP)
	_map_bounds = Rect2(safe_local.position, Vector2(safe_local.size.x, map_height))
	map_viewport.position = _map_bounds.position
	map_viewport.size = _map_bounds.size
	_postcard.scale = Vector2.ONE
	_postcard_home_position = Vector2(safe_local.position.x, _map_bounds.end.y + BOTTOM_POSTCARD_GAP)
	_postcard_offscreen_position = _postcard_home_position + Vector2(0.0, postcard_height + 24.0)
	_postcard.call("set_bottom_layout", true, Vector2(safe_local.size.x, postcard_height))
	_postcard.position = _postcard_offscreen_position if _postcard_sliding_out else _postcard_home_position
	_map_scale = minf(1.0, _map_bounds.size.y / MAP_DESIGN_SIZE.y)
	back_button.scale = Vector2.ONE * minf(1.0, safe_local.size.y / DESIGN_SIZE.y)
	back_button.position = safe_local.position + Vector2(0.0, 10.0)
	drag_hint.scale = Vector2.ONE * _map_scale
	drag_hint.position = _map_bounds.position + Vector2(5.0, _map_bounds.size.y - 77.0 * _map_scale)


func _layout_zoom_control() -> void:
	if not is_instance_valid(_zoom_control) or not _map_bounds.has_area():
		return
	var design_to_window_scale := _design_to_window_scale()
	var local_width := maxf(ZOOM_CONTROL_SIZE.x, 44.0 / design_to_window_scale.x)
	_zoom_control.scale = Vector2.ONE
	_zoom_control.size = Vector2(local_width, ZOOM_CONTROL_SIZE.y)
	_zoom_control.position = Vector2(
		_map_bounds.end.x - local_width - ZOOM_CONTROL_GAP / design_to_window_scale.x,
		_map_bounds.end.y - ZOOM_CONTROL_SIZE.y - ZOOM_CONTROL_GAP / design_to_window_scale.y
	)
	_zoom_control.get_node("ZoomInLabel").position = Vector2.ZERO + Vector2.DOWN * 2.0
	_zoom_control.get_node("ZoomInLabel").size = Vector2(local_width, 18.0)
	_zoom_slider.position = Vector2.ZERO + Vector2.DOWN * 20.0
	_zoom_slider.size = Vector2(local_width, 82.0)
	_zoom_control.get_node("ZoomOutLabel").position = Vector2.DOWN * 100.0
	_zoom_control.get_node("ZoomOutLabel").size = Vector2(local_width, 18.0)
	_zoom_label.position = Vector2(0.0, 120.0)
	_zoom_label.size = Vector2(local_width, 20.0)
	_zoom_label.add_theme_font_size_override(
		"font_size", 17 if design_to_window_scale.y < 0.75 else 13
	)
	_update_zoom_controls()


func _layout_my_worlds_button(safe_local: Rect2) -> void:
	if not is_instance_valid(_my_worlds_button) or not safe_local.has_area():
		return
	var postcard_is_visible := is_instance_valid(_postcard) and _postcard.is_visible_in_tree()
	var button_bounds := _map_bounds if postcard_is_visible and _map_bounds.has_area() else safe_local
	var window_scale := _design_to_window_scale()
	var width := minf(
		maxf(184.0, 112.0 / window_scale.x),
		maxf(1.0, safe_local.size.x - 24.0 / window_scale.x)
	)
	var height := maxf(60.0, 48.0 / window_scale.y)
	_my_worlds_button.size = Vector2(width, height)
	_my_worlds_button.position = Vector2(
		button_bounds.end.x - width - 12.0 / window_scale.x,
		safe_local.position.y + 10.0 / window_scale.y
	)


func _design_to_window_scale() -> Vector2:
	var final_scale := get_viewport().get_final_transform().get_scale()
	return Vector2(
		maxf(0.001, _layout_scale * absf(final_scale.x)),
		maxf(0.001, _layout_scale * absf(final_scale.y))
	)


func _layout_modal(modal: Control) -> void:
	if not is_instance_valid(modal):
		return
	var viewport_bounds := get_viewport().get_visible_rect()
	var bounds := SafeArea.view_bounds(get_viewport())
	var local_bounds := Rect2(
		(bounds.position - viewport_bounds.position) / _layout_scale,
		bounds.size / _layout_scale
	)
	var scale_factor := minf(1.0, minf(local_bounds.size.x / DESIGN_SIZE.x, local_bounds.size.y / DESIGN_SIZE.y))
	modal.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	modal.size = DESIGN_SIZE
	modal.scale = Vector2.ONE * scale_factor
	modal.position = local_bounds.get_center() - DESIGN_SIZE * scale_factor * 0.5


func _selected_pin_intersects_map() -> bool:
	var pin := _pin_nodes.get(selected_destination_id) as Control
	if pin == null or not _map_bounds.has_area():
		return false
	var map_rect := map_viewport.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, map_viewport.size)
	var pin_rect := pin.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, pin.size)
	return map_rect.intersects(pin_rect)


func _selected_pin_has_focus() -> bool:
	var pin := _pin_nodes.get(selected_destination_id) as Control
	return pin != null and get_viewport().gui_get_focus_owner() == pin


func fit_to_visible_area() -> void:
	_fit_design_canvas()


func focus_back() -> void:
	if is_my_worlds_open():
		_my_worlds_view.focus_back()
		return
	back_button.grab_focus()


func get_selected_destination_name() -> String:
	if is_my_worlds_open():
		return _my_worlds_view.get_selected_world_name()
	var record: Variant = catalog.destinations.get(selected_destination_id)
	if record is Dictionary:
		var title := str(record.get("title", ""))
		if not title.is_empty():
			return title
	return String(selected_destination_id).replace("_", " ").capitalize()


func slide_postcard_right(duration: float = 0.3) -> Tween:
	if is_my_worlds_open():
		return _my_worlds_view.slide_right(duration)
	if not is_instance_valid(_postcard):
		return null
	_kill_postcard_motion()
	_postcard_sliding_out = true
	_postcard_motion = create_tween()
	_postcard_motion.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_postcard_motion.tween_property(_postcard, "position", _postcard_offscreen_position, duration)
	return _postcard_motion


func restore_postcard(duration: float = 0.2) -> Tween:
	if is_my_worlds_open():
		return _my_worlds_view.restore_panel(duration)
	if not is_instance_valid(_postcard):
		return null
	_kill_postcard_motion()
	_postcard_sliding_out = false
	_postcard.show()
	_postcard_motion = create_tween()
	_postcard_motion.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_postcard_motion.tween_property(_postcard, "position", _postcard_home_position, duration)
	return _postcard_motion


func _kill_postcard_motion() -> void:
	if is_instance_valid(_postcard_motion) and _postcard_motion.is_running():
		_postcard_motion.kill()


func set_launch_pending(pending: bool) -> void:
	if is_my_worlds_open():
		_my_worlds_view.set_launch_pending(pending)
		return
	if is_instance_valid(_postcard) and _postcard.has_method("set_launch_pending"):
		_postcard.call("set_launch_pending", pending)
	_update_focus_links()


func show_launch_error(message: String) -> void:
	if is_my_worlds_open():
		_my_worlds_view.show_launch_error(message)
		return
	if is_instance_valid(_postcard) and _postcard.has_method("show_launch_error"):
		_postcard.call("show_launch_error", message)
	_update_focus_links()


func show_region_transfer_countdown(seconds: int) -> void:
	if is_instance_valid(_postcard):
		_postcard.call("show_region_transfer_countdown", seconds)


func set_interaction_enabled(enabled: bool) -> void:
	if not enabled:
		cancel_touch_gesture()
		_cancel_wheel_zoom()
		_slider_pointer_down = false
	_interaction_enabled = enabled
	var atlas_enabled := enabled and not is_my_worlds_open()
	_android_map_touch.set_active(atlas_enabled)
	back_button.mouse_filter = Control.MOUSE_FILTER_STOP if atlas_enabled else Control.MOUSE_FILTER_IGNORE
	back_button.focus_mode = Control.FOCUS_ALL if atlas_enabled else Control.FOCUS_NONE
	_my_worlds_button.mouse_filter = Control.MOUSE_FILTER_STOP if atlas_enabled and not _region_transfer_mode else Control.MOUSE_FILTER_IGNORE
	_my_worlds_button.focus_mode = Control.FOCUS_ALL if atlas_enabled and not _region_transfer_mode else Control.FOCUS_NONE
	map_viewport.focus_mode = Control.FOCUS_ALL if atlas_enabled else Control.FOCUS_NONE
	_zoom_slider.mouse_filter = Control.MOUSE_FILTER_STOP if atlas_enabled else Control.MOUSE_FILTER_IGNORE
	_zoom_slider.focus_mode = Control.FOCUS_ALL if atlas_enabled else Control.FOCUS_NONE
	for pin in _pin_nodes.values():
		pin.mouse_filter = Control.MOUSE_FILTER_STOP if atlas_enabled else Control.MOUSE_FILTER_IGNORE
		pin.focus_mode = Control.FOCUS_ALL if atlas_enabled else Control.FOCUS_NONE
	if is_instance_valid(_portrait_button):
		_portrait_button.disabled = not atlas_enabled
		_portrait_button.focus_mode = Control.FOCUS_ALL if atlas_enabled else Control.FOCUS_NONE
	if is_instance_valid(_postcard):
		var launch_button := _postcard.get_node_or_null("LaunchButton") as BaseButton
		if launch_button != null:
			launch_button.mouse_filter = Control.MOUSE_FILTER_STOP if atlas_enabled else Control.MOUSE_FILTER_IGNORE
			launch_button.focus_mode = Control.FOCUS_ALL if atlas_enabled and _launch_is_enabled() else Control.FOCUS_NONE
		var join_button := _postcard.get_node_or_null("JoinByIPButton") as BaseButton
		if join_button != null:
			join_button.mouse_filter = Control.MOUSE_FILTER_STOP if atlas_enabled else Control.MOUSE_FILTER_IGNORE
			join_button.focus_mode = Control.FOCUS_ALL if atlas_enabled and _join_is_enabled() else Control.FOCUS_NONE
			join_button.disabled = not atlas_enabled or not _join_is_enabled()
	if is_instance_valid(_my_worlds_view):
		_my_worlds_view.set_interaction_enabled(enabled)
	if atlas_enabled:
		_update_focus_links()


func get_pin_center_screen(destination_id: StringName) -> Vector2:
	var pin := _pin_nodes.get(destination_id) as Control
	if pin == null:
		return Vector2(-1.0, -1.0)
	return pin.get_global_transform_with_canvas() * (pin.size * 0.5)


func get_pin_tip_screen(destination_id: StringName) -> Vector2:
	if not _pin_tips_world.has(destination_id):
		return Vector2(-1.0, -1.0)
	return map_to_screen(_pin_tips_world[destination_id])


func map_to_screen(world_position: Vector2) -> Vector2:
	return world_map.get_global_transform_with_canvas() * world_position


## Called by MainMenu before its one-finger touch-to-GUI bridge.
## Returning true means the atlas owns this event as part of a claimed pinch.
func handle_raw_touch_event(event: InputEvent) -> bool:
	if not (event is InputEventScreenTouch or event is InputEventScreenDrag):
		return false
	if event.device == InputEvent.DEVICE_ID_EMULATION or Input.emulate_mouse_from_touch:
		return false
	if is_my_worlds_open() or not _interaction_enabled or is_instance_valid(_join_dialog) \
			or is_instance_valid(_wardrobe_flow):
		return false
	if _slider_pointer_down:
		_clear_touch_tracking()
		return false
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed and not touch.canceled:
			var candidate := {
				"position": touch.position,
				"started_on_map": _is_interactive_map_position(touch.position),
			}
			if _pinch_active:
				_raw_touches[touch.index] = candidate
				return true
			_raw_touches[touch.index] = candidate
			if bool(candidate["started_on_map"]):
				for existing_id in _raw_touches:
					if existing_id == touch.index:
						continue
					var existing: Dictionary = _raw_touches[existing_id]
					if bool(existing.get("started_on_map", false)):
						_begin_pinch(int(existing_id), touch.index)
						return true
			return false
		var was_pinching := _pinch_active
		_raw_touches.erase(touch.index)
		if was_pinching:
			if _raw_touches.is_empty():
				_clear_touch_tracking()
			return true
		return false
	var drag := event as InputEventScreenDrag
	if _pinch_active:
		if _raw_touches.has(drag.index):
			var touch_state: Dictionary = _raw_touches[drag.index]
			touch_state["position"] = drag.position
			_raw_touches[drag.index] = touch_state
			_update_pinch_from_touches()
		return true
	if _raw_touches.has(drag.index):
		var touch_state: Dictionary = _raw_touches[drag.index]
		touch_state["position"] = drag.position
		_raw_touches[drag.index] = touch_state
	return false


func cancel_touch_gesture() -> void:
	_clear_touch_tracking()
	_pointer_down = false
	_pointer_dragging = false
	_cancel_pressed_pins()


func _begin_pinch(first_id: int, second_id: int) -> void:
	var first: Dictionary = _raw_touches[first_id]
	var second: Dictionary = _raw_touches[second_id]
	_cancel_wheel_zoom()
	_pinch_active = true
	_pinch_pair_ids = Vector2i(first_id, second_id)
	var first_position: Vector2 = first["position"]
	var second_position: Vector2 = second["position"]
	_pinch_previous_midpoint = (first_position + second_position) * 0.5
	_pinch_previous_distance = first_position.distance_to(second_position)
	_pinch_has_distance_baseline = _pinch_previous_distance >= MIN_PINCH_DISTANCE
	_pointer_down = false
	_pointer_dragging = false
	_cancel_pressed_pins()


func _update_pinch_from_touches() -> void:
	if not _pinch_active or _raw_touches.size() < 2:
		return
	var first_id := _pinch_pair_ids.x
	var second_id := _pinch_pair_ids.y
	if not _raw_touches.has(first_id) or not _raw_touches.has(second_id):
		return
	var first: Dictionary = _raw_touches[first_id]
	var second: Dictionary = _raw_touches[second_id]
	var first_position: Vector2 = first["position"]
	var second_position: Vector2 = second["position"]
	var midpoint := (first_position + second_position) * 0.5
	var distance := first_position.distance_to(second_position)
	var old_midpoint_in_map := _screen_to_map_viewport(_pinch_previous_midpoint)
	var world_anchor := _map_viewport_to_world(old_midpoint_in_map)
	var new_midpoint_in_map := _screen_to_map_viewport(midpoint)
	var new_zoom := _map_zoom
	if _pinch_has_distance_baseline:
		new_zoom = _map_zoom * maxf(distance, 1.0) / maxf(_pinch_previous_distance, 1.0)
	else:
		_pinch_has_distance_baseline = distance >= MIN_PINCH_DISTANCE
	_set_map_zoom_around_world(new_zoom, world_anchor, new_midpoint_in_map)
	_pinch_previous_midpoint = midpoint
	_pinch_previous_distance = distance


func _clear_touch_tracking() -> void:
	_raw_touches.clear()
	_pinch_active = false
	_pinch_pair_ids = Vector2i(-1, -1)
	_pinch_previous_midpoint = Vector2.ZERO
	_pinch_previous_distance = 0.0
	_pinch_has_distance_baseline = false


func _is_interactive_map_position(screen_position: Vector2) -> bool:
	if is_my_worlds_open() or not _interaction_enabled or not is_instance_valid(map_viewport) \
			or not map_viewport.is_visible_in_tree():
		return false
	var map_rect := map_viewport.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, map_viewport.size)
	if not map_rect.has_point(screen_position):
		return false
	for control in [back_button, _my_worlds_button, _postcard, _zoom_control]:
		if not is_instance_valid(control) or not control.is_visible_in_tree():
			continue
		var control_rect: Rect2 = control.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, control.size)
		if control_rect.has_point(screen_position):
			return false
	return true


func _is_zoom_control_position(screen_position: Vector2) -> bool:
	if not is_instance_valid(_zoom_control) or not _zoom_control.is_visible_in_tree():
		return false
	var zoom_rect := _zoom_control.get_global_transform_with_canvas() * Rect2(
		Vector2.ZERO, _zoom_control.size
	)
	return zoom_rect.has_point(screen_position)


func _set_selected_destination(destination_id: StringName) -> void:
	destination_id = CATALOG.canonical_destination_id(destination_id)
	if not _pin_nodes.has(destination_id):
		return
	selected_destination_id = destination_id
	for id in _pin_nodes:
		_pin_nodes[id].call("set_selected", id == destination_id)
	if is_instance_valid(_postcard):
		var record: Variant = catalog.destinations.get(destination_id)
		if record is Dictionary:
			_postcard.call("present", record)
			_postcard.show()
	_update_focus_links()


func _on_pin_activated(destination_id: StringName) -> void:
	_set_selected_destination(destination_id)
	_reveal_focused_pin(destination_id)


func _on_pin_focus_entered(destination_id: StringName) -> void:
	if _pointer_down:
		return
	_set_selected_destination(destination_id)
	_reveal_focused_pin(destination_id)


func _reveal_focused_pin(destination_id: StringName) -> void:
	var pin := _pin_nodes.get(destination_id) as Control
	if pin == null:
		return
	var display_scale := _effective_map_scale()
	var margin := MAP_REVEAL_MARGIN / maxf(_map_zoom, 0.001)
	var visible_width := _map_bounds.size.x / maxf(display_scale, 0.001)
	var visible_height := _map_bounds.size.y / maxf(display_scale, 0.001)
	var vertical_offset := _vertical_map_offset(display_scale, _map_bounds)
	var visible_top := _map_scroll_y - vertical_offset / maxf(display_scale, 0.001)
	var next_scroll_x := _map_scroll_x
	var next_scroll_y := _map_scroll_y
	var pin_world_rect := Rect2(pin.position, pin.size / maxf(_map_zoom, 0.001))
	var pin_left := pin_world_rect.position.x - _map_scroll_x
	var pin_right := pin_left + pin_world_rect.size.x
	if pin_left < margin:
		next_scroll_x = pin.position.x - margin
	elif pin_right > visible_width - margin:
		next_scroll_x = pin_world_rect.end.x - visible_width + margin
	var pin_top := pin_world_rect.position.y
	var pin_bottom := pin_world_rect.end.y
	if pin_top < visible_top + margin:
		next_scroll_y = pin_top - margin + vertical_offset / maxf(display_scale, 0.001)
	elif pin_bottom > visible_top + visible_height - margin:
		next_scroll_y = pin_bottom - visible_height + margin + vertical_offset / maxf(display_scale, 0.001)
	var zoom_control_global := _zoom_control.get_global_transform_with_canvas() * Rect2(
		Vector2.ZERO, _zoom_control.size
	)
	var zoom_control_view := map_viewport.get_global_transform_with_canvas().affine_inverse() * zoom_control_global
	var pin_view_rect := Rect2(
		Vector2(
			(pin_world_rect.position.x - next_scroll_x) * display_scale,
			vertical_offset + (pin_world_rect.position.y - next_scroll_y) * display_scale
		),
		pin_world_rect.size * display_scale
	)
	if pin_view_rect.intersects(zoom_control_view):
		var view_margin := MAP_REVEAL_MARGIN * _map_scale
		if pin_view_rect.get_center().x <= zoom_control_view.get_center().x:
			next_scroll_x = pin_world_rect.end.x - (zoom_control_view.position.x - view_margin) / display_scale
		else:
			next_scroll_x = pin_world_rect.position.x - (zoom_control_view.end.x + view_margin) / display_scale
	next_scroll_x = clampf(next_scroll_x, MAP_SCROLL_MIN_X, _map_scroll_max_x)
	next_scroll_y = clampf(next_scroll_y, 0.0, _map_scroll_max_y)
	var projected_pin_rect := Rect2(
		Vector2(
			(pin_world_rect.position.x - next_scroll_x) * display_scale,
			vertical_offset + (pin_world_rect.position.y - next_scroll_y) * display_scale
		),
		pin_world_rect.size * display_scale
	)
	if projected_pin_rect.intersects(zoom_control_view):
		var view_margin := MAP_REVEAL_MARGIN * _map_scale
		var scroll_above_slider := pin_world_rect.end.y \
			- (zoom_control_view.position.y - view_margin - vertical_offset) / display_scale
		next_scroll_y = maxf(next_scroll_y, clampf(scroll_above_slider, 0.0, _map_scroll_max_y))
	_set_map_scroll_position(next_scroll_x, next_scroll_y)


func _update_focus_links() -> void:
	var atlas_enabled := _interaction_enabled and not is_my_worlds_open()
	var my_worlds_available := atlas_enabled and not _region_transfer_mode
	_my_worlds_button.focus_mode = Control.FOCUS_ALL if my_worlds_available else Control.FOCUS_NONE
	_my_worlds_button.mouse_filter = Control.MOUSE_FILTER_STOP if my_worlds_available else Control.MOUSE_FILTER_IGNORE
	_my_worlds_button.disabled = not my_worlds_available
	if not atlas_enabled:
		return
	_zoom_slider.focus_mode = Control.FOCUS_ALL if _interaction_enabled else Control.FOCUS_NONE
	if destination_order.is_empty():
		back_button.focus_neighbor_right = back_button.get_path_to(_zoom_slider)
		back_button.focus_neighbor_bottom = back_button.get_path_to(_zoom_slider)
		back_button.focus_previous = back_button.get_path_to(
			_my_worlds_button if my_worlds_available else _zoom_slider
		)
		if my_worlds_available:
			back_button.focus_next = back_button.get_path_to(_zoom_slider)
			_my_worlds_button.focus_neighbor_left = _my_worlds_button.get_path_to(back_button)
			_my_worlds_button.focus_neighbor_right = _my_worlds_button.get_path_to(_zoom_slider)
			_my_worlds_button.focus_neighbor_top = _my_worlds_button.get_path_to(back_button)
			_my_worlds_button.focus_neighbor_bottom = _my_worlds_button.get_path_to(_zoom_slider)
		else:
			back_button.focus_next = back_button.get_path_to(_zoom_slider)
			_zoom_slider.focus_previous = _zoom_slider.get_path_to(back_button)
		_zoom_slider.focus_next = _zoom_slider.get_path_to(
			_my_worlds_button if my_worlds_available else back_button
		)
		if my_worlds_available:
			_my_worlds_button.focus_previous = _my_worlds_button.get_path_to(_zoom_slider)
			_my_worlds_button.focus_next = _my_worlds_button.get_path_to(back_button)
		_zoom_slider.focus_neighbor_left = _zoom_slider.get_path_to(map_viewport)
		_zoom_slider.focus_neighbor_right = _zoom_slider.get_path_to(back_button)
		return
	var selected_pin := _pin_nodes.get(selected_destination_id) as Control
	if selected_pin == null:
		selected_pin = map_viewport
	back_button.focus_neighbor_right = back_button.get_path_to(selected_pin)
	back_button.focus_neighbor_bottom = back_button.get_path_to(selected_pin)
	back_button.focus_neighbor_left = back_button.get_path_to(back_button)
	back_button.focus_neighbor_top = back_button.get_path_to(back_button)
	back_button.focus_previous = back_button.get_path_to(_zoom_slider)
	back_button.focus_next = back_button.get_path_to(selected_pin)
	if my_worlds_available:
		_my_worlds_button.focus_neighbor_left = _my_worlds_button.get_path_to(back_button)
		_my_worlds_button.focus_neighbor_right = _my_worlds_button.get_path_to(map_viewport)
		_my_worlds_button.focus_neighbor_top = _my_worlds_button.get_path_to(back_button)
		_my_worlds_button.focus_neighbor_bottom = _my_worlds_button.get_path_to(selected_pin)
	if not is_instance_valid(_postcard):
		return
	var launch_button := _postcard.get_node_or_null("LaunchButton") as BaseButton
	if launch_button == null:
		return
	var launch_enabled := _launch_is_enabled()
	launch_button.focus_mode = Control.FOCUS_ALL if launch_enabled else Control.FOCUS_NONE
	var join_button := _postcard.get_node_or_null("JoinByIPButton") as BaseButton
	var join_enabled := join_button != null and join_button.visible and _join_is_enabled()
	if join_button != null:
		join_button.focus_mode = Control.FOCUS_ALL if join_enabled else Control.FOCUS_NONE
		join_button.disabled = not join_enabled
		if join_enabled:
			join_button.focus_neighbor_top = join_button.get_path_to(selected_pin)
			join_button.focus_neighbor_bottom = join_button.get_path_to(launch_button)
			join_button.focus_neighbor_left = join_button.get_path_to(_portrait_button)
			join_button.focus_neighbor_right = join_button.get_path_to(map_viewport)
			join_button.focus_previous = join_button.get_path_to(launch_button)
			join_button.focus_next = join_button.get_path_to(_zoom_slider)
	for id in _pin_nodes:
		var pin := _pin_nodes[id] as Control
		for action in [&"ui_left", &"ui_right", &"ui_up", &"ui_down"]:
			var neighbor_id := _neighbor_pin_id(id, action)
			var neighbor: Control = _pin_nodes.get(neighbor_id) as Control if neighbor_id != &"" else null
			if action == &"ui_right" and id == selected_destination_id and launch_enabled:
				neighbor = launch_button
			if neighbor == null:
				neighbor = map_viewport
			_set_focus_neighbor(pin, action, neighbor)
		var order_index := destination_order.find(id)
		var next_id := destination_order[posmod(order_index + 1, destination_order.size())]
		var previous_id := destination_order[posmod(order_index - 1, destination_order.size())]
		var next_node: Control = _portrait_button if id == selected_destination_id else _pin_nodes[next_id]
		var previous_node: Control = _pin_nodes[previous_id]
		pin.focus_next = pin.get_path_to(next_node)
		pin.focus_previous = pin.get_path_to(previous_node)
	if my_worlds_available:
		selected_pin.focus_previous = selected_pin.get_path_to(back_button)
	launch_button.focus_neighbor_left = launch_button.get_path_to(_portrait_button)
	launch_button.focus_neighbor_top = launch_button.get_path_to(join_button if join_enabled else selected_pin)
	launch_button.focus_neighbor_right = launch_button.get_path_to(_zoom_slider)
	launch_button.focus_neighbor_bottom = launch_button.get_path_to(_zoom_slider)
	launch_button.focus_previous = launch_button.get_path_to(_portrait_button)
	launch_button.focus_next = launch_button.get_path_to(join_button if join_enabled else _zoom_slider)
	var last_card_action: Control = join_button if join_enabled else (launch_button if launch_enabled else _portrait_button)
	_zoom_slider.focus_previous = _zoom_slider.get_path_to(last_card_action)
	_zoom_slider.focus_next = _zoom_slider.get_path_to(
		_my_worlds_button if my_worlds_available else back_button
	)
	_zoom_slider.focus_neighbor_left = _zoom_slider.get_path_to(selected_pin)
	_zoom_slider.focus_neighbor_right = _zoom_slider.get_path_to(back_button)
	_zoom_slider.focus_neighbor_top = _zoom_slider.get_path_to(_zoom_slider)
	_zoom_slider.focus_neighbor_bottom = _zoom_slider.get_path_to(_zoom_slider)
	back_button.focus_previous = back_button.get_path_to(
		_my_worlds_button if my_worlds_available else _zoom_slider
	)
	if my_worlds_available:
		_my_worlds_button.focus_previous = _my_worlds_button.get_path_to(_zoom_slider)
		_my_worlds_button.focus_next = _my_worlds_button.get_path_to(back_button)
	_portrait_button.focus_neighbor_left = _portrait_button.get_path_to(selected_pin)
	_portrait_button.focus_neighbor_right = _portrait_button.get_path_to(launch_button if launch_enabled else back_button)
	_portrait_button.focus_previous = _portrait_button.get_path_to(selected_pin)
	_portrait_button.focus_next = _portrait_button.get_path_to(launch_button if launch_enabled else _zoom_slider)
	map_viewport.focus_neighbor_left = map_viewport.get_path_to(map_viewport)
	map_viewport.focus_neighbor_right = map_viewport.get_path_to(map_viewport)
	map_viewport.focus_neighbor_top = map_viewport.get_path_to(map_viewport)
	map_viewport.focus_neighbor_bottom = map_viewport.get_path_to(map_viewport)


func _set_focus_neighbor(control: Control, action: StringName, neighbor: Control) -> void:
	var path := control.get_path_to(neighbor)
	match action:
		&"ui_left": control.focus_neighbor_left = path
		&"ui_right": control.focus_neighbor_right = path
		&"ui_up": control.focus_neighbor_top = path
		&"ui_down": control.focus_neighbor_bottom = path


func _neighbor_pin_id(current_id: StringName, action: StringName) -> StringName:
	if not _pin_tips_world.has(current_id):
		return &""
	var origin: Vector2 = _pin_tips_world[current_id]
	var best_id: StringName = &""
	var best_score := INF
	for candidate_id in _pin_tips_world:
		if candidate_id == current_id:
			continue
		var delta: Vector2 = _pin_tips_world[candidate_id] - origin
		var is_in_direction := (
			(action == &"ui_left" and delta.x < -1.0)
			or (action == &"ui_right" and delta.x > 1.0)
			or (action == &"ui_up" and delta.y < -1.0)
			or (action == &"ui_down" and delta.y > 1.0)
		)
		if not is_in_direction:
			continue
		var primary := absf(delta.x) if action in [&"ui_left", &"ui_right"] else absf(delta.y)
		var secondary := absf(delta.y) if action in [&"ui_left", &"ui_right"] else absf(delta.x)
		var score := primary + secondary * 1.5
		if score < best_score:
			best_score = score
			best_id = candidate_id
	return best_id


func _input(event: InputEvent) -> void:
	if is_instance_valid(_join_dialog):
		if event.is_action_pressed(&"ui_cancel") and not (event is InputEventKey and event.echo):
			get_viewport().set_input_as_handled()
			_close_join_dialog()
		return
	if is_instance_valid(_wardrobe_flow):
		return
	if is_my_worlds_open():
		return
	if not _interaction_enabled:
		return
	if event is InputEventMouseButton:
		if _handle_map_mouse_button(event):
			return
	if event is InputEventMouseMotion:
		if _handle_map_mouse_motion(event):
			return
	if event.is_action_pressed(&"ui_cancel") and not (event is InputEventKey and event.echo):
		get_viewport().set_input_as_handled()
		back_requested.emit()
		return
	_handle_navigation_action(event)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		cancel_touch_gesture()
		_cancel_wheel_zoom()
		_slider_pointer_down = false
		_android_map_touch.set_active(false)
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN and _interaction_enabled and not is_my_worlds_open():
		_android_map_touch.set_active(true)


func _exit_tree() -> void:
	_clear_touch_tracking()
	_android_map_touch.set_active(false)


func _handle_map_mouse_button(event: InputEventMouseButton) -> bool:
	if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if _is_zoom_control_position(event.position):
			get_viewport().set_input_as_handled()
			return true
		if not event.pressed or not _is_interactive_map_position(event.position):
			return false
		var wheel_amount := event.factor if event.factor > 0.0 else 1.0
		var direction := 1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1
		var map_point := _screen_to_map_viewport(event.position)
		_queue_wheel_zoom(map_point, direction, wheel_amount)
		get_viewport().set_input_as_handled()
		return true
	if event.button_index != MOUSE_BUTTON_LEFT:
		return false
	var map_point := _screen_to_map_viewport(event.position)
	var inside_map := _is_interactive_map_position(event.position)
	if event.pressed:
		if _is_zoom_control_position(event.position):
			_cancel_wheel_zoom()
			_clear_touch_tracking()
			_slider_pointer_down = true
			return false
		if event.canceled or not inside_map:
			return false
		_pointer_down = true
		_pointer_dragging = false
		_pointer_press_local = map_point
		_scroll_at_pointer_press = _map_scroll_x
		_scroll_y_at_pointer_press = _map_scroll_y
		return false
	if _slider_pointer_down:
		_slider_pointer_down = false
		return false
	if not _pointer_down:
		return false
	var did_drag := _pointer_dragging
	if did_drag or event.canceled:
		_cancel_pressed_pins()
		get_viewport().set_input_as_handled()
	_pointer_down = false
	_pointer_dragging = false
	return did_drag or event.canceled


func _handle_map_mouse_motion(event: InputEventMouseMotion) -> bool:
	if _slider_pointer_down:
		return false
	if not _pointer_down:
		return false
	var map_point := _screen_to_map_viewport(event.position)
	var delta := map_point - _pointer_press_local
	if not _pointer_dragging and delta.length() >= DRAG_THRESHOLD:
		_cancel_wheel_zoom()
		_pointer_dragging = true
		_cancel_pressed_pins()
		map_viewport.grab_focus()
	if not _pointer_dragging:
		return false
	var display_scale := _effective_map_scale()
	_set_map_scroll_position(
		_scroll_at_pointer_press - delta.x / maxf(display_scale, 0.001),
		_scroll_y_at_pointer_press - delta.y / maxf(display_scale, 0.001)
	)
	get_viewport().set_input_as_handled()
	return true


func _screen_to_map_viewport(screen_point: Vector2) -> Vector2:
	return map_viewport.get_global_transform_with_canvas().affine_inverse() * screen_point


func _cancel_pressed_pins() -> void:
	for pin in _pin_nodes.values():
		if pin is BaseButton:
			pin.set_pressed_no_signal(false)
	if back_button.button_pressed:
		back_button.set_pressed_no_signal(false)


func _handle_navigation_action(event: InputEvent) -> void:
	var direction: StringName = &""
	for action in [&"ui_left", &"ui_right", &"ui_up", &"ui_down"]:
		if event.is_action_pressed(action) and not (event is InputEventKey and event.echo):
			direction = action
			break
	var focus_owner := get_viewport().gui_get_focus_owner()
	if direction == &"":
		if event.is_action_pressed(&"ui_accept") and focus_owner == map_viewport:
			var selected_pin := _pin_nodes.get(selected_destination_id) as Control
			if selected_pin != null:
				selected_pin.grab_focus()
				get_viewport().set_input_as_handled()
		return
	if focus_owner == _zoom_slider:
		if direction == &"ui_up":
			_zoom_slider.value = clampf(_map_zoom + ZOOM_FINE_STEP, MAP_ZOOM_MIN, MAP_ZOOM_MAX)
			get_viewport().set_input_as_handled()
			return
		if direction == &"ui_down":
			_zoom_slider.value = clampf(_map_zoom - ZOOM_FINE_STEP, MAP_ZOOM_MIN, MAP_ZOOM_MAX)
			get_viewport().set_input_as_handled()
			return
		if direction == &"ui_left":
			_focus_selected_pin()
		elif direction == &"ui_right":
			focus_back()
		get_viewport().set_input_as_handled()
		return
	if focus_owner == back_button:
		if direction in [&"ui_right", &"ui_down"]:
			_focus_selected_pin()
		else:
			map_viewport.grab_focus()
			_pan_from_direction(direction)
		get_viewport().set_input_as_handled()
		return
	if focus_owner == _my_worlds_button:
		if direction in [&"ui_left", &"ui_up"]:
			back_button.grab_focus()
		elif direction == &"ui_down":
			_focus_selected_pin()
		else:
			map_viewport.grab_focus()
			_pan_from_direction(direction)
		get_viewport().set_input_as_handled()
		return
	var focused_pin_id := _focused_pin_id(focus_owner)
	if focused_pin_id != &"":
		if direction == &"ui_right" and focused_pin_id == selected_destination_id and _launch_is_enabled():
			_postcard.get_node("LaunchButton").grab_focus()
		else:
			var neighbor_id := _neighbor_pin_id(focused_pin_id, direction)
			if neighbor_id != &"":
				(_pin_nodes[neighbor_id] as Control).grab_focus()
			else:
				map_viewport.grab_focus()
				_pan_from_direction(direction)
		get_viewport().set_input_as_handled()
		return
	if is_instance_valid(_postcard) and focus_owner == _postcard.get_node_or_null("JoinByIPButton"):
		if direction == &"ui_up":
			_focus_selected_pin()
		elif direction == &"ui_down":
			_postcard.get_node("LaunchButton").grab_focus()
		elif direction == &"ui_left":
			_portrait_button.grab_focus()
		else:
			map_viewport.grab_focus()
			_pan_from_direction(direction)
		get_viewport().set_input_as_handled()
		return
	if is_instance_valid(_postcard) and focus_owner == _postcard.get_node_or_null("LaunchButton"):
		if direction == &"ui_left":
			_portrait_button.grab_focus()
		elif direction in [&"ui_right", &"ui_down"]:
			_zoom_slider.grab_focus()
		elif direction == &"ui_up":
			var join_button := _postcard.get_node_or_null("JoinByIPButton") as BaseButton
			if join_button != null and join_button.visible and _join_is_enabled():
				join_button.grab_focus()
			else:
				_focus_selected_pin()
		else:
			map_viewport.grab_focus()
			_pan_from_direction(direction)
		get_viewport().set_input_as_handled()
		return
	if focus_owner == _portrait_button:
		if direction == &"ui_right" and _launch_is_enabled():
			_postcard.get_node("LaunchButton").grab_focus()
		elif direction in [&"ui_left", &"ui_up"]:
			_focus_selected_pin()
		else:
			focus_back()
		get_viewport().set_input_as_handled()
		return
	if focus_owner == map_viewport:
		_pan_from_direction(direction)
		get_viewport().set_input_as_handled()


func _focused_pin_id(focus_owner: Control) -> StringName:
	for id in _pin_nodes:
		if _pin_nodes[id] == focus_owner:
			return id
	return &""


func _focus_selected_pin() -> void:
	var pin := _pin_nodes.get(selected_destination_id) as Control
	if pin != null:
		pin.grab_focus()


func _pan_from_direction(action: StringName) -> void:
	if action == &"ui_left":
		_set_map_scroll(_map_scroll_x - MAP_PAN_STEP)
	elif action == &"ui_right":
		_set_map_scroll(_map_scroll_x + MAP_PAN_STEP)
	elif action == &"ui_up":
		_set_map_scroll_position(_map_scroll_x, _map_scroll_y - MAP_PAN_STEP)
	elif action == &"ui_down":
		_set_map_scroll_position(_map_scroll_x, _map_scroll_y + MAP_PAN_STEP)


func _set_map_scroll(value: float) -> void:
	_set_map_scroll_position(value, _map_scroll_y)


func _set_map_scroll_position(horizontal: float, vertical: float) -> void:
	_map_scroll_x = clampf(horizontal, MAP_SCROLL_MIN_X, _map_scroll_max_x)
	_map_scroll_y = clampf(vertical, 0.0, _map_scroll_max_y)
	_apply_map_scroll()
	_layout_session_notice()


func _effective_map_scale() -> float:
	return maxf(_map_scale * _map_zoom, 0.001)


func _vertical_map_offset(scale: float, bounds: Rect2) -> float:
	return maxf(0.0, (bounds.size.y - WORLD_SIZE.y * scale) * 0.5)


func _update_map_scroll_limits() -> void:
	var display_scale := _effective_map_scale()
	_map_scroll_max_x = maxf(MAP_SCROLL_MIN_X, WORLD_SIZE.x - _map_bounds.size.x / display_scale)
	_map_scroll_max_y = maxf(0.0, WORLD_SIZE.y - _map_bounds.size.y / display_scale)


func _map_viewport_to_world(map_point: Vector2) -> Vector2:
	var display_scale := _effective_map_scale()
	var vertical_offset := _vertical_map_offset(display_scale, _map_bounds)
	return Vector2(
		_map_scroll_x + map_point.x / display_scale,
		_map_scroll_y + (map_point.y - vertical_offset) / display_scale
	)


func _queue_wheel_zoom(map_point: Vector2, direction: int, wheel_amount: float) -> void:
	var same_direction := _wheel_zoom_active and _wheel_zoom_direction == direction
	var base_zoom := _wheel_zoom_target if same_direction else _map_zoom
	if not same_direction or _wheel_zoom_anchor_view.distance_to(map_point) >= 1.0:
		_wheel_zoom_anchor_view = map_point
		_wheel_zoom_anchor_world = _map_viewport_to_world(map_point)
	_wheel_zoom_start = _map_zoom
	_wheel_zoom_target = clampf(
		base_zoom * pow(WHEEL_ZOOM_STEP, float(direction) * wheel_amount),
		MAP_ZOOM_MIN,
		MAP_ZOOM_MAX
	)
	_wheel_zoom_elapsed = 0.0
	_wheel_zoom_active = not is_equal_approx(_wheel_zoom_target, _map_zoom)
	_wheel_zoom_direction = direction if _wheel_zoom_active else 0
	if not _wheel_zoom_active:
		_wheel_zoom_target = _map_zoom
		_update_zoom_controls()


func _on_zoom_slider_changed(value: float) -> void:
	if not _interaction_enabled:
		return
	_cancel_wheel_zoom()
	var center := map_viewport.size * 0.5
	_set_map_zoom_around_world(value, _map_viewport_to_world(center), center)


func _update_zoom_controls() -> void:
	if not is_instance_valid(_zoom_slider) or not is_instance_valid(_zoom_label):
		return
	_zoom_slider.set_value_no_signal(_map_zoom)
	_zoom_label.text = "%d%%" % roundi(_map_zoom * 100.0)


func _zoom_at_map_point(zoom: float, map_point: Vector2) -> void:
	_set_map_zoom_around_world(zoom, _map_viewport_to_world(map_point), map_point)


func _set_map_zoom_around_world(zoom: float, world_anchor: Vector2, map_point: Vector2) -> void:
	_map_zoom = clampf(zoom, MAP_ZOOM_MIN, MAP_ZOOM_MAX)
	_update_map_scroll_limits()
	var display_scale := _effective_map_scale()
	var vertical_offset := _vertical_map_offset(display_scale, _map_bounds)
	_set_map_scroll_position(
		world_anchor.x - map_point.x / display_scale,
		world_anchor.y - (map_point.y - vertical_offset) / display_scale
	)


func _apply_map_scroll() -> void:
	if not is_instance_valid(world_map):
		return
	var display_scale := _effective_map_scale()
	world_map.scale = Vector2.ONE * display_scale
	landscape.scale = Vector2(0.8423913, 0.84210526) * display_scale
	var vertical_offset := _vertical_map_offset(display_scale, _map_bounds)
	world_map.position = Vector2(-_map_scroll_x, vertical_offset / display_scale - _map_scroll_y) * display_scale
	landscape.position = _map_bounds.position + Vector2(
		-_map_scroll_x * display_scale,
		vertical_offset - _map_scroll_y * display_scale
	)
	_update_pin_visual_transforms()
	_update_zoom_controls()


func _update_pin_visual_transforms() -> void:
	var inverse_zoom := 1.0 / maxf(_map_zoom, 0.001)
	for id in _pin_nodes:
		var pin := _pin_nodes[id] as Control
		var tip: Vector2 = _pin_tips_world[id]
		var tip_offset: Vector2 = pin.get("tip_offset")
		pin.scale = Vector2.ONE * inverse_zoom
		pin.position = tip - tip_offset * inverse_zoom


func _launch_is_enabled() -> bool:
	if not is_instance_valid(_postcard):
		return false
	var launch_button := _postcard.get_node_or_null("LaunchButton") as BaseButton
	return launch_button != null and not launch_button.disabled \
		and (not _selected_scene_path().is_empty() or not _selected_world_pin().is_empty())


func _join_is_enabled() -> bool:
	if not LAN_ACCESS.enabled(self):
		return false
	if _join_connection_state in [&"connecting", &"authenticating", &"synchronizing", &"reconnecting"]:
		return false
	return _join_connection_state != &"connected" or _has_guest_session


func _selected_scene_path() -> String:
	var record: Variant = catalog.destinations.get(selected_destination_id)
	if not record is Dictionary:
		return ""
	return CATALOG.launch_scene(record)


func _selected_world_pin() -> Dictionary:
	var record: Variant = catalog.destinations.get(selected_destination_id)
	if not record is Dictionary:
		return {}
	return CATALOG.world_pin(record)


func _on_postcard_launch_requested() -> void:
	if is_my_worlds_open() or not _interaction_enabled or not _launch_is_enabled():
		return
	var pin := _selected_world_pin()
	if not pin.is_empty():
		world_launch_requested.emit(pin, selected_destination_id)
		return
	launch_requested.emit(_selected_scene_path())


func _on_back_pressed() -> void:
	back_requested.emit()
