extends Node3D
class_name BoulderMossResponse

const PRESS_SHADER: Shader = preload("res://features/environment/woodland/shaders/boulder_moss_press.gdshader")
const CUSHION_SHADER: Shader = preload("res://features/environment/woodland/shaders/creek_cushion_response.gdshader")
const CONTACT_FADE_IN := 0.040
const CONTACT_RECOVERY := 0.20
const SURFACE_TOLERANCE := 0.055
const BRUSH_SWEEP := 0.72
const BRUSH_RADIUS := 0.64
const BRUSH_BODY_RADIUS := 1.05
const CONTACT_NEAR_RADIUS := 2.8
const CONTACT_POINT_EPSILON_SQ := 0.0004
const MAX_CONTACT_PROJECTION_TRIANGLES := 8000
const SOFT_MOSS_SWAY := 0.045
const SOLID_MOSS_SWAY := 0.014


class MossSurface:
	var mesh: MeshInstance3D
	var surface_index: int
	var previous_override: Material
	var material: ShaderMaterial
	var support: CollisionObject3D
	var is_soft_moss := false
	var approximate_contacts := false
	var faces := PackedVector3Array()
	var local_bounds := AABB()
	var contacts := PackedVector4Array([Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO])
	var last_sample_points := PackedVector3Array([Vector3.INF, Vector3.INF, Vector3.INF, Vector3.INF])
	var last_sample_normals := PackedVector3Array([Vector3.INF, Vector3.INF, Vector3.INF, Vector3.INF])
	var last_sample_half_spans := PackedFloat32Array([-1.0, -1.0, -1.0, -1.0])
	var last_sample_kinds := PackedInt32Array([-1, -1, -1, -1])
	var surface_points := PackedVector3Array([Vector3.INF, Vector3.INF, Vector3.INF, Vector3.INF])
	var rebound_ages := PackedFloat32Array([-1.0, -1.0, -1.0, -1.0])


var _level_root: Node3D
var _runner: ParkourController
var _actor_view: ChibiActorReadView
var _actor_contacts: Callable
var _receivers: Dictionary = {} # MeshInstance3D -> Array[MossSurface]
var _supports: Dictionary = {} # CollisionObject3D -> active moss surface count
var _contact_response_enabled := true


## Bind one receiver to a playable level. This discovers nested and streamed
## instances both now and when they are added later.
func bind_level(level_root: Node3D, runner: ParkourController) -> void:
	setup(level_root, runner)


## Bind measured Adaptive contacts without assuming a legacy pose modifier.
func bind_actor_level(level_root: Node3D, view: ChibiActorReadView, contacts: Callable) -> void:
	setup(level_root, null)
	_actor_view = view
	_actor_contacts = contacts


## Keep the existing level integration point. The receiver owns moss surfaces;
## AmbientBreeze publishes the shared shader globals for wind.
func setup(level_root: Node3D, runner: ParkourController) -> void:
	if _level_root != null and is_instance_valid(get_tree()):
		var old_tree := get_tree()
		if old_tree.node_added.is_connected(_on_tree_node_added):
			old_tree.node_added.disconnect(_on_tree_node_added)
		if old_tree.node_removed.is_connected(_on_tree_node_removed):
			old_tree.node_removed.disconnect(_on_tree_node_removed)
	_level_root = level_root
	_runner = runner
	_actor_view = null
	_actor_contacts = Callable()
	_contact_response_enabled = not OS.get_cmdline_user_args().has("--vegetation-response=off")
	var tree := get_tree()
	if tree != null:
		if not tree.node_added.is_connected(_on_tree_node_added):
			tree.node_added.connect(_on_tree_node_added)
		if not tree.node_removed.is_connected(_on_tree_node_removed):
			tree.node_removed.connect(_on_tree_node_removed)
	_scan_subtree(level_root)
	set_physics_process(_contact_response_enabled)


func set_response_enabled(enabled: bool) -> void:
	_contact_response_enabled = enabled and not OS.get_cmdline_user_args().has("--vegetation-response=off")
	set_physics_process(_contact_response_enabled or _has_pending_contacts())


func _exit_tree() -> void:
	var tree := get_tree()
	if tree != null:
		if tree.node_added.is_connected(_on_tree_node_added):
			tree.node_added.disconnect(_on_tree_node_added)
		if tree.node_removed.is_connected(_on_tree_node_removed):
			tree.node_removed.disconnect(_on_tree_node_removed)
	for mesh_variant in _receivers.keys():
		_unregister_mesh(mesh_variant as MeshInstance3D)
	_receivers.clear()
	_supports.clear()


