extends Control
class_name LevelMapView

signal travel_accepted

const CLOUD_TEXTURE_PATH := "res://levels/rooftop_gym/map/rooftop_map_cloud_cover.png"
const LevelMapGeometry := preload("res://ui/menu/journal/level_map_geometry.gd")
const Thumbnail := preload("res://ui/menu/character/chibi_thumbnail.gd")
const JOURNAL_FONT: Font = preload("res://ui/menu/berry_journal_font.tres")
const BUTTON_STYLE := preload("res://ui/menu/journal/journal_button_style.gd")
const SLIDER_THUMB: Texture2D = preload("res://ui/menu/art/mobile_options/slider_thumb.png")
const CHARACTER_MARKER_SIZE := Vector2(46.0, 46.0)
const DRAG_THRESHOLD := 12.0
const MIN_PINCH_DISTANCE := 8.0
const MIN_ZOOM := 1.0
const MAX_ZOOM := 1.6
const WHEEL_ZOOM_STEP := 1.2
const INK := Color("#4f1939")
const PIN_NORMAL := Color("#dc8f9e")
const PIN_ACTIVE := Color("#e83f5b")
const PIN_PAPER := Color("#fff1dc")
const COMPANION_MARKER_COLOR := Color("#398f7c")
const COMPANION_MARKER_HIGHLIGHT := Color("#5cb99f")

var map_scroll_min_x: float:
	get: return 0.0
var map_scroll_max_x: float:
	get: return _map_scroll_max.x
var map_scroll_x: float:
	get: return _map_scroll.x
var map_scroll_min_y: float:
	get: return 0.0
var map_scroll_max_y: float:
	get: return _map_scroll_max.y
var map_scroll_y: float:
	get: return _map_scroll.y

var _mobile := false
var _interaction_active := false
var _waypoints: Array[Dictionary] = []
var _geometry: LevelMapGeometry
var _area_name := ""
var _use_clouds := false
var _travel_callable := Callable()
var _selected_id: StringName = &""
var _hovered_id: StringName = &""
var _focused_id: StringName = &""
var _cloud_texture: Texture2D
var _map_tab_focus: Control
var _resume_focus: Control
var _map_viewport: Control
var _world_map: Control
var _map_image: TextureRect
var _map_cloud_cover: TextureRect
var _map_frame: Panel
var _book_crease: ColorRect
var _heading: Label
var _selection_card: Panel
var _selected_waypoint_label: Label
var _selection_note: Label
var _travel_button: Button
var _zoom_label: Label
var _zoom_control: Panel
var _zoom_plus_label: Label
var _zoom_minus_label: Label
var _zoom_slider: VSlider
var _zoom_slider_focus_outline: Panel
var _waypoint_tooltip: Panel
var _waypoint_tooltip_label: Label
var _pin_buttons: Dictionary = {}
var _pin_bodies: Dictionary = {}
var _pin_outlines: Dictionary = {}
var _pin_rings: Dictionary = {}
var _pin_dots: Dictionary = {}
var _pin_kinds: Dictionary = {}
var _normalized_waypoint_points: Dictionary = {}
var _local_marker_provider := Callable()
var _local_marker_id: StringName = &""
var _local_marker_name := ""
var _local_marker_appearance: Dictionary = {}
var _local_marker_normalized_position := Vector2(-1.0, -1.0)
var _local_marker_mouse_hovered := false
var _local_marker_focused := false
var _local_marker_tapped := false
var _companion_marker_provider := Callable()
var _companion_markers: Dictionary[StringName, Dictionary] = {}
var _hovered_companion_marker_id: StringName = &""
var _focused_companion_marker_id: StringName = &""
var _tapped_companion_marker_id: StringName = &""
var _local_marker_button: Button
var _local_marker_portrait: TextureRect
var _local_marker_connector: Line2D
var _map_rect := Rect2()
var _map_zoom := 1.0
var _map_scroll := Vector2.ZERO
var _map_scroll_max := Vector2.ZERO

var _mouse_down := false
var _mouse_dragging := false
var _mouse_press_local := Vector2.ZERO
var _mouse_scroll_at_press := Vector2.ZERO
var _raw_touches: Dictionary = {}
var _pinch_active := false
var _pinch_pair_ids := Vector2i(-1, -1)
var _pinch_previous_midpoint := Vector2.ZERO
var _pinch_previous_distance := 0.0
var _pinch_has_distance_baseline := false


func _ready() -> void:
	_build_ui()
	_layout_map()


func _process(_delta: float) -> void:
	if _interaction_active and is_visible_in_tree():
		var previous_position := _local_marker_normalized_position
		if _local_marker_provider.is_valid():
			_refresh_local_marker()
		var local_position_changed := not previous_position.is_equal_approx(_local_marker_normalized_position)
		var companion_position_changed := _refresh_companion_markers()
		if local_position_changed or companion_position_changed:
			_layout_pin_positions()
			_update_waypoint_tooltip()


func configure(mobile: bool) -> void:
	_mobile = mobile
	if not is_node_ready():
		return
	_layout_map()
	_update_selection()


func bind_level_map(geometry: LevelMapGeometry, area_name: String, pins: Array[Dictionary], travel: Callable = Callable(), marker_provider: Callable = Callable(), use_clouds: bool = false, map_texture: Texture2D = null) -> void:
	_geometry = geometry
	_area_name = area_name
	_use_clouds = use_clouds
	_waypoints = pins.duplicate(true)
	_travel_callable = travel
	_local_marker_provider = marker_provider
	_map_image.texture = map_texture
	_heading.text = area_name
	_prepare_map_render()
	_selected_id = &""
	_rebuild_pin_buttons()
	_refresh_local_marker()
	_layout_map()
	_reset_map_view()
	_update_selection()


func get_map_geometry() -> LevelMapGeometry:
	return _geometry


## The map asks its world owner for a fresh local marker snapshot when shown.
## Keeping this as data plus a provider leaves the presentation reusable by
## future world-owned marker snapshots without coupling it to LAN transport.
func set_local_marker_provider(provider: Callable) -> void:
	_local_marker_provider = provider
	_refresh_local_marker()
	_layout_pin_positions()
	_update_waypoint_tooltip()


## Companion marker snapshots are owned by the active level or region session.
## They are sampled while the Map page is open, independently of the local marker.
func set_companion_marker_provider(provider: Callable) -> void:
	_companion_marker_provider = provider
	if not provider.is_valid():
		if _clear_companion_markers():
			_layout_pin_positions()
		_update_waypoint_tooltip()
	elif _interaction_active and is_visible_in_tree():
		_refresh_companion_markers()
		_layout_pin_positions()
		_update_waypoint_tooltip()


func get_selected_map_waypoint_id() -> StringName:
	return _selected_id


func get_map_zoom() -> float:
	return _map_zoom


func select_map_waypoint(waypoint_id: StringName) -> bool:
	if not _has_waypoint(waypoint_id):
		return false
	_select_waypoint(waypoint_id)
	return true


func get_waypoint_map_position(waypoint_id: StringName) -> Vector2:
	for waypoint: Dictionary in _waypoints:
		if StringName(waypoint.get("id", &"")) == waypoint_id:
			return world_position_to_map_position(waypoint.get("position", Vector3.ZERO))
	return Vector2(-1.0, -1.0)


func get_local_marker_map_position(marker_id: StringName) -> Vector2:
	return _local_marker_normalized_position if marker_id == _local_marker_id else Vector2(-1.0, -1.0)


func get_local_marker_screen_position(marker_id: StringName) -> Vector2:
	if marker_id != _local_marker_id or _local_marker_button == null or not _local_marker_button.visible:
		return Vector2(-1.0, -1.0)
	return _local_marker_button.get_global_transform_with_canvas() * (_local_marker_button.size * 0.5)


func world_position_to_map_position(local_position: Vector3) -> Vector2:
	if _geometry == null or _geometry.bounds_xz.size.x <= 0.0 or _geometry.bounds_xz.size.y <= 0.0:
		return Vector2(-1.0, -1.0)
	var bounds := _geometry.bounds_xz
	return Vector2((local_position.x - bounds.position.x) / bounds.size.x, (local_position.z - bounds.position.y) / bounds.size.y)


func _set_map_zoom(value: float) -> void:
	if _map_viewport == null:
		return
	var center := _map_viewport.size * 0.5
	_zoom_at_view_point(value, center, center)


func map_to_screen(normalized_point: Vector2) -> Vector2:
	var map_point := _map_rect.position + normalized_point * _map_rect.size
	return _world_map.get_global_transform_with_canvas() * map_point


func get_pin_tip_screen(waypoint_id: StringName) -> Vector2:
	var pin := _pin_buttons.get(waypoint_id) as Control
	if pin == null:
		return Vector2(-1.0, -1.0)
	return pin.get_global_transform_with_canvas() * (pin.size * 0.5)


func get_entry_focus() -> Control:
	for waypoint: Dictionary in _waypoints:
		var pin := _pin_buttons.get(StringName(waypoint.get("id", &""))) as Button
		if pin != null and not pin.disabled:
			return pin
	return _zoom_slider if _zoom_slider != null else _travel_button


func set_outer_focus(map_tab: Control, resume: Control) -> void:
	_map_tab_focus = map_tab
	_resume_focus = resume
	_wire_focus_routes()


func set_interaction_active(active: bool) -> void:
	if _interaction_active == active:
		return
	_interaction_active = active
	if active:
		_refresh_local_marker()
		_refresh_companion_markers()
		_reset_map_view()
		_update_waypoint_tooltip()
	else:
		reset_map_gestures()
		_hovered_id = &""
		_focused_id = &""
		_local_marker_mouse_hovered = false
		_local_marker_focused = false
		_local_marker_tapped = false
		_hovered_companion_marker_id = &""
		_focused_companion_marker_id = &""
		_tapped_companion_marker_id = &""
		_waypoint_tooltip.hide()
		_update_marker_visuals()


