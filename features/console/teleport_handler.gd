class_name ChibiTeleportHandler
extends RefCounted

## Game-owned teleport command validation and runner reset behavior.
## The caller supplies the current level and uses the console context for policy.

const MAX_STREAM_READY_FRAMES := 240
const FLOOR_QUERY_HEIGHT := 2048.0
const FLOOR_QUERY_DEPTH := 4096.0
const MAX_SURFACE_HITS := 64
const FOOTING_SAMPLE_FRACTION := 0.55
const SURFACE_CLEARANCE := 0.025
const ConsoleResult := preload("res://addons/sh_console/types/sh_console_result.gd")
const ConsolePermissionResult := preload("res://addons/sh_console/types/sh_console_permission_result.gd")

var _level: Node
var _runner: CharacterBody3D
var _developer_mode_provider: Callable
var _solo_session_provider: Callable
var _pending := false
var _bound_level_id := 0
var _bound_runner_id := 0


func bind(
	level: Node,
	runner: CharacterBody3D,
	developer_mode_provider: Callable = Callable(),
	solo_session_provider: Callable = Callable()
) -> void:
	_level = level
	_runner = runner
	_developer_mode_provider = developer_mode_provider
	_solo_session_provider = solo_session_provider
	_bound_level_id = level.get_instance_id() if is_instance_valid(level) else 0
	_bound_runner_id = runner.get_instance_id() if is_instance_valid(runner) else 0


func permission(
	context: Variant,
	_command: StringName,
	_arguments: PackedStringArray
) -> Variant:
	var state := _permission_state(context)
	if not bool(state.get("allowed", false)):
		return ConsolePermissionResult.deny(String(state.get("reason", "Permission denied.")))
	return ConsolePermissionResult.allow()


func execute(context: Variant, arguments: PackedStringArray) -> Variant:
	var gate := _permission_state(context)
	if not bool(gate.get("allowed", false)):
		return ConsoleResult.failure(String(gate.get("reason", "Permission denied.")))
	if _pending:
		return ConsoleResult.failure("A teleport is already waiting for the destination.")
	if not _binding_is_current():
		return ConsoleResult.failure("Teleport is unavailable because this level is closing.")

	var parsed := _parse_coordinates(arguments)
	if not bool(parsed.get("ok", false)):
		return ConsoleResult.failure(String(parsed.get("reason", "Invalid coordinates.")))

	_pending = true
	var request_level_id := _bound_level_id
	var request_runner_id := _bound_runner_id
	var requested: Vector3 = parsed.get("position", Vector3.ZERO)
	var exact_destination := bool(parsed.get("exact", false))
	if not requested.is_finite():
		_pending = false
		return ConsoleResult.failure("Coordinates must be finite numbers within the supported range.")
	var stream_scope: Dictionary = {}
	var current_position := _runner.global_position
	var footprint_radius := _runner_footprint_radius()
	if _level.has_method("is_teleport_destination_available"):
		var availability: Variant = _level.call(
			"is_teleport_destination_available", requested, footprint_radius
		)
		if availability is Dictionary and not bool(availability.get("ok", false)):
			_pending = false
			return ConsoleResult.failure(String(availability.get("reason", "The destination is unavailable.")))
		if availability is bool and not availability:
			_pending = false
			return ConsoleResult.failure("The destination is outside the available level area.")

	if _level.has_method("begin_teleport_destination"):
		stream_scope = _level.call("begin_teleport_destination", requested, footprint_radius)
		if not bool(stream_scope.get("ok", false)):
			_pending = false
			return ConsoleResult.failure(String(stream_scope.get("reason", "The destination is unavailable.")))
		if _level.has_method("wait_for_teleport_destination"):
			var is_ready: bool = await _level.call(
				"wait_for_teleport_destination",
				_stream_cells(stream_scope),
				MAX_STREAM_READY_FRAMES
			)
			if not is_ready:
				_finish_stream_scope(stream_scope, current_position)
				_pending = false
				return ConsoleResult.failure("The destination area did not finish loading.")

	gate = _permission_state(context)
	if not bool(gate.get("allowed", false)):
		_finish_stream_scope(stream_scope, _runner_position_or(current_position))
		_pending = false
		return ConsoleResult.failure(String(gate.get("reason", "Permission denied.")))
	if not _binding_matches(request_level_id, request_runner_id):
		_finish_stream_scope(stream_scope, _runner_position_or(current_position))
		_pending = false
		return ConsoleResult.failure("Teleport was cancelled because this level changed.")

	var validation: Dictionary
	if exact_destination:
		validation = _validate_exact_destination(requested)
	else:
		validation = _find_safe_standing_destination(requested.x, requested.z)
	if not bool(validation.get("ok", false)):
		_finish_stream_scope(stream_scope, _runner_position_or(current_position))
		_pending = false
		return ConsoleResult.failure(String(validation.get("reason", "The destination is not safe.")))

	gate = _permission_state(context)
	if not bool(gate.get("allowed", false)):
		_finish_stream_scope(stream_scope, _runner_position_or(current_position))
		_pending = false
		return ConsoleResult.failure(String(gate.get("reason", "Permission denied.")))
	if not _binding_matches(request_level_id, request_runner_id):
		_finish_stream_scope(stream_scope, _runner_position_or(current_position))
		_pending = false
		return ConsoleResult.failure("Teleport was cancelled because this level changed.")

	var destination: Vector3 = validation.get("position", requested)
	_commit_destination(destination)
	_finish_stream_scope(stream_scope, destination)
	_pending = false
	return ConsoleResult.success(
		"Teleported to %.2f, %.2f, %.2f." % [destination.x, destination.y, destination.z]
	)


