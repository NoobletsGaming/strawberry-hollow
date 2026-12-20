class_name RooftopAdaptiveEnvironment
extends Node3D
## Owns the Gym's Adaptive vegetation and contact presentation.

const FootprintTrail := preload("res://features/runner/vfx/footprint_trail.gd")
const RooftopFootprintReceiver := preload("res://levels/rooftop_gym/scripts/rooftop_footprint_receiver.gd")
const FOOTPRINT_SHADER_PATH := "res://levels/rooftop_gym/shaders/gym_grid.gdshader"
const SLOTS: Array[StringName] = [
	ShSupportTarget.SLOT_LEFT_FOOT, ShSupportTarget.SLOT_RIGHT_FOOT,
	ShSupportTarget.SLOT_LEFT_HAND, ShSupportTarget.SLOT_RIGHT_HAND
]

var _level: Node3D
var _player: ChibiPlayer
var _view: ChibiActorReadView
var _presenter: ChibiAnimationPresenter
var _footprint_trail: FootprintTrail
var _footprint_deck_bodies: Array[StaticBody3D] = []
var _footprint_deck_material: ShaderMaterial
var _footprint_surface_meshes_by_rid: Dictionary = {}
var _footprint_surface_receivers_by_mesh: Dictionary = {}
var _footprint_surface_receivers: Array[RooftopFootprintReceiver] = []
var _last_foot_tokens := [0, 0]
var _free_foot_supports := [0, 0]


func setup(session: Node3D, player: ChibiPlayer) -> void:
	_level = session.get_parent() as Node3D
	_player = player
	_presenter = player.get_node("Chibi/AnimationPresenter") as ChibiAnimationPresenter
	_view = session.call("get_actor_read_view") as ChibiActorReadView
	if _view == null:
		_view = ChibiActorReadView.new(player.chibi)
	var plants := PlantProximityResponse.new()
	plants.name = "PlantProximityResponse"
	add_child(plants)
	var meadow := _level.get_node_or_null("RaisedMeadow") as RaisedMeadow
	var excluded: Array[Node3D] = []
	if meadow != null:
		for root_name in [&"SmallMushroomA", &"SmallMushroomB", &"SmallBellflowers"]:
			var root := meadow.get_node_or_null(NodePath(String(root_name))) as Node3D
			if root != null:
				excluded.append(root)
	plants.bind_actor_level(_level, _view, _level.get_node_or_null("WindTunnel") as RunnerWindField3D, excluded)
	var moss := BoulderMossResponse.new()
	moss.name = "BoulderMossResponse"
	add_child(moss)
	moss.bind_actor_level(_level, _view, _sample_contacts)
	var breeze := WoodlandAmbientBreeze.new()
	breeze.name = "AmbientBreeze"
	breeze.configure_level(_level, null, false)
	add_child(breeze)
	if meadow != null:
		meadow.bind_actor(_view, plants, breeze)
	_setup_rooftop_footprints()
	_footprint_trail = FootprintTrail.new()
	_footprint_trail.name = "FootprintTrail"
	add_child(_footprint_trail)
	_footprint_trail.setup(_publish_rooftop_footprints)
	# The motor and animation presenter resolve their targets first.
	process_physics_priority = 20
	set_physics_process(true)


func _sample_contacts() -> Dictionary:
	var contacts: Array = []
	var soles: Array = []
	if not is_instance_valid(_presenter) or _presenter.pose_modifier == null:
		return {"contacts": [{}, {}, {}, {}], "soles": [Vector3.INF, Vector3.INF]}
	var modifier := _presenter.pose_modifier
	var receiver := _presenter.pose_receiver
	for i in SLOTS.size():
		var measured := modifier.measure_slot_contact_world(SLOTS[i])
		var point: Vector3 = measured.get("position", Vector3.INF) if measured.get("valid", false) else Vector3.INF
		if i < 2:
			soles.append(point)
		var contact: Dictionary = {}
		var target := receiver.slot_target(SLOTS[i]) if receiver != null else null
		if target != null and point.is_finite() and receiver.is_slot_loaded(SLOTS[i]):
			var support := target.get_support()
			var normal := receiver.slot_world_transform(SLOTS[i]).basis.y.normalized()
			if support != null and point.distance_to(receiver.slot_world_transform(SLOTS[i]).origin) <= 0.08:
				contact = {"support": support, "point": point, "normal": normal}
		contacts.append(contact)
	return {"contacts": contacts, "soles": soles}