## The HUD calls this before forwarding raw touches to its gameplay pointer.
## A touch that starts inside MapViewport remains owned through release or cancel.
func handle_map_raw_touch(event: InputEvent) -> bool:
	if not _interaction_active or not is_visible_in_tree():
		return false
	if not (event is InputEventScreenTouch or event is InputEventScreenDrag):
		return false
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return false
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed and not touch.canceled:
			var local_position := _screen_to_viewport(touch.position)
			if not Rect2(Vector2.ZERO, _map_viewport.size).has_point(local_position) \
					or _is_gui_overlay_position(local_position):
				return false
			_raw_touches[touch.index] = {
				"position": touch.position,
				"start_local": local_position,
				"scroll_at_press": _map_scroll,
				"dragging": false,
			}
			if not _pinch_active and _raw_touches.size() >= 2:
				var ids: Array = _raw_touches.keys()
				_begin_pinch(int(ids[0]), int(ids[1]))
			return true
		if not _raw_touches.has(touch.index):
			return false
		var was_pinching := _pinch_active
		var touch_state: Dictionary = _raw_touches[touch.index]
		if touch.canceled:
			reset_map_gestures()
			return true
		if not was_pinching and not bool(touch_state.get("dragging", false)) \
				and not _is_gui_overlay_position(_screen_to_viewport(touch.position)):
			_select_pin_at_screen_position(touch.position)
		_raw_touches.erase(touch.index)
		if _raw_touches.is_empty():
			_clear_touch_tracking()
		return true
	var drag := event as InputEventScreenDrag
	if not _raw_touches.has(drag.index):
		return false
	var drag_state: Dictionary = _raw_touches[drag.index]
	drag_state["position"] = drag.position
	_raw_touches[drag.index] = drag_state
	if _pinch_active:
		_update_pinch_from_touches()
		return true
	var start_local: Vector2 = drag_state["start_local"]
	var current_local := _screen_to_viewport(drag.position)
	var delta := current_local - start_local
	if not bool(drag_state.get("dragging", false)) and delta.length() >= DRAG_THRESHOLD:
		drag_state["dragging"] = true
		drag_state["scroll_at_press"] = _map_scroll
		_raw_touches[drag.index] = drag_state
		_cancel_pressed_pins()
	if bool(drag_state.get("dragging", false)):
		var scroll_at_press: Vector2 = drag_state["scroll_at_press"]
		_set_map_scroll_position(scroll_at_press - delta / maxf(_map_zoom, 0.001))
	return true


func reset_map_gestures() -> void:
	_clear_touch_tracking()
	_mouse_down = false
	_mouse_dragging = false
	_hovered_id = &""
	_focused_id = &""
	_local_marker_mouse_hovered = false
	_local_marker_focused = false
	_local_marker_tapped = false
	_hovered_companion_marker_id = &""
	_focused_companion_marker_id = &""
	_tapped_companion_marker_id = &""
	if _waypoint_tooltip != null:
		_waypoint_tooltip.hide()
	if not _pin_buttons.is_empty():
		_update_marker_visuals()
	_cancel_pressed_pins()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout_map()


func _input(event: InputEvent) -> void:
	if not _interaction_active or not is_visible_in_tree():
		return
	if event is InputEventMouseButton:
		_handle_mouse_button(event as InputEventMouseButton)
	elif event is InputEventMouseMotion:
		_handle_mouse_motion(event as InputEventMouseMotion)


func _build_ui() -> void:
	_heading = _make_label("MapHeading", 22)
	_heading.text = "Map"
	add_child(_heading)

	_map_frame = Panel.new()
	_map_frame.name = "MapFrame"
	_map_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map_frame.add_theme_stylebox_override("panel", _frame_style())
	add_child(_map_frame)

	_map_viewport = Control.new()
	_map_viewport.name = "MapViewport"
	_map_viewport.mouse_filter = Control.MOUSE_FILTER_STOP
	_map_viewport.focus_mode = Control.FOCUS_ALL
	_map_viewport.clip_contents = true
	_map_frame.add_child(_map_viewport)

	_map_cloud_cover = TextureRect.new()
	_map_cloud_cover.name = "MapCloudCover"
	_map_cloud_cover.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_map_cloud_cover.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_map_cloud_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map_viewport.add_child(_map_cloud_cover)

	_world_map = Control.new()
	_world_map.name = "WorldMap"
	_world_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map_viewport.add_child(_world_map)

	_map_image = TextureRect.new()
	_map_image.name = "MapSurface"
	_map_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_map_image.stretch_mode = TextureRect.STRETCH_SCALE
	_map_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_world_map.add_child(_map_image)
	_build_local_marker()

	_book_crease = ColorRect.new()
	_book_crease.name = "MapBookCrease"
	_book_crease.color = Color("#b47c8040")
	_book_crease.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_book_crease.z_index = 3
	_map_viewport.add_child(_book_crease)

	_selection_card = Panel.new()
	_selection_card.name = "MapSelectionCard"
	_selection_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_selection_card.z_index = 30
	_selection_card.visible = false
	_selection_card.add_theme_stylebox_override("panel", _make_panel_style(
		Color("#fff1dc"), Color("#edc28e"), 1, 16, 0.35
	))
	_map_viewport.add_child(_selection_card)
	var stitch := Panel.new()
	stitch.name = "MapSelectionStitch"
	stitch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var stitch_style := StyleBoxFlat.new()
	stitch_style.bg_color = Color.TRANSPARENT
	stitch_style.draw_center = false
	stitch_style.border_color = Color("#f4d9ad")
	stitch_style.set_border_width_all(1)
	stitch_style.set_corner_radius_all(11)
	stitch.add_theme_stylebox_override("panel", stitch_style)
	_selection_card.add_child(stitch)
	stitch.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stitch.offset_left = 5.0
	stitch.offset_top = 5.0
	stitch.offset_right = -5.0
	stitch.offset_bottom = -5.0

	_selected_waypoint_label = _make_label("MapSelectedWaypointLabel", 22)
	_selected_waypoint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_selected_waypoint_label.text = "Choose an area"
	_set_accessibility_name(_selected_waypoint_label, "No practice area selected")
	_selection_card.add_child(_selected_waypoint_label)
	_selection_note = _make_label("MapSelectionNote", 15)
	_selection_note.text = "Return point after a fall"
	_selection_note.add_theme_color_override("font_color", Color("#95506c"))
	_set_accessibility_name(_selection_note, "Return point after a fall")
	_selection_note.hide()
	_selection_card.add_child(_selection_note)

	_travel_button = _make_button("MapTravelButton", "Travel")
	_travel_button.add_theme_font_size_override("font_size", 22)
	BUTTON_STYLE.apply(_travel_button, BUTTON_STYLE.Role.RESUME)
	_travel_button.pressed.connect(_on_travel_pressed)
	_selection_card.add_child(_travel_button)

	_zoom_control = Panel.new()
	_zoom_control.name = "MapZoomControl"
	_zoom_control.mouse_filter = Control.MOUSE_FILTER_STOP
	_zoom_control.z_index = 29
	_zoom_control.add_theme_stylebox_override("panel", _make_panel_style(
		Color("#fff3df"), Color("#edc28e"), 1, 18, 0.3
	))
	_map_viewport.add_child(_zoom_control)

	_zoom_plus_label = _make_label("MapZoomInLabel", 22)
	_zoom_plus_label.text = "+"
	_zoom_control.add_child(_zoom_plus_label)

	_zoom_label = _make_label("MapZoomLabel", 15)
	_zoom_label.text = "100%"
	_zoom_control.add_child(_zoom_label)

	_zoom_minus_label = _make_label("MapZoomOutLabel", 22)
	_zoom_minus_label.text = "−"
	_zoom_control.add_child(_zoom_minus_label)

	_zoom_slider = VSlider.new()
	_zoom_slider.name = "MapZoomSlider"
	_zoom_slider.min_value = MIN_ZOOM
	_zoom_slider.max_value = MAX_ZOOM
	_zoom_slider.step = 0.01
	_zoom_slider.value = MIN_ZOOM
	_zoom_slider.focus_mode = Control.FOCUS_ALL
	_zoom_slider.mouse_filter = Control.MOUSE_FILTER_STOP
	_zoom_slider.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_zoom_slider.accessibility_name = "Map zoom"
	_zoom_slider.accessibility_description = "Zoom from the whole rooftop to 160 percent."
	_zoom_slider.tooltip_text = "Map zoom · 100% to 160%"
	_zoom_slider.add_theme_stylebox_override("slider", _make_panel_style(
		Color("#fae2cb"), Color("#d89980"), 1, 9
	))
	_zoom_slider.add_theme_stylebox_override("grabber_area", _make_panel_style(
		Color("#dc8f9e"), Color.TRANSPARENT, 0, 9
	))
	_zoom_slider.add_theme_stylebox_override("grabber_area_highlight", _make_panel_style(
		Color("#e83f5b"), Color.TRANSPARENT, 0, 9
	))
	var thumb_image := SLIDER_THUMB.get_image()
	thumb_image.resize(32, 32, Image.INTERPOLATE_LANCZOS)
	var thumb_texture := ImageTexture.create_from_image(thumb_image)
	for icon in [&"grabber", &"grabber_highlight", &"grabber_disabled"]:
		_zoom_slider.add_theme_icon_override(icon, thumb_texture)
	_zoom_slider.value_changed.connect(_on_zoom_slider_changed)
	_zoom_control.add_child(_zoom_slider)

	_zoom_slider_focus_outline = Panel.new()
	_zoom_slider_focus_outline.name = "MapZoomSliderFocusOutline"
	_zoom_slider_focus_outline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_zoom_slider_focus_outline.add_theme_stylebox_override("panel", _make_panel_style(
		Color.TRANSPARENT, Color("#fff8e8"), 2, 11
	))
	_zoom_slider_focus_outline.hide()
	_zoom_slider.add_child(_zoom_slider_focus_outline)
	_zoom_slider_focus_outline.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_zoom_slider.focus_entered.connect(_zoom_slider_focus_outline.show)
	_zoom_slider.focus_exited.connect(_zoom_slider_focus_outline.hide)

	_waypoint_tooltip = Panel.new()
	_waypoint_tooltip.name = "MapWaypointTooltip"
	_waypoint_tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_waypoint_tooltip.z_index = 40
	_waypoint_tooltip.visible = false
	_waypoint_tooltip.add_theme_stylebox_override("panel", _make_panel_style(
		Color("#fff3e2"), Color("#e8b585"), 1, 9, 0.35
	))
	_map_viewport.add_child(_waypoint_tooltip)

	_waypoint_tooltip_label = _make_label("MapWaypointTooltipLabel", 17)
	_waypoint_tooltip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_waypoint_tooltip_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_waypoint_tooltip.add_child(_waypoint_tooltip_label)


