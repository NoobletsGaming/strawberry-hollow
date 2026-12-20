class_name ChibiRunnerTeleportAdapter
extends RefCounted

## Scene-bound teleport probes and the runner-owned reposition command.

const FLOOR_QUERY_HEIGHT := 2048.0
const FLOOR_QUERY_DEPTH := 4096.0
const MAX_SURFACE_HITS := 64
const FOOTING_SAMPLE_FRACTION := 0.55
const SURFACE_CLEARANCE := 0.025

var _level_ref: WeakRef
var _runner_ref: WeakRef
var _read_view: RefCounted
var _bound_level_id := 0
var _bound_runner_id := 0


func bind(level_root: Node, runner: Node3D) -> void:
	_level_ref = weakref(level_root) if is_instance_valid(level_root) else null
	_runner_ref = weakref(runner) if is_instance_valid(runner) else null
	_read_view = runner.call("get_read_view") as RefCounted if is_instance_valid(runner) else null
	_bound_level_id = level_root.get_instance_id() if is_instance_valid(level_root) else 0
	_bound_runner_id = runner.get_instance_id() if is_instance_valid(runner) else 0


func is_bound_to(level_root: Node, adapter_id: int) -> bool:
	return get_instance_id() == adapter_id and _live_level() == level_root \
		and _binding_is_current()


func is_available() -> bool:
	return _binding_is_current()


func get_world_position() -> Vector3:
	return _read_view.get_world_position() if _binding_is_current() else Vector3.ZERO


func get_footprint_radius() -> float:
	var runner := _live_runner()
	if runner == null:
		return 0.28
	if _collision_shape(runner) != null and _collision_shape(runner).shape is CapsuleShape3D:
		return (_collision_shape(runner).shape as CapsuleShape3D).radius
	return 0.28


func validate_exact_destination(destination: Vector3) -> Dictionary:
	if not _binding_is_current():
		return {"ok": false, "reason": "Teleport was cancelled because this level changed."}
	if not destination.is_finite():
		return {"ok": false, "reason": "Coordinates must be finite numbers."}
	var shape_data := _standing_shape_data()
	if not bool(shape_data.get("ok", false)):
		return shape_data
	var runner := _live_runner()
	var space := _body(runner).get_world_3d().direct_space_state
	var query := _standing_clearance_query(destination, shape_data)
	if not space.intersect_shape(query, 1).is_empty():
		return {"ok": false, "reason": "That exact destination is blocked."}
	return {"ok": true, "position": destination}


func find_safe_standing_destination(x: float, z: float) -> Dictionary:
	if not _binding_is_current():
		return {"ok": false, "reason": "The destination area is no longer available."}
	if not is_finite(x) or not is_finite(z):
		return {"ok": false, "reason": "Coordinates must be finite numbers."}
	var shape_data := _standing_shape_data()
	if not bool(shape_data.get("ok", false)):
		return shape_data
	var runner := _live_runner()
	var space := _body(runner).get_world_3d().direct_space_state
	var collision_mask := _body(runner).collision_mask
	var ignored: Array[RID] = [_body(runner).get_rid()]
	var start_position: Vector3 = _read_view.get_world_position()
	var top_y: float = start_position.y + FLOOR_QUERY_HEIGHT
	var bottom_y: float = start_position.y - FLOOR_QUERY_DEPTH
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
		if _is_walkable_normal(hit_normal) and _has_footing(
			space, x, z, hit_position, collision_mask, ignored, shape_data
		):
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


