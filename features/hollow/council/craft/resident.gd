extends "res://features/fairies/grove/grove_cast_actor.gd"
## One of the original Grove residents. Cloth, tools and expression pieces
## follow the actual bone pose, including during a handoff and a turn.

const KIT := preload("res://features/hollow/council/craft/bindings.gd")
const TAILOR := preload("res://features/hollow/council/craft/tailor.gd")
const FORM := preload("res://features/hollow/art/forms.gd")
const HAIR := preload("res://features/hollow/council/craft/hair.gd")
const WINGS := preload("res://features/hollow/council/craft/wings.gd")
const BODICE := preload("res://features/hollow/council/craft/bodice.gd")
const CONTACT := preload("res://features/hollow/contact.gdshader")
const BLUSH := preload("res://features/hollow/council/craft/blush.gdshader")
enum Joint { SPINE, HEAD, ARM_L, ARM_R, WING_L, WING_R, PELVIS, LEG_L, LEG_R }
const BONES := ["spine", "head", "arm_l", "arm_r", "wing_l", "wing_r", "pelvis", "leg_l", "leg_r"]
const FABRIC := {
	&"elder": ["426e67", "8b7e7c", "cfbb92", "c89478"],
	&"wonder": ["699043", "762e47", "654136", "eeaa81"],
	&"builder": ["b35b32", "482533", "23706b", "bb7957"],
	&"host": ["538986", "54382d", "dba95d", "c78d68"],
}

