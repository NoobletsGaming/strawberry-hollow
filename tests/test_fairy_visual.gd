extends "res://tests/sandboxed_test.gd"

const FAIRY_SCENE: PackedScene = preload("res://features/fairies/fairy_visual.tscn")
const PIP_RIG := preload("res://features/fairies/pip_rig.gd")
const REQUIRED_BONES := ["root", "body", "head", "arm_l", "arm_r", "wing_l", "wing_r", "leg_l", "leg_r"]
const FACE_KEYS := [
	"Blink_L", "Blink_R", "Look_Left", "Look_Right", "Look_Up", "Look_Down",
	"Mouth_Open", "Mouth_Smile", "Mouth_Pucker", "Brow_Lower_L", "Brow_Lower_R",
	"Brow_Raise_L", "Brow_Raise_R", "Expr_Angry", "Expr_Happy", "Expr_Sad",
	"Expr_Sleepy", "Expr_Focused", "Expr_Surprised", "Expr_Effort",
]

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var fairy := FAIRY_SCENE.instantiate() as FairyVisual
	root.add_child(fairy)
	await process_frame
	var scale_node := fairy.get_node_or_null("MeterScale") as Node3D
	_check(fairy.rotation.y > 3.0, "fairy visual faces Chibi's forward convention")
	_check(scale_node != null and scale_node.scale.is_equal_approx(Vector3.ONE * 0.01), "centimeter conversion is applied once on visual child")

	var controls := PIP_RIG.new(fairy)
	var skeleton: Skeleton3D = controls.skeleton
	_check(skeleton != null and skeleton.get_bone_count() == 92, "imported K1 Pip skeleton has 92 bones")
	if skeleton != null:
		for bone_name in REQUIRED_BONES:
			_check(skeleton.find_bone(bone_name) >= 0, "Pip skeleton includes %s" % bone_name)
		for side in ["_l", "_r"]:
			for joint in ["clavicle", "upperarm", "lowerarm", "hand", "thigh", "calf", "foot", "ball", "wing_upper", "wing_lower", "wing_upper_tip", "wing_lower_tip"]:
				_check(skeleton.find_bone(joint + side) >= 0, "Pip skeleton includes %s" % (joint + side))
			for digit in ["index", "middle", "ring", "pinky", "thumb"]:
				for segment in range(1, 3 if digit == "thumb" else 4):
					var bone_name := "hand%s_%s_%02d" % [side, digit, segment]
					_check(skeleton.find_bone(bone_name) >= 0, "Pip skeleton includes %s" % bone_name)

	var mesh: MeshInstance3D = controls.mesh
	_check(mesh != null and mesh.get_blend_shape_count() == FACE_KEYS.size(), "Pip has 20 native facial controls")
	if mesh != null:
		for key: String in FACE_KEYS:
			_check(mesh.find_blend_shape_by_name(key) >= 0, "Pip has native shape %s" % key)

	var player := _find_type(fairy, "AnimationPlayer") as AnimationPlayer
	_check(player != null, "imported Pip AnimationPlayer is present")
	if player != null:
		var imported := player.get_animation_library(&"")
		_check(imported != null and imported.has_animation(&"Anim_Pip_HoverWave"), "authored hover clip imported")
		_check(imported != null and imported.has_animation(&"Anim_Pip_Celebrate"), "authored celebrate clip imported")
		var hover := player.get_animation(&"fairy_runtime/hover")
		var celebrate := player.get_animation(&"fairy_runtime/celebrate")
		_check(hover != null and hover.loop_mode == Animation.LOOP_LINEAR, "private hover clip loops")
		_check(celebrate != null and celebrate.loop_mode == Animation.LOOP_NONE, "private celebrate clip is one-shot")
		_check(player.current_animation == &"fairy_runtime/hover", "hover starts automatically")
		fairy.play_celebrate()
		_check(player.current_animation == &"fairy_runtime/celebrate", "play_celebrate plays celebrate")
		fairy.play_hover()
		_check(player.current_animation == &"fairy_runtime/hover", "play_hover returns to hover")
		fairy.play_celebrate()
		player.advance(player.current_animation_length + 0.1)
		_check(player.current_animation == &"fairy_runtime/hover", "finished celebrate returns to hover")

	var height := _visual_height(fairy)
	_check(absf(height - 0.6) < 0.0005, "neutral visual height %.3fm matches the 60 cm K1 source" % height)
	if mesh != null:
		_check_faces(controls)
	if skeleton != null and skeleton.find_bone("upperarm_l") >= 0 and skeleton.find_bone("upperarm_r") >= 0:
		if player != null:
			player.stop()
		for side in ["_l", "_r"]:
			_check_hand(fairy, controls, side)
	print("Fairy visual checks: %d failures; height %.3fm" % [failures, height])
	quit(1 if failures > 0 else 0)


func _check_faces(controls) -> void:
	var other := FAIRY_SCENE.instantiate() as FairyVisual
	root.add_child(other)
	var other_controls := PIP_RIG.new(other)
	var mesh: MeshInstance3D = controls.mesh
	var other_mesh: MeshInstance3D = other_controls.mesh
	_check(other_mesh != null, "second Pip has its own facial mesh instance")
	if other_mesh == null:
		other.free()
		return

	other_controls.face({"Blink_R": 0.3})
	controls.face({"Blink_L": 0.65, "Mouth_Smile": 0.42})
	_check_shape(mesh, "Blink_L", 0.65)
	_check_shape(mesh, "Mouth_Smile", 0.42)
	_check_shape(mesh, "Blink_R", 0.0)
	_check_shape(other_mesh, "Blink_L", 0.0)
	_check_shape(other_mesh, "Blink_R", 0.3)

	controls.face({"Expr_Happy": 0.8})
	_check_shape(mesh, "Blink_L", 0.0)
	_check_shape(mesh, "Mouth_Smile", 0.0)
	_check_shape(mesh, "Expr_Happy", 0.8)
	controls.face({})
	for key: String in FACE_KEYS:
		_check_shape(mesh, key, 0.0)
	_check_shape(other_mesh, "Blink_R", 0.3)
	other_controls.face({})
	_check_shape(other_mesh, "Blink_R", 0.0)
	other.free()

