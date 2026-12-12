class_name ChibiCarryPresenter
extends Node3D
## Shows inventory carry visuals in front of Chibi's chest and asks the pose modifier to support them.

const CARRY_VISUAL_MAX_DIMENSION := 0.28
const CARRY_CHEST_RAISE := 0.20
const CARRY_FORWARD_OFFSET := 0.41
const CARRY_BOB_AMPLITUDE := 0.012
const CARRY_BOB_FREQUENCY_HZ := 0.72
const PICKUP_LIFT_START := -0.18
const PICKUP_LIFT_END := 0.0
const PICKUP_LIFT_DURATION := 0.62
const PICKUP_HOLD_DURATION := 0.22
const COMPATIBLE_STATES: Array[String] = ["Locomotion"]

var runner: ParkourController
var inventory: PlayerInventory
var hotbar: PlayerHotbar
var pose_modifier: ChibiPoseModifier
var carry_pose_modifier: ChibiCarryPoseModifier
var skeleton: Skeleton3D
var chest_bone := -1
var selected_root: Node3D
var acknowledgement_root: Node3D
var selected_item_id := &""
var acknowledgement_item_id: StringName = &""
var _ack_elapsed := -1.0
var _ack_lift := 0.0
var _pose_weight := 0.0
var _hand_targets_world := PackedVector3Array()
var _bob_elapsed := 0.0


func bind(
	target_runner: ParkourController,
	modifier: ChibiPoseModifier,
	carry_modifier: ChibiCarryPoseModifier,
	rig: Skeleton3D
) -> void:
	runner = target_runner
	pose_modifier = modifier
	carry_pose_modifier = carry_modifier
	skeleton = rig
	chest_bone = skeleton.find_bone("spine_01") if skeleton != null else -1
	if runner == null:
		return
	_bind_inventory()
	_bind_hotbar()
	_refresh_selected_item()
	set_process(true)


## Clear transient pickup lift and hand-pose history after a scene-local reset.
## Inventory and the selected shortcut remain owned by the runner.
func reset_transient_presentation() -> void:
	_clear_acknowledgement()
	_bob_elapsed = 0.0
	_pose_weight = 0.0
	_hand_targets_world.clear()
	if is_instance_valid(runner) and runner.anim_ctrl != null:
		runner.anim_ctrl.set_adaptive_carry_animation(false)
	if carry_pose_modifier != null:
		carry_pose_modifier.target_worlds = PackedVector3Array()
		carry_pose_modifier.pose_weight = 0.0
		carry_pose_modifier.pose_enabled = false


func _bind_inventory() -> void:
	inventory = runner.inventory
	if inventory != null and inventory.has_signal("item_accepted"):
		var callback := Callable(self, "_on_item_accepted")
		if not inventory.is_connected("item_accepted", callback):
			inventory.connect("item_accepted", callback)


func _bind_hotbar() -> void:
	hotbar = runner.hotbar
	if hotbar != null and hotbar.has_signal("selection_changed"):
		var callback := Callable(self, "_on_selection_changed")
		if not hotbar.is_connected("selection_changed", callback):
			hotbar.connect("selection_changed", callback)
		selected_item_id = hotbar.selected_item_id


func _process(delta: float) -> void:
	if not is_instance_valid(runner) or skeleton == null or chest_bone < 0:
		return
	_bob_elapsed += maxf(delta, 0.0)
	if acknowledgement_root != null:
		_advance_acknowledgement(delta)
	var eligible := _can_carry()
	_update_anchor(eligible)
	if acknowledgement_root != null:
		acknowledgement_root.visible = eligible
	var has_selected_item := selected_root != null and inventory.get_quantity(selected_item_id) > 0
	if selected_root != null:
		selected_root.visible = eligible and has_selected_item and acknowledgement_root == null
	var has_carry_visual := has_selected_item or acknowledgement_root != null
	if runner.anim_ctrl != null:
		runner.anim_ctrl.set_adaptive_carry_animation(eligible and has_carry_visual)
	var target_weight := 1.0 if eligible and has_carry_visual else 0.0
	_pose_weight = move_toward(_pose_weight, target_weight, maxf(delta, 0.0) * 8.0)
	if carry_pose_modifier != null:
		carry_pose_modifier.target_worlds = _hand_targets_world
		carry_pose_modifier.pose_weight = _pose_weight
		carry_pose_modifier.pose_enabled = eligible