var role: StringName
var _kit: KIT
var _anchors: Array[Node3D] = []
var _indices: Array[int] = []
var _rest_inverse: Array[Transform3D] = []
var _axis: Array[Basis] = []
var _eyes: Array[Node3D] = []
var _irises: Array[Node3D] = []
var _brows: Array[Node3D] = []
var _lips: Array[Node3D] = []
var _mouth := Vector3.ZERO
var _mouth_inner: Node3D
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
var _eye_attention := Vector3.BACK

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
	# Sculpted hair and leaves replace the source cap and flat wing panels.
	# Keep the original skin, tunic and the berry picker's stained hand.
	skin.set_surface_override_material(1, lashes)
	skin.set_surface_override_material(5, lashes)
	var eyes := 0.681 if role == &"elder" else (0.651 if role in [&"wonder", &"host"] else 0.666)
	for bone: String in BONES:
		var idx := _skeleton.find_bone(bone)
		var rest := _skeleton.get_bone_global_rest(idx)
		_indices.append(idx)
		_rest_inverse.append(rest.affine_inverse())
		_axis.append(rest.basis.orthonormalized().transposed())
		_anchors.append(null)
	var head := _anchor(Joint.HEAD)
	_face(head, eyes)
	var chest := _anchor(Joint.SPINE)
	_costume(head, chest, eyes)
	BODICE.new().attach(chest, role)
	_left = _anchor(Joint.ARM_L)
	_right = _anchor(Joint.ARM_R)
	var wings := WINGS.new()
	wings.attach(_anchor(Joint.WING_L), -1.0, role)
	wings.attach(_anchor(Joint.WING_R), 1.0, role)
	_fingers(_left, -1.0)
	_fingers(_right, 1.0)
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
	var iris := {&"elder": "587a81", &"wonder": "806237", &"builder": "39776e", &"host": "705778"}
	var cheek_ink := ShaderMaterial.new()
	cheek_ink.shader = BLUSH
	cheek_ink.set_shader_parameter(&"pigment", Color(0.80, 0.30, 0.25, 0.56))
	var cheek_mesh := QuadMesh.new()
	cheek_mesh.size = Vector2(0.047, 0.028)
	cheek_mesh.material = cheek_ink
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var eye := Node3D.new()
		head.add_child(eye)
		# Follow the curve of the cheek and keep the lids close to the face.
		# A shallow profile prevents the coloured layers floating in profile.
		eye.position = Vector3(s * 0.040, height, 0.092)
		eye.rotation.y = s * 0.24
		eye.scale.z = 0.57
		_eyes.append(eye)
		# A warm lid surrounds a small coloured iris. The pieces blink together.
		_kit.oval(eye, Vector3.ZERO, Vector3(0.021, 0.023, 0.013), "75463e")
		_kit.oval(eye, Vector3(0,0,0.007), Vector3(0.0188, 0.0205, 0.011), "cda88e")
		var pupil := Node3D.new()
		eye.add_child(pupil)
		_irises.append(pupil)
		_kit.oval(pupil, Vector3(0,0,0.014), Vector3(0.0166, 0.0202, 0.008), iris[role])
		_kit.oval(pupil, Vector3(0,0.001,0.020), Vector3(0.0105, 0.0163, 0.005), "382029")
		_kit.oval(pupil, Vector3(-0.005, 0.007, 0.024), Vector3.ONE * 0.0042, "fffbee")
		_kit.oval(pupil, Vector3(0.006,-0.006,0.022), Vector3.ONE * 0.0012, "fffbee")
		_kit.rod(eye, Vector3(0.016*s,0.010,0.012), Vector3(0.025*s,0.015,0.009), 0.0025, "674038")
		var cheek := MeshInstance3D.new()
		cheek.mesh = cheek_mesh
		cheek.position = Vector3(0.060 * s, height - 0.023, 0.087)
		cheek.rotation.y = 0.46 * s
		cheek.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		head.add_child(cheek)
		for freckle in 3:
			var p := Vector3(s*(0.052 + 0.008*freckle), height-0.027+0.004*sin(freckle*2.2), 0.089-0.002*freckle)
			_kit.oval(head, p, Vector3(0.0024,0.0021,0.0018), "ad6854")
		var brow := Node3D.new()
		brow.position = Vector3(0.041 * s, height + 0.029, 0.097)
		head.add_child(brow)
		_brows.append(brow)
		var hair_ink := "928087" if role == &"elder" else "724337"
		for j in 3:
			var q := float(j - 1)
			var tuft := _kit.oval(brow, Vector3(q * 0.0073, 0.0018 * (1.0 - absf(q)), 0.0),
				Vector3(0.0078, 0.0029, 0.0027), hair_ink)
			tuft.rotation.z = -q * 0.16
		for j in 3:
			_lips.append(_kit.rod(head, _mouth, _mouth + Vector3.RIGHT * 0.015, 0.0026, "67353f"))
	var nose_ink := Color(FABRIC[role][3]).lerp(Color("db8574"), 0.25).to_html(false)
	_mouth_inner = _kit.oval(head, _mouth + Vector3(0,-0.001,-0.0005),
		Vector3(0.010,0.003,0.0028), "67353f")
	_kit.oval(head, Vector3(0,height-0.016,0.106), Vector3(0.007,0.012,0.007), nose_ink)
	_kit.oval(head, Vector3(0,height-0.020,0.111), Vector3(0.0085,0.007,0.008), nose_ink)
	_kit.oval(head, _mouth + Vector3(0,-0.007,0.001), Vector3(0.009,0.0028,0.003), "cd806d")
	_face_detail(head, height)

