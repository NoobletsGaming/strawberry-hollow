class_name GroundBuildLayout
extends BuildLayout

## A layout whose level surface is sampled from the live world's collision geometry.
## Placed objects still use the ordinary layout's support and overlap rules.
const REACH := 1000.0
const SUPPORT_TOLERANCE := 0.035
const MIN_NORMAL_Y := 0.996
const CLEARANCE := 0.035

var _runner: ParkourController
var _world: BuildWorld
var _excluded: Array[RID] = []
var _exclude_frame := -1
var _exclude_revision := -1


func setup(runner: ParkourController, world: BuildWorld) -> void:
	_runner = runner
	_world = world
	dynamic_ground = true
	var ground := BuildSurfaceDef.new()
	ground.id = &"ground"
	ground.kind = &"ground"
	ground.label = "ground"
	ground.area = Rect2(-100000, -100000, 200000, 200000)
	add_level_surface(ground)
	# The outdoor catalogue also contains items whose definition calls the support a floor.
	var floor_surface := BuildSurfaceDef.new()
	floor_surface.id = &"floor"
	floor_surface.kind = &"floor"
	floor_surface.label = "floor"
	floor_surface.area = ground.area
	add_level_surface(floor_surface)


func _pose(placement: Dictionary, moved: Dictionary = {}) -> Transform3D:
	var pose := super._pose(placement, moved)
	if placement.owner == LEVEL:
		pose.origin.y += float(placement.get("ground_y", 0.0))
	return pose


## Ignore our own bodies: the layout checks their bounds, including items being moved.
func _exclude() -> Array[RID]:
	var frame := Engine.get_process_frames()
	if frame == _exclude_frame and revision == _exclude_revision:
		return _excluded
	_exclude_frame = frame
	_exclude_revision = revision
	_excluded = []
	if is_instance_valid(_runner):
		_excluded.append(_runner.get_rid())
	if is_instance_valid(_world):
		for id in ids():
			var node := _world.node_of(id)
			if node == null:
				continue
			var body := node.get_node_or_null("Body") as PhysicsBody3D
			if body != null:
				_excluded.append(body.get_rid())
	return _excluded


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	if not is_instance_valid(_runner) or not _runner.is_inside_tree():
		return {}
	var query := PhysicsRayQueryParameters3D.create(from, to, 0xffffffff, _exclude())
	query.collide_with_areas = false
	return _runner.get_world_3d().direct_space_state.intersect_ray(query)


func _cast(from: Vector3, direction: Vector3, skip: Array[int], through_flat: bool) -> Dictionary:
	var item_hit := super._cast(from, direction, skip, through_flat)
	var hit := _ray(from, from + direction * REACH)
	if not hit.is_empty() and (item_hit.is_empty() \
			or from.distance_to(hit.position) < from.distance_to(item_hit.point)):
		return {"id": 0, "point": hit.position}
	return item_hit


func aim(id: int, def_id: StringName, from: Vector3, direction: Vector3,
		grab: Vector3, yaw: float, grid: int) -> Dictionary:
	var item_def := def(def_id)
	if _socket_only(item_def):
		return super.aim(id, def_id, from, direction, grab, yaw, grid)
	var moving: Array[int] = []
	if id != 0:
		moving = subtree(id)
	var hit := _cast(from, direction, moving, true)
	if not _level_only(item_def) and hit.get("id", 0) != 0:
		var result := super.aim(id, def_id, from, direction, grab, yaw, grid)
		if not result.is_empty() and result.owner == LEVEL:
			result.ground_y = world_of(hit.id).origin.y
		return result
	var ground := _ray(from, from + direction * REACH)
	if ground.is_empty() or not (item_def.fits_on.has(&"floor") or item_def.fits_on.has(&"ground")):
		return {}
	var centre := _centre_for(ground.position, grab, yaw)
	if grid != 0:
		var step := grid_step(LEVEL)
		centre = centre.snapped(Vector2(step, step))
	return {"id": id, "def": def_id, "owner": LEVEL,
			"surface": &"ground" if item_def.fits_on.has(&"ground") else &"floor",
			"at": centre, "yaw": yaw, "ground_y": (ground.position as Vector3).y}


func check(placement: Dictionary) -> String:
	var reason := super.check(placement)
	return reason if not reason.is_empty() else ground_reason(placement)


## Recheck the entire contact footprint and physical clearance on every confirmation.
func ground_reason(placement: Dictionary) -> String:
	if placement.is_empty() or not is_instance_valid(_runner):
		return "No supported ground here"
	var poses := trial_poses(placement)
	if placement.owner == LEVEL:
		var pose: Transform3D = poses[placement.id]
		var item_def := def(placement.def)
		var half := Vector2(item_def.size.x, item_def.size.z) * 0.5
		if item_def.base != Vector2.ZERO:
			half = item_def.base * 0.5
		# Corners, edge midpoints and centre catch ledges and uneven ground.
		for x: float in [-1.0, 0.0, 1.0]:
			for z: float in [-1.0, 0.0, 1.0]:
				var point := pose * Vector3(half.x * x * 0.98, 0, half.y * z * 0.98)
				var hit := _ray(point + Vector3.UP * SUPPORT_TOLERANCE, point - Vector3.UP * SUPPORT_TOLERANCE)
				if hit.is_empty() or (hit.normal as Vector3).y < MIN_NORMAL_Y \
						or absf((hit.position as Vector3).y - point.y) > SUPPORT_TOLERANCE:
					return "Keep the whole item on level ground"
	for id: int in poses:
		var item_def := def(placement.def) if id == placement.id else def(item(id).def)
		if item_def.overlay:
			continue
		var pose: Transform3D = poses[id]
		var shape := BoxShape3D.new()
		shape.size = Vector3(item_def.size.x, maxf(item_def.size.y - CLEARANCE, 0.01), item_def.size.z)
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = shape
		query.transform = pose.translated(Vector3.UP * (CLEARANCE + shape.size.y * 0.5))
		query.exclude = _exclude()
		query.collide_with_areas = false
		if not _runner.get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty():
			return "Something is in the way"
	return ""
