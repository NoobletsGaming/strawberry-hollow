class_name ChibiCarryAdapter
extends Node3D
## Game-side carry visual and optional soft hand-brace adapter for Chibi.
## Renders the selected or newly picked-up item in front of Chibi's chest and
## submits optional SOFT_BRACE targets to ChibiAnimationPresenter.pose_receiver.

const CARRY_VISUAL_MAX_DIMENSION := 0.28
const CARRY_CHEST_RAISE := 0.18
const CARRY_FORWARD_OFFSET := 0.40
const CARRY_BOB_AMPLITUDE := 0.012
const CARRY_BOB_FREQUENCY_HZ := 0.72
const PICKUP_LIFT_START := -0.18
const PICKUP_LIFT_END := 0.0
const PICKUP_LIFT_DURATION := 0.62
const PICKUP_HOLD_DURATION := 0.22
const HAND_SIDE_OFFSET := 0.14
const HAND_VERTICAL_OFFSET := -0.02

var _character: ShCharacter3D
var _presenter: ChibiAnimationPresenter
var _inventory: PlayerInventory
var _hotbar: PlayerHotbar
var _external_busy_check: Callable = Callable()
var _skeleton: Skeleton3D
var _chest_bone := -1
var _selected_root: Node3D
var _acknowledgement_root: Node3D
var _selected_item_id: StringName = &""
var _acknowledgement_item_id: StringName = &""
var _ack_elapsed := -1.0
var _ack_lift := 0.0
var _bob_elapsed := 0.0
var _left_hand_token := 0
var _right_hand_token := 0
var _bound := false


func bind(
	character: ShCharacter3D,
	presenter: ChibiAnimationPresenter,
	player_inventory: PlayerInventory,
	player_hotbar: PlayerHotbar,
	external_busy_check: Callable = Callable()
) -> bool:
	unbind()
	if not is_instance_valid(character) or player_inventory == null or player_hotbar == null:
		return false
	_character = character
	_presenter = presenter
	_inventory = player_inventory
	_hotbar = player_hotbar
	_external_busy_check = external_busy_check
	_resolve_skeleton()
	if not _inventory.item_accepted.is_connected(_on_item_accepted):
		_inventory.item_accepted.connect(_on_item_accepted)
	if not _inventory.changed.is_connected(_on_inventory_changed):
		_inventory.changed.connect(_on_inventory_changed)
	if not _hotbar.selection_changed.is_connected(_on_selection_changed):
		_hotbar.selection_changed.connect(_on_selection_changed)
	_selected_item_id = _hotbar.selected_item_id
	_bound = true
	_refresh_selected_item()
	set_process(true)
	return true


func unbind() -> void:
	_release_hand_targets()
	_clear_acknowledgement()
	if is_instance_valid(_selected_root):
		_selected_root.queue_free()
	_selected_root = null
	if _inventory != null:
		if _inventory.item_accepted.is_connected(_on_item_accepted):
			_inventory.item_accepted.disconnect(_on_item_accepted)
		if _inventory.changed.is_connected(_on_inventory_changed):
			_inventory.changed.disconnect(_on_inventory_changed)
	if _hotbar != null and _hotbar.selection_changed.is_connected(_on_selection_changed):
		_hotbar.selection_changed.disconnect(_on_selection_changed)
	_character = null
	_presenter = null
	_inventory = null
	_hotbar = null
	_external_busy_check = Callable()
	_skeleton = null
	_chest_bone = -1
	_selected_item_id = &""
	_bob_elapsed = 0.0
	_bound = false
	set_process(false)


func is_bound() -> bool:
	return _bound and is_instance_valid(_character)


func reset_transient_presentation() -> void:
	_clear_acknowledgement()
	_bob_elapsed = 0.0
	_release_hand_targets()


func is_carrying_visible_item() -> bool:
	if is_instance_valid(_acknowledgement_root) and _acknowledgement_root.visible:
		return true
	return is_instance_valid(_selected_root) and _selected_root.visible


func _ready() -> void:
	set_process(_bound)