func _make_label(node_name: String, font_size: int) -> Label:
	var label := Label.new()
	label.name = node_name
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", JOURNAL_FONT)
	label.add_theme_color_override("font_color", INK)
	label.add_theme_font_size_override("font_size", font_size)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return label


func _build_local_marker() -> void:
	_local_marker_connector = Line2D.new()
	_local_marker_connector.name = "MapCharacterMarkerLeader"
	_local_marker_connector.default_color = PIN_ACTIVE
	_local_marker_connector.width = 2.0
	_local_marker_connector.antialiased = true
	_local_marker_connector.z_index = 3
	_local_marker_connector.hide()
	_world_map.add_child(_local_marker_connector)

	_local_marker_button = Button.new()
	_local_marker_button.name = "MapCharacterMarker_local_player"
	_local_marker_button.size = CHARACTER_MARKER_SIZE
	_local_marker_button.text = ""
	_local_marker_button.flat = false
	_local_marker_button.focus_mode = Control.FOCUS_ALL
	_local_marker_button.mouse_filter = Control.MOUSE_FILTER_STOP
	_local_marker_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_local_marker_button.z_index = 5
	_local_marker_button.tooltip_text = ""
	_local_marker_button.accessibility_name = "Your character"
	_local_marker_button.accessibility_description = "Your current position in %s." % _area_name
	_local_marker_button.set_meta("map_normalized_position", Vector2(-1.0, -1.0))
	_local_marker_button.add_theme_stylebox_override("normal", _character_marker_style(
		Color("#fff1dc"), Color("#95506c"), 2
	))
	_local_marker_button.add_theme_stylebox_override("hover", _character_marker_style(
		Color("#fff4ce"), PIN_ACTIVE, 3
	))
	_local_marker_button.add_theme_stylebox_override("pressed", _character_marker_style(
		Color("#f4c9b7"), Color("#8e4161"), 3
	))
	_local_marker_button.add_theme_stylebox_override("disabled", _character_marker_style(
		Color("#eaded4"), Color("#d4c4bd"), 1
	))
	var focus_style := _character_marker_style(Color.TRANSPARENT, Color("#fff2a9"), 4)
	focus_style.draw_center = false
	_local_marker_button.add_theme_stylebox_override("focus", focus_style)
	_world_map.add_child(_local_marker_button)
	_local_marker_button.hide()

	_local_marker_portrait = TextureRect.new()
	_local_marker_portrait.name = "Portrait"
	_local_marker_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_local_marker_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_local_marker_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var mask := ShaderMaterial.new()
	mask.shader = preload("res://ui/menu/atlas/atlas_portrait_mask.gdshader")
	_local_marker_portrait.material = mask
	_local_marker_button.add_child(_local_marker_portrait)
	_local_marker_portrait.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_local_marker_portrait.offset_left = 5.0
	_local_marker_portrait.offset_top = 5.0
	_local_marker_portrait.offset_right = -5.0
	_local_marker_portrait.offset_bottom = -5.0

	_local_marker_button.pressed.connect(_on_local_marker_pressed)
	_local_marker_button.focus_entered.connect(_on_local_marker_focus_entered)
	_local_marker_button.focus_exited.connect(_on_local_marker_focus_exited)
	_local_marker_button.mouse_entered.connect(_on_local_marker_mouse_entered)
	_local_marker_button.mouse_exited.connect(_on_local_marker_mouse_exited)


