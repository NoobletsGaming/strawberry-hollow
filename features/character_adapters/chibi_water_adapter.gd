class_name ChibiWaterAdapter
extends Node
## Samples game water volumes and requests collision-resolved swimming from the
## character motor. This adapter owns water control only while _swimming is true.

const START_FLOOR_DEPTH := 1.0
const EXIT_FLOOR_DEPTH := 0.81
const START_WET_DEPTH := 0.92
const BANK_CONTACT_TOLERANCE := 0.045
const SURFACE_TOLERANCE := 0.10
const WADING_SPEED := 1.70
const MAX_SWIM_SPEED := 2.30
const MAX_VERTICAL_SPEED := 1.65
const DIVE_KICK_TIME := 0.26
const YAW_LIMIT := 8.6
const MAX_ENTRY_SINK_SPEED := 2.8
const WORLD_MASK := 1

var _character: ShCharacter3D
var _presenter: ChibiAnimationPresenter
var _input_source: ChibiPlayer
var _traversal: ShTraversalController
var _busy_check: Callable
var _water: WaterBody3D
var _swimming := false
var _mantle_handoff := false
var _mantle_retry := 0.0
var _entry_velocity := Vector3.ZERO
var _entry_velocity_pending := false
var _surface_swimming := false
var _wet_depth := 0.0
var _floor_depth := 0.0
var _surface_y := 0.0
var _surface_weight := 0.0
var _tread_weight := 0.0
var _kick_time := 0.0
var _pitch := 0.0
var _yaw_rate := 0.0
var _dive_pose := 0.0
var _rise_pose := 0.0
var _glide_pose := 0.0
var _ripple_clock := 0.0
var _bubble_clock := 0.0
var _ripple_side := false
var _camera: Camera3D
var _camera_water: WaterBody3D
var _original_environment: Environment
var _dry_environment: Environment
var _water_environment: Environment
var _camera_weight := 0.0
var _camera_color := Color(0.10, 0.56, 0.64)
var _camera_visibility := 20.0


func _init() -> void:
	# The player samples controls first, then water queues the motor's step.
	process_physics_priority = -20
	process_priority = 20


func bind(
	character: ShCharacter3D,
	presenter: ChibiAnimationPresenter = null,
	input_source: ChibiPlayer = null,
	busy_check: Callable = Callable(),
	traversal: ShTraversalController = null
) -> bool:
	unbind()
	if not is_instance_valid(character):
		return false
	_character = character
	_presenter = presenter
	_input_source = input_source
	_traversal = traversal
	_busy_check = busy_check
	set_physics_process(true)
	set_process(true)
	return true


func unbind() -> void:
	reset()
	_character = null
	_presenter = null
	_input_source = null
	_traversal = null
	_busy_check = Callable()
	set_physics_process(false)
	set_process(false)


func reset() -> void:
	if is_instance_valid(_character):
		if _swimming and _character.is_external_control_active():
			_character.end_external_control(_character.velocity)
		_character.clear_external_speed_cap()
	if is_instance_valid(_presenter):
		_presenter.clear_water_presentation()
	if is_instance_valid(_input_source):
		_input_source.clear_camera_ceiling()
	_restore_camera()
	_water = null
	_swimming = false
	_mantle_handoff = false
	_mantle_retry = 0.0
	_wet_depth = 0.0
	_floor_depth = 0.0
	_surface_y = 0.0
	_reset_swim_values()


func get_active_water() -> WaterBody3D:
	return _water if is_instance_valid(_water) else null


func get_water_state() -> Dictionary:
	return {
		"in_water": is_instance_valid(_water),
		"swimming": _swimming,
		"mantle_handoff": _mantle_handoff,
		"wet_depth": _wet_depth,
		"floor_depth": _floor_depth,
		"surface_y": _surface_y,
	}