func _on_tree_node_added(node: Node) -> void:
	if _level_root == null or not is_instance_valid(node):
		return
	if node is MeshInstance3D:
		_consider_mesh(node as MeshInstance3D)


func _on_tree_node_removed(node: Node) -> void:
	if node is MeshInstance3D:
		_unregister_mesh(node as MeshInstance3D)


func _scan_subtree(node: Node) -> void:
	if not is_instance_valid(node):
		return
	if node is MeshInstance3D:
		_consider_mesh(node as MeshInstance3D)
	for child in node.get_children():
		_scan_subtree(child)


func _consider_mesh(mesh: MeshInstance3D) -> void:
	if not is_instance_valid(mesh) or not mesh.is_inside_tree() or _level_root == null \
			or not _level_root.is_ancestor_of(mesh) or mesh.mesh == null:
		return
	if _receivers.has(mesh):
		return
	if _is_wind_only_cushion(mesh):
		return
	var surfaces: Array = []
	for surface_index in mesh.mesh.get_surface_count():
		var active_material := mesh.get_active_material(surface_index)
		if not active_material is StandardMaterial3D:
			continue
		var base := active_material as StandardMaterial3D
		if not _is_moss_surface(mesh, surface_index, base):
			continue
		var receiver := _build_receiver(mesh, surface_index, base)
		if receiver == null:
			continue
		surfaces.append(receiver)
		_register_support(receiver.support)
	if not surfaces.is_empty():
		_receivers[mesh] = surfaces


func _is_wind_only_cushion(mesh: MeshInstance3D) -> bool:
	# CreekVegetation owns the Trail Cushion's pose and sole-pressure spring;
	# its custom shader reads the same shared wind globals as these moss surfaces.
	if mesh.material_override is ShaderMaterial:
		var override := mesh.material_override as ShaderMaterial
		if override.shader == CUSHION_SHADER:
			return true
	if mesh.mesh == null:
		return false
	for surface_index in mesh.mesh.get_surface_count():
		var active := mesh.get_active_material(surface_index)
		if active is ShaderMaterial and (active as ShaderMaterial).shader == CUSHION_SHADER:
			return true
	return false


func _is_moss_surface(mesh: MeshInstance3D, surface_index: int, material: StandardMaterial3D) -> bool:
	# Match authored moss material slots so mixed assets keep their botanical,
	# bark, and stone surfaces unchanged.
	var slot_name := material.resource_name.strip_edges().to_lower()
	if slot_name in [
		"moss", "mossbase", "m_cushionmoss", "m_valleymoss", "m_valleybouldermoss",
		"m_valleymosstips", "m_valleygatemoss", "m_valleyvaultmoss", "mi_forest_mossbank"
	] \
			or slot_name.ends_with(" moss"):
		return true
	# The legacy birch trail cushion uses authored slots named MossBase,
	# UnderNap, and TipNap. Some imported copies retain only Woodland_00 names;
	# the base moss is still the first surface on that single shared mesh. Do not
	# infer moss from the mesh name: its nap and tip materials stay rigid.
	var scene_path := mesh.scene_file_path.to_lower()
	return scene_path.contains("birch_trail_plush_moss") and surface_index == 0


func _build_receiver(mesh: MeshInstance3D, surface_index: int, base: StandardMaterial3D) -> MossSurface:
	var arrays := mesh.mesh.surface_get_arrays(surface_index)
	if arrays.is_empty():
		return null
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	if vertices.is_empty():
		return null
	var receiver := MossSurface.new()
	receiver.mesh = mesh
	receiver.surface_index = surface_index
	receiver.previous_override = mesh.get_surface_override_material(surface_index)
	receiver.support = _find_support(mesh)
	receiver.is_soft_moss = _is_soft_moss(mesh)
	receiver.local_bounds = _bounds_for(vertices)
	var indices: Variant = arrays[Mesh.ARRAY_INDEX]
	var triangle_count: int = vertices.size() / 3
	if indices is PackedInt32Array and not indices.is_empty():
		triangle_count = indices.size() / 3
	# Keep exact contact projection for the passable moss mounds. Only large,
	# fixed cover surfaces use direct world anchors to avoid a costly face scan.
	receiver.approximate_contacts = not receiver.is_soft_moss and triangle_count > MAX_CONTACT_PROJECTION_TRIANGLES
	if not receiver.approximate_contacts:
		if indices == null or indices.is_empty():
			receiver.faces = vertices.duplicate()
		else:
			receiver.faces.resize(indices.size())
			for index in indices.size():
				receiver.faces[index] = vertices[indices[index]]
	receiver.material = _make_response_material(base, receiver)
	mesh.set_surface_override_material(surface_index, receiver.material)
	mesh.extra_cull_margin = maxf(mesh.extra_cull_margin, 0.04)
	return receiver


