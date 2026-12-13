extends RefCounted
## Level entry owns the runner's staged pose and the transition to live input.

const RUNNER_SCENE := preload("res://features/runner/chibi_runner.tscn")

var camera: ChibiCameraController
var input: ChibiInput
var hud: TouchControlsHUD

var _actor: ParkourController


func prepare(position: Vector3, yaw_radians: float) -> ParkourController:
	var instance := RUNNER_SCENE.instantiate()
	if not instance is ParkourController:
		if is_instance_valid(instance):
			instance.free()
		return null
	_actor = instance
	_actor.name = "Runner"
	_actor.process_mode = Node.PROCESS_MODE_DISABLED
	_actor.position = position
	_actor.rotation.y = yaw_radians
	camera = _actor.camera_ctrl
	input = _actor.chibi_input
	hud = _actor.touch_hud
	return _actor


func mount(parent: Node3D) -> void:
	# Initialise camera, station registry and HUD against the live scene.
	parent.add_child(_actor)
	if is_instance_valid(input):
		input.set_gameplay_input_suppressed(true)
	if is_instance_valid(camera):
		camera.reset_after_teleport(true)


func activate() -> void:
	_actor.process_mode = Node.PROCESS_MODE_INHERIT
	if is_instance_valid(input):
		input.set_gameplay_input_suppressed(false)


func has_spawn_support(space: PhysicsDirectSpaceState3D, spawn: Vector3,
		surface_height: float, collision_mask: int) -> bool:
	var excluded: Array[RID] = [_actor.get_rid()]
	var ray := PhysicsRayQueryParameters3D.create(
		spawn + Vector3.UP * 2.0, spawn - Vector3.UP * 5.0, collision_mask, excluded
	)
	var hit := space.intersect_ray(ray)
	if hit.is_empty():
		return false
	var ground: Vector3 = hit.position
	if not ground.is_finite() or absf(ground.y - surface_height) > 0.25:
		return false
	var shape_node := _actor.collision_shape
	if not is_instance_valid(shape_node) or shape_node.shape == null:
		return false
	var clearance := PhysicsShapeQueryParameters3D.new()
	clearance.shape = shape_node.shape
	# The runner is still detached. Its configured capsule is a direct child.
	clearance.transform = _actor.transform * shape_node.transform
	clearance.collision_mask = collision_mask
	clearance.exclude = excluded
	return space.intersect_shape(clearance, 1).is_empty()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and is_instance_valid(_actor) and _actor.get_parent() == null:
		_actor.free()