func _physics_process(_delta: float) -> void:
	if not is_instance_valid(_presenter) or _presenter.pose_receiver == null or _presenter.pose_modifier == null:
		return
	var receiver := _presenter.pose_receiver
	var slots := [ShSupportTarget.SLOT_LEFT_FOOT, ShSupportTarget.SLOT_RIGHT_FOOT]
	for i in 2:
		var slot: StringName = slots[i]
		var target := receiver.slot_target(slot)
		if target == null:
			_last_foot_tokens[i] = 0
			_sample_free_foot_contact(i, slot)
			continue
		_free_foot_supports[i] = 0
		if not receiver.is_slot_loaded(slot) or target.source != ShSupportTarget.Source.GROUND:
			_last_foot_tokens[i] = 0
			continue
		if _player.chibi.snapshot().speed < 0.25:
			_last_foot_tokens[i] = target.token
			continue
		var measured := _presenter.pose_modifier.measure_slot_contact_world(slot)
		if not measured.get("valid", false):
			continue
		var contact: Transform3D = receiver.slot_world_transform(slot)
		var sole: Vector3 = measured.position
		if sole.distance_to(contact.origin) > 0.055:
			continue
		if _last_foot_tokens[i] == target.token:
			continue
		var support := target.get_support()
		if not support is CollisionObject3D:
			continue
		var normal := contact.basis.y.normalized()
		var query := PhysicsRayQueryParameters3D.create(
			sole + normal * 0.045, sole - normal * 0.045,
			_player.chibi.collision_mask, [_player.chibi.get_rid()])
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if hit.get("collider") != support:
			continue
		_last_foot_tokens[i] = target.token
		_on_ground_footstep_planted(&"foot_l" if i == 0 else &"foot_r",
			hit.position, hit.normal, -contact.basis.z, support, target.support_rid)


