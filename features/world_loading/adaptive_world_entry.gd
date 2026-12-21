extends RefCounted
## Owns the reversible Adaptive actor composition for an authored world.

var input: ChibiInput
var hud: TouchControlsHUD
var player: ChibiPlayer
var pickup: ChibiPickupAdapter
var _water: ChibiWaterAdapter
var _stations: ChibiStationInteractor
var _traversal: ShTraversalController
var _root: Node3D


func prepare(position: Vector3, yaw_radians: float) -> ChibiPlayer:
	player = preload("res://features/character/chibi_player.tscn").instantiate() as ChibiPlayer
	player.name = "Player"
	player.process_mode = Node.PROCESS_MODE_DISABLED
	player.position = position
	player.rotation.y = yaw_radians
	_stations = ChibiStationInteractor.new()
	_stations.name = "StationInteractor"
	_stations.character_path = NodePath("../Chibi")
	player.add_child(_stations)
	_traversal = player.get_node_or_null("Chibi/TraversalController") as ShTraversalController
	if _traversal != null:
		_traversal.external_priority_owner_path = _traversal.get_path_to(_stations)
	# Atlas return is configured while the world is still staged.
	hud = TouchControlsHUD.new()
	hud.name = "TouchControlsHUD"
	return player


func mount(parent: Node3D, destination: String = "") -> void:
	_root = parent
	parent.add_child(player)
	player.set_controls_enabled(false)
	pickup = ChibiPickupAdapter.new()
	pickup.name = "PickupAdapter"
	parent.add_child(pickup)
	pickup.bind(player.chibi)
	if not destination.is_empty():
		pickup.bind_adventure(destination)
	var carry := ChibiCarryAdapter.new()
	carry.name = "CarryAdapter"
	parent.add_child(carry)
	var presenter := player.chibi.get_node_or_null("AnimationPresenter") as ChibiAnimationPresenter
	carry.bind(player.chibi, presenter, pickup.inventory, pickup.hotbar, Callable(self, "_actor_busy"))
	_water = ChibiWaterAdapter.new()
	_water.name = "WaterAdapter"
	parent.add_child(_water)
	_water.bind(player.chibi, presenter, player, Callable(self, "_actor_busy"), _traversal)
	player.get_read_view().set_water_state_provider(Callable(_water, "get_water_state"))
	parent.add_child(hud)
	hud.bind_adaptive_player(player, pickup)
	if pickup.adventure_record != null:
		pickup.bind_loot_hud(hud)
	input = hud.chibi_input


func activate() -> void:
	player.process_mode = Node.PROCESS_MODE_INHERIT
	player.set_controls_enabled(true)
	var binder_script := load("res://features/world_editor/world_designer_level_binder.gd") as Script
	var binder := binder_script.new() as Node
	binder.name = "WorldDesignerHost"
	if not bool(binder.call("bind_authored_world", _root, player, input, hud,
			player.get_read_view(), player.chibi.get_rid())):
		binder.free()
		push_error("The Adaptive world designer could not bind to the HUD.")
		return
	_root.add_child(binder)


func _actor_busy() -> bool:
	return (is_instance_valid(_stations) and _stations.has_active_station()) \
		or (is_instance_valid(_traversal) and _traversal.is_traversal_active())


func capture_playtest_state(read_view: RefCounted) -> Dictionary:
	if not is_instance_valid(player) or read_view == null or not bool(read_view.call("is_available")):
		return {}
	return {
		"transform": player.chibi.global_transform,
		"velocity": player.chibi.velocity,
		"inventory": pickup.inventory.snapshot() if is_instance_valid(pickup) else {},
		"hotbar": pickup.hotbar.snapshot() if is_instance_valid(pickup) else {},
		"equipment": pickup.equipment.snapshot() if is_instance_valid(pickup) else {},
	}


func restore_playtest_state(state: Dictionary) -> bool:
	if not is_instance_valid(player) or state.is_empty():
		return false
	var pose: Variant = state.get("transform")
	if pose is Transform3D:
		if is_instance_valid(_water):
			_water.reset()
		player.travel_to(pose)
		player.orient_camera_to(pose)
	var velocity: Variant = state.get("velocity")
	if velocity is Vector3:
		player.chibi.velocity = velocity
	if is_instance_valid(pickup):
		var inventory: Variant = state.get("inventory")
		var hotbar: Variant = state.get("hotbar")
		if inventory is Dictionary:
			pickup.inventory.restore_snapshot(inventory)
		if hotbar is Dictionary:
			pickup.hotbar.restore_snapshot(hotbar, pickup.inventory)
		var equipment: Variant = state.get("equipment")
		if equipment is Dictionary:
			pickup.equipment.restore_snapshot(equipment)
	return true


func has_spawn_support(space: PhysicsDirectSpaceState3D, spawn: Vector3,
		surface_height: float, collision_mask: int) -> bool:
	if not is_instance_valid(player) or not spawn.is_finite() or not is_finite(surface_height):
		return false
	var body := player.get_node_or_null("Chibi") as CharacterBody3D
	var shape := body.get_node_or_null("CollisionShape3D") as CollisionShape3D if body != null else null
	if shape == null or shape.shape == null:
		return false
	var ray := PhysicsRayQueryParameters3D.create(
		spawn + Vector3.UP * 2.0, spawn - Vector3.UP * 5.0, collision_mask)
	var hit := space.intersect_ray(ray)
	if hit.is_empty():
		return false
	var ground: Vector3 = hit.position
	if not ground.is_finite() or absf(ground.y - surface_height) > 0.25:
		return false
	var clearance := PhysicsShapeQueryParameters3D.new()
	clearance.shape = shape.shape
	clearance.transform = player.transform * body.transform * shape.transform
	clearance.collision_mask = collision_mask
	return space.intersect_shape(clearance, 1).is_empty()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		if is_instance_valid(player) and player.get_parent() == null:
			player.free()
		if is_instance_valid(hud) and hud.get_parent() == null:
			hud.free()
