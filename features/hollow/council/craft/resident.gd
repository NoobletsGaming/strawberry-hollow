extends "res://features/fairies/grove/grove_cast_actor.gd"
## One of the original Grove residents. Cloth, tools and expression pieces
## follow the actual bone pose, including during a handoff and a turn.

const KIT := preload("res://features/hollow/council/craft/bindings.gd")
const TAILOR := preload("res://features/hollow/council/craft/tailor.gd")
const CONTACT := preload("res://features/hollow/contact.gdshader")
enum Joint { SPINE, HEAD, ARM_L, ARM_R, WING_L, WING_R, PELVIS, LEG_L, LEG_R }
const BONES := ["spine", "head", "arm_l", "arm_r", "wing_l", "wing_r", "pelvis", "leg_l", "leg_r"]
const FABRIC := {
	&"elder": ["426e67", "aa9ea6", "cfbb92", "dba17d"],
	&"wonder": ["699043", "762e47", "654136", "eeaa81"],
	&"builder": ["b35b32", "482533", "23706b", "bb7957"],
}

var role: StringName
var _kit: KIT
var _anchors: Array[Node3D] = []
var _indices: Array[int] = []
var _rest_inverse: Array[Transform3D] = []
var _axis: Array[Basis] = []
var _eyes: Array[Node3D] = []
var _brows: Array[Node3D] = []
var _lips: Array[Node3D] = []
var _mouth := Vector3.ZERO
var _left: Node3D
var _right: Node3D
var _hand := Vector3.ZERO
var _cord: Array[Node3D] = []
var _hazel: Node3D
var _age := 0.0
var _tilt := 0.0
var _smile := 0.0
var _brow := 0.0
var _attention := Vector3.BACK

func dress(who: StringName, model: PackedScene, kit: KIT) -> void:
	role = who
	_kit = kit
	setup(String(who), model.resource_path)
	_animation_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var colors: Array = FABRIC[role]
	var skin := _visual.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	# These three GLBs share the order of tunic, hair, trim, skin, eyes and
	# wings. Leave Wonder's last, berry-stained hand material untouched.
	for i in 4:
		skin.set_surface_override_material(i, kit.paint(colors[i]))
	var lashes := StandardMaterial3D.new()
	lashes.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	lashes.albedo_color = Color.TRANSPARENT
	skin.set_surface_override_material(4, lashes)
	var leaf := kit.paint("8ab66b" if role != &"elder" else "97bfad")
	skin.set_surface_override_material(5, leaf)
	var eyes := 0.681 if role == &"elder" else (0.651 if role == &"wonder" else 0.666)
	for bone: String in BONES:
		var idx := _skeleton.find_bone(bone)
		var rest := _skeleton.get_bone_global_rest(idx)
		_indices.append(idx)
		_rest_inverse.append(rest.affine_inverse())
		_axis.append(rest.basis.orthonormalized().transposed())
		_anchors.append(null)
	var head := _anchor(Joint.HEAD)
	_face(head, eyes)
	_costume(head, _anchor(Joint.SPINE), eyes)
	_left = _anchor(Joint.ARM_L)
	_right = _anchor(Joint.ARM_R)
	var tailor := TAILOR.new()
	tailor.hem(role, _anchor(Joint.PELVIS))
	tailor.limbs(role, [_left, _right], [_anchor(Joint.LEG_L), _anchor(Joint.LEG_R)])
	if role == &"builder":
		_tools()
	var ground := MeshInstance3D.new()
	var patch := PlaneMesh.new()
	patch.size = Vector2(0.64, 0.36)
	ground.mesh = patch
	ground.position.y = 0.006
	var contact := ShaderMaterial.new()
	contact.shader = CONTACT
	contact.set_shader_parameter("strength", 0.71)
	ground.material_override = contact
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ground)
	_age = 2.0 if role == &"elder" else (2.94 if role == &"wonder" else 4.0)

func _anchor(joint: Joint) -> Node3D:
	var part := Node3D.new()
	part.name = BONES[joint] + "_details"
	_skeleton.add_child(part)
	_anchors[joint] = part
	return part