func _exit_tree() -> void:
	unbind()


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_character) or not _character.is_inside_tree():
		return
	_mantle_retry = maxf(0.0, _mantle_retry - delta)
	# Reset or another controller may have taken the motor since the last tick.
	if _swimming and not _character.is_external_control_active():
		_swimming = false
		_reset_swim_values()
	if _mantle_handoff:
		if is_instance_valid(_traversal) and _traversal.is_traversal_active():
			# The traversal owns movement and hands while the mask stays fitted.
			_publish()
			return
		_mantle_handoff = false
		# Resume the ordinary wet-depth stow rule even if another owner is busy.
		_publish()
	var busy := (_busy_check.is_valid() and bool(_busy_check.call())) \
		or (_character.is_external_control_active() and not _swimming)
	if busy:
		if _swimming or is_instance_valid(_water):
			reset()
		return
	var body := WaterBody3D.find_at(_character, _character.global_position, get_active_water(), SURFACE_TOLERANCE)
	if body != _water:
		_water = body
		_ripple_clock = 0.0
		_bubble_clock = 0.0
	if not is_instance_valid(body):
		if _swimming:
			_end_swim()
		_character.clear_external_speed_cap()
		_wet_depth = 0.0
		_floor_depth = 0.0
		_surface_y = 0.0
		_publish()
		_update_camera_ceiling()
		return

	_surface_y = body.get_surface_height_at(_character.global_position)
	_wet_depth = _surface_y - _character.global_position.y
	_floor_depth = _probe_floor_depth(body)
	if _swimming and _floor_depth < EXIT_FLOOR_DEPTH \
			and (_character.is_on_floor() or _floor_depth - _wet_depth <= BANK_CONTACT_TOLERANCE):
		_end_swim()
	elif not _swimming and not _character.is_external_control_active():
		var locomotion := _character.get_locomotion_state_key()
		if locomotion in [ShCharacter3D.GROUNDED_KEY, ShCharacter3D.AIRBORNE_KEY] \
				and _floor_depth >= START_FLOOR_DEPTH and _wet_depth >= START_WET_DEPTH:
			_begin_swim(body)

	if _swimming:
		_character.clear_external_speed_cap()
		if not _try_bank_mantle(body):
			_swim_step(body, delta)
	else:
		var weight := smoothstep(0.12, 0.80, _wet_depth)
		if weight > 0.001:
			var dry_speed := maxf(_character.jog_speed, 0.0)
			_character.set_external_speed_cap(lerpf(dry_speed, minf(dry_speed, WADING_SPEED), weight))
		else:
			_character.clear_external_speed_cap()
		_tick_wade_ripples(body, delta)
	_publish()
	_update_camera_ceiling()


func _probe_floor_depth(body: WaterBody3D) -> float:
	var max_depth := body.get_max_depth_at(_character.global_position)
	var world := _character.get_world_3d()
	if world == null:
		return max_depth
	# Start near the feet to avoid treating a submerged roof as a floor.
	var p := _character.global_position
	var origin := Vector3(p.x, minf(_surface_y - 0.03, p.y + 0.08), p.z)
	var end := Vector3(p.x, _surface_y - max_depth - 0.10, p.z)
	var query := PhysicsRayQueryParameters3D.create(origin, end, WORLD_MASK, [_character.get_rid()])
	query.hit_from_inside = true
	var hit := world.direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return max_depth
	var hit_position: Vector3 = hit.get("position", origin)
	if not body.contains_horizontal(hit_position):
		return max_depth
	return clampf(body.get_surface_height_at(hit_position) - hit_position.y, 0.0, body.get_max_depth_at(hit_position))