func _bounds_for(vertices: PackedVector3Array) -> AABB:
	var minimum := vertices[0]
	var maximum := vertices[0]
	for vertex in vertices:
		minimum = minimum.min(vertex)
		maximum = maximum.max(vertex)
	return AABB(minimum, maximum - minimum)


func _find_support(mesh: MeshInstance3D) -> CollisionObject3D:
	var ancestor := mesh.get_parent()
	while ancestor != null and ancestor != _level_root:
		if ancestor is CollisionObject3D:
			return ancestor as CollisionObject3D
		ancestor = ancestor.get_parent()
	return null


func _is_soft_moss(mesh: MeshInstance3D) -> bool:
	# Imported mound scenes are freely walkable surface props. Keep moss on
	# boulder_variants and the wrapped scenery feature on the lower rock envelope.
	var ancestor: Node = mesh
	while ancestor != null and ancestor != _level_root:
		var scene_path := ancestor.scene_file_path.to_lower()
		if scene_path.contains("/mound_variants/") or scene_path.contains("birch_trail_plush_moss"):
			return true
		ancestor = ancestor.get_parent()
	return false


func _register_support(support: CollisionObject3D) -> void:
	if support == null:
		return
	_supports[support] = int(_supports.get(support, 0)) + 1


func _unregister_support(support: CollisionObject3D) -> void:
	if support == null or not _supports.has(support):
		return
	var remaining := int(_supports[support]) - 1
	if remaining <= 0:
		_supports.erase(support)
	else:
		_supports[support] = remaining


func _unregister_mesh(mesh: MeshInstance3D) -> void:
	if not _receivers.has(mesh):
		return
	var surfaces: Array = _receivers[mesh]
	for receiver_variant in surfaces:
		var receiver := receiver_variant as MossSurface
		if receiver == null:
			continue
		_unregister_support(receiver.support)
		if is_instance_valid(mesh) and mesh.mesh != null \
				and receiver.surface_index < mesh.mesh.get_surface_count() \
				and mesh.get_surface_override_material(receiver.surface_index) == receiver.material:
			mesh.set_surface_override_material(receiver.surface_index, receiver.previous_override)
	_receivers.erase(mesh)


func _make_response_material(base: StandardMaterial3D, receiver: MossSurface) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = PRESS_SHADER
	material.resource_name = "%s Moss Response" % base.resource_name
	material.set_shader_parameter("base_color", base.albedo_color)
	material.set_shader_parameter("base_texture", base.albedo_texture)
	material.set_shader_parameter("has_base_texture", base.albedo_texture != null)
	material.set_shader_parameter("normal_texture", base.normal_texture)
	material.set_shader_parameter("has_normal_texture", base.normal_enabled and base.normal_texture != null)
	material.set_shader_parameter("normal_strength", base.normal_scale)
	material.set_shader_parameter("roughness", base.roughness)
	material.set_shader_parameter("base_specular", base.metallic_specular)
	material.set_shader_parameter("uv_scale", Vector2(base.uv1_scale.x, base.uv1_scale.y))
	material.set_shader_parameter("uv_offset", Vector2(base.uv1_offset.x, base.uv1_offset.y))
	var slot_name := base.resource_name.to_lower()
	var packed_surface := slot_name in ["m_cushionmoss", "m_valleymoss", "m_valleybouldermoss"] \
		and base.ao_texture != null and base.roughness_texture == base.ao_texture
	material.set_shader_parameter("packed_surface_texture", base.ao_texture)
	material.set_shader_parameter("use_packed_surface_texture", packed_surface)
	material.set_shader_parameter("moss_contacts", receiver.contacts)
	material.set_shader_parameter("moss_rebound_age", receiver.rebound_ages)
	material.set_shader_parameter("moss_sway_amplitude", SOFT_MOSS_SWAY if receiver.is_soft_moss else SOLID_MOSS_SWAY)
	material.set_shader_parameter("moss_contact_radius", 0.30 if receiver.approximate_contacts else 0.17)
	material.set_shader_parameter("wind_bounds", Vector4(
		receiver.local_bounds.position.y,
		maxf(receiver.local_bounds.size.y, 0.001),
		receiver.local_bounds.get_center().x,
		receiver.local_bounds.get_center().z
	))
	var half := receiver.local_bounds.size * 0.5
	material.set_shader_parameter("wind_footprint", Vector2(maxf(half.x, 0.001), maxf(half.z, 0.001)))
	material.set_shader_parameter("water_caustic_strength", 0.0)
	return material