func _face(head: Node3D, height: float) -> void:
	_mouth = Vector3(0, height - 0.040, 0.102)
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var eye := Node3D.new()
		head.add_child(eye)
		eye.position = Vector3(s * 0.040, height, 0.098)
		_eyes.append(eye)
		_kit.oval(eye, Vector3.ZERO, Vector3(0.019, 0.021, 0.013), "382029")
		_kit.oval(eye, Vector3(-0.005, 0.007, 0.011), Vector3.ONE * 0.0065, "fffbee")
		_kit.oval(head, Vector3(0.064 * s, height - 0.024, 0.083),
				Vector3(0.018, 0.008, 0.006), "e78073").rotation.y = 0.52 * s
		_brows.append(_kit.oval(head, Vector3(0.041 * s, height + 0.029, 0.097),
			Vector3(0.015, 0.0037, 0.003), "6d3c38"))
		_lips.append(_kit.rod(head, _mouth, _mouth + Vector3.RIGHT * 0.015, 0.003, "67353f"))

func _costume(head: Node3D, chest: Node3D, eyes: float) -> void:
	# Each craft has a different silhouette. Low tied silver hair and a
	# seed clasp, a berry picker’s bunch, and a practical teal head wrap.
	if role == &"elder":
		_kit.oval(head, Vector3(0, eyes + 0.131, -0.054), Vector3(0.083, 0.071, 0.070), "c2b8ac")
		_kit.oval(head, Vector3(-0.035, eyes + 0.095, 0.062), Vector3(0.082, 0.043, 0.045), "ccbeb2", 0.42)
		_kit.rod(head, Vector3(-0.060, eyes + 0.112, -0.075), Vector3(0.125, eyes + 0.178, 0.01), 0.007, "7e4b31")
		_kit.oval(head, Vector3(0.125, eyes + 0.178, 0.01), Vector3(0.019, 0.034, 0.013), "8aab59", -0.92)
		_kit.oval(chest, Vector3(0.0, 0.49, 0.092), Vector3(0.024, 0.033, 0.012), "eab550")
		for s: float in [-1.0, 1.0]:
			_kit.oval(chest, Vector3(0.061 * s, 0.521, 0.077), Vector3(0.075, 0.027, 0.021), "c5b696", s * 0.45)
	elif role == &"wonder":
		for j in 3:
			var angle := TAU * j / 3.0
			_kit.oval(head, Vector3(-0.093 + 0.020 * cos(angle), eyes + 0.093 + 0.018 * sin(angle), 0.063),
				Vector3.ONE * 0.024, "c0435a" if j == 0 else "8f2d49")
		_kit.oval(head, Vector3(-0.096, eyes + 0.142, 0.042), Vector3(0.021, 0.050, 0.021), "92b748", 0.92)
		_kit.oval(head, Vector3(-0.034, eyes + 0.078, 0.084), Vector3(0.054, 0.029, 0.034), "8e3750", 0.26)
		_kit.oval(chest, Vector3(-0.030, 0.406, 0.073), Vector3(0.027, 0.086, 0.014), "daac65", 0.47)
	else:
		_kit.oval(head, Vector3(0, eyes + 0.073, -0.011), Vector3(0.127, 0.034, 0.118), "257575", -0.13)
		for s: float in [-1.0, 1.0]:
			_kit.oval(head, Vector3(0.111 + 0.028 * s, eyes + 0.087, 0.014),
				Vector3(0.017, 0.055, 0.020), "408d81", -0.45 * s)
		_kit.loop(chest, Vector3(-0.011, 0.389, 0.101), 0.025, "f4b253")

func _tools() -> void:
	_hand = Vector3(0.154, 0.318, 0.024)
	for j in 3:
		_kit.loop(_right, _hand + Vector3(0.0, -0.039 + j * 0.005, 0.007 * j), 0.058, "e3ad5d")
	_hazel = Node3D.new()
	_left.add_child(_hazel)
	_hazel.position = Vector3(-_hand.x, _hand.y, _hand.z)
	_kit.rod(_hazel, Vector3(0, -0.06, 0), Vector3(-0.025, 0.124, 0), 0.014, "7e462a")
	_kit.rod(_hazel, Vector3(-0.013, 0.054, 0), Vector3(0.037, 0.094, 0), 0.009, "845137")
	_kit.oval(_hazel, Vector3(-0.025, 0.124, 0), Vector3(0.014, 0.011, 0.014), "f6cb8c", 0.39)
	for j in 3:
		_kit.oval(_hazel, Vector3(-0.009, 0.025 + 0.009 * j, 0), Vector3(0.019, 0.006, 0.019), "ffcd75")
	for j in 9:
		_cord.append(_kit.rod(_skeleton, Vector3.ZERO, Vector3.UP, 0.006, "e3ad5d"))