func _begin_swim(body: WaterBody3D) -> void:
	var entry_velocity := _character.velocity
	entry_velocity.y = maxf(entry_velocity.y, -MAX_ENTRY_SINK_SPEED)
	if not _character.begin_external_control(false):
		return
	# The motor retains collision authority. Queue the entry velocity immediately.
	_entry_velocity = entry_velocity
	_entry_velocity_pending = true
	_swimming = true
	_surface_swimming = body.ceiling_below_surface <= 0.0 \
		and _character.get_capsule_center_world().y > _surface_y - 0.55
	_surface_weight = 1.0 - smoothstep(0.14, 0.52, _surface_y - _character.get_capsule_center_world().y) \
		if _surface_swimming else 0.0
	_tread_weight = 1.0 - smoothstep(0.10, 1.15, Vector2(entry_velocity.x, entry_velocity.z).length())
	body.emit_ripple(_character.get_capsule_center_world(), 0.85)


func _end_swim() -> void:
	if _swimming and is_instance_valid(_character) and _character.is_external_control_active():
		_character.end_external_control(_character.velocity)
	_swimming = false
	_reset_swim_values()


## Transfer control only for a supported, clear landing above the open surface.
## The traversal controller validates its own offer and owns the entire mantle.
func _try_bank_mantle(body: WaterBody3D) -> bool:
	if _mantle_retry > 0.0 or not is_instance_valid(_traversal) or not _traversal.enabled \
			or body.ceiling_below_surface > 0.0 or not _character.is_on_wall() \
			or _character.get_capsule_center_world().y < _surface_y - 0.55 \
			or not is_instance_valid(_input_source) or not _input_source.is_rise_held():
		return false
	var direction := _character.get_intent_direction()
	if direction.length_squared() < 0.04:
		return false
	var offer := _traversal.probe.probe(_character, direction, _traversal.collision_mask, false, true)
	if not offer.is_valid() or offer.kind != ShTraversalOffer.Kind.MANTLE \
			or offer.top_point_world.y < _surface_y - 0.12:
		return false
	var velocity := _character.velocity
	if not _character.end_external_control(velocity):
		return false
	if _traversal.try_vault_or_mantle(direction, false, true):
		_swimming = false
		_mantle_handoff = true
		_water = null
		_wet_depth = 0.0
		_floor_depth = 0.0
		_surface_y = 0.0
		_reset_swim_values()
		if is_instance_valid(_input_source):
			_input_source.set_camera_ceiling()
		return true
	# A traversal cooldown or higher-priority owner may reject the offer.
	# Resume swimming without restarting the gear or emitting another splash.
	_mantle_retry = 0.25
	if _character.begin_external_control(false):
		_entry_velocity = velocity
		_entry_velocity_pending = true
	else:
		_swimming = false
		return true
	return false


func _reset_swim_values() -> void:
	_entry_velocity = Vector3.ZERO
	_entry_velocity_pending = false
	_surface_swimming = false
	_surface_weight = 0.0
	_tread_weight = 0.0
	_kick_time = 0.0
	_pitch = 0.0
	_yaw_rate = 0.0
	_dive_pose = 0.0
	_rise_pose = 0.0
	_glide_pose = 0.0
	_ripple_clock = 0.0
	_bubble_clock = 0.0
	_ripple_side = false