func _permission_state(context: Variant) -> Dictionary:
	var reason := "Teleport is not permitted in this session."
	if _developer_mode_provider.is_valid() and not bool(_developer_mode_provider.call()):
		reason = "Enable developer mode on the title screen by pressing the strawberry three times."
		if _has_context_method(context, "teleport_denial_reason"):
			var developer_reason: Variant = context.call("teleport_denial_reason")
			if developer_reason is String and not developer_reason.is_empty():
				reason = developer_reason
		return {"allowed": false, "reason": reason}
	if _solo_session_provider.is_valid() and not bool(_solo_session_provider.call()):
		reason = "Teleport is only available in a solo session."
		if _has_context_method(context, "teleport_denial_reason"):
			var solo_reason: Variant = context.call("teleport_denial_reason")
			if solo_reason is String and not solo_reason.is_empty():
				reason = solo_reason
		return {"allowed": false, "reason": reason}
	if _has_context_method(context, "can_run_teleport"):
		if bool(context.call("can_run_teleport")):
			return {"allowed": true, "reason": ""}
	elif not _developer_mode_provider.is_valid() or not _solo_session_provider.is_valid():
		return {"allowed": false, "reason": "Teleport permission is unavailable."}
	if _has_context_method(context, "teleport_denial_reason"):
		var supplied_reason: Variant = context.call("teleport_denial_reason")
		if supplied_reason is String and not supplied_reason.is_empty():
			reason = supplied_reason
	return {"allowed": false, "reason": reason}


func _has_context_method(context: Variant, method: StringName) -> bool:
	return context is Object and is_instance_valid(context) and context.has_method(method)


func _parse_coordinates(arguments: PackedStringArray) -> Dictionary:
	if arguments.size() != 2 and arguments.size() != 3:
		return {
			"ok": false,
			"reason": "Usage: /teleport x z or /teleport x y z.",
		}
	var values: Array[float] = []
	for argument in arguments:
		if not argument.is_valid_float():
			return {"ok": false, "reason": "Coordinates must be finite numbers."}
		var coordinate := argument.to_float()
		if not is_finite(coordinate):
			return {"ok": false, "reason": "Coordinates must be finite numbers."}
		values.append(coordinate)
	if values.size() == 2:
		var position := Vector3(values[0], _runner.global_position.y, values[1])
		if not position.is_finite():
			return {"ok": false, "reason": "Coordinates must be finite numbers within the supported range."}
		return {
			"ok": true,
			"exact": false,
			"position": position,
		}
	var exact_position := Vector3(values[0], values[1], values[2])
	if not exact_position.is_finite():
		return {"ok": false, "reason": "Coordinates must be finite numbers within the supported range."}
	return {
		"ok": true,
		"exact": true,
		"position": exact_position,
	}


