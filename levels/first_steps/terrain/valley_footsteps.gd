extends Node3D

const FootprintTrail := preload("res://features/runner/vfx/footprint_trail.gd")
const DIRT_PUFF := preload("res://features/runner/vfx/footstep_dirt_puff.tscn")
const GRASS_TUFTS := preload("res://features/runner/vfx/footstep_grass_tufts.tscn")

# Paint slots are authored in woodland_terrain_assets.tres.
const MEADOW_GRASS := 0
const INTERACTIVE_MEADOW := 4
const WARM_PATH := 1
const CREEK_EARTH := 2
const MOSSY_STONE := 3
const FOOT_SIDES := [&"foot_l", &"foot_r"]
const MOSS_CONTACT_RADIUS := 0.045
const MOSS_RIPPLE_CAPACITY := 4
const MOSS_RIPPLE_DURATION := 0.4
const GRASS_PRINT_DEPTH := 0.022
const DIRT_PRINT_DEPTH := 0.030

var _terrain: Terrain3D
var _runner: ParkourController
var _trail: FootprintTrail
var _particles_enabled := true
var _moss_contacts := PackedVector3Array([Vector3.INF, Vector3.INF])
var _ripple_count: int = 0
var _ripple_events: PackedVector4Array = PackedVector4Array([
	Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO,
])
var _moss_buffer: SubViewport
var _moss_was_drawn := false


func setup(
		runner: ParkourController,
		terrain: Terrain3D,
		surface_impressions_enabled: bool = true
) -> void:
	_runner = runner
	_terrain = terrain
	_particles_enabled = DisplayServer.get_name() != "headless"
	if surface_impressions_enabled:
		# Terrain3D 1.1 redraws this buffer only when its clipmap target moves.
		_moss_buffer = terrain.get_node_or_null("DBufferViewport") as SubViewport
		_trail = FootprintTrail.new()
		_trail.name = "FootprintTrail"
		add_child(_trail)
		_trail.setup(_apply_footprints)
	runner.ground_footstep_planted.connect(_on_footstep)
	runner.ground_footsteps_reset.connect(_clear)
	if _trail != null:
		_publish_moss_ripples()
	set_process(false)


func _process(delta: float) -> void:
	if _ripple_count <= 0:
		return
	var write_index := 0
	for read_index in _ripple_count:
		var event := _ripple_events[read_index]
		event.z += delta
		if event.z >= MOSS_RIPPLE_DURATION:
			continue
		_ripple_events[write_index] = event
		write_index += 1
	for index in range(write_index, MOSS_RIPPLE_CAPACITY):
		_ripple_events[index] = Vector4.ZERO
	_ripple_count = write_index
	if _ripple_count == 0:
		set_process(false)
	_publish_moss_ripples()


func _physics_process(_delta: float) -> void:
	if _trail == null or _runner.pose_mod == null or _terrain.tessellation_level == 0:
		return
	var runner_read_view := _runner.get_read_view()
	var grounded := runner_read_view.get_movement_mode() == "Locomotion" \
		and runner_read_view.is_grounded()
	var settling := grounded \
		and runner_read_view.get_planar_speed() < _runner.config.run_anim_threshold
	for foot in FOOT_SIDES.size():
		var contact := _moss_contacts[foot]
		var anchor := _runner.pose_mod.get_ground_contact_target_world(foot, Vector3.INF)
		if grounded and contact.is_finite() and anchor.is_finite() and anchor.distance_to(contact) < MOSS_CONTACT_RADIUS:
			continue
		if settling:
			var sole := _runner.pose_mod.get_visible_sole_world(foot)
			if sole.is_finite() and contact.is_finite() and sole.distance_to(contact) < MOSS_CONTACT_RADIUS:
				continue
			if sole.is_finite() and _moss_weight(_terrain.data.get_texture_id(sole)) > 0.04:
				# Idle shoes lack gait anchors. Confirm contact with the terrain
				# so standing on a prop above painted moss leaves it undisturbed.
				var ray := PhysicsRayQueryParameters3D.create(
					sole + Vector3.UP * 0.05, sole - Vector3.UP * 0.05, 1, [_runner.get_rid()])
				var hit := get_world_3d().direct_space_state.intersect_ray(ray)
				if not hit.is_empty() and hit.rid == _terrain.collision.get_rid() \
						and WaterBody3D.find_at(_runner, hit.position) == null:
					_press_moss(foot, hit.position, -_runner.visual_pivot.global_basis.z)
					continue
		if contact.is_finite():
			_trail.release_moss(FOOT_SIDES[foot])
			_moss_contacts[foot] = Vector3.INF