func _physics_process(delta: float) -> void:
	var runner_position := Vector3.INF
	var pose: ChibiPoseModifier
	if is_instance_valid(_runner):
		var runner_read_view := _runner.get_read_view()
		runner_position = runner_read_view.get_world_position()
		pose = _runner.pose_mod
	var contacts: Array = []
	var soles: Array = []
	if _actor_view != null and _actor_view.is_available():
		runner_position = _actor_view.get_world_position()
		if _contact_response_enabled and _actor_contacts.is_valid():
			var samples: Dictionary = _actor_contacts.call()
			contacts = samples.get("contacts", [])
			soles = samples.get("soles", [])
	elif _contact_response_enabled and pose != null:
		contacts = [
			_foot_contact(pose, 0), _foot_contact(pose, 1),
			pose.get_hand_press_contact(0), pose.get_hand_press_contact(1)
		]
		soles = [pose.get_visible_sole_world(0), pose.get_visible_sole_world(1)]
	for mesh_variant in _receivers.keys():
		var mesh := mesh_variant as MeshInstance3D
		if not is_instance_valid(mesh):
			continue
		var surfaces: Array = _receivers[mesh]
		for receiver_variant in surfaces:
			var receiver := receiver_variant as MossSurface
			if receiver == null or not is_instance_valid(receiver.mesh):
				continue
			var near_player := runner_position.is_finite() and _surface_near_runner(receiver, runner_position, CONTACT_NEAR_RADIUS)
			if not near_player and not _has_pending_animation(receiver):
				continue
			var dirty := false
			if _contact_response_enabled and contacts.size() == 4 and near_player:
				dirty = _tick_contacts(receiver, contacts, soles, delta)
			else:
				dirty = _decay_contacts(receiver, delta)
			if dirty:
				receiver.material.set_shader_parameter("moss_contacts", receiver.contacts)
				receiver.material.set_shader_parameter("moss_rebound_age", receiver.rebound_ages)
	if not _contact_response_enabled and not _has_pending_contacts():
		set_physics_process(false)


func _surface_near_runner(receiver: MossSurface, point: Vector3, extra_radius: float) -> bool:
	if not point.is_finite():
		return false
	var local_point := receiver.mesh.to_local(point)
	var closest := local_point.clamp(receiver.local_bounds.position, receiver.local_bounds.end)
	return receiver.mesh.to_global(closest).distance_squared_to(point) <= extra_radius * extra_radius


func _has_pending_animation(receiver: MossSurface) -> bool:
	for side in 4:
		if receiver.contacts[side].w > 0.001 or receiver.rebound_ages[side] >= 0.0:
			return true
	return false


func _has_pending_contacts() -> bool:
	for surfaces_variant in _receivers.values():
		for receiver_variant in surfaces_variant:
			var receiver := receiver_variant as MossSurface
			if receiver != null and _has_pending_animation(receiver):
				return true
	return false