func _check_shape(mesh: MeshInstance3D, key: String, expected: float) -> void:
	var index := mesh.find_blend_shape_by_name(key)
	_check(index >= 0, "Pip has native shape %s" % key)
	if index >= 0:
		_check(is_equal_approx(mesh.get_blend_shape_value(index), expected), "%s has weight %.2f" % [key, expected])

func _check_hand(fairy: FairyVisual, controls, side: String) -> void:
	var skeleton: Skeleton3D = controls.skeleton
	var upper := skeleton.find_bone("upperarm" + side)
	var lower := skeleton.find_bone("lowerarm" + side)
	var hand := skeleton.find_bone("hand" + side)
	_check(lower >= 0 and hand >= 0, "Pip has a lower arm and hand on %s" % side)
	if lower < 0 or hand < 0:
		return

	skeleton.reset_bone_poses()
	skeleton.force_update_all_bone_transforms()
	_check(_palm_shift(controls, side, hand) > 0.0001, "turning the %s hand moves its palm" % side)
	_check(_palm_shift(controls, side, lower) > 0.0001, "turning the %s lower arm moves its palm" % side)

	var original_transform := fairy.transform
	fairy.position = Vector3(2.0, 1.0, -3.0)
	fairy.rotation = Vector3(0.0, 0.71, 0.0)
	fairy.scale = Vector3.ONE * 0.23
	skeleton.reset_bone_poses()
	skeleton.force_update_all_bone_transforms()
	var finger_rotations: Dictionary = {}
	for digit in ["index", "middle", "ring", "pinky", "thumb"]:
		for segment in range(1, 3 if digit == "thumb" else 4):
			var finger := skeleton.find_bone("hand%s_%s_%02d" % [side, digit, segment])
			if finger >= 0:
				finger_rotations[finger] = skeleton.get_bone_pose_rotation(finger)

	var direction := (Vector3(0.36, 0.48, -0.8) if side == "_l" else Vector3(-0.4, 0.3, 0.87)).normalized()
	var result: Vector3 = controls.aim_arm(side, direction, 1.0, 1.0)
	skeleton.force_update_all_bone_transforms()
	var palm: Vector3 = controls.palm_world(side)
	var shoulder := skeleton.to_global(skeleton.get_bone_global_pose(upper).origin)
	_check(result.is_equal_approx(palm), "aim returns the %s palm in world space" % side)
	_check((palm - shoulder).normalized().dot(direction) > 0.98, "the %s palm aims in the requested world direction" % side)
	var grip_turn := 0.0
	for finger: int in finger_rotations:
		grip_turn = maxf(grip_turn, skeleton.get_bone_pose_rotation(finger).angle_to(finger_rotations[finger]))
	_check(grip_turn > 0.05, "grip bends native %s finger joints" % side)
	skeleton.reset_bone_poses()
	fairy.transform = original_transform

func _palm_shift(controls, side: String, bone: int) -> float:
	var skeleton: Skeleton3D = controls.skeleton
	var before: Vector3 = controls.palm_world(side)
	var rotation := skeleton.get_bone_pose_rotation(bone)
	var shift := 0.0
	for axis: Vector3 in [Vector3.RIGHT, Vector3.UP, Vector3.BACK]:
		skeleton.set_bone_pose_rotation(bone, rotation * Quaternion(axis, deg_to_rad(65.0)))
		skeleton.force_update_all_bone_transforms()
		var after: Vector3 = controls.palm_world(side)
		shift = maxf(shift, before.distance_to(after))
	skeleton.set_bone_pose_rotation(bone, rotation)
	skeleton.force_update_all_bone_transforms()
	return shift

func _find_type(node: Node, type_name: String) -> Node:
	if node.get_class() == type_name:
		return node
	for child in node.get_children():
		var result := _find_type(child, type_name)
		if result != null:
			return result
	return null


func _visual_height(node: Node3D) -> float:
	var min_y := INF
	var max_y := -INF
	var mesh_nodes: Array[MeshInstance3D] = []
	_collect_meshes(node, mesh_nodes)
	for mesh_node in mesh_nodes:
		var bounds := mesh_node.get_aabb()
		for corner_index in range(8):
			var corner := Vector3(
				bounds.position.x + (bounds.size.x if corner_index & 1 else 0.0),
				bounds.position.y + (bounds.size.y if corner_index & 2 else 0.0),
				bounds.position.z + (bounds.size.z if corner_index & 4 else 0.0)
			)
			var world_corner := mesh_node.global_transform * corner
			min_y = minf(min_y, world_corner.y)
			max_y = maxf(max_y, world_corner.y)
	return max_y - min_y


func _collect_meshes(node: Node, result: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		result.append(node as MeshInstance3D)
	for child in node.get_children():
		_collect_meshes(child, result)


func _check(condition: bool, description: String) -> void:
	if condition:
		return
	failures += 1
	push_error("FAIL: %s" % description)