func _exit_tree() -> void:
	unbind()


func _process(delta: float) -> void:
	if not _bound or not is_instance_valid(_character):
		return
	if _skeleton == null or _chest_bone < 0:
		_resolve_skeleton()
	_bob_elapsed += maxf(delta, 0.0)
	if _acknowledgement_root != null:
		_advance_acknowledgement(delta)
	var eligible := _can_carry()
	var item_root := _acknowledgement_root if _acknowledgement_root != null else _selected_root
	var has_selected := _selected_root != null and _inventory != null \
		and _inventory.get_quantity(_selected_item_id) > 0
	if _acknowledgement_root != null:
		_acknowledgement_root.visible = eligible
	if _selected_root != null:
		_selected_root.visible = eligible and has_selected and _acknowledgement_root == null
	var showing := eligible and (has_selected or _acknowledgement_root != null) and item_root != null
	if showing:
		var center := _compute_carry_center(item_root)
		_place_visual_center(item_root, center)
		_update_hand_targets(center)
	else:
		_release_hand_targets()


func _can_carry() -> bool:
	if not is_instance_valid(_character) or not _character.is_inside_tree():
		return false
	if _character.get_locomotion_state_key() != ShCharacter3D.GROUNDED_KEY:
		return false
	if not _character.is_on_floor():
		return false
	if _external_busy_check.is_valid() and bool(_external_busy_check.call()):
		return false
	return true


func _compute_carry_center(item_root: Node3D) -> Vector3:
	var actor_basis := _character.global_basis.orthonormalized()
	var chest_origin := _character.global_position + Vector3.UP * 0.72
	if is_instance_valid(_skeleton) and _chest_bone >= 0:
		var chest := _skeleton.global_transform * _skeleton.get_bone_global_pose(_chest_bone)
		chest_origin = chest.origin
	var bob := sin(_bob_elapsed * TAU * CARRY_BOB_FREQUENCY_HZ) * CARRY_BOB_AMPLITUDE
	var lift := _ack_lift if item_root == _acknowledgement_root else 0.0
	return chest_origin + Vector3.UP * (CARRY_CHEST_RAISE + bob + lift) \
		- actor_basis.z * CARRY_FORWARD_OFFSET


func _update_hand_targets(center_world: Vector3) -> void:
	if not is_instance_valid(_presenter):
		return
	var receiver := _presenter.pose_receiver
	if receiver == null:
		return
	var actor_xform := _character.global_transform
	var inv_actor := actor_xform.affine_inverse()
	var local_center := inv_actor * center_world
	var left_local := Transform3D(
		Basis.IDENTITY,
		local_center + Vector3(-HAND_SIDE_OFFSET, HAND_VERTICAL_OFFSET, 0.0)
	)
	var right_local := Transform3D(
		Basis.IDENTITY,
		local_center + Vector3(HAND_SIDE_OFFSET, HAND_VERTICAL_OFFSET, 0.0)
	)
	if _left_hand_token == 0:
		_left_hand_token = receiver.acquire(ShSupportTarget.new(
			ShSupportTarget.SLOT_LEFT_HAND,
			_character,
			left_local,
			ShSupportTarget.Intent.SOFT_BRACE,
			ShSupportTarget.Source.FIXTURE
		))
	else:
		receiver.update_local_transform(ShSupportTarget.SLOT_LEFT_HAND, _left_hand_token, left_local)
	if _right_hand_token == 0:
		_right_hand_token = receiver.acquire(ShSupportTarget.new(
			ShSupportTarget.SLOT_RIGHT_HAND,
			_character,
			right_local,
			ShSupportTarget.Intent.SOFT_BRACE,
			ShSupportTarget.Source.FIXTURE
		))
	else:
		receiver.update_local_transform(ShSupportTarget.SLOT_RIGHT_HAND, _right_hand_token, right_local)