func _character_marker_style(background: Color, border: Color, border_width: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(99)
	style.shadow_color = Color(0.38, 0.19, 0.24, 0.3)
	style.shadow_size = 4
	style.shadow_offset = Vector2(0.0, 2.0)
	return style


func _make_panel_style(
	background: Color,
	border: Color,
	border_width: int,
	radius: int,
	shadow_alpha: float = 0.0
) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(radius)
	if shadow_alpha > 0.0:
		style.shadow_color = Color(0.38, 0.19, 0.24, shadow_alpha)
		style.shadow_size = 5
		style.shadow_offset = Vector2(0.0, 3.0)
	return style


func _frame_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color.TRANSPARENT
	style.draw_center = false
	style.border_color = Color("#c79b84")
	style.set_border_width_all(2)
	style.set_corner_radius_all(17)
	return style


func _make_button(node_name: String, accessible_name: String) -> Button:
	var button := Button.new()
	button.name = node_name
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.text = accessible_name
	button.tooltip_text = accessible_name
	button.add_theme_font_override("font", JOURNAL_FONT)
	_set_accessibility_name(button, accessible_name)
	return button


func _prepare_map_render() -> void:
	_map_cloud_cover.visible = _use_clouds
	if _use_clouds and _cloud_texture == null:
		_cloud_texture = ResourceLoader.load(CLOUD_TEXTURE_PATH, "Texture2D") as Texture2D
		_map_cloud_cover.texture = _cloud_texture
	if _geometry == null or _geometry.mesh == null or _map_image.texture == null:
		_map_image.hide()
		return
	_map_image.show()


func _refresh_local_marker() -> void:
	if _local_marker_button == null:
		return
	if not _local_marker_provider.is_valid():
		_clear_local_marker()
		return
	var supplied: Variant = _local_marker_provider.call()
	if not supplied is Dictionary:
		_clear_local_marker()
		return
	var snapshot: Dictionary = supplied
	var marker_id := StringName(snapshot.get("id", &""))
	var display_name := str(snapshot.get("display_name", "")).strip_edges()
	var appearance: Variant = snapshot.get("appearance", {})
	var position: Variant = snapshot.get("position", Vector3.ZERO)
	if marker_id.is_empty() or display_name.is_empty() \
			or not appearance is Dictionary or appearance.is_empty() or not position is Vector3:
		_clear_local_marker()
		return
	var appearance_changed: bool = appearance != _local_marker_appearance
	var identity_changed := marker_id != _local_marker_id or display_name != _local_marker_name
	var normalized_position := world_position_to_map_position(position)
	var position_changed := not normalized_position.is_equal_approx(_local_marker_normalized_position)
	if not appearance_changed and not identity_changed and not position_changed:
		return
	_local_marker_id = marker_id
	_local_marker_name = display_name
	if appearance_changed:
		_local_marker_appearance = appearance.duplicate(true)
	_local_marker_normalized_position = normalized_position
	_local_marker_button.name = "MapCharacterMarker_%s" % marker_id
	_local_marker_button.accessibility_name = display_name
	_local_marker_button.accessibility_description = "Your current position in %s. Activate to reveal %s." % [_area_name, display_name]
	_local_marker_button.set_meta("map_marker_id", marker_id)
	_local_marker_button.set_meta("map_normalized_position", _local_marker_normalized_position)
	_local_marker_button.show()
	if appearance_changed:
		# Supersede a pending wardrobe render if the provider changed.
		_local_marker_portrait.remove_meta(Thumbnail.REQUEST)
		var painted: Variant = _local_marker_appearance.get("portrait")
		if painted is Texture2D:
			_local_marker_portrait.texture = painted
		else:
			_local_marker_portrait.texture = null
			Thumbnail.load_into(_local_marker_portrait, _local_marker_appearance, true)
	if identity_changed:
		_local_marker_tapped = false
		if _local_marker_focused and _local_marker_button.has_focus():
			_local_marker_focused = false
	if appearance_changed or identity_changed:
		_wire_focus_routes()
		_update_waypoint_tooltip()


func _clear_local_marker() -> void:
	_local_marker_id = &""
	_local_marker_name = ""
	_local_marker_appearance.clear()
	_local_marker_normalized_position = Vector2(-1.0, -1.0)
	_local_marker_mouse_hovered = false
	_local_marker_focused = false
	_local_marker_tapped = false
	if _local_marker_button != null:
		_local_marker_button.hide()
	if _local_marker_connector != null:
		_local_marker_connector.hide()
	_update_waypoint_tooltip()


func _refresh_companion_markers() -> bool:
	if not _companion_marker_provider.is_valid():
		return _clear_companion_markers()
	var supplied: Variant = _companion_marker_provider.call()
	if not supplied is Array:
		return _clear_companion_markers()
	var snapshots: Array[Dictionary] = []
	for value: Variant in supplied:
		if value is Dictionary:
			snapshots.append(value)
	snapshots.sort_custom(func(first: Dictionary, second: Dictionary) -> bool:
		return String(first.get("id", "")) < String(second.get("id", ""))
	)
	var seen: Dictionary[StringName, bool] = {}
	var changed := false
	for snapshot: Dictionary in snapshots:
		var marker_id := StringName(snapshot.get("id", &""))
		var display_name := str(snapshot.get("display_name", "")).strip_edges()
		var appearance: Variant = snapshot.get("appearance", {})
		var position: Variant = snapshot.get("position", Vector3.ZERO)
		if marker_id.is_empty() or not String(marker_id).begins_with("companion_") \
				or display_name.is_empty() or not appearance is Dictionary \
				or appearance.is_empty() or not position is Vector3:
			continue
		seen[marker_id] = true
		var normalized_position := world_position_to_map_position(position)
		var is_new := not _companion_markers.has(marker_id)
		var marker: Dictionary = _companion_markers.get(marker_id, {})
		if is_new:
			marker = _create_companion_marker(marker_id)
		var appearance_changed: bool = is_new or appearance != marker.get("appearance", {})
		var identity_changed: bool = is_new or display_name != String(marker.get("display_name", ""))
		var old_position: Vector2 = marker.get("normalized_position", Vector2(-1.0, -1.0))
		var position_changed: bool = is_new or not normalized_position.is_equal_approx(old_position)
		var button := marker["button"] as Button
		if appearance_changed:
			marker["appearance"] = appearance.duplicate(true)
			Thumbnail.load_into(marker["portrait"] as TextureRect, marker["appearance"], true)
		if identity_changed:
			marker["display_name"] = display_name
			button.accessibility_name = display_name
			button.accessibility_description = "Current position of %s in %s. Activate to reveal their name." % [display_name, _area_name]
		if position_changed:
			marker["normalized_position"] = normalized_position
		button.set_meta("map_marker_id", marker_id)
		button.set_meta("map_normalized_position", marker["normalized_position"])
		button.show()
		_companion_markers[marker_id] = marker
		changed = changed or is_new or appearance_changed or identity_changed or position_changed
	for marker_id: StringName in _companion_markers.keys():
		if not seen.has(marker_id):
			_clear_companion_marker(marker_id)
			changed = true
	return changed


func _create_companion_marker(marker_id: StringName) -> Dictionary:
	var connector := Line2D.new()
	connector.name = "MapCharacterMarkerLeader_%s" % marker_id
	connector.default_color = COMPANION_MARKER_COLOR
	connector.width = 2.0
	connector.antialiased = true
	connector.z_index = 3
	connector.hide()
	_world_map.add_child(connector)

	var button := Button.new()
	button.name = "MapCharacterMarker_%s" % marker_id
	button.size = CHARACTER_MARKER_SIZE
	button.text = ""
	button.flat = false
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.z_index = 6
	button.tooltip_text = ""
	button.accessibility_description = "Current companion position in %s." % _area_name
	button.set_meta("map_marker_id", marker_id)
	button.set_meta("map_normalized_position", Vector2(-1.0, -1.0))
	button.add_theme_stylebox_override("normal", _character_marker_style(
		Color("#fff1dc"), COMPANION_MARKER_COLOR, 3
	))
	button.add_theme_stylebox_override("hover", _character_marker_style(
		Color("#fff4ce"), COMPANION_MARKER_HIGHLIGHT, 4
	))
	button.add_theme_stylebox_override("pressed", _character_marker_style(
		Color("#f4c9b7"), Color("#247560"), 4
	))
	button.add_theme_stylebox_override("disabled", _character_marker_style(
		Color("#eaded4"), Color("#b7c9c1"), 1
	))
	var focus_style := _character_marker_style(Color.TRANSPARENT, Color("#fff2a9"), 4)
	focus_style.draw_center = false
	button.add_theme_stylebox_override("focus", focus_style)
	_world_map.add_child(button)

	var ring := Panel.new()
	ring.name = "CompanionRing"
	ring.position = Vector2(-3.0, -3.0)
	ring.size = CHARACTER_MARKER_SIZE + Vector2(6.0, 6.0)
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ring_style := StyleBoxFlat.new()
	ring_style.bg_color = Color.TRANSPARENT
	ring_style.draw_center = false
	ring_style.border_color = COMPANION_MARKER_COLOR
	ring_style.set_border_width_all(3)
	ring_style.set_corner_radius_all(99)
	ring.add_theme_stylebox_override("panel", ring_style)
	button.add_child(ring)

	var portrait := TextureRect.new()
	portrait.name = "Portrait"
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var mask := ShaderMaterial.new()
	mask.shader = preload("res://ui/menu/atlas/atlas_portrait_mask.gdshader")
	portrait.material = mask
	button.add_child(portrait)
	portrait.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	portrait.offset_left = 8.0
	portrait.offset_top = 8.0
	portrait.offset_right = -8.0
	portrait.offset_bottom = -8.0

	button.pressed.connect(_on_companion_marker_pressed.bind(marker_id))
	button.focus_entered.connect(_on_companion_marker_focus_entered.bind(marker_id))
	button.focus_exited.connect(_on_companion_marker_focus_exited.bind(marker_id))
	button.mouse_entered.connect(_on_companion_marker_mouse_entered.bind(marker_id))
	button.mouse_exited.connect(_on_companion_marker_mouse_exited.bind(marker_id))
	return {
		"id": marker_id,
		"display_name": "",
		"appearance": {},
		"normalized_position": Vector2(-1.0, -1.0),
		"button": button,
		"portrait": portrait,
		"connector": connector,
	}


func _clear_companion_markers() -> bool:
	if _companion_markers.is_empty():
		return false
	for marker_id: StringName in _companion_markers.keys():
		_clear_companion_marker(marker_id)
	return true


func _clear_companion_marker(marker_id: StringName) -> void:
	var marker: Dictionary = _companion_markers.get(marker_id, {})
	if marker.is_empty():
		return
	var button := marker.get("button") as Button
	var connector := marker.get("connector") as Line2D
	var had_focus := button != null and button.has_focus()
	if _hovered_companion_marker_id == marker_id:
		_hovered_companion_marker_id = &""
	if _focused_companion_marker_id == marker_id:
		_focused_companion_marker_id = &""
	if _tapped_companion_marker_id == marker_id:
		_tapped_companion_marker_id = &""
	_companion_markers.erase(marker_id)
	if button != null:
		button.hide()
		button.focus_mode = Control.FOCUS_NONE
		button.queue_free()
	if connector != null:
		connector.hide()
		connector.queue_free()
	if had_focus and _map_viewport != null and _interaction_active:
		_map_viewport.grab_focus()
	_update_waypoint_tooltip()


func _rebuild_pin_buttons() -> void:
	for pin: Button in _pin_buttons.values():
		pin.free()
	_pin_buttons.clear()
	_pin_bodies.clear()
	_pin_outlines.clear()
	_pin_rings.clear()
	_pin_dots.clear()
	_pin_kinds.clear()
	_normalized_waypoint_points.clear()
	for waypoint: Dictionary in _waypoints:
		var waypoint_id := StringName(waypoint.get("id", &""))
		if waypoint_id.is_empty():
			continue
		var label := String(waypoint.get("label", String(waypoint_id)))
		var kind := StringName(waypoint.get("kind", &"travel" if _travel_callable.is_valid() else &"landmark"))
		var pin := _make_pin_button(waypoint_id, label)
		_pin_kinds[waypoint_id] = kind
		_world_map.add_child(pin)
		_pin_buttons[waypoint_id] = pin
	_wire_focus_routes()


func _make_pin_button(waypoint_id: StringName, label: String) -> Button:
	var pin := Button.new()
	pin.name = "MapWaypointPin_%s" % waypoint_id
	pin.text = ""
	pin.flat = true
	pin.focus_mode = Control.FOCUS_ALL
	pin.mouse_filter = Control.MOUSE_FILTER_STOP
	pin.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	pin.z_index = 4
	# The custom tooltip is clamped to the map window; retain the name for assistive UI.
	pin.tooltip_text = ""
	pin.clip_contents = false
	_set_accessibility_name(pin, label)
	var empty := StyleBoxEmpty.new()
	for state in [&"normal", &"hover", &"pressed", &"disabled"]:
		pin.add_theme_stylebox_override(state, empty)
	var focus_style := StyleBoxFlat.new()
	focus_style.bg_color = Color.TRANSPARENT
	focus_style.border_color = Color("#fff8e8")
	focus_style.set_border_width_all(2)
	focus_style.set_corner_radius_all(25)
	pin.add_theme_stylebox_override(&"focus", focus_style)
	pin.size = Vector2(52, 56)
	pin.set_meta("waypoint_id", waypoint_id)
	pin.set_meta("map_normalized_position", Vector2(-1.0, -1.0))

	var ring := Panel.new()
	ring.name = "PinRing"
	ring.position = Vector2(13, 15)
	ring.size = Vector2(26, 26)
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring.add_theme_stylebox_override("panel", _marker_ring_style(PIN_NORMAL))
	pin.add_child(ring)

	var dot := Panel.new()
	dot.name = "PinDot"
	dot.position = Vector2(20, 22)
	dot.size = Vector2(12, 12)
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dot.add_theme_stylebox_override("panel", _marker_dot_style(PIN_NORMAL))
	pin.add_child(dot)

	var body := Polygon2D.new()
	body.name = "PinBody"
	body.polygon = PackedVector2Array([
		Vector2(26, 28), Vector2(18, 21), Vector2(12, 15), Vector2(10, 9),
		Vector2(12, 5), Vector2(17, 2), Vector2(26, 0), Vector2(35, 2),
		Vector2(40, 5), Vector2(42, 9), Vector2(40, 15), Vector2(34, 21),
	])
	body.color = PIN_ACTIVE
	body.visible = false
	pin.add_child(body)

	var outline := Line2D.new()
	outline.name = "PinOutline"
	outline.points = PackedVector2Array([
		Vector2(26, 28), Vector2(18, 21), Vector2(12, 15), Vector2(10, 9),
		Vector2(12, 5), Vector2(17, 2), Vector2(26, 0), Vector2(35, 2),
		Vector2(40, 5), Vector2(42, 9), Vector2(40, 15), Vector2(34, 21),
		Vector2(26, 28),
	])
	outline.width = 2.5
	outline.default_color = PIN_PAPER
	outline.visible = false
	pin.add_child(outline)

	pin.pressed.connect(_select_waypoint.bind(waypoint_id))
	pin.focus_entered.connect(_reveal_focused_pin.bind(waypoint_id))
	pin.focus_entered.connect(_on_pin_focus_entered.bind(waypoint_id))
	pin.focus_exited.connect(_on_pin_focus_exited.bind(waypoint_id))
	pin.mouse_entered.connect(_on_pin_mouse_entered.bind(waypoint_id))
	pin.mouse_exited.connect(_on_pin_mouse_exited.bind(waypoint_id))
	_pin_bodies[waypoint_id] = body
	_pin_outlines[waypoint_id] = outline
	_pin_rings[waypoint_id] = ring
	_pin_dots[waypoint_id] = dot
	return pin


func _marker_ring_style(color: Color) -> StyleBoxFlat:
	var style := _make_panel_style(Color(color, 0.2), Color(color, 0.84), 2, 99)
	return style


func _marker_dot_style(color: Color) -> StyleBoxFlat:
	return _make_panel_style(color, Color.TRANSPARENT, 0, 99)


func _layout_map() -> void:
	if _map_viewport == null:
		return
	var map_bounds: Rect2
	if _mobile:
		map_bounds = Rect2(116.0, 102.0, 734.0, 234.0)
		_heading.position = Vector2(170.0, 66.0)
		_heading.size = Vector2(260.0, 33.0)
		_heading.add_theme_font_size_override("font_size", 22)
		_selected_waypoint_label.add_theme_font_size_override("font_size", 15)
		_travel_button.add_theme_font_size_override("font_size", 16)
		_zoom_label.add_theme_font_size_override("font_size", 12)
		_waypoint_tooltip_label.add_theme_font_size_override("font_size", 15)
	else:
		map_bounds = Rect2(144.0, 186.0, 943.0, 391.0)
		_heading.position = Vector2(243.0, 118.0)
		_heading.size = Vector2(320.0, 34.0)
		_heading.add_theme_font_size_override("font_size", 30)
		_selected_waypoint_label.add_theme_font_size_override("font_size", 18)
		_travel_button.add_theme_font_size_override("font_size", 22)
		_zoom_label.add_theme_font_size_override("font_size", 14)
		_waypoint_tooltip_label.add_theme_font_size_override("font_size", 17)

	_map_frame.position = map_bounds.position
	_map_frame.size = map_bounds.size
	_map_viewport.position = Vector2(3.0, 3.0)
	_map_viewport.size = map_bounds.size - Vector2(6.0, 6.0)
	_map_cloud_cover.position = Vector2.ZERO
	_map_cloud_cover.size = _map_viewport.size
	_world_map.size = _map_viewport.size
	_map_rect = _fit_world_bounds(_geometry, _map_viewport.size)
	_map_image.position = _map_rect.position
	_map_image.size = _map_rect.size
	_book_crease.position = Vector2(_map_viewport.size.x * 0.5 - 1.0, 0.0)
	_book_crease.size = Vector2(2.0, _map_viewport.size.y)
	if _mobile:
		_selection_card.position = Vector2(449.0, 121.0)
		_selection_card.size = Vector2(206.0, 96.0)
		_selected_waypoint_label.position = Vector2(7.0, 3.0)
		_selected_waypoint_label.size = Vector2(192.0, 38.0)
		_travel_button.position = Vector2(34.0, 43.0)
		_travel_button.size = Vector2(138.0, 48.0)
		_selection_note.position = Vector2(8.0, 42.0)
		_selection_note.size = Vector2(190.0, 43.0)
		_zoom_control.position = Vector2(661.0, 75.0)
		_zoom_control.size = Vector2(52.0, 144.0)
		_zoom_plus_label.position = Vector2(3.0, 0.0)
		_zoom_plus_label.size = Vector2(46.0, 20.0)
		_zoom_slider.position = Vector2(2.0, 20.0)
		_zoom_slider.size = Vector2(48.0, 82.0)
		_zoom_minus_label.position = Vector2(3.0, 98.0)
		_zoom_minus_label.size = Vector2(46.0, 20.0)
		_zoom_label.position = Vector2(2.0, 120.0)
		_zoom_label.size = Vector2(48.0, 18.0)
	else:
		_selection_card.position = Vector2(664.0, 240.0)
		_selection_card.size = Vector2(211.0, 120.0)
		_selected_waypoint_label.position = Vector2(8.0, 6.0)
		_selected_waypoint_label.size = Vector2(195.0, 50.0)
		_travel_button.position = Vector2(23.0, 71.0)
		_travel_button.size = Vector2(165.0, 42.0)
		_selection_note.position = Vector2(9.0, 58.0)
		_selection_note.size = Vector2(193.0, 48.0)
		_zoom_control.position = Vector2(886.0, 158.0)
		_zoom_control.size = Vector2(46.0, 202.0)
		_zoom_plus_label.position = Vector2(3.0, 1.0)
		_zoom_plus_label.size = Vector2(40.0, 24.0)
		_zoom_slider.position = Vector2(4.0, 25.0)
		_zoom_slider.size = Vector2(38.0, 130.0)
		_zoom_minus_label.position = Vector2(3.0, 154.0)
		_zoom_minus_label.size = Vector2(40.0, 22.0)
		_zoom_label.position = Vector2(-3.0, 178.0)
		_zoom_label.size = Vector2(52.0, 20.0)
	_zoom_slider_focus_outline.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_zoom_slider_focus_outline.offset_left = -4.0
	_zoom_slider_focus_outline.offset_top = -3.0
	_zoom_slider_focus_outline.offset_right = 4.0
	_zoom_slider_focus_outline.offset_bottom = 3.0
	_zoom_slider.custom_minimum_size = _zoom_slider.size
	_layout_pin_positions()
	_apply_map_transform()
	_update_zoom_controls()
	_update_waypoint_tooltip()
	_wire_focus_routes()


func _fit_world_bounds(geometry: LevelMapGeometry, available_size: Vector2) -> Rect2:
	if geometry == null or geometry.bounds_xz.size.x <= 0.0 or geometry.bounds_xz.size.y <= 0.0:
		return Rect2(Vector2.ZERO, available_size)
	var bounds_size := geometry.bounds_xz.size
	var fit_scale := minf(available_size.x / bounds_size.x, available_size.y / bounds_size.y)
	var image_size := bounds_size * fit_scale
	return Rect2((available_size - image_size) * 0.5, image_size)


func _layout_pin_positions() -> void:
	if _world_map == null:
		return
	_normalized_waypoint_points.clear()
	var counter_scale := Vector2.ONE / maxf(_map_zoom, 0.001)
	for waypoint: Dictionary in _waypoints:
		var waypoint_id := StringName(waypoint.get("id", &""))
		var pin := _pin_buttons.get(waypoint_id) as Button
		if pin == null:
			continue
		var world_position: Vector3 = waypoint.get("position", Vector3.ZERO)
		var normalized := world_position_to_map_position(world_position)
		_normalized_waypoint_points[waypoint_id] = normalized
		pin.scale = counter_scale
		pin.position = _map_rect.position + normalized * _map_rect.size - pin.size * counter_scale * 0.5
		pin.set_meta("map_normalized_position", normalized)
	_layout_character_markers()


func _layout_character_markers() -> void:
	if _world_map == null or _map_viewport == null:
		return
	var occupied_marker_rects: Array[Rect2] = []
	if _local_marker_button != null and not _local_marker_id.is_empty():
		_layout_character_marker(
			_local_marker_button,
			_local_marker_connector,
			_local_marker_normalized_position,
			occupied_marker_rects,
			false,
			PIN_ACTIVE
		)
	var marker_ids := _sorted_companion_marker_ids()
	for marker_index in marker_ids.size():
		var marker_id := marker_ids[marker_index]
		var marker: Dictionary = _companion_markers[marker_id]
		_layout_character_marker(
			marker["button"] as Button,
			marker["connector"] as Line2D,
			marker["normalized_position"],
			occupied_marker_rects,
			true,
			COMPANION_MARKER_COLOR,
			marker_index
		)
	_wire_focus_routes()


func _layout_character_marker(
	button: Button,
	connector: Line2D,
	normalized_position: Vector2,
	occupied_marker_rects: Array[Rect2],
	is_companion: bool,
	leader_color: Color,
	marker_index: int = 0
) -> void:
	if button == null or connector == null:
		return
	button.show()
	button.z_index = 6 + marker_index if is_companion else 5
	var counter_scale := Vector2.ONE / maxf(_map_zoom, 0.001)
	button.scale = counter_scale
	var anchor_map := _map_rect.position + normalized_position * _map_rect.size
	var anchor_viewport := _world_map.position + anchor_map * _map_zoom
	var half_size := button.size * 0.5
	var clip_bounds := Rect2(Vector2.ZERO, _map_viewport.size)
	button.focus_mode = Control.FOCUS_ALL
	if not clip_bounds.has_point(anchor_viewport):
		button.position = anchor_map - half_size * counter_scale
		connector.hide()
		return

	var offsets: Array[Vector2] = [
		Vector2.ZERO,
		Vector2(56.0, 0.0), Vector2(-56.0, 0.0),
		Vector2(0.0, -60.0), Vector2(0.0, 60.0),
		Vector2(56.0, -60.0), Vector2(-56.0, -60.0),
		Vector2(56.0, 60.0), Vector2(-56.0, 60.0),
		Vector2(96.0, 0.0), Vector2(-96.0, 0.0),
		Vector2(0.0, -96.0), Vector2(0.0, 96.0),
		Vector2(68.0, -68.0), Vector2(-68.0, -68.0),
		Vector2(68.0, 68.0), Vector2(-68.0, 68.0),
		Vector2(132.0, 0.0), Vector2(-132.0, 0.0),
		Vector2(0.0, -132.0), Vector2(0.0, 132.0),
	]
	var selected_center := anchor_viewport
	var found_clear := false
	# Optional, normalised artwork bounds. Prefer a free spot over blank
	# paper. Never lose a reachable button to a decorative constraint.
	var ink: Array[Rect2] = []
	if _geometry != null and _geometry.has_meta(&"marker_clearance"):
		for box: Rect2 in _geometry.get_meta(&"marker_clearance"):
			var centre := _map_rect.position + box.position * _map_rect.size
			ink.append(Rect2(_world_map.position + centre * _map_zoom, box.size * _map_rect.size * _map_zoom))
	for offset: Vector2 in offsets:
		var candidate := anchor_viewport + offset
		var candidate_rect := Rect2(candidate - half_size, button.size)
		if not clip_bounds.encloses(candidate_rect) or not _rect_clear_of_overlays(candidate_rect):
			continue
		var overlaps_pin := false
		for pin: Button in _pin_buttons.values():
			if _pin_rect_in_viewport(pin).intersects(candidate_rect):
				overlaps_pin = true
				break
		if overlaps_pin:
			continue
		var overlaps_marker := false
		for marker_rect: Rect2 in occupied_marker_rects:
			if marker_rect.intersects(candidate_rect):
				overlaps_marker = true
				break
		if overlaps_marker:
			continue
		if not found_clear:
			selected_center = candidate
			found_clear = true
		var on_drawing := false
		for mark: Rect2 in ink:
			if mark.intersects(candidate_rect):
				on_drawing = true
				break
		if not on_drawing:
			selected_center = candidate
			break
	if not found_clear:
		button.hide()
		button.focus_mode = Control.FOCUS_NONE
		connector.hide()
		return
	var map_center := (selected_center - _world_map.position) / maxf(_map_zoom, 0.001)
	button.position = map_center - half_size * counter_scale
	connector.default_color = leader_color
	connector.points = PackedVector2Array([anchor_map, map_center])
	connector.width = 2.0 / maxf(_map_zoom, 0.001)
	connector.visible = selected_center.distance_to(anchor_viewport) > 4.0
	occupied_marker_rects.append(Rect2(selected_center - half_size, button.size))


func _sorted_companion_marker_ids() -> Array[StringName]:
	var ids: Array[StringName] = []
	for marker_id: StringName in _companion_markers.keys():
		ids.append(marker_id)
	ids.sort()
	return ids


func _wire_focus_routes() -> void:
	if _zoom_slider == null or _travel_button == null:
		return
	var companion_ids := _sorted_companion_marker_ids()
	var pins: Array[Button] = []
	for waypoint: Dictionary in _waypoints:
		var pin := _pin_buttons.get(StringName(waypoint.get("id", &""))) as Button
		if pin != null:
			pins.append(pin)
	for index in pins.size():
		var pin := pins[index]
		var previous: Control = pins[index - 1] if index > 0 else (_map_tab_focus if _map_tab_focus != null else pin)
		var tab_next: Control = pins[index + 1] if index + 1 < pins.size() else _first_character_marker_after_pins()
		var directional_next: Control = pins[index + 1] if index + 1 < pins.size() else _zoom_slider
		pin.focus_previous = pin.get_path_to(previous)
		pin.focus_next = pin.get_path_to(tab_next)
		pin.focus_neighbor_left = pin.get_path_to(previous)
		pin.focus_neighbor_right = pin.get_path_to(directional_next)
		pin.focus_neighbor_top = pin.get_path_to(previous)
		pin.focus_neighbor_bottom = pin.get_path_to(directional_next)
	if _has_focusable_local_marker():
		var marker_previous: Control = pins.back() if not pins.is_empty() else (_map_tab_focus if _map_tab_focus != null else _zoom_slider)
		var marker_next: Control = _first_focusable_companion_marker()
		if marker_next == null:
			marker_next = _zoom_slider
		_local_marker_button.focus_previous = _local_marker_button.get_path_to(marker_previous)
		_local_marker_button.focus_next = _local_marker_button.get_path_to(marker_next)
		_local_marker_button.focus_neighbor_left = _local_marker_button.get_path_to(marker_previous)
		_local_marker_button.focus_neighbor_right = _local_marker_button.get_path_to(marker_next)
		_local_marker_button.focus_neighbor_top = _local_marker_button.get_path_to(marker_previous)
		_local_marker_button.focus_neighbor_bottom = _local_marker_button.get_path_to(marker_next)
	for index in companion_ids.size():
		var marker_id := companion_ids[index]
		var marker_button := _companion_markers[marker_id]["button"] as Button
		if marker_button == null or marker_button.focus_mode == Control.FOCUS_NONE:
			continue
		var previous_marker: Control
		if index > 0:
			previous_marker = _previous_focusable_companion_marker(companion_ids, index)
		if previous_marker == null:
			if _has_focusable_local_marker():
				previous_marker = _local_marker_button
			elif not pins.is_empty():
				previous_marker = pins.back()
			elif _map_tab_focus != null:
				previous_marker = _map_tab_focus
			else:
				previous_marker = marker_button
		var next_marker: Control = _next_focusable_companion_marker(companion_ids, index)
		if next_marker == null:
			next_marker = _zoom_slider
		marker_button.focus_previous = marker_button.get_path_to(previous_marker)
		marker_button.focus_next = marker_button.get_path_to(next_marker)
		marker_button.focus_neighbor_left = marker_button.get_path_to(previous_marker)
		marker_button.focus_neighbor_right = marker_button.get_path_to(next_marker)
		marker_button.focus_neighbor_top = marker_button.get_path_to(previous_marker)
		marker_button.focus_neighbor_bottom = marker_button.get_path_to(next_marker)
	var previous_to_slider: Control = _map_tab_focus if _map_tab_focus != null else _zoom_slider
	if not pins.is_empty():
		previous_to_slider = pins.back()
	if _has_focusable_local_marker():
		previous_to_slider = _local_marker_button
	var last_companion := _last_focusable_companion_marker(companion_ids)
	if last_companion != null:
		previous_to_slider = last_companion
	_zoom_slider.focus_previous = _zoom_slider.get_path_to(previous_to_slider)
	_zoom_slider.focus_next = _zoom_slider.get_path_to(_travel_button)
	_zoom_slider.focus_neighbor_top = _zoom_slider.get_path_to(previous_to_slider)
	_zoom_slider.focus_neighbor_left = _zoom_slider.get_path_to(previous_to_slider)
	_zoom_slider.focus_neighbor_right = _zoom_slider.get_path_to(_travel_button)
	_travel_button.focus_previous = _travel_button.get_path_to(_zoom_slider)
	_travel_button.focus_next = _travel_button.get_path_to(_resume_focus) if _resume_focus != null else _travel_button.get_path_to(_travel_button)
	_travel_button.focus_neighbor_top = _travel_button.get_path_to(_zoom_slider)
	_travel_button.focus_neighbor_left = _travel_button.get_path_to(_zoom_slider)
	if _resume_focus != null:
		_travel_button.focus_neighbor_bottom = _travel_button.get_path_to(_resume_focus)
		_travel_button.focus_next = _travel_button.get_path_to(_resume_focus)
	var after_slider: Control = _travel_button if not _travel_button.disabled else _resume_focus
	if after_slider != null:
		_zoom_slider.focus_next = _zoom_slider.get_path_to(after_slider)
		_zoom_slider.focus_neighbor_right = _zoom_slider.get_path_to(after_slider)


func _has_focusable_local_marker() -> bool:
	return _local_marker_id != &"" and _local_marker_button != null \
		and _local_marker_button.focus_mode == Control.FOCUS_ALL


func _first_character_marker_after_pins() -> Control:
	if _has_focusable_local_marker():
		return _local_marker_button
	var companion := _first_focusable_companion_marker()
	return companion if companion != null else _zoom_slider


func _first_focusable_companion_marker() -> Control:
	for marker_id: StringName in _sorted_companion_marker_ids():
		var button := _companion_markers[marker_id]["button"] as Button
		if button != null and button.focus_mode != Control.FOCUS_NONE:
			return button
	return null


func _last_focusable_companion_marker(marker_ids: Array[StringName]) -> Control:
	for index in range(marker_ids.size() - 1, -1, -1):
		var button := _companion_markers[marker_ids[index]]["button"] as Button
		if button != null and button.focus_mode != Control.FOCUS_NONE:
			return button
	return null


func _previous_focusable_companion_marker(marker_ids: Array[StringName], from_index: int) -> Control:
	for index in range(from_index - 1, -1, -1):
		var button := _companion_markers[marker_ids[index]]["button"] as Button
		if button != null and button.focus_mode != Control.FOCUS_NONE:
			return button
	return null


func _next_focusable_companion_marker(marker_ids: Array[StringName], from_index: int) -> Control:
	for index in range(from_index + 1, marker_ids.size()):
		var button := _companion_markers[marker_ids[index]]["button"] as Button
		if button != null and button.focus_mode != Control.FOCUS_NONE:
			return button
	return null


func _select_pin_at_screen_position(screen_position: Vector2) -> void:
	var marker_ids := _sorted_companion_marker_ids()
	marker_ids.reverse()
	for marker_id: StringName in marker_ids:
		var companion_button := _companion_markers[marker_id]["button"] as Button
		if companion_button == null or not companion_button.visible:
			continue
		var companion_local := companion_button.get_global_transform_with_canvas().affine_inverse() * screen_position
		if Rect2(Vector2.ZERO, companion_button.size).has_point(companion_local):
			_tapped_companion_marker_id = marker_id
			_local_marker_tapped = false
			_update_waypoint_tooltip()
			return
	if _local_marker_button != null and _local_marker_button.visible:
		var marker_local := _local_marker_button.get_global_transform_with_canvas().affine_inverse() * screen_position
		if Rect2(Vector2.ZERO, _local_marker_button.size).has_point(marker_local):
			_local_marker_tapped = true
			_tapped_companion_marker_id = &""
			_update_waypoint_tooltip()
			return
	_local_marker_tapped = false
	_tapped_companion_marker_id = &""
	var selected_id: StringName = &""
	var selected_distance := INF
	for waypoint: Dictionary in _waypoints:
		var waypoint_id := StringName(waypoint.get("id", &""))
		var pin := _pin_buttons.get(waypoint_id) as Button
		if pin == null:
			continue
		var pin_local := pin.get_global_transform_with_canvas().affine_inverse() * screen_position
		if not Rect2(Vector2.ZERO, pin.size).has_point(pin_local):
			continue
		var distance := pin_local.distance_to(pin.size * 0.5)
		if distance < selected_distance:
			selected_id = waypoint_id
			selected_distance = distance
	if selected_id != &"":
		_select_waypoint(selected_id)
	else:
		_update_waypoint_tooltip()


func _reveal_focused_pin(waypoint_id: StringName) -> void:
	var pin := _pin_buttons.get(waypoint_id) as Button
	if pin == null:
		return
	_reveal_focused_map_control(pin)


func _reveal_focused_local_marker() -> void:
	if _local_marker_button == null or _local_marker_id.is_empty():
		return
	_reveal_focused_map_control(_local_marker_button)


func _reveal_focused_map_control(control: Control) -> void:
	var control_rect := _pin_rect_in_viewport(control)
	var margin := 8.0
	var safe_bounds := Rect2(Vector2.ONE * margin, _map_viewport.size - Vector2.ONE * (margin * 2.0))
	var base_target := control_rect.position
	base_target.x = clampf(base_target.x, safe_bounds.position.x, safe_bounds.end.x - control_rect.size.x)
	base_target.y = clampf(base_target.y, safe_bounds.position.y, safe_bounds.end.y - control_rect.size.y)
	var targets: Array[Vector2] = [base_target]
	for overlay_rect in _active_overlay_rects():
		var current_target_rect := Rect2(base_target, control_rect.size)
		if not current_target_rect.intersects(overlay_rect):
			continue
		targets.append(Vector2(base_target.x, overlay_rect.position.y - margin - control_rect.size.y))
		targets.append(Vector2(overlay_rect.position.x - margin - control_rect.size.x, base_target.y))
		targets.append(Vector2(overlay_rect.end.x + margin, base_target.y))
		targets.append(Vector2(base_target.x, overlay_rect.end.y + margin))

	var best_scroll := _map_scroll
	var best_distance := INF
	var has_best := false
	_update_map_scroll_limits()
	for target in targets:
		target.x = clampf(target.x, safe_bounds.position.x, safe_bounds.end.x - control_rect.size.x)
		target.y = clampf(target.y, safe_bounds.position.y, safe_bounds.end.y - control_rect.size.y)
		var requested_delta := target - control_rect.position
		var candidate_scroll := Vector2(
			clampf(_map_scroll.x - requested_delta.x / maxf(_map_zoom, 0.001), 0.0, _map_scroll_max.x),
			clampf(_map_scroll.y - requested_delta.y / maxf(_map_zoom, 0.001), 0.0, _map_scroll_max.y)
		)
		var realized_delta := -((candidate_scroll - _map_scroll) * _map_zoom)
		var realized_rect := Rect2(control_rect.position + realized_delta, control_rect.size)
		if not safe_bounds.encloses(realized_rect) or not _rect_clear_of_overlays(realized_rect):
			continue
		var distance := candidate_scroll.distance_to(_map_scroll)
		if distance < best_distance:
			best_scroll = candidate_scroll
			best_distance = distance
			has_best = true
	if has_best and best_scroll.distance_to(_map_scroll) > 0.01:
		_set_map_scroll_position(best_scroll)
	elif not has_best and not safe_bounds.encloses(control_rect):
		var clamp_delta := base_target - control_rect.position
		_set_map_scroll_position(_map_scroll - clamp_delta / maxf(_map_zoom, 0.001))


func _pin_rect_in_viewport(pin: Control) -> Rect2:
	var viewport_inverse := _map_viewport.get_global_transform_with_canvas().affine_inverse()
	var pin_transform := pin.get_global_transform_with_canvas()
	var top_left := viewport_inverse * (pin_transform * Vector2.ZERO)
	var bottom_right := viewport_inverse * (pin_transform * pin.size)
	return Rect2(top_left, bottom_right - top_left)


func _active_overlay_rects() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	if _selection_card.visible:
		rects.append(Rect2(_selection_card.position, _selection_card.size))
	if _zoom_control.visible:
		rects.append(Rect2(_zoom_control.position, _zoom_control.size))
	return rects


func _rect_clear_of_overlays(rect: Rect2) -> bool:
	for overlay_rect in _active_overlay_rects():
		if rect.intersects(overlay_rect):
			return false
	return true


func _update_selection() -> void:
	for waypoint: Dictionary in _waypoints:
		var waypoint_id := StringName(waypoint.get("id", &""))
		var label := String(waypoint.get("label", String(waypoint_id)))
		var selected := waypoint_id == _selected_id
		var pin := _pin_buttons.get(waypoint_id) as Button
		if pin == null:
			continue
		pin.accessibility_description = "%s%s" % [label, ", selected" if selected else ""]
		if selected:
			_selected_waypoint_label.text = label
			_set_accessibility_name(_selected_waypoint_label, label)
	if _selected_id.is_empty():
		_selected_waypoint_label.text = "Choose an area"
		_set_accessibility_name(_selected_waypoint_label, "No practice area selected")
		_selection_card.hide()
		_travel_button.visible = true
		_travel_button.disabled = true
		_travel_button.accessibility_description = "Select a practice area before travelling."
	else:
		_selection_card.show()
		var selected_kind := _get_waypoint_kind(_selected_id)
		var can_travel := selected_kind == &"travel" and _travel_callable.is_valid()
		_selection_note.visible = selected_kind == &"return"
		_travel_button.text = "Travel" if can_travel else ""
		_travel_button.visible = can_travel
		_travel_button.disabled = not can_travel
		_travel_button.accessibility_description = "Travel to %s and resume the game." % _selected_waypoint_label.text if can_travel else "Informational map marker."
	_update_marker_visuals()
	_update_waypoint_tooltip()
	_update_zoom_controls()
	_wire_focus_routes()


func _update_zoom_controls() -> void:
	if _zoom_label == null or _zoom_slider == null:
		return
	_zoom_label.text = "%d%%" % roundi(_map_zoom * 100.0)
	_zoom_slider.set_value_no_signal(_map_zoom)


func _update_marker_visuals() -> void:
	for waypoint: Dictionary in _waypoints:
		var waypoint_id := StringName(waypoint.get("id", &""))
		var selected := waypoint_id == _selected_id
		var highlighted := waypoint_id == _hovered_id or waypoint_id == _focused_id
		var marker_color := _pin_color(waypoint_id, highlighted)
		var ring := _pin_rings.get(waypoint_id) as Panel
		var dot := _pin_dots.get(waypoint_id) as Panel
		var body := _pin_bodies.get(waypoint_id) as Polygon2D
		var outline := _pin_outlines.get(waypoint_id) as Line2D
		if ring != null:
			ring.visible = not selected
			ring.add_theme_stylebox_override("panel", _marker_ring_style(marker_color))
		if dot != null:
			dot.visible = not selected
			dot.add_theme_stylebox_override("panel", _marker_dot_style(marker_color))
		if body != null:
			body.visible = selected
			body.color = _pin_color(waypoint_id, true)
		if outline != null:
			outline.visible = selected
			outline.default_color = _pin_color(waypoint_id, true).lightened(0.5)


func _pin_color(waypoint_id: StringName, highlighted: bool) -> Color:
	var kind := StringName(_pin_kinds.get(waypoint_id, &"landmark"))
	match kind:
		&"return":
			return Color("#68a897") if highlighted else Color("#94c8b1")
		&"landmark":
			return Color("#d49e4f") if highlighted else Color("#e4c27b")
		&"checkpoint":
			return Color("#7869b4") if highlighted else Color("#a69ad5")
		_:
			return PIN_ACTIVE if highlighted else PIN_NORMAL


func _get_waypoint_kind(waypoint_id: StringName) -> StringName:
	for waypoint: Dictionary in _waypoints:
		if StringName(waypoint.get("id", &"")) == waypoint_id:
			return StringName(waypoint.get("kind", &"travel" if _travel_callable.is_valid() else &"landmark"))
	return &"landmark"


func _update_waypoint_tooltip() -> void:
	if not _interaction_active:
		_waypoint_tooltip.hide()
		return
	if _local_marker_name != "" and _local_marker_mouse_hovered:
		_layout_character_tooltip()
		return
	if _companion_markers.has(_hovered_companion_marker_id):
		_layout_companion_marker_tooltip(_hovered_companion_marker_id)
		return
	if _hovered_id != "":
		_layout_waypoint_tooltip(_hovered_id)
		return
	if _local_marker_name != "" and (_local_marker_focused or _local_marker_tapped):
		_layout_character_tooltip()
		return
	if _companion_markers.has(_focused_companion_marker_id) \
			or _companion_markers.has(_tapped_companion_marker_id):
		var marker_id := _focused_companion_marker_id \
			if _companion_markers.has(_focused_companion_marker_id) else _tapped_companion_marker_id
		_layout_companion_marker_tooltip(marker_id)
		return
	if _focused_id.is_empty() or _focused_id == _selected_id:
		_waypoint_tooltip.hide()
		return
	_layout_waypoint_tooltip(_focused_id)


func _layout_waypoint_tooltip(waypoint_id: StringName) -> void:
	var pin := _pin_buttons.get(waypoint_id) as Button
	if pin == null or _map_viewport.size.x <= 0.0 or _map_viewport.size.y <= 0.0:
		_waypoint_tooltip.hide()
		return
	var title := String(waypoint_id)
	for waypoint: Dictionary in _waypoints:
		if StringName(waypoint.get("id", &"")) == waypoint_id:
			title = String(waypoint.get("label", title))
			break
	_layout_map_tooltip(title, get_pin_tip_screen(waypoint_id))


func _layout_character_tooltip() -> void:
	if _local_marker_button == null or not _local_marker_button.visible:
		_waypoint_tooltip.hide()
		return
	_layout_map_tooltip(
		_local_marker_name,
		get_local_marker_screen_position(_local_marker_id),
		CHARACTER_MARKER_SIZE.y * 0.5 + 8.0
	)


func _layout_companion_marker_tooltip(marker_id: StringName) -> void:
	var marker: Dictionary = _companion_markers.get(marker_id, {})
	var button := marker.get("button") as Button
	if marker.is_empty() or button == null or not button.visible:
		_waypoint_tooltip.hide()
		return
	var anchor := button.get_global_transform_with_canvas() * (button.size * 0.5)
	_layout_map_tooltip(
		String(marker.get("display_name", "")),
		anchor,
		CHARACTER_MARKER_SIZE.y * 0.5 + 8.0
	)


func _layout_map_tooltip(
	title: String, anchor_screen_position: Vector2, anchor_clearance: float = 12.0
) -> void:
	if _map_viewport.size.x <= 0.0 or _map_viewport.size.y <= 0.0:
		_waypoint_tooltip.hide()
		return
	var font_size := 15 if _mobile else 17
	var max_width := minf(220.0 if _mobile else 270.0, _map_viewport.size.x - 24.0)
	var text_width := JOURNAL_FONT.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x
	var tooltip_width := clampf(text_width + 24.0, 112.0, max_width)
	var inner_width := tooltip_width - 18.0
	var wrapped := text_width > inner_width
	var rows := 2.0 if wrapped else 1.0
	var tooltip_height := ceilf(JOURNAL_FONT.get_height(font_size) * rows) + 12.0
	_waypoint_tooltip.size = Vector2(tooltip_width, tooltip_height)
	_waypoint_tooltip_label.add_theme_font_size_override("font_size", font_size)
	_waypoint_tooltip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrapped else TextServer.AUTOWRAP_OFF
	_waypoint_tooltip_label.text = title
	_waypoint_tooltip_label.position = Vector2(9.0, 6.0)
	_waypoint_tooltip_label.size = Vector2(inner_width, tooltip_height - 12.0)
	var anchor := _screen_to_viewport(anchor_screen_position)
	var candidates := [
		Vector2(anchor.x - tooltip_width * 0.5, anchor.y - tooltip_height - anchor_clearance),
		Vector2(anchor.x - tooltip_width * 0.5, anchor.y + anchor_clearance),
		Vector2(anchor.x - tooltip_width - anchor_clearance, anchor.y - tooltip_height * 0.5),
		Vector2(anchor.x + anchor_clearance, anchor.y - tooltip_height * 0.5),
	]
	var margin := 8.0
	var chosen := Vector2(
		clampf(candidates[0].x, margin, _map_viewport.size.x - tooltip_width - margin),
		clampf(candidates[0].y, margin, _map_viewport.size.y - tooltip_height - margin)
	)
	var found_clear := false
	for candidate in candidates:
		var clamped := Vector2(
			clampf(candidate.x, margin, _map_viewport.size.x - tooltip_width - margin),
			clampf(candidate.y, margin, _map_viewport.size.y - tooltip_height - margin)
		)
		if _rect_clear_of_overlays(Rect2(clamped, _waypoint_tooltip.size)):
			chosen = clamped
			found_clear = true
			break
	if not found_clear:
		chosen.y = clampf(anchor.y - tooltip_height - margin, margin, _map_viewport.size.y - tooltip_height - margin)
	_waypoint_tooltip.position = chosen
	_waypoint_tooltip.show()


func _on_pin_mouse_entered(waypoint_id: StringName) -> void:
	_hovered_id = waypoint_id
	_update_marker_visuals()
	_update_waypoint_tooltip()


func _on_pin_mouse_exited(waypoint_id: StringName) -> void:
	if _hovered_id == waypoint_id:
		_hovered_id = &""
	_update_marker_visuals()
	_update_waypoint_tooltip()


func _on_pin_focus_entered(waypoint_id: StringName) -> void:
	_focused_id = waypoint_id
	_local_marker_tapped = false
	_tapped_companion_marker_id = &""
	_update_marker_visuals()
	_update_waypoint_tooltip()


func _on_pin_focus_exited(waypoint_id: StringName) -> void:
	if _focused_id == waypoint_id:
		_focused_id = &""
	_update_marker_visuals()
	_update_waypoint_tooltip()


func _on_travel_pressed() -> void:
	if _selected_id.is_empty() or not _travel_callable.is_valid():
		return
	if bool(_travel_callable.call(_selected_id)):
		travel_accepted.emit()


func _on_local_marker_pressed() -> void:
	_local_marker_tapped = true
	_tapped_companion_marker_id = &""
	_update_waypoint_tooltip()


func _on_local_marker_focus_entered() -> void:
	_local_marker_focused = true
	_focused_companion_marker_id = &""
	_reveal_focused_local_marker()
	_update_waypoint_tooltip()


func _on_local_marker_focus_exited() -> void:
	_local_marker_focused = false
	_update_waypoint_tooltip()


func _on_local_marker_mouse_entered() -> void:
	_local_marker_mouse_hovered = true
	_update_waypoint_tooltip()


func _on_local_marker_mouse_exited() -> void:
	_local_marker_mouse_hovered = false
	_update_waypoint_tooltip()


func _on_companion_marker_pressed(marker_id: StringName) -> void:
	if not _companion_markers.has(marker_id):
		return
	_tapped_companion_marker_id = marker_id
	_local_marker_tapped = false
	_update_waypoint_tooltip()


func _on_companion_marker_focus_entered(marker_id: StringName) -> void:
	if not _companion_markers.has(marker_id):
		return
	_focused_companion_marker_id = marker_id
	_local_marker_tapped = false
	_tapped_companion_marker_id = &""
	var button := _companion_markers[marker_id]["button"] as Control
	_reveal_focused_map_control(button)
	_update_waypoint_tooltip()


func _on_companion_marker_focus_exited(marker_id: StringName) -> void:
	if _focused_companion_marker_id == marker_id:
		_focused_companion_marker_id = &""
	_update_waypoint_tooltip()


func _on_companion_marker_mouse_entered(marker_id: StringName) -> void:
	if not _companion_markers.has(marker_id):
		return
	_hovered_companion_marker_id = marker_id
	_update_waypoint_tooltip()


func _on_companion_marker_mouse_exited(marker_id: StringName) -> void:
	if _hovered_companion_marker_id == marker_id:
		_hovered_companion_marker_id = &""
	_update_waypoint_tooltip()


func _select_waypoint(waypoint_id: StringName) -> void:
	if not _has_waypoint(waypoint_id):
		return
	_selected_id = waypoint_id
	_local_marker_tapped = false
	_tapped_companion_marker_id = &""
	_update_selection()
	var pin := _pin_buttons.get(waypoint_id) as Button
	if pin != null and pin.has_focus():
		_reveal_focused_pin(waypoint_id)


func _on_zoom_slider_changed(value: float) -> void:
	var center := _map_viewport.size * 0.5
	_zoom_at_view_point(value, center, center)


func _handle_mouse_button(event: InputEventMouseButton) -> void:
	var local_position := _screen_to_viewport(event.position)
	var over_overlay := _is_gui_overlay_position(local_position)
	if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		if not event.pressed or over_overlay \
				or not Rect2(Vector2.ZERO, _map_viewport.size).has_point(local_position):
			return
		var wheel_amount := event.factor if event.factor > 0.0 else 1.0
		var zoom_step := pow(WHEEL_ZOOM_STEP, wheel_amount)
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_step = 1.0 / zoom_step
		_zoom_at_view_point(_map_zoom * zoom_step, local_position, local_position)
		get_viewport().set_input_as_handled()
		return
	if event.button_index != MOUSE_BUTTON_LEFT:
		return
	if event.pressed:
		if event.canceled or over_overlay \
				or not Rect2(Vector2.ZERO, _map_viewport.size).has_point(local_position):
			return
		_mouse_down = true
		_mouse_dragging = false
		_mouse_press_local = local_position
		_mouse_scroll_at_press = _map_scroll
		return
	if not _mouse_down:
		return
	if _mouse_dragging or event.canceled:
		_cancel_pressed_pins()
		get_viewport().set_input_as_handled()
	_mouse_down = false
	_mouse_dragging = false


func _handle_mouse_motion(event: InputEventMouseMotion) -> void:
	if not _mouse_down:
		return
	var local_position := _screen_to_viewport(event.position)
	var delta := local_position - _mouse_press_local
	if not _mouse_dragging and delta.length() >= DRAG_THRESHOLD:
		_mouse_dragging = true
		_local_marker_tapped = false
		_tapped_companion_marker_id = &""
		_map_viewport.grab_focus()
		_cancel_pressed_pins()
	if not _mouse_dragging:
		return
	_set_map_scroll_position(_mouse_scroll_at_press - delta / maxf(_map_zoom, 0.001))
	get_viewport().set_input_as_handled()


func _is_gui_overlay_position(local_position: Vector2) -> bool:
	if _zoom_control != null and _zoom_control.visible \
			and Rect2(_zoom_control.position, _zoom_control.size).has_point(local_position):
		return true
	return _selection_card != null and _selection_card.visible \
		and Rect2(_selection_card.position, _selection_card.size).has_point(local_position)


func _begin_pinch(first_id: int, second_id: int) -> void:
	var first: Dictionary = _raw_touches[first_id]
	var second: Dictionary = _raw_touches[second_id]
	_pinch_active = true
	_pinch_pair_ids = Vector2i(first_id, second_id)
	var first_position: Vector2 = first["position"]
	var second_position: Vector2 = second["position"]
	_pinch_previous_midpoint = (first_position + second_position) * 0.5
	_pinch_previous_distance = first_position.distance_to(second_position)
	_pinch_has_distance_baseline = _pinch_previous_distance >= MIN_PINCH_DISTANCE
	_cancel_pressed_pins()
	_mouse_down = false
	_mouse_dragging = false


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
	var previous_local := _screen_to_viewport(_pinch_previous_midpoint)
	var midpoint_local := _screen_to_viewport(midpoint)
	var map_anchor := _viewport_to_map_local(previous_local)
	var new_zoom := _map_zoom
	if _pinch_has_distance_baseline:
		new_zoom = _map_zoom * maxf(distance, 1.0) / maxf(_pinch_previous_distance, 1.0)
	else:
		_pinch_has_distance_baseline = distance >= MIN_PINCH_DISTANCE
	_zoom_at_map_anchor(new_zoom, map_anchor, midpoint_local)
	_pinch_previous_midpoint = midpoint
	_pinch_previous_distance = distance


func _zoom_at_view_point(value: float, old_view_point: Vector2, new_view_point: Vector2) -> void:
	_zoom_at_map_anchor(value, _viewport_to_map_local(old_view_point), new_view_point)


func _zoom_at_map_anchor(value: float, map_anchor: Vector2, view_point: Vector2) -> void:
	_map_zoom = clampf(value, MIN_ZOOM, MAX_ZOOM)
	_update_map_scroll_limits()
	var next_scroll := map_anchor - view_point / maxf(_map_zoom, 0.001)
	_set_map_scroll_position(next_scroll)


func _viewport_to_map_local(view_point: Vector2) -> Vector2:
	var screen_position := _map_viewport.get_global_transform_with_canvas() * view_point
	return _world_map.get_global_transform_with_canvas().affine_inverse() * screen_position


func _screen_to_viewport(screen_position: Vector2) -> Vector2:
	return _map_viewport.get_global_transform_with_canvas().affine_inverse() * screen_position


func _set_map_scroll_position(value: Vector2) -> void:
	_update_map_scroll_limits()
	_map_scroll = Vector2(
		clampf(value.x, 0.0, _map_scroll_max.x),
		clampf(value.y, 0.0, _map_scroll_max.y)
	)
	_apply_map_transform()


func _update_map_scroll_limits() -> void:
	if _map_viewport == null or _world_map == null or _world_map.size == Vector2.ZERO:
		_map_scroll_max = Vector2.ZERO
		return
	_map_scroll_max = Vector2(
		maxf(0.0, _world_map.size.x - _map_viewport.size.x / maxf(_map_zoom, 0.001)),
		maxf(0.0, _world_map.size.y - _map_viewport.size.y / maxf(_map_zoom, 0.001))
	)


func _apply_map_transform() -> void:
	if _world_map == null or _map_viewport == null:
		return
	_update_map_scroll_limits()
	_world_map.scale = Vector2.ONE * _map_zoom
	_world_map.position = -_map_scroll * _map_zoom
	_layout_pin_positions()
	_update_zoom_controls()
	_update_waypoint_tooltip()


func _reset_map_view() -> void:
	_map_zoom = MIN_ZOOM
	_map_scroll = Vector2.ZERO
	_apply_map_transform()


func _cancel_pressed_pins() -> void:
	for pin: Button in _pin_buttons.values():
		pin.set_pressed_no_signal(false)
	if _local_marker_button != null:
		_local_marker_button.set_pressed_no_signal(false)
	for marker: Dictionary in _companion_markers.values():
		var button := marker.get("button") as Button
		if button != null:
			button.set_pressed_no_signal(false)


func _clear_touch_tracking() -> void:
	_raw_touches.clear()
	_pinch_active = false
	_pinch_pair_ids = Vector2i(-1, -1)
	_pinch_previous_midpoint = Vector2.ZERO
	_pinch_previous_distance = 0.0
	_pinch_has_distance_baseline = false


func _set_accessibility_name(control: Control, name: String) -> void:
	for property in control.get_property_list():
		if StringName(property.get("name", "")) == &"accessibility_name":
			control.set("accessibility_name", name)
			return


func _has_waypoint(waypoint_id: StringName) -> bool:
	for waypoint: Dictionary in _waypoints:
		if StringName(waypoint.get("id", &"")) == waypoint_id:
			return true
	return false