func _tick_contacts(receiver: MossSurface, contacts: Array, soles: Array, delta: float) -> bool:
	var dirty := false
	for side in 4:
		var sample: Vector4 = receiver.contacts[side]
		var previous_strength := sample.w
		var previous_rebound_age := receiver.rebound_ages[side]
		var desired := 0.0
		var surface_point := Vector3.INF
		var contact: Dictionary = contacts[side]
		if not contact.is_empty():
			var contact_point: Vector3 = contact.get("point", Vector3.INF)
			var contact_normal: Vector3 = contact.get("normal", Vector3.UP)
			if receiver.support != null and contact.get("support") == receiver.support:
				surface_point = contact_point if receiver.approximate_contacts else \
					_cached_projection(receiver, side, contact_point, contact_normal, SURFACE_TOLERANCE, 1)
				if surface_point.is_finite():
					desired = 1.0
			elif _surface_near_runner(receiver, contact_point, BRUSH_RADIUS):
				surface_point = contact_point if receiver.approximate_contacts else \
					_cached_projection(receiver, side, contact_point, contact_normal, 0.18, 2)
				if surface_point.is_finite():
					var distance := 0.0 if receiver.approximate_contacts else contact_point.distance_to(surface_point)
					desired = 0.62 * (1.0 - smoothstep(0.08, BRUSH_RADIUS, distance))
		if desired <= 0.0 and side < 2 and side < soles.size():
			var sole: Vector3 = soles[side]
			if sole.is_finite() and _surface_near_runner(receiver, sole, BRUSH_SWEEP):
				surface_point = sole if receiver.approximate_contacts else \
					_cached_projection(receiver, side, sole, Vector3.UP, BRUSH_SWEEP, 3)
				if surface_point.is_finite():
					var distance := 0.0 if receiver.approximate_contacts else sole.distance_to(surface_point)
					if distance <= BRUSH_SWEEP:
						desired = 0.72 * (1.0 - smoothstep(0.12, BRUSH_SWEEP, distance))
		if desired <= 0.0 and side < 2 and _runner_is_brushing():
			var actor_transform: Transform3D
			if _actor_view != null:
				actor_transform = _actor_view.get_interpolated_world_transform()
			else:
				actor_transform = _runner.get_read_view().get_interpolated_world_transform()
			var lateral := actor_transform.basis.x * (-0.18 if side == 0 else 0.18)
			var body_anchor := actor_transform.origin + Vector3.UP * 0.32 + lateral
			var target := receiver.mesh.global_transform * receiver.local_bounds.get_center()
			var toward_surface := target - body_anchor
			if toward_surface.length() <= BRUSH_BODY_RADIUS:
				surface_point = body_anchor if receiver.approximate_contacts else \
					_cached_projection(receiver, side, body_anchor, toward_surface, BRUSH_BODY_RADIUS, 4)
				if surface_point.is_finite():
					var distance := 0.0 if receiver.approximate_contacts else body_anchor.distance_to(surface_point)
					desired = 0.48 * (1.0 - smoothstep(0.12, BRUSH_BODY_RADIUS, distance))
		if desired > 0.02 and receiver.rebound_ages[side] >= 0.0:
			receiver.rebound_ages[side] = -1.0
		if surface_point.is_finite() and desired > 0.001:
			sample.x = surface_point.x
			sample.y = surface_point.y
			sample.z = surface_point.z
		else:
			desired = 0.0
		sample.w = move_toward(sample.w, desired, delta / (CONTACT_FADE_IN if desired > sample.w else CONTACT_RECOVERY))
		if desired <= 0.0 and previous_strength > 0.02 and sample.w <= 0.02 \
				and receiver.rebound_ages[side] < 0.0:
			receiver.rebound_ages[side] = 0.0
		if receiver.rebound_ages[side] >= 0.0:
			receiver.rebound_ages[side] += delta
			if receiver.rebound_ages[side] > 0.46:
				receiver.rebound_ages[side] = -1.0
		if sample != receiver.contacts[side] or receiver.rebound_ages[side] != previous_rebound_age:
			receiver.contacts[side] = sample
			dirty = true
	return dirty


func _decay_contacts(receiver: MossSurface, delta: float) -> bool:
	var dirty := false
	for side in 4:
		var sample: Vector4 = receiver.contacts[side]
		var previous_strength := sample.w
		var previous_rebound_age := receiver.rebound_ages[side]
		sample.w = move_toward(sample.w, 0.0, delta / CONTACT_RECOVERY)
		if previous_strength > 0.02 and sample.w <= 0.02 and receiver.rebound_ages[side] < 0.0:
			receiver.rebound_ages[side] = 0.0
		if receiver.rebound_ages[side] >= 0.0:
			receiver.rebound_ages[side] += delta
			if receiver.rebound_ages[side] > 0.46:
				receiver.rebound_ages[side] = -1.0
		if sample != receiver.contacts[side] or receiver.rebound_ages[side] != previous_rebound_age:
			receiver.contacts[side] = sample
			dirty = true
	return dirty


func _cached_projection(receiver: MossSurface, side: int, point: Vector3, normal: Vector3, half_span: float, query_kind: int) -> Vector3:
	if not point.is_finite():
		return Vector3.INF
	var axis := normal.normalized() if normal.length_squared() > 0.0001 else Vector3.UP
	if receiver.last_sample_points[side].is_finite() \
			and receiver.last_sample_points[side].distance_squared_to(point) <= CONTACT_POINT_EPSILON_SQ \
			and receiver.last_sample_normals[side].is_finite() \
			and receiver.last_sample_normals[side].distance_squared_to(axis) <= 0.000001 \
			and is_equal_approx(receiver.last_sample_half_spans[side], half_span) \
			and receiver.last_sample_kinds[side] == query_kind:
		return receiver.surface_points[side]
	receiver.last_sample_points[side] = point
	receiver.last_sample_normals[side] = axis
	receiver.last_sample_half_spans[side] = half_span
	receiver.last_sample_kinds[side] = query_kind
	receiver.surface_points[side] = _project_surface(receiver, point, normal, half_span)
	return receiver.surface_points[side]


