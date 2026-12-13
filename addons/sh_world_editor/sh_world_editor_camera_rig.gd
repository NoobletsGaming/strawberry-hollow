class_name ShWorldEditorCameraRig
extends Node3D
## Orbit camera whose pivot is the current world focus point.

signal focus_changed(world_position: Vector3)
signal top_view_changed(enabled: bool)

const DEFAULT_MIN_DISTANCE := 6.0
const DEFAULT_MAX_DISTANCE := 512.0
const DEFAULT_ELEVATION_MIN := 10.0
const DEFAULT_ELEVATION_MAX := 85.0
const TOP_VIEW_ELEVATION := 89.5
const PIXELS_PER_DEGREE := 0.25

@onready var camera: Camera3D = $Camera3D

var min_distance: float = DEFAULT_MIN_DISTANCE
var max_distance: float = DEFAULT_MAX_DISTANCE
var distance: float = 48.0
var yaw_degrees: float = 0.0
var elevation_degrees: float = 48.0
var focus_point: Vector3 = Vector3.ZERO
var _top_view: bool = false
var _saved_yaw_degrees: float = 0.0
var _saved_elevation_degrees: float = 48.0


func _ready() -> void:
	set_as_top_level(true)
	if camera == null:
		camera = Camera3D.new()
		camera.name = "Camera3D"
		add_child(camera)
	_sync_transform()


func configure_zoom(minimum: float, initial: float, maximum: float) -> void:
	min_distance = maxf(minimum, 0.25)
	max_distance = maxf(maximum, min_distance + 1.0)
	distance = clampf(initial, min_distance, max_distance)
	_sync_transform()


func set_focus_point(world_position: Vector3) -> void:
	if not world_position.is_finite():
		return
	focus_point = world_position
	global_position = world_position
	focus_changed.emit(world_position)


func orbit_by_pixels(relative: Vector2) -> void:
	rotate_around_target(
		-deg_to_rad(relative.x * PIXELS_PER_DEGREE),
		deg_to_rad(relative.y * PIXELS_PER_DEGREE)
	)


func rotate_around_target(yaw_delta_radians: float, elevation_delta_radians: float = 0.0) -> void:
	if _top_view:
		return
	yaw_degrees = wrapf(yaw_degrees + rad_to_deg(yaw_delta_radians), -360.0, 360.0)
	elevation_degrees = clampf(
		elevation_degrees + rad_to_deg(elevation_delta_radians),
		DEFAULT_ELEVATION_MIN,
		DEFAULT_ELEVATION_MAX
	)
	_sync_transform()


func pan_screen_delta(relative: Vector2) -> bool:
	var viewport := camera.get_viewport() if camera != null else null
	if viewport == null:
		return false
	var center := viewport.get_visible_rect().size * 0.5
	return pan_between_screen_positions(center, center + relative)


func pan_between_screen_positions(from_position: Vector2, to_position: Vector2) -> bool:
	if camera == null or not is_instance_valid(camera):
		return false
	var from_world := _intersect_focus_plane(from_position)
	var to_world := _intersect_focus_plane(to_position)
	if from_world == null or to_world == null:
		return false
	var delta: Vector3 = from_world - to_world
	delta.y = 0.0
	if delta.is_zero_approx():
		return true
	set_focus_point(focus_point + delta)
	return true


func zoom_by_factor(distance_factor: float) -> void:
	if not is_finite(distance_factor) or distance_factor <= 0.0:
		return
	distance = clampf(distance * distance_factor, min_distance, max_distance)
	_sync_transform()


func set_top_view(enabled: bool) -> void:
	if _top_view == enabled:
		return
	if enabled:
		_saved_yaw_degrees = yaw_degrees
		_saved_elevation_degrees = elevation_degrees
		_top_view = true
		elevation_degrees = TOP_VIEW_ELEVATION
	else:
		_top_view = false
		yaw_degrees = _saved_yaw_degrees
		elevation_degrees = _saved_elevation_degrees
	_sync_transform()
	top_view_changed.emit(_top_view)


func toggle_top_view() -> bool:
	set_top_view(not _top_view)
	return _top_view


func is_top_view() -> bool:
	return _top_view


func _sync_transform() -> void:
	global_position = focus_point
	global_rotation = Vector3(0.0, deg_to_rad(yaw_degrees), 0.0)
	if camera == null:
		return
	var elevation := deg_to_rad(elevation_degrees)
	camera.position = Vector3(0.0, sin(elevation) * distance, cos(elevation) * distance)
	camera.rotation = Vector3(-deg_to_rad(elevation_degrees), 0.0, 0.0)


func _intersect_focus_plane(screen_position: Vector2) -> Variant:
	if camera == null:
		return null
	var ray_origin := camera.project_ray_origin(screen_position)
	var ray_direction := camera.project_ray_normal(screen_position)
	if absf(ray_direction.y) < 0.0001:
		return null
	var distance_along_ray := (focus_point.y - ray_origin.y) / ray_direction.y
	if distance_along_ray < 0.0:
		return null
	return ray_origin + ray_direction * distance_along_ray