func _validate_exact_destination(destination: Vector3) -> Dictionary:
	if not destination.is_finite():
		return {"ok": false, "reason": "Coordinates must be finite numbers."}
	var shape_data := _standing_shape_data()
	if not bool(shape_data.get("ok", false)):
		return shape_data
	var space := _runner.get_world_3d().direct_space_state
	var query := _standing_clearance_query(destination, shape_data)
	if not space.intersect_shape(query, 1).is_empty():
		return {"ok": false, "reason": "That exact destination is blocked."}
	return {"ok": true, "position": destination}


func _find_safe_standing_destination(x: float, z: float) -> Dictionary:
	var shape_data := _standing_shape_data()
	if not bool(shape_data.get("ok", false)):
		return shape_data
	var space := _runner.get_world_3d().direct_space_state
	var collision_mask := _runner.collision_mask
	var ignored: Array[RID] = [_runner.get_rid()]
	var top_y := _runner.global_position.y + FLOOR_QUERY_HEIGHT
	var bottom_y := _runner.global_position.y - FLOOR_QUERY_DEPTH
	var last_hit_rid := RID()
	for _surface_index in range(MAX_SURFACE_HITS):
		var query := PhysicsRayQueryParameters3D.create(
			Vector3(x, top_y, z), Vector3(x, bottom_y, z), collision_mask, ignored
		)
		query.hit_from_inside = false
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			break
		var hit_position: Vector3 = hit.get("position", Vector3.ZERO)
		var hit_normal: Vector3 = hit.get("normal", Vector3.ZERO)
		var hit_rid: RID = hit.get("rid", RID())
		if _is_walkable_normal(hit_normal) and _has_footing(space, x, z, hit_position, collision_mask, ignored, shape_data):
			var candidate := hit_position + Vector3.UP * SURFACE_CLEARANCE
			var clearance_query := _standing_clearance_query(candidate, shape_data)
			if space.intersect_shape(clearance_query, 1).is_empty():
				return {"ok": true, "position": candidate}
		if hit_rid.is_valid() and not ignored.has(hit_rid):
			ignored.append(hit_rid)
			last_hit_rid = hit_rid
		else:
			# Avoid repeatedly receiving the same inside-surface hit on malformed collision.
			if hit_rid == last_hit_rid:
				break
			last_hit_rid = hit_rid
			top_y = hit_position.y - SURFACE_CLEARANCE
	if not _binding_is_current():
		return {"ok": false, "reason": "The destination area is no longer available."}
	return {"ok": false, "reason": "No safe standing surface was found at those X/Z coordinates."}


func _has_footing(
	space: PhysicsDirectSpaceState3D,
	x: float,
	z: float,
	center_hit: Vector3,
	collision_mask: int,
	ignored: Array[RID],
	shape_data: Dictionary
) -> bool:
	var radius := float(shape_data.get("radius", 0.28)) * FOOTING_SAMPLE_FRACTION
	var probes: Array[Vector2] = [
		Vector2(radius, 0.0),
		Vector2(-radius, 0.0),
		Vector2(0.0, radius),
		Vector2(0.0, -radius),
	]
	var height_tolerance := maxf(0.08, radius * 1.2)
	for probe in probes:
		var query := PhysicsRayQueryParameters3D.create(
			Vector3(x + probe.x, center_hit.y + height_tolerance + 0.06, z + probe.y),
			Vector3(x + probe.x, center_hit.y - height_tolerance - 0.06, z + probe.y),
			collision_mask,
			ignored
		)
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			return false
		var normal: Vector3 = hit.get("normal", Vector3.ZERO)
		var hit_position: Vector3 = hit.get("position", Vector3.ZERO)
		if not _is_walkable_normal(normal) or absf(hit_position.y - center_hit.y) > height_tolerance:
			return false
	return true


func _is_walkable_normal(normal: Vector3) -> bool:
	if normal.length_squared() < 0.0001:
		return false
	var max_angle := _runner.floor_max_angle
	return normal.normalized().dot(Vector3.UP) >= cos(max_angle)