func _update_anchor(eligible: bool) -> void:
	var item_root := acknowledgement_root if acknowledgement_root != null else selected_root
	if item_root == null or (item_root == selected_root and
		(inventory == null or inventory.get_quantity(selected_item_id) <= 0)):
		_hand_targets_world.clear()
		return

	var chest := skeleton.global_transform * skeleton.get_bone_global_pose(chest_bone)
	var actor_basis := runner.global_basis.orthonormalized()
	var bob := 0.0
	if eligible:
		bob = sin(_bob_elapsed * TAU * CARRY_BOB_FREQUENCY_HZ) * CARRY_BOB_AMPLITUDE
	var lift := _ack_lift if item_root == acknowledgement_root else 0.0
	var chest_forward_offset := (chest.origin - runner.global_position).dot(actor_basis.z)
	var center := chest.origin + Vector3.UP * (CARRY_CHEST_RAISE + bob + lift) \
		- actor_basis.z * (CARRY_FORWARD_OFFSET + chest_forward_offset)
	var half_height := _carry_visual_half_height(item_root)
	_place_visual_center(item_root, center)
	var bottom := center - Vector3.UP * half_height
	if pose_modifier != null:
		_hand_targets_world = pose_modifier.get_carry_hand_targets(skeleton, bottom)
	else:
		_hand_targets_world.clear()


func _can_carry() -> bool:
	if runner == null or not COMPATIBLE_STATES.has(runner.current_state):
		return false
	if not runner.is_on_floor() or runner.has_balance_footing():
		return false
	if pose_modifier != null and (
		pose_modifier.parkour_state != "Locomotion"
		or (pose_modifier.slide_dive_active and pose_modifier.slide_dive_phase < 1.0)
		or pose_modifier._wall_pose_blend > 0.03
		or pose_modifier._ledge_weight > 0.03
		or pose_modifier._swim_pose_weight > 0.02
		or pose_modifier._wade_weight > 0.02
		or pose_modifier._scarf_pose_blend > 0.03
		or pose_modifier.wade_weight_target > 0.02
		or pose_modifier.wind_pose_brace_blend > 0.08
		or pose_modifier.wind_pose_recoil_blend > 0.08
		or (pose_modifier.dive_gear != null and pose_modifier.dive_gear.gesture_weight > 0.02)
	):
		return false
	var phase := runner.scarf_glide_phase
	return not phase in [&"deploy", &"glide", &"stow", &"cancel"]


func _on_item_accepted(item_id: StringName, accepted_count: int) -> void:
	if accepted_count <= 0:
		return
	var scene := _carry_scene(item_id)
	if scene == null:
		return
	_clear_acknowledgement()
	acknowledgement_root = scene.instantiate() as Node3D
	if acknowledgement_root == null:
		return
	acknowledgement_item_id = item_id
	add_child(acknowledgement_root)
	_fit_carry_visual(acknowledgement_root)
	_ack_lift = PICKUP_LIFT_START
	_ack_elapsed = 0.0
	if selected_root != null:
		selected_root.visible = false


func _on_selection_changed(_slot: int, item_id: StringName) -> void:
	if selected_item_id == item_id:
		return
	selected_item_id = item_id
	_refresh_selected_item()


func _refresh_selected_item() -> void:
	if selected_root != null:
		selected_root.queue_free()
	selected_root = null
	if selected_item_id.is_empty():
		return
	var scene := _carry_scene(selected_item_id)
	if scene == null:
		return
	selected_root = scene.instantiate() as Node3D
	if selected_root != null:
		add_child(selected_root)
		_fit_carry_visual(selected_root)
		selected_root.visible = _can_carry() and acknowledgement_root == null


func _carry_scene(item_id: StringName) -> PackedScene:
	if inventory == null:
		return null
	var definition := inventory.get_definition(item_id)
	return definition.carry_scene if definition != null else null


func _fit_carry_visual(item_root: Node3D) -> void:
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
	if size > CARRY_VISUAL_MAX_DIMENSION:
		var fit := CARRY_VISUAL_MAX_DIMENSION / size
		item_root.scale *= fit
	item_root.set_meta("carry_visual_center", bounds.position + bounds.size * 0.5)
	item_root.set_meta("carry_visual_size", bounds.size)


func _carry_visual_half_height(item_root: Node3D) -> float:
	var visual_size: Vector3 = item_root.get_meta("carry_visual_size", Vector3.ZERO)
	return visual_size.y * item_root.global_basis.y.length() * 0.5


func _place_visual_center(item_root: Node3D, center_world: Vector3) -> void:
	var center_local: Vector3 = item_root.get_meta("carry_visual_center", Vector3.ZERO)
	item_root.global_position = center_world - item_root.global_basis * center_local


func _advance_acknowledgement(delta: float) -> void:
	_ack_elapsed += maxf(delta, 0.0)
	var lift_end := PICKUP_LIFT_DURATION
	var hold_end := lift_end + PICKUP_HOLD_DURATION
	if _ack_elapsed <= lift_end:
		var t := smoothstep(0.0, 1.0, _ack_elapsed / PICKUP_LIFT_DURATION)
		_ack_lift = lerpf(PICKUP_LIFT_START, PICKUP_LIFT_END, t)
	elif _ack_elapsed <= hold_end:
		_ack_lift = PICKUP_LIFT_END
	else:
		_clear_acknowledgement()


func _clear_acknowledgement() -> void:
	if acknowledgement_root != null:
		acknowledgement_root.queue_free()
		acknowledgement_root = null
	acknowledgement_item_id = &""
	_ack_elapsed = -1.0
	_ack_lift = 0.0