func _project_surface(receiver: MossSurface, point: Vector3, normal: Vector3, half_span: float) -> Vector3:
	if receiver.approximate_contacts:
		return Vector3.INF
	var axis := normal.normalized() if normal.length_squared() > 0.0001 else Vector3.UP
	var from := receiver.mesh.to_local(point + axis * half_span)
	var to := receiver.mesh.to_local(point - axis * half_span)
	if not receiver.local_bounds.intersects_segment(from, to):
		return Vector3.INF
	var best_position := Vector3.INF
	var best_distance := INF
	for index in range(0, receiver.faces.size(), 3):
		if index + 2 >= receiver.faces.size():
			break
		var hit: Variant = Geometry3D.segment_intersects_triangle(
			from, to, receiver.faces[index], receiver.faces[index + 1], receiver.faces[index + 2]
		)
		if hit is Vector3:
			var world_hit := receiver.mesh.to_global(hit)
			var distance := world_hit.distance_squared_to(point)
			if distance < best_distance:
				best_distance = distance
				best_position = world_hit
	return best_position


func _runner_is_brushing() -> bool:
	if _actor_view != null:
		return _actor_view.is_available() and (_actor_view.is_grounded() or _actor_view.get_movement_mode() in ["Climbing", "MantleUp", "LedgeShimmy"])
	if not is_instance_valid(_runner):
		return false
	var runner_read_view := _runner.get_read_view()
	return runner_read_view.is_grounded() \
		or runner_read_view.get_movement_mode() in ["Climbing", "MantleUp", "LedgeShimmy"]


func _foot_contact(pose: ChibiPoseModifier, side: int) -> Dictionary:
	var planted := pose.get_ground_press_contact(side)
	var runner_read_view := _runner.get_read_view()
	if not planted.is_empty() or runner_read_view.get_movement_mode() != "Locomotion" \
			or not runner_read_view.is_grounded() or runner_read_view.get_planar_speed() < 0.65:
		return planted
	# Keep the authored sole projection for support hulls. Each receiver caches its
	# drawn triangles and only reprojects after the support point moves 2 cm.
	for index in _runner.get_slide_collision_count():
		var floor_contact := _runner.get_slide_collision(index)
		var body := floor_contact.get_collider() as CollisionObject3D
		if body == null or not _supports.has(body) or floor_contact.get_normal().y < 0.55:
			continue
		var sole := pose.get_visible_sole_world(side)
		if not sole.is_finite():
			return {}
		var query := PhysicsRayQueryParameters3D.create(
			sole + Vector3.UP * 0.045, sole - Vector3.UP * 0.035, 1, [_runner.get_rid()]
		)
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if hit.get("collider") == body:
			return {"support": body, "point": hit.position, "normal": hit.normal}
	return {}


## Public state probes for shared woodland response fixtures.
func get_registered_moss_surface_count() -> int:
	var count := 0
	for surfaces_variant in _receivers.values():
		var surfaces: Array = surfaces_variant
		count += surfaces.size()
	return count


func get_contact_projection_disabled_surface_count() -> int:
	var count := 0
	for surfaces_variant in _receivers.values():
		for receiver_variant in surfaces_variant:
			var receiver := receiver_variant as MossSurface
			if receiver != null and receiver.approximate_contacts:
				count += 1
	return count


func get_active_contact_count() -> int:
	var count := 0
	for surfaces_variant in _receivers.values():
		var surfaces: Array = surfaces_variant
		for receiver_variant in surfaces:
			var receiver := receiver_variant as MossSurface
			for contact in receiver.contacts:
				if contact.w > 0.02:
					count += 1
	return count


func is_surface_registered(mesh: MeshInstance3D, surface_index: int) -> bool:
	if not _receivers.has(mesh):
		return false
	for receiver_variant in _receivers[mesh]:
		var receiver := receiver_variant as MossSurface
		if receiver != null and receiver.surface_index == surface_index:
			return true
	return false