func _face_detail(head: Node3D, height: float) -> void:
	var form := FORM.new()
	var skin := Color(FABRIC[role][3])
	var crease := skin.lerp(Color("834c42"), 0.13)
	var inner := skin.lerp(Color("b46f60"), 0.36)
	for side: float in [-1.0, 1.0]:
		# A rounded pointed ear with a soft inner fold, visible below the hair.
		var turn := Basis(Vector3.BACK, -side * 0.40)
		var ear := Vector3(side*0.114, height-0.027, 0.012)
		form.oval(ear, Vector3(0.019,0.034,0.015), skin, turn, 12, 8, 0.24)
		form.oval(ear+Vector3(0,0,0.012), Vector3(0.010,0.021,0.005), inner, turn, 10, 7, 0.25)
		form.path(ear+Vector3(-side*0.002,-0.013,0.017), ear+Vector3(side*0.008,0.0,0.020),
			ear+Vector3(side*0.002,0.013,0.015), 0.0017, 0.0008, skin, 6, 5)
		# Lower eyelids sit on the cheek. Elder's short folds mark the corners
		# of the eyes and mouth without painting hard lines across her face.
		form.path(Vector3(side*0.024,height-0.021,0.096), Vector3(side*0.042,height-0.029,0.095),
			Vector3(side*0.059,height-0.021,0.090), 0.0015, 0.0006, crease, 7, 5)
		if role == &"elder":
			for j in 2:
				var y := height - 0.004 - j*0.010
				form.path(Vector3(side*0.060,y,0.091), Vector3(side*0.069,y-0.001,0.087),
					Vector3(side*0.073,y-0.004,0.081), 0.0008, 0.00035, crease, 6, 5)
			form.path(Vector3(side*0.018,height-0.040,0.103), Vector3(side*0.027,height-0.044,0.098),
				Vector3(side*0.031,height-0.053,0.095), 0.0009, 0.00035, crease, 6, 5)
			# Low, open rims leave her eyes visible as she looks over them.
			var rim := PackedVector3Array()
			var widths := PackedFloat32Array()
			for j in 17:
				var a := PI * float(j) / 16.0
				rim.append(Vector3(side * 0.040 + 0.025 * cos(a),
					height - 0.010 - 0.017 * sin(a), 0.111 - 0.006 * absf(cos(a))))
				widths.append(0.0014)
			form.twig(rim, widths, Color("a77f49"), 7)
			form.path(Vector3(side*0.065,height-0.010,0.105),
				Vector3(side*0.091,height+0.001,0.082),
				Vector3(side*0.113,height+0.002,0.032), 0.0017, 0.0011, Color("a77f49"), 8, 6)
	if role == &"elder":
		form.path(Vector3(-0.015,height-0.010,0.105), Vector3(0,height+0.001,0.118),
			Vector3(0.015,height-0.010,0.105), 0.0016, 0.0016, Color("a77f49"), 8, 7)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.91
	form.finish(head, "EarsAndExpression", mat, false)

func _hair(head: Node3D, height: float) -> void:
	HAIR.new().attach(head, height, role)

func _fingers(anchor: Node3D, side: float) -> void:
	var form := FORM.new()
	var skin := Color(FABRIC[role][3])
	for i in 4:
		if role == &"elder":
			# Open fingertips emerge past the palm when she raises her hand.
			var x := side * 0.157 + (i - 1.5) * 0.010
			var a := Vector3(x, 0.310, 0.034)
			var b := Vector3(x + (i - 1.5) * 0.003,
				0.267 + 0.006 * absf(i - 1.3), 0.037)
			form.capsule(a, b, 0.0053, skin, 0.70, 0.10, 9)
		else:
			var x := side*0.156 + (i-1.5)*0.010
			var a := Vector3(x, 0.326, 0.034)
			var b := Vector3(x + side*0.002, 0.299 + 0.003*absf(i-1.2), 0.037)
			form.capsule(a, b, 0.0063, skin, 0.72, 0.10, 8)
	if role == &"elder":
		form.capsule(Vector3(side * 0.139, 0.321, 0.030), Vector3(side * 0.121, 0.292, 0.043),
			0.007, skin, 0.72, 0.16, 9)
	else:
		form.capsule(Vector3(side*0.140,0.328,0.029), Vector3(side*0.136,0.311,0.041),
			0.008, skin, 0.72, 0.16, 9)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.89
	form.finish(anchor, "Fingers", mat, false)