func _tie() -> void:
	var start := _right.transform * _hand
	var end := _left.transform * _hazel.position
	var p := start
	_hazel.basis = _left.basis.inverse() * Basis(Vector3.BACK, 0.19)
	for i in _cord.size():
		var t := float(i + 1) / float(_cord.size())
		var q := start.lerp(end, t)
		q.y -= 0.099 * sin(t * PI)
		q.z += 0.107 * sin(t * PI)
		_kit.stretch(_cord[i], p, q, 0.006)
		p = q

func _turn(joint: Joint, axis: Vector3, angle: float) -> void:
	var index := _indices[joint]
	var rotation_at_joint := _skeleton.get_bone_pose_rotation(index)
	_skeleton.set_bone_pose_rotation(index, rotation_at_joint * Quaternion(_axis[joint] * axis, angle))

func perform(delta: float, clip: StringName, look: Vector3, lean: float, mood: float,
		worry: float, hand: float, talk: float) -> void:
	_age += delta
	if get_current_clip() != clip:
		play_clip(clip, true)
	_skeleton.reset_bone_poses()
	_animation_player.advance(delta)
	var ease := 1.0 - exp(-delta * 6.3)
	_tilt = lerpf(_tilt, lean, ease)
	_smile = lerpf(_smile, mood, ease)
	_brow = lerpf(_brow, worry, ease)
	var direction := basis.inverse() * (look - position - Vector3.UP * 0.65)
	_attention = _attention.lerp(direction.normalized(), ease)
	var pitch := -atan2(_attention.y, Vector2(_attention.x, _attention.z).length())
	var yaw := atan2(_attention.x, _attention.z)
	_turn(Joint.SPINE, Vector3.RIGHT, absf(_tilt) * 0.31 + 0.021 * sin(_age * 3.2))
	_turn(Joint.HEAD, Vector3.UP, clampf(yaw, -0.54, 0.54))
	_turn(Joint.HEAD, Vector3.RIGHT, clampf(pitch, -0.44, 0.44) + 0.036 * talk * sin(_age * 11.0))
	_turn(Joint.HEAD, Vector3.BACK, _tilt)
	var blink := maxf(0.06, smoothstep(0.02, 0.11, absf(fposmod(_age, 3.79) - 1.85)))
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		_turn(Joint.WING_L if i == 0 else Joint.WING_R, Vector3.UP, side * (0.15 + 0.17 * sin(_age * 5.7 + side * 0.33)))
		_eyes[i].scale.y = blink
		_brows[i].rotation.z = -side * _brow * 0.51
		var lip := _mouth + Vector3(side * (0.013 + 0.005 * absf(_smile)), 0.009 * _smile, -0.001)
		_kit.stretch(_lips[i], _mouth + Vector3.DOWN * talk * (0.004 + 0.004 * sin(_age * 18.0)), lip, 0.0031)
	if role == &"builder":
		_turn(Joint.ARM_L, Vector3.RIGHT, -1.43 * hand)
		_turn(Joint.ARM_L, Vector3.BACK, 0.24 * hand)
		_turn(Joint.ARM_R, Vector3.RIGHT, -0.59 * hand)
	else:
		_turn(Joint.ARM_R, Vector3.RIGHT, -1.26 * hand)
		_turn(Joint.ARM_R, Vector3.BACK, 0.53 * hand)
	for i in _anchors.size():
		if _anchors[i] != null:
			_anchors[i].transform = _skeleton.get_bone_global_pose(_indices[i]) * _rest_inverse[i]
	if _hazel:
		_tie()