func _standing_shape_data() -> Dictionary:
	var collision_shape := _runner.get("collision_shape") as CollisionShape3D
	if collision_shape == null or collision_shape.shape == null:
		return {"ok": false, "reason": "The runner has no collision shape to validate."}
	var standing_shape := collision_shape.shape.duplicate() as Shape3D
	if standing_shape == null:
		return {"ok": false, "reason": "The runner collision shape cannot be validated."}
	var radius := 0.28
	if standing_shape is CapsuleShape3D:
		var capsule := standing_shape as CapsuleShape3D
		radius = capsule.radius
		var config: Variant = _runner.get("config")
		var standing_height := float(config.get("capsule_height")) if config is Object else capsule.height
		capsule.height = maxf(standing_height, capsule.radius * 2.0)
		return {
			"ok": true,
			"shape": capsule,
			"radius": radius,
			"shape_node": collision_shape,
			"relative_transform": _relative_standing_transform(collision_shape, capsule.height),
		}
	return {
		"ok": true,
		"shape": standing_shape,
		"radius": radius,
		"shape_node": collision_shape,
		"relative_transform": _relative_standing_transform(collision_shape, 0.0),
	}


func _relative_standing_transform(collision_shape: CollisionShape3D, standing_height: float) -> Transform3D:
	var relative: Transform3D = _runner.global_transform.affine_inverse() * collision_shape.global_transform
	if standing_height > 0.0:
		relative.origin.y = standing_height * 0.5
	return relative


func _standing_clearance_query(destination: Vector3, shape_data: Dictionary) -> PhysicsShapeQueryParameters3D:
	var destination_basis := Basis(Vector3.UP, _runner.global_rotation.y)
	var root_transform := Transform3D(destination_basis, destination)
	var relative_transform: Transform3D = shape_data.get("relative_transform", Transform3D.IDENTITY)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape_data.get("shape") as Shape3D
	query.transform = root_transform * relative_transform
	query.collision_mask = _runner.collision_mask
	query.exclude = [_runner.get_rid()]
	return query


func _runner_footprint_radius() -> float:
	var collision_shape := _runner.get("collision_shape") as CollisionShape3D
	if collision_shape != null and collision_shape.shape is CapsuleShape3D:
		return (collision_shape.shape as CapsuleShape3D).radius
	return 0.28


func _commit_destination(destination: Vector3) -> void:
	var yaw := _runner.global_rotation.y
	_runner.call("reset_for_respawn", destination)
	_runner.global_rotation = Vector3(0.0, yaw, 0.0)
	_runner.reset_physics_interpolation()
	var camera: Variant = _runner.get("camera_ctrl")
	if camera is Object and camera.has_method("reset_after_teleport"):
		camera.call("reset_after_teleport")


func _finish_stream_scope(scope: Dictionary, position: Vector3) -> void:
	if scope.is_empty() or not is_instance_valid(_level) or not _level.has_method("finish_teleport_destination"):
		return
	_level.call("finish_teleport_destination", _stream_cells(scope), position)


func _stream_cells(scope: Dictionary) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var raw_cells: Variant = scope.get("cells", [])
	if raw_cells is Array:
		for cell in raw_cells:
			if cell is Vector2i:
				cells.append(cell)
	return cells


func _runner_position_or(fallback: Vector3) -> Vector3:
	return _runner.global_position if is_instance_valid(_runner) else fallback


func _binding_is_current() -> bool:
	return _binding_matches(_bound_level_id, _bound_runner_id)


func _binding_matches(level_id: int, runner_id: int) -> bool:
	if not is_instance_valid(_level) or not is_instance_valid(_runner):
		return false
	if _level.get_instance_id() != level_id or _runner.get_instance_id() != runner_id:
		return false
	if _level.is_queued_for_deletion() or _runner.is_queued_for_deletion():
		return false
	if not _level.is_inside_tree() or not _runner.is_inside_tree():
		return false
	var tree := _level.get_tree()
	if tree != null and tree.current_scene != null and tree.current_scene != _level:
		return false
	return true