func _costume(head: Node3D, chest: Node3D, eyes: float) -> void:
	_hair(head, eyes)
	# Each craft has a different silhouette. Low tied silver hair and a
	# seed clasp, a berry picker’s bunch, and a practical teal head wrap.
	if role == &"elder":
		_kit.oval(head, Vector3(0, eyes + 0.131, -0.054), Vector3(0.083, 0.071, 0.070), "716660")
		_kit.rod(head, Vector3(-0.060, eyes + 0.112, -0.075), Vector3(0.125, eyes + 0.178, 0.01), 0.007, "7e4b31")
		_kit.oval(head, Vector3(0.125, eyes + 0.178, 0.01), Vector3(0.019, 0.034, 0.013), "8aab59", -0.92)
		_kit.oval(chest, Vector3(0.0, 0.49, 0.095), Vector3(0.020, 0.026, 0.010), "a9753b")
		_kit.oval(chest, Vector3(0.0, 0.49, 0.104), Vector3(0.012, 0.018, 0.007), "d6a74e")
	elif role == &"host":
		# A tied seed pouch and a pale leaf pin mark the keeper of the guest room.
		_kit.oval(head, Vector3(0.032, eyes + 0.116, -0.052), Vector3(0.069, 0.057, 0.066), "5f392e")
		_kit.oval(head, Vector3(0.084, eyes + 0.093, 0.048), Vector3(0.026, 0.055, 0.018), "accb85", -0.46)
		_kit.oval(chest, Vector3(0.0, 0.407, 0.094), Vector3(0.039, 0.050, 0.019), "e7ac54")
		var pouch := Vector3(0.104,0.319,0.071)
		_kit.oval(chest, pouch, Vector3(0.043,0.050,0.025), "795139", -0.18)
		_kit.oval(chest, pouch+Vector3(0,0.024,0.012), Vector3(0.044,0.024,0.019), "b4814c", -0.18)
		_kit.oval(chest, pouch+Vector3(0.004,0.008,0.028), Vector3.ONE*0.008, "eac26a")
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
	# Eyes lead a turn, then settle under the head. This keeps the listener's
	# attention on the speaker or the work between their hands.
	_eye_attention = _eye_attention.lerp(direction.normalized(), 1.0 - exp(-delta * 17.0))
	var pitch := -atan2(_attention.y, Vector2(_attention.x, _attention.z).length())
	var yaw := atan2(_attention.x, _attention.z)
	var eye_yaw := wrapf(atan2(_eye_attention.x, _eye_attention.z) - clampf(yaw, -0.54, 0.54), -PI, PI)
	var eye_pitch := -atan2(_eye_attention.y, Vector2(_eye_attention.x, _eye_attention.z).length()) - clampf(pitch, -0.44, 0.44)
	var pupil_x := clampf(eye_yaw, -0.50, 0.50) * 0.0048
	var pupil_y := -clampf(eye_pitch, -0.45, 0.45) * 0.0046
	_turn(Joint.SPINE, Vector3.RIGHT, absf(_tilt) * 0.31 + 0.021 * sin(_age * 3.2))
	_turn(Joint.HEAD, Vector3.UP, clampf(yaw, -0.54, 0.54))
	_turn(Joint.HEAD, Vector3.RIGHT, clampf(pitch, -0.44, 0.44) + 0.036 * talk * sin(_age * 11.0))
	_turn(Joint.HEAD, Vector3.BACK, _tilt)
	var blink := maxf(0.06, smoothstep(0.02, 0.11, absf(fposmod(_age, 3.79) - 1.85)))
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		_turn(Joint.WING_L if i == 0 else Joint.WING_R, Vector3.UP, side * (0.15 + 0.17 * sin(_age * 5.7 + side * 0.33)))
		_eyes[i].scale.y = blink * (0.88 if role == &"elder" else 1.0)
		_irises[i].position = Vector3(pupil_x, pupil_y, 0.0)
		_brows[i].rotation.z = -side * _brow * (0.32 if role == &"elder" else 0.51)
		# Six short, overlapping strokes follow the lip instead of forming a V.
		for j in 3:
			var a := float(j) / 3.0
			var b := float(j + 1) / 3.0
			var open := talk * (0.003 + 0.003 * sin(_age * 18.0))
			var span := 0.013 + 0.004 * absf(_smile)
			var start := _mouth + Vector3(side * span * a, 0.008 * _smile * a * a - open * (1.0-a), -0.001 * a * a)
			var end := _mouth + Vector3(side * span * b, 0.008 * _smile * b * b - open * (1.0-b), -0.001 * b * b)
			_kit.stretch(_lips[i * 3 + j], start, end, 0.0026 * (1.0 - 0.28 * b))
	if _mouth_inner:
		var open := clampf(talk * (0.59 + 0.41 * sin(_age * 18.0)), 0.0, 1.0)
		_mouth_inner.scale.y = 0.006 * (0.04 + 0.96 * open)
	if role == &"elder":
		# Turn the palm out to the side so the fingers stay visible in profile.
		_turn(Joint.ARM_R, Vector3.RIGHT, -0.78 * hand)
		_turn(Joint.ARM_R, Vector3.BACK, 1.65 * hand)
		_turn(Joint.ARM_L, Vector3.RIGHT, -0.20 * hand)
		_turn(Joint.ARM_L, Vector3.BACK, -0.12 * hand)
	elif role == &"builder":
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