func _swim_step(body: WaterBody3D, delta: float) -> void:
	var wish := _character.get_intent_direction()
	var rise := is_instance_valid(_input_source) and _input_source.is_rise_held()
	var dive := not rise and is_instance_valid(_input_source) and _input_source.is_dive_held()
	var open_water := body.ceiling_below_surface <= 0.0
	var center_y := _character.get_capsule_center_world().y
	var surface_h := _surface_y - 0.04
	if not open_water:
		_surface_swimming = false
	elif dive and _surface_swimming:
		_surface_swimming = false
		_kick_time = DIVE_KICK_TIME
	if rise:
		_kick_time = 0.0
		if open_water and center_y >= surface_h - 0.16:
			_surface_swimming = true
	var kick := _kick_time / DIVE_KICK_TIME
	var current := body.get_current_at(_character.global_position)
	var current_horizontal := Vector3(current.x, 0.0, current.z)
	var velocity := _entry_velocity if _entry_velocity_pending else _character.velocity
	_entry_velocity_pending = false
	var relative := Vector3(velocity.x, 0.0, velocity.z) - current_horizontal
	var horizontal := current_horizontal + _steer_swim(wish, delta, relative)
	var vertical := 0.0
	if not open_water and rise:
		var half_height := center_y - _character.global_position.y
		var headroom := body.get_volume_ceiling_height_at(_character.global_position) - (center_y + half_height) - 0.04
		vertical = clampf(headroom * 5.0, -0.65, MAX_VERTICAL_SPEED)
	elif _surface_swimming or rise:
		vertical = clampf((surface_h - center_y) * 4.8, -0.75, MAX_VERTICAL_SPEED)
	elif dive:
		vertical = -MAX_VERTICAL_SPEED
	elif kick > 0.0:
		vertical = -MAX_VERTICAL_SPEED * smoothstep(0.0, 1.0, kick)
	if _floor_depth < EXIT_FLOOR_DEPTH and not dive and kick <= 0.0:
		vertical = lerpf(vertical, -0.60, 1.0 - smoothstep(0.58, EXIT_FLOOR_DEPTH, _floor_depth))
	_kick_time = maxf(0.0, _kick_time - delta)
	var response := 11.0 if rise or _surface_swimming else 8.5
	var target := Vector3(horizontal.x, lerpf(velocity.y, vertical, 1.0 - exp(-response * delta)), horizontal.z)
	var facing := _update_heading(wish, relative, delta)
	# Facing and collision are resolved by the motor.
	_character.step_external_velocity(target, facing)
	_update_pose(body, relative, wish.length(), rise, dive, kick, current_horizontal.length_squared() > 0.000001, delta)


func _steer_swim(wish: Vector3, delta: float, relative: Vector3) -> Vector3:
	var speed := relative.length()
	var strength := wish.length()
	if strength <= 0.05:
		return relative.move_toward(Vector3.ZERO, (5.0 + speed * 1.35) * delta)
	var direction := wish / strength
	var forward_speed := relative.dot(direction)
	var lateral := relative - direction * forward_speed
	var target_speed := strength * MAX_SWIM_SPEED
	if forward_speed < 0.0 and -forward_speed < 19.5 * delta:
		forward_speed = minf(target_speed, 8.6 * (delta + forward_speed / 19.5))
	else:
		forward_speed = move_toward(forward_speed, target_speed, (19.5 if forward_speed < 0.0 else 8.6) * delta)
	lateral = lateral.move_toward(Vector3.ZERO, 11.0 * delta)
	return (direction * forward_speed + lateral).limit_length(maxf(speed, MAX_SWIM_SPEED))


func _update_heading(wish: Vector3, horizontal: Vector3, delta: float) -> Vector3:
	var yaw := _character.global_rotation.y
	var goal := yaw
	if wish.length_squared() > 0.0025:
		goal = atan2(-wish.x, -wish.z)
		var speed := horizontal.length()
		if speed > 0.12:
			var course := atan2(-horizontal.x, -horizontal.z)
			var turn := angle_difference(course, goal)
			goal -= turn * 0.62 * smoothstep(0.12, 1.75, speed) * (1.0 - smoothstep(1.1, 2.55, absf(turn)))
	elif horizontal.length_squared() > 0.09:
		goal += clampf(angle_difference(goal, atan2(-horizontal.x, -horizontal.z)), -0.64, 0.64)
	var rate := clampf(angle_difference(yaw, goal) * 13.0, -YAW_LIMIT, YAW_LIMIT)
	_yaw_rate = lerpf(_yaw_rate, rate, 1.0 - exp(-20.0 * delta))
	# Do not write the actor transform. Pass the next heading to its motor.
	return Vector3.FORWARD.rotated(Vector3.UP, yaw + _yaw_rate * delta)


