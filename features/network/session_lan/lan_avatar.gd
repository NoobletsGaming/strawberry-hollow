class_name LanAvatar
extends Node3D

## A smoothed Chibi display for another LAN peer. It owns no input, physics, or
## gameplay authority; the host pose and carried item are presentation data.

const RUNNER_MODEL: PackedScene = preload("res://features/character/chibi_visual.tscn")
const RunnerAppearance := preload("res://features/runner/appearance/runner_appearance.gd")
const RUN_SPEED_THRESHOLD := 0.6
const INTERPOLATION_RATE := 13.0
const CARRY_HEIGHT := 1.22
const CARRY_MAX_DIMENSION := 0.28
const STRAWBERRY: ItemDefinition = preload("res://features/items/inventory/strawberry.tres")
const RIVER_PEBBLE: ItemDefinition = preload("res://features/items/inventory/river_pebble.tres")
const CARRY_ITEMS: Dictionary = {
	&"strawberry": STRAWBERRY,
	&"material.river_pebble": RIVER_PEBBLE,
}

var peer_id := 0
var carried_item_id: StringName = &""
var _target_transform := Transform3D.IDENTITY
var _has_pose := false
var _last_pose_usec := 0
var _target_speed := 0.0
var _is_running := false
var _model: Node3D
var _animation_player: AnimationPlayer
var _carried_visual: Node3D
var _appearance_profile: Dictionary = {}
var _profile_applied := false


func configure(remote_peer_id: int, profile: Dictionary = {}) -> bool:
	if remote_peer_id <= 0 or (peer_id != 0 and peer_id != remote_peer_id):
		return false
	peer_id = remote_peer_id
	if not is_instance_valid(_model):
		visible = false
	set_profile(profile)
	return is_instance_valid(_model)


func _use_model(scene: PackedScene) -> void:
	if is_instance_valid(_model) and _model.scene_file_path == scene.resource_path:
		return
	if is_instance_valid(_model):
		remove_child(_model)
		_model.queue_free()
	_model = scene.instantiate() as Node3D
	_model.name = "ChibiVisual"
	_model.rotation.y = PI
	add_child(_model)
	_animation_player = _find_animation_player(_model)
	_play_locomotion(_is_running)


func set_profile(profile: Dictionary) -> void:
	if peer_id <= 0:
		return
	var normalized := profile.duplicate(true)
	if normalized.has("profile") and normalized.profile is Dictionary:
		normalized = normalized.profile.duplicate(true)
	var appearance: Variant = normalized.get("appearance", {})
	if not appearance is Dictionary:
		appearance = {}
	var base := str(appearance.get("base", "chibi"))
	var styles: Variant = appearance.get("styles", {})
	var colors: Variant = appearance.get("colors", {})
	if not styles is Dictionary:
		styles = {}
	if not colors is Dictionary:
		colors = {}
	var appearance_data := {"base": base, "styles": styles, "colors": colors}
	var next_profile := {"name": str(normalized.get("name", "Chibi")), "appearance": appearance_data}
	if is_instance_valid(_model) and _profile_applied and next_profile == _appearance_profile:
		return
	_appearance_profile = next_profile.duplicate(true)
	_profile_applied = true
	var native: bool = base == "chibi" and colors.is_empty()
	for style in styles.values():
		if style != "chibi":
			native = false
			break
	if native:
		_use_model(RUNNER_MODEL)
		return
	# Custom profiles use the same compatible skeleton as the fitting room.
	var fitting := load(RunnerAppearance.FITTING_MODEL) as PackedScene
	if fitting == null:
		_use_model(RUNNER_MODEL)
		return
	_use_model(fitting)
	var skeletons := _model.find_children("*", "Skeleton3D", true, false)
	if skeletons.size() > 0:
		RunnerAppearance.apply(_model, skeletons[0] as Skeleton3D, base, styles, colors)