func commit_destination(destination: Vector3) -> bool:
	if not _binding_is_current() or not destination.is_finite():
		return false
	var runner := _live_runner()
	var body := _body(runner)
	var yaw := body.global_rotation.y
	if runner is ChibiPlayer:
		(runner as ChibiPlayer).travel_to(Transform3D(Basis(Vector3.UP, yaw), destination))
		(runner as ChibiPlayer).orient_camera_to(body.global_transform)
	else:
		var legacy := runner as ParkourController
		legacy.reset_for_respawn(destination)
		legacy.global_rotation = Vector3(0.0, yaw, 0.0)
		legacy.reset_physics_interpolation()
		if legacy.camera_ctrl != null:
			legacy.camera_ctrl.reset_after_teleport()
	return true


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
	var runner := _live_runner()
	return runner != null and normal.normalized().dot(Vector3.UP) >= cos(_body(runner).floor_max_angle)


func _standing_shape_data() -> Dictionary:
	var runner := _live_runner()
	if runner == null:
		return {"ok": false, "reason": "The runner is unavailable."}
	var collision_shape := _collision_shape(runner)
	if collision_shape == null or collision_shape.shape == null:
		return {"ok": false, "reason": "The runner has no collision shape to validate."}
	var standing_shape := collision_shape.shape.duplicate() as Shape3D
	if standing_shape == null:
		return {"ok": false, "reason": "The runner collision shape cannot be validated."}
	var radius := 0.28
	if standing_shape is CapsuleShape3D:
		var capsule := standing_shape as CapsuleShape3D
		radius = capsule.radius
		var standing_height := capsule.height
		if runner is ChibiPlayer:
			standing_height = (runner as ChibiPlayer).get_read_view().get_standing_height() \
				/ maxf(_body(runner).global_basis.y.length(), 0.0001)
		elif runner is ParkourController and (runner as ParkourController).config != null:
			standing_height = (runner as ParkourController).config.capsule_height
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


func _relative_standing_transform(
	collision_shape: CollisionShape3D, standing_height: float
) -> Transform3D:
	var runner := _live_runner()
	var relative: Transform3D = _body(runner).global_transform.affine_inverse() * collision_shape.global_transform
	if standing_height > 0.0:
		relative.origin.y = standing_height * 0.5
	return relative


func _standing_clearance_query(
	destination: Vector3, shape_data: Dictionary
) -> PhysicsShapeQueryParameters3D:
	var runner := _live_runner()
	var destination_basis := Basis(Vector3.UP, _body(runner).global_rotation.y)
	var root_transform := Transform3D(destination_basis, destination)
	var relative_transform: Transform3D = shape_data.get("relative_transform", Transform3D.IDENTITY)
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = shape_data.get("shape") as Shape3D
	query.transform = root_transform * relative_transform
	query.collision_mask = _body(runner).collision_mask
	query.exclude = [_body(runner).get_rid()]
	return query


func _live_level() -> Node:
	if _level_ref == null:
		return null
	var level: Object = _level_ref.get_ref()
	return level as Node if is_instance_valid(level) else null


func _body(runner: Node3D) -> CharacterBody3D:
	if runner is ChibiPlayer:
		return (runner as ChibiPlayer).chibi
	return runner as CharacterBody3D


func _collision_shape(runner: Node3D) -> CollisionShape3D:
	return _body(runner).get_node_or_null("CollisionShape3D") as CollisionShape3D


func _live_runner() -> Node3D:
	if _runner_ref == null:
		return null
	var runner: Object = _runner_ref.get_ref()
	return runner as Node3D if is_instance_valid(runner) else null


func _binding_is_current() -> bool:
	var level := _live_level()
	var runner := _live_runner()
	if level == null or runner == null or _read_view == null:
		return false
	if level.get_instance_id() != _bound_level_id or runner.get_instance_id() != _bound_runner_id:
		return false
	if level.is_queued_for_deletion() or runner.is_queued_for_deletion():
		return false
	if not level.is_inside_tree() or not runner.is_inside_tree() or not _read_view.is_available():
		return false
	if not level.is_ancestor_of(runner):
		return false
	var tree := level.get_tree()
	if tree == null or runner.get_tree() != tree:
		return false
	return tree.current_scene == null or tree.current_scene == level