func _on_footstep(side: StringName, position: Vector3, normal: Vector3, forward: Vector3, support: Node3D, support_rid: RID) -> void:
	if support != _terrain and support_rid != _terrain.collision.get_rid():
		return
	var paint := _terrain.data.get_texture_id(position)
	if not paint.is_finite():
		return
	var trail_available := _trail != null
	if trail_available:
		var moss_strength := _moss_weight(paint)
		if moss_strength > 0.04:
			_add_moss_ripple(position, moss_strength)
			_press_moss(0 if side == FOOT_SIDES[0] else 1, position, forward)
	var surface := int(paint.y if paint.z >= 0.5 else paint.x)
	var grass := surface == MEADOW_GRASS or surface == INTERACTIVE_MEADOW
	if not grass and surface != WARM_PATH and surface != CREEK_EARTH:
		return
	if trail_available:
		_trail.stamp(position, forward, side, GRASS_PRINT_DEPTH if grass else DIRT_PRINT_DEPTH, grass)
	if _particles_enabled:
		var burst := (GRASS_TUFTS if grass else DIRT_PUFF).instantiate() as Node3D
		var basis := Basis(normal.cross(-forward), normal, -forward)
		burst.transform = global_transform.affine_inverse() * Transform3D(basis, position + normal * 0.025)
		add_child(burst)


func _press_moss(foot: int, position: Vector3, forward: Vector3) -> void:
	_moss_contacts[foot] = position
	_trail.press_moss(position, forward, FOOT_SIDES[foot])
	if _terrain.tessellation_level == 0:
		_trail.release_moss(FOOT_SIDES[foot])


func _add_moss_ripple(position: Vector3, strength: float) -> void:
	if _ripple_count == MOSS_RIPPLE_CAPACITY:
		for index in range(1, MOSS_RIPPLE_CAPACITY):
			_ripple_events[index - 1] = _ripple_events[index]
		_ripple_count = MOSS_RIPPLE_CAPACITY - 1
	_ripple_events[_ripple_count] = Vector4(
		position.x,
		position.z,
		0.0,
		clampf(strength, 0.0, 1.0)
	)
	_ripple_count += 1
	set_process(true)
	_publish_moss_ripples()


func _publish_moss_ripples() -> void:
	if _terrain == null or _terrain.material == null:
		return
	var material_rid := _terrain.material.get_material_rid()
	if not material_rid.is_valid():
		return
	RenderingServer.material_set_param(material_rid, &"moss_ripple_count", _ripple_count)
	RenderingServer.material_set_param(material_rid, &"moss_ripple_events", _ripple_events)


func _moss_weight(paint: Vector3) -> float:
	if not paint.is_finite():
		return 0.0
	return (1.0 - paint.z if int(paint.x) == MOSSY_STONE else 0.0) \
		+ (paint.z if int(paint.y) == MOSSY_STONE else 0.0)


func _apply_footprints(count: int, poses: PackedVector4Array, styles: PackedVector4Array) -> void:
	_publish_footprints(_terrain.material.get_material_rid(), count, poses, styles)
	if _moss_buffer == null or _terrain.tessellation_level == 0:
		return
	var moss_visible := false
	for i in count:
		if styles[i].w == FootprintTrail.MOSS_STYLE:
			moss_visible = true
			break
	if moss_visible or _moss_was_drawn:
		_publish_footprints(_terrain.material.get_buffer_material_rid(), count, poses, styles)
		_moss_buffer.render_target_update_mode = SubViewport.UPDATE_ONCE
	_moss_was_drawn = moss_visible


func _publish_footprints(material_rid: RID, count: int, poses: PackedVector4Array, styles: PackedVector4Array) -> void:
	if not material_rid.is_valid():
		return
	RenderingServer.material_set_param(material_rid, &"footprint_count", count)
	if count > 0:
		RenderingServer.material_set_param(material_rid, &"footprint_pose", poses)
		RenderingServer.material_set_param(material_rid, &"footprint_style", styles)


func _clear() -> void:
	if _trail != null:
		_moss_contacts.fill(Vector3.INF)
		_ripple_count = 0
		_ripple_events.fill(Vector4.ZERO)
		_publish_moss_ripples()
		_trail.clear()
	set_process(false)
	for child in get_children():
		if child is GPUParticles3D:
			child.hide()
			child.queue_free()