## Accepts the host-sanitized transform. Scale is stripped again locally so
## visual interpolation cannot inherit malformed or non-uniform basis scale.
func apply_pose(pose: Transform3D, host_carried_item: StringName = &"") -> void:
	if not is_instance_valid(_model) and not configure(peer_id):
		return
	if not pose.is_finite() or pose.basis.x.length_squared() < 0.000001 \
			or pose.basis.y.length_squared() < 0.000001 or pose.basis.z.length_squared() < 0.000001:
		return
	var normalized_pose := Transform3D(pose.basis.orthonormalized(), pose.origin)
	var now_usec := Time.get_ticks_usec()
	if _has_pose:
		var elapsed := maxf(float(now_usec - _last_pose_usec) / 1000000.0, 0.001)
		_target_speed = _target_transform.origin.distance_to(normalized_pose.origin) / elapsed
	else:
		_target_speed = 0.0
	_target_transform = normalized_pose
	_last_pose_usec = now_usec
	if not _has_pose:
		global_transform = normalized_pose
		_has_pose = true
		visible = true
	_set_carried_item(host_carried_item)
	_play_locomotion(_target_speed >= RUN_SPEED_THRESHOLD)


func has_current_pose() -> bool:
	return _has_pose and global_position.is_finite()


func map_marker_profile() -> Dictionary:
	if not _profile_applied:
		return {}
	var appearance: Variant = _appearance_profile.get("appearance", {})
	if not appearance is Dictionary:
		return {}
	return {
		"display_name": str(_appearance_profile.get("name", "Chibi")),
		"appearance": appearance.duplicate(true),
	}


func set_carried_item(item_id: StringName) -> void:
	_set_carried_item(item_id)


func _set_carried_item(item_id: StringName) -> void:
	if item_id == carried_item_id and (item_id.is_empty() or is_instance_valid(_carried_visual)):
		return
	carried_item_id = item_id
	if is_instance_valid(_carried_visual):
		_carried_visual.queue_free()
	_carried_visual = null
	if item_id.is_empty() or not CARRY_ITEMS.has(item_id):
		return
	var definition := CARRY_ITEMS[item_id] as ItemDefinition
	if definition == null or definition.carry_scene == null:
		return
	_carried_visual = definition.carry_scene.instantiate() as Node3D
	if _carried_visual == null:
		return
	_carried_visual.name = "CarriedItem"
	add_child(_carried_visual)
	_carried_visual.position = Vector3(0.0, CARRY_HEIGHT, 0.02)
	_fit_carried_visual(_carried_visual)


func _process(delta: float) -> void:
	if not _has_pose:
		return
	var blend := 1.0 - exp(-INTERPOLATION_RATE * maxf(delta, 0.0))
	var next_position := global_position.lerp(_target_transform.origin, blend)
	var current_rotation := Quaternion(global_basis.orthonormalized())
	var target_rotation := Quaternion(_target_transform.basis)
	var next_basis := Basis(current_rotation.slerp(target_rotation, blend))
	global_transform = Transform3D(next_basis, next_position)
	var should_run := _target_speed >= RUN_SPEED_THRESHOLD
	if should_run != _is_running:
		_play_locomotion(should_run)


func _play_locomotion(running: bool) -> void:
	_is_running = running
	if not is_instance_valid(_animation_player):
		return
	var animation_name := "Anim_Chibi_Run" if running else "Anim_Chibi_Idle"
	if _animation_player.has_animation(animation_name):
		_animation_player.play(animation_name, 0.14)


func _find_animation_player(root: Node) -> AnimationPlayer:
	if root is AnimationPlayer:
		return root as AnimationPlayer
	for child in root.get_children():
		var found := _find_animation_player(child)
		if found != null:
			return found
	return null


func _fit_carried_visual(item_root: Node3D) -> void:
	item_root.force_update_transform()
	var bounds := AABB()
	var has_bounds := false
	for mesh_instance: MeshInstance3D in item_root.find_children("*", "MeshInstance3D", true, false):
		if mesh_instance.mesh == null:
			continue
		var mesh_to_root := item_root.global_transform.affine_inverse() * mesh_instance.global_transform
		var mesh_bounds: AABB = mesh_to_root * mesh_instance.mesh.get_aabb()
		bounds = mesh_bounds if not has_bounds else bounds.merge(mesh_bounds)
		has_bounds = true
	if not has_bounds:
		return
	var size := maxf(bounds.size.x, maxf(bounds.size.y, bounds.size.z))
	if size > CARRY_MAX_DIMENSION:
		item_root.scale *= CARRY_MAX_DIMENSION / size