func _update_pose(body: WaterBody3D, relative: Vector3, input_strength: float, rise: bool, dive: bool, kick: float, current_active: bool, delta: float) -> void:
	var center_depth := _surface_y - _character.get_capsule_center_world().y
	var near_surface := 1.0 - smoothstep(0.14, 0.52, center_depth)
	var surface_target := 0.0
	if body.ceiling_below_surface <= 0.0:
		if _surface_swimming or rise:
			surface_target = near_surface
		elif dive or kick > 0.0:
			surface_target = near_surface * (1.0 - _dive_pose)
	_surface_weight = lerpf(_surface_weight, surface_target, 1.0 - exp(-8.0 * delta))
	var speed := relative.length()
	var drive := maxf(input_strength, maxf(1.0 if rise or dive else 0.0, kick))
	var idle_target := 1.0 - smoothstep(0.10, 1.13, maxf(speed, maxf(input_strength, kick) * 0.38))
	_tread_weight = lerpf(_tread_weight, idle_target, 1.0 - exp(-8.0 * delta))
	var blend := 1.0 - exp(-11.0 * delta)
	_glide_pose = lerpf(_glide_pose, smoothstep(0.17, 1.10, speed) * (1.0 - smoothstep(0.05, 0.40, drive)), blend)
	_dive_pose = lerpf(_dive_pose, maxf(kick, 0.54 if dive else 0.0), blend)
	var vertical := 0.0 if current_active and not rise and not dive and kick <= 0.0 else _character.velocity.y
	_rise_pose = lerpf(_rise_pose, smoothstep(0.12, 1.04, vertical) if rise else 0.0, blend)
	var submerged_pitch := clampf(rad_to_deg(atan2(vertical, maxf(0.65, speed))) - 15.0 * _dive_pose, -58.0, 49.0)
	var surface_pitch := -lerpf(13.0, 19.0, _glide_pose) * smoothstep(0.14, 1.25, speed)
	_pitch = lerpf(_pitch, lerpf(submerged_pitch, surface_pitch, _surface_weight), 1.0 - exp(-9.0 * delta))
	_ripple_clock -= delta
	_bubble_clock -= delta
	if _surface_weight > 0.5 and _ripple_clock <= 0.0 and speed > 0.15:
		_ripple_side = not _ripple_side
		var side := _character.global_basis.x * (0.25 if _ripple_side else -0.25)
		body.emit_ripple(_character.get_capsule_center_world() + side, 0.55)
		_ripple_clock = 0.35
	if _bubble_clock <= 0.0 and _surface_weight < 0.5 and is_instance_valid(_presenter):
		var outlet := _presenter.get_snorkel_outlet_world()
		if outlet.is_finite() and body.emit_bubble(outlet):
			_bubble_clock = lerpf(0.65, 0.18, clampf(_character.velocity.length() / MAX_SWIM_SPEED, 0.0, 1.0))


func _tick_wade_ripples(body: WaterBody3D, delta: float) -> void:
	_ripple_clock -= delta
	if not _character.is_on_floor() or _ripple_clock > 0.0:
		return
	var speed := Vector2(_character.velocity.x, _character.velocity.z).length()
	if speed > 0.15:
		var weight := smoothstep(0.12, 0.80, _wet_depth)
		body.emit_ripple(_character.global_position, lerpf(0.26, 0.49, weight))
		if _wet_depth > 0.28:
			body.emit_ripple(_character.get_capsule_center_world(), lerpf(0.45, 0.96, weight))
		_ripple_clock = 0.025 if _wet_depth < 0.18 else clampf(0.65 / speed, 0.15, 0.45)
	elif _wet_depth > 0.35:
		body.emit_ripple(_character.global_position, 0.22)
		_ripple_clock = 0.48