# Flat travel leaves the feet in their animation poses. Observe the sole
# crossing the ground instead of requiring an IK lock for a footprint.
func _sample_free_foot_contact(index: int, slot: StringName) -> void:
	if not is_instance_valid(_player) or not _player.chibi.is_on_floor():
		_free_foot_supports[index] = 0
		return
	var motion := _player.chibi.snapshot()
	if not motion.grounded or motion.speed < 0.25 or motion.sliding or motion.rolling:
		_free_foot_supports[index] = 0
		return
	var measured := _presenter.pose_modifier.measure_slot_contact_world(slot)
	if not measured.get("valid", false):
		_free_foot_supports[index] = 0
		return
	var sole: Vector3 = measured.position
	var query := PhysicsRayQueryParameters3D.create(
		sole + Vector3.UP * 0.035, sole - Vector3.UP * 0.075,
		_player.chibi.collision_mask, [_player.chibi.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or not hit.get("collider") is CollisionObject3D:
		_free_foot_supports[index] = 0
		return
	var normal: Vector3 = hit.normal
	var point: Vector3 = hit.position
	var clearance := (sole - point).dot(normal)
	var support := hit.collider as CollisionObject3D
	var support_id := support.get_instance_id()
	# Keep a contact latched until the sole lifts. This prevents repeated
	# stamps while the same foot is down.
	if clearance > 0.055 or normal.y < 0.35:
		_free_foot_supports[index] = 0
		return
	if clearance < -0.03 or clearance > 0.035 or _free_foot_supports[index] == support_id:
		return
	_free_foot_supports[index] = support_id
	_on_ground_footstep_planted(&"foot_l" if index == 0 else &"foot_r",
		point, normal, motion.facing, support, support.get_rid())


func clear_footprints() -> void:
	_last_foot_tokens = [0, 0]
	_free_foot_supports = [0, 0]
	_clear_rooftop_footprints()


func _setup_rooftop_footprints() -> void:
	var rooftop_deck := _level.get_node_or_null("RooftopDeck")
	if rooftop_deck != null:
		for child in rooftop_deck.get_children():
			if not child is StaticBody3D or not child.name.begins_with("MainDeck"):
				continue
			var deck_body := child as StaticBody3D
			var has_grid_footprint_surface := false
			for component in deck_body.get_children():
				if not component is MeshInstance3D:
					continue
				var deck_mesh := component as MeshInstance3D
				var source_material := deck_mesh.material_override as ShaderMaterial
				if source_material == null or source_material.shader == null \
					or source_material.shader.resource_path != FOOTPRINT_SHADER_PATH:
					continue
				if _footprint_deck_material == null:
					_footprint_deck_material = source_material.duplicate() as ShaderMaterial
				deck_mesh.material_override = _footprint_deck_material
				has_grid_footprint_surface = true
			if has_grid_footprint_surface:
				_footprint_deck_bodies.append(deck_body)


func _register_rooftop_surface_body(body: CollisionObject3D) -> void:
	if body == null or not body.get_rid().is_valid() or _footprint_deck_bodies.has(body):
		return
	var surface_meshes: Array[MeshInstance3D] = []
	for child in body.get_children():
		if child is MeshInstance3D and (child.name == "Body" or child.name == "RouteCap"):
			var mesh := child as MeshInstance3D
			if mesh.visible and mesh.mesh != null:
				surface_meshes.append(mesh)
	if surface_meshes.is_empty():
		for child in body.get_children():
			if child is MeshInstance3D:
				var mesh := child as MeshInstance3D
				if mesh.visible and mesh.mesh != null:
					surface_meshes.append(mesh)
	if surface_meshes.is_empty():
		for descendant in body.find_children("*", "MeshInstance3D", true, false):
			if descendant is MeshInstance3D:
				var mesh := descendant as MeshInstance3D
				if mesh.visible and mesh.mesh != null:
					surface_meshes.append(mesh)
	if surface_meshes.is_empty():
		var ancestor := body.get_parent()
		while ancestor != null and ancestor != _level:
			if ancestor is MeshInstance3D:
				var mesh := ancestor as MeshInstance3D
				if mesh.visible and mesh.mesh != null:
					surface_meshes.append(mesh)
					break
			ancestor = ancestor.get_parent()
	if not surface_meshes.is_empty():
		_footprint_surface_meshes_by_rid[body.get_rid()] = surface_meshes


func _publish_rooftop_footprints(count: int, poses: PackedVector4Array, styles: PackedVector4Array) -> void:
	if _footprint_deck_material == null:
		return
	_footprint_deck_material.set_shader_parameter(&"footprint_count", count)
	if count == 0:
		return
	_footprint_deck_material.set_shader_parameter(&"footprint_pose", poses)
	_footprint_deck_material.set_shader_parameter(&"footprint_style", styles)


func _on_ground_footstep_planted(side: StringName, position: Vector3, normal: Vector3, forward: Vector3,
		support: Node3D, support_rid: RID) -> void:
	if not support is CollisionObject3D or not support_rid.is_valid():
		return
	var support_body := support as CollisionObject3D
	if support_body.get_rid() != support_rid:
		return
	var contact_normal := normal.normalized()
	if contact_normal.is_zero_approx() or contact_normal.dot(Vector3.UP) < 0.25:
		return
	if support is StaticBody3D and _footprint_deck_bodies.has(support):
		if _footprint_trail != null:
			_footprint_trail.stamp(position, forward, side)
		return
	if not _footprint_surface_meshes_by_rid.has(support_rid):
		_register_rooftop_surface_body(support_body)
	var surface_meshes: Array = _footprint_surface_meshes_by_rid.get(support_rid, [])
	for surface_mesh in surface_meshes:
		if not is_instance_valid(surface_mesh):
			continue
		var mesh_id: int = surface_mesh.get_instance_id()
		var receiver := _footprint_surface_receivers_by_mesh.get(mesh_id) as RooftopFootprintReceiver
		if not is_instance_valid(receiver):
			receiver = RooftopFootprintReceiver.new()
			receiver.name = "RooftopFootprintReceiver"
			surface_mesh.add_child(receiver)
			receiver.setup(surface_mesh)
			_footprint_surface_receivers_by_mesh[mesh_id] = receiver
			_footprint_surface_receivers.append(receiver)
		receiver.stamp(position, contact_normal, forward, side)


func _clear_rooftop_footprints() -> void:
	if _footprint_trail != null:
		_footprint_trail.clear()
	for receiver in _footprint_surface_receivers:
		if is_instance_valid(receiver):
			receiver.clear()