func _release_hand_targets() -> void:
	if is_instance_valid(_presenter) and _presenter.pose_receiver != null:
		var receiver := _presenter.pose_receiver
		if _left_hand_token != 0:
			receiver.release(ShSupportTarget.SLOT_LEFT_HAND, _left_hand_token)
		if _right_hand_token != 0:
			receiver.release(ShSupportTarget.SLOT_RIGHT_HAND, _right_hand_token)
	_left_hand_token = 0
	_right_hand_token = 0


func _resolve_skeleton() -> void:
	_skeleton = null
	_chest_bone = -1
	if not is_instance_valid(_character):
		return
	var found := _character.find_child("Skeleton3D", true, false) as Skeleton3D
	if found != null:
		_skeleton = found
		_chest_bone = _skeleton.find_bone("spine_01")


func _on_item_accepted(item_id: StringName, accepted_count: int) -> void:
	if accepted_count <= 0:
		return
	var scene := _carry_scene(item_id)
	if scene == null:
		return
	_clear_acknowledgement()
	_acknowledgement_root = scene.instantiate() as Node3D
	if _acknowledgement_root == null:
		return
	_acknowledgement_item_id = item_id
	add_child(_acknowledgement_root)
	_fit_carry_visual(_acknowledgement_root)
	_ack_lift = PICKUP_LIFT_START
	_ack_elapsed = 0.0
	if _selected_root != null:
		_selected_root.visible = false


func _on_inventory_changed() -> void:
	if _inventory != null and _inventory.get_quantity(_selected_item_id) <= 0:
		if is_instance_valid(_selected_root):
			_selected_root.hide()
		return
	if _selected_root == null and not _selected_item_id.is_empty():
		_refresh_selected_item()


func _on_selection_changed(_slot: int, item_id: StringName) -> void:
	if _selected_item_id == item_id:
		return
	_selected_item_id = item_id
	_refresh_selected_item()


func _refresh_selected_item() -> void:
	if is_instance_valid(_selected_root):
		_selected_root.queue_free()
	_selected_root = null
	if _selected_item_id.is_empty() or _inventory == null or _inventory.get_quantity(_selected_item_id) <= 0:
		return
	var scene := _carry_scene(_selected_item_id)
	if scene == null:
		return
	_selected_root = scene.instantiate() as Node3D
	if _selected_root != null:
		add_child(_selected_root)
		_fit_carry_visual(_selected_root)
		_selected_root.visible = _can_carry() and _acknowledgement_root == null


func _carry_scene(item_id: StringName) -> PackedScene:
	if _inventory == null:
		return null
	var definition := _inventory.get_definition(item_id)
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
	var max_dim := maxf(bounds.size.x, maxf(bounds.size.y, bounds.size.z))
	if max_dim > CARRY_VISUAL_MAX_DIMENSION:
		item_root.scale *= CARRY_VISUAL_MAX_DIMENSION / max_dim
	item_root.set_meta("carry_visual_center", bounds.position + bounds.size * 0.5)


func _place_visual_center(item_root: Node3D, center_world: Vector3) -> void:
	var center_local: Vector3 = item_root.get_meta("carry_visual_center", Vector3.ZERO)
	item_root.global_position = center_world - item_root.global_basis * center_local


func _advance_acknowledgement(delta: float) -> void:
	_ack_elapsed += maxf(delta, 0.0)
	var hold_end := PICKUP_LIFT_DURATION + PICKUP_HOLD_DURATION
	if _ack_elapsed <= PICKUP_LIFT_DURATION:
		var t := smoothstep(0.0, 1.0, _ack_elapsed / PICKUP_LIFT_DURATION)
		_ack_lift = lerpf(PICKUP_LIFT_START, PICKUP_LIFT_END, t)
	elif _ack_elapsed <= hold_end:
		_ack_lift = PICKUP_LIFT_END
	else:
		_clear_acknowledgement()


func _clear_acknowledgement() -> void:
	if is_instance_valid(_acknowledgement_root):
		_acknowledgement_root.queue_free()
	_acknowledgement_root = null
	_acknowledgement_item_id = &""
	_ack_elapsed = -1.0
	_ack_lift = 0.0