func _publish() -> void:
	if not is_instance_valid(_presenter):
		return
	_presenter.set_water_presentation({
		"in_water": is_instance_valid(_water),
		"swimming": _swimming,
		"gear_fitted": _mantle_handoff,
		"wet_depth": _wet_depth,
		"wade_weight": smoothstep(0.20, 0.55, _wet_depth) if not _swimming else 0.0,
		"surface_y": _surface_y,
		"surface_weight": _surface_weight,
		"tread_weight": _tread_weight,
		"pitch_degrees": _pitch,
		"speed": Vector2(_character.velocity.x, _character.velocity.z).length() / MAX_SWIM_SPEED,
		"turn": _yaw_rate / YAW_LIMIT,
		"dive": _dive_pose,
		"rise": _rise_pose,
		"glide": _glide_pose,
	})


func _update_camera_ceiling() -> void:
	if not is_instance_valid(_input_source):
		return
	var body := get_active_water()
	if body != null and body.ceiling_below_surface > 0.0:
		_input_source.set_camera_ceiling(body.get_volume_ceiling_height_at(_character.global_position))
	else:
		_input_source.set_camera_ceiling()


func _process(delta: float) -> void:
	if not is_instance_valid(_input_source) or not is_instance_valid(_input_source.camera):
		return
	var camera := _input_source.camera
	if camera != _camera:
		_restore_camera()
		_camera = camera
	var body := WaterBody3D.find_at(camera, camera.global_position, _camera_water, 0.65)
	_camera_water = body
	var target := 0.0
	if body != null:
		var depth := body.get_surface_height_at(camera.global_position) - camera.global_position.y
		target = 1.0 if body.ceiling_below_surface > 0.0 else smoothstep(-0.45, 0.55, depth)
		var profile := body.get_profile()
		if profile != null:
			_camera_color = _camera_color.lerp(profile.underwater_color, 1.0 - exp(-5.0 * delta))
			_camera_visibility = lerpf(_camera_visibility, maxf(profile.visibility_distance, 4.0), 1.0 - exp(-5.0 * delta))
	_camera_weight = lerpf(_camera_weight, target, 1.0 - exp(-7.0 * delta))
	if _camera_weight <= 0.001:
		if camera.environment == _water_environment:
			camera.environment = _original_environment
		return
	if _water_environment == null:
		_original_environment = camera.environment
		_dry_environment = camera.environment
		if _dry_environment == null and camera.get_world_3d() != null:
			_dry_environment = camera.get_world_3d().environment
		if _dry_environment == null:
			_dry_environment = Environment.new()
		_water_environment = _dry_environment.duplicate() as Environment
	var w := _camera_weight
	# World lighting can change while the camera is underwater.
	_water_environment.ambient_light_color = _dry_environment.ambient_light_color
	_water_environment.ambient_light_energy = _dry_environment.ambient_light_energy
	_water_environment.fog_enabled = _dry_environment.fog_enabled or w > 0.001
	_water_environment.fog_mode = Environment.FOG_MODE_DEPTH
	_water_environment.fog_density = lerpf(_dry_environment.fog_density, 0.28, w)
	_water_environment.fog_light_color = _dry_environment.fog_light_color.lerp(_camera_color, w)
	_water_environment.fog_depth_begin = lerpf(_dry_environment.fog_depth_begin, 0.0, w)
	_water_environment.fog_depth_end = lerpf(_dry_environment.fog_depth_end, _camera_visibility, w)
	_water_environment.fog_depth_curve = lerpf(_dry_environment.fog_depth_curve, 1.0, w)
	_water_environment.fog_sky_affect = lerpf(_dry_environment.fog_sky_affect, 1.0, w)
	camera.environment = _water_environment


func _restore_camera() -> void:
	if is_instance_valid(_camera) and _camera.environment == _water_environment:
		_camera.environment = _original_environment
	_camera = null
	_camera_water = null
	_original_environment = null
	_dry_environment = null
	_water_environment = null
	_camera_weight = 0.0
	_camera_color = Color(0.10, 0.56, 0.64)
	_camera_visibility = 20.0
