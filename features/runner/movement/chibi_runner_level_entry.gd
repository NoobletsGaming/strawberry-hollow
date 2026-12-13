extends RefCounted
## Level entry owns the runner's staged pose and the transition to live input.

const RUNNER_SCENE := preload("res://features/runner/chibi_runner.tscn")

var camera: ChibiCameraController
var input: ChibiInput
var hud: TouchControlsHUD

var _actor: ParkourController
var _authored_world_root: Node3D
var _world_designer_host: Node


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
	_authored_world_root = parent
	parent.add_child(_actor)
	if is_instance_valid(input):
		input.set_gameplay_input_suppressed(true)
	if is_instance_valid(camera):
		camera.reset_after_teleport(true)


func activate() -> void:
	_actor.process_mode = Node.PROCESS_MODE_INHERIT
	if is_instance_valid(input):
		input.set_gameplay_input_suppressed(false)
	_bind_world_designer()


func _bind_world_designer() -> void:
	if not is_instance_valid(_authored_world_root) or not is_instance_valid(hud):
		return
	if is_instance_valid(_world_designer_host):
		return
	var binder_script := load("res://features/world_editor/world_designer_level_binder.gd") as Script
	if binder_script == null:
		push_error("The world designer level binder could not be loaded for this authored world.")
		return
	var binder := binder_script.new() as Node
	if binder == null or not binder.has_method("bind_authored_world"):
		if is_instance_valid(binder):
			binder.free()
		push_error("The world designer level binder could not be initialized for this authored world.")
		return
	binder.name = "WorldDesignerHost"
	if not bool(binder.call(
		"bind_authored_world", _authored_world_root, _actor, input, hud,
		_actor.get_read_view(), _actor.get_rid()
	)):
		binder.free()
		push_error("The world designer entry could not bind to the authored-world HUD.")
		return
	_authored_world_root.add_child(binder)
	_world_designer_host = binder


## Capture visit-local runner state for a disposable world-authoring playtest.
## Position comes through the public read view; this level-entry owner reads
## the remaining actor-owned details needed to restore its runner.
func capture_playtest_state(read_view: ChibiRunnerReadView) -> Dictionary:
	if not is_instance_valid(_actor) or read_view == null or not read_view.is_available():
		return {}
	var pose := _actor.global_transform
	pose.origin = read_view.get_world_position()
	return {
		"transform": pose,
		"velocity": _actor.velocity,
		"inventory": _actor.inventory.snapshot() if _actor.inventory != null else {},
		"hotbar": _actor.hotbar.snapshot() if _actor.hotbar != null else {},
	}


## Restore the level-entry actor after the disposable playtest overlay ends.
func restore_playtest_state(state: Dictionary) -> bool:
	if not is_instance_valid(_actor) or state.is_empty():
		return false
	var transform_value: Variant = state.get("transform")
	if transform_value is Transform3D:
		_actor.global_transform = transform_value
	var velocity_value: Variant = state.get("velocity")
	if velocity_value is Vector3:
		_actor.velocity = velocity_value
	var inventory_data: Variant = state.get("inventory")
	if inventory_data is Dictionary and _actor.inventory != null:
		_actor.inventory.restore_snapshot(inventory_data)
	var hotbar_data: Variant = state.get("hotbar")
	if hotbar_data is Dictionary and _actor.hotbar != null:
		_actor.hotbar.restore_snapshot(hotbar_data, _actor.inventory)
	if is_instance_valid(camera):
		camera.reset_after_teleport(true)
	return true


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
