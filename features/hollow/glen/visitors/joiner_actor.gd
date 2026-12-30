extends "res://features/fairies/grove/grove_cast_actor.gd"
## An original dressed Grove performer. The shared Grove skeleton and clips
## supply the body and flight. All face, cloth and tool details belong here.

const KIT := preload("res://features/hollow/council/craft/bindings.gd")
const MODELS := ["res://features/fairies/grove/carrier_a.glb", "res://features/fairies/grove/carrier_b.glb"]
const DYES := [
	["497b70", "59374f", "796047", "bf825c", "69452d", "c7a664", "799c89"],
	["a86148", "805039", "67877a", "e0a476", "714b38", "e1bd72", "b98774"]
]
# Centers of the skinned palms in the Grove models' rest coordinates.
const PALMS := [
	[Vector3(-0.152, 0.316, 0.022), Vector3(0.146, 0.312, 0.024)],
	[Vector3(-0.155, 0.323, 0.023), Vector3(0.149, 0.323, 0.023)]
]

var _kit := KIT.new()
var _variant := 0
var _indices: Dictionary = {}
var _anchors: Dictionary = {}
var _palm_local: Dictionary = {}
var _eyes: Array[Node3D] = []
var _brows: Array[Node3D] = []
var _lips: Array[Node3D] = []
var _age := 0.0
var _mood := 0.0


func dress_joiner(variant: int) -> bool:
	_variant = clampi(variant, 0, 1)
	if not setup("joiner_%d" % _variant, MODELS[_variant]):
		return false
	_animation_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var skin := _visual.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var dye: Array = DYES[_variant]
	for i in 4:
		skin.set_surface_override_material(i, _kit.paint(dye[i]))
	var hide_eyes := StandardMaterial3D.new()
	hide_eyes.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hide_eyes.albedo_color = Color.TRANSPARENT
	skin.set_surface_override_material(4, hide_eyes)
	# The original translucent wings remain on their own material.
	if skin.mesh.get_surface_count() > 6:
		skin.set_surface_override_material(6, _kit.paint(dye[3]))
	for bone: String in ["spine", "head", "pelvis", "arm_l", "arm_r", "wing_l", "wing_r"]:
		_indices[bone] = _skeleton.find_bone(bone)
	for bone: String in ["spine", "head", "pelvis"]:
		var anchor := Node3D.new()
		_skeleton.add_child(anchor)
		_anchors[bone] = anchor
	for side in 2:
		var key := "l" if side == 0 else "r"
		var arm: int = _indices["arm_" + key]
		_palm_local[key] = _skeleton.get_bone_global_rest(arm).affine_inverse() * PALMS[_variant][side]
	_make_face()
	_make_clothes()
	_sync_anchors()
	return true


func _make_face() -> void:
	var head: Node3D = _anchors["head"]
	var y := 0.655 if _variant == 0 else 0.666
	for side: float in [-1.0, 1.0]:
		var eye := Node3D.new()
		head.add_child(eye)
		eye.position = Vector3(side * 0.039, y, 0.098)
		_kit.oval(eye, Vector3.ZERO, Vector3(0.018, 0.021, 0.013), "382029")
		_kit.oval(eye, Vector3(-0.005, 0.007, 0.011), Vector3.ONE * 0.006, "fffbee")
		_eyes.append(eye)
		_brows.append(_kit.oval(head, Vector3(side * 0.040, y + 0.029, 0.097),
			Vector3(0.015, 0.0035, 0.004), "67443c"))
		_kit.oval(head, Vector3(side * 0.062, y - 0.024, 0.083),
			Vector3(0.016, 0.007, 0.005), "d68166", side * 0.2)
		_lips.append(_kit.rod(head, Vector3(0, y - 0.040, 0.103),
			Vector3(side * 0.015, y - 0.038, 0.102), 0.003, "67353f"))
	# A woven band and folded leaf keep the hair silhouette distinct.
	var dye: Array = DYES[_variant]
	_kit.oval(head, Vector3(0, y + 0.074, -0.008), Vector3(0.119, 0.029, 0.109), dye[0])
	_kit.oval(head, Vector3(0, y + 0.052, 0.081), Vector3(0.082, 0.010, 0.020), dye[5])
	if _variant == 0:
		_kit.oval(head, Vector3(-0.090, y + 0.080, 0.020), Vector3(0.020, 0.049, 0.017), "92aa69", -0.7)
		_kit.rod(head, Vector3(-0.100, y + 0.046, 0.020), Vector3(-0.079, y + 0.118, 0.025), 0.003, dye[5])
	else:
		# The braid sits behind the shoulder, away from the working hands.
		for i in 7:
			var x := 0.075 + 0.009 * sin(float(i) * 1.7)
			_kit.oval(head, Vector3(x, y + 0.020 - 0.022 * i, -0.091),
				Vector3(0.021, 0.023, 0.019) * (1.0 - 0.045 * i), dye[1], 0.3 * sin(float(i)))
		_kit.oval(head, Vector3(0.075, y - 0.138, -0.091), Vector3(0.015, 0.011, 0.015), dye[5])


func _make_clothes() -> void:
	var chest: Node3D = _anchors["spine"]
	var hip: Node3D = _anchors["pelvis"]
	var dye: Array = DYES[_variant]
	# A shaped apron follows the front of the tunic. Its rolled hem and
	# stitching remain attached to the spine during the crouch.
	var cloth := SurfaceTool.new()
	cloth.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.92
	cloth.set_material(mat)
	for row in 9:
		var t := float(row) / 8.0
		var y := lerpf(0.265, 0.483, t)
		var half := lerpf(0.082, 0.060, t)
		for col in 9:
			var u := float(col) / 4.0 - 1.0
			var z := 0.091 + 0.009 * (1.0 - u * u) + 0.002 * cos(u * PI * 3.0)
			cloth.set_color(Color(dye[6]).lerp(Color(dye[5]), 0.10 * absf(u)))
			cloth.add_vertex(Vector3(half * u, y, z))
			if row > 0 and col > 0:
				var n := row * 9 + col
				for k: int in [n - 10, n - 9, n, n - 10, n, n - 1]:
					cloth.add_index(k)
	cloth.generate_normals()
	var apron := MeshInstance3D.new()
	apron.mesh = cloth.commit()
	apron.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chest.add_child(apron)
	for side: float in [-1.0, 1.0]:
		_kit.rod(chest, Vector3(side * 0.060, 0.481, 0.094), Vector3(side * 0.076, 0.548, 0.066), 0.010, dye[6])
		_kit.oval(chest, Vector3(side * 0.057, 0.480, 0.103), Vector3.ONE * 0.009, dye[5])
		for j in 8:
			var y := 0.281 + float(j) * 0.024
			_kit.rod(chest, Vector3(side * 0.070, y, 0.098), Vector3(side * 0.068, y + 0.010, 0.098), 0.0018, dye[5])
	_kit.oval(chest, Vector3(0, 0.359, 0.103), Vector3(0.042, 0.026, 0.006), dye[0])
	_kit.rod(chest, Vector3(-0.038, 0.379, 0.109), Vector3(0.038, 0.379, 0.109), 0.003, dye[5])
	# A small woven belt pouch makes the two working silhouettes distinct.
	var side := -1.0 if _variant == 0 else 1.0
	_kit.oval(hip, Vector3(side * 0.104, 0.328, 0.004), Vector3(0.047, 0.060, 0.035), dye[4])
	_kit.oval(hip, Vector3(side * 0.104, 0.358, 0.031), Vector3(0.040, 0.027, 0.017), dye[0])
	_kit.oval(hip, Vector3(side * 0.104, 0.349, 0.046), Vector3.ONE * 0.007, dye[5])


func pose_joiner(delta: float, clip: StringName, look_world: Vector3, smile: float,
		flight: float, targets: Dictionary, reach: float, joy := 0.0) -> void:
	if _skeleton == null:
		return
	_age += maxf(delta, 0.0)
	if get_current_clip() != clip:
		play_clip(clip, true)
	_skeleton.reset_bone_poses()
	_animation_player.advance(maxf(delta, 0.0))
	var head: int = _indices["head"]
	var direction := _skeleton.to_local(look_world) - _skeleton.get_bone_global_pose(head).origin - Vector3.UP * 0.10
	var yaw := clampf(atan2(direction.x, direction.z), -0.56, 0.56)
	var pitch := clampf(atan2(-direction.y, Vector2(direction.x, direction.z).length()), -0.32, 0.43)
	_turn("head", Vector3.UP, yaw)
	_turn("head", Vector3.RIGHT, pitch)
	_turn("head", Vector3.BACK, 0.05 * sin(_age * 1.5) + 0.06 * smile)
	_turn("spine", Vector3.RIGHT, 0.028 * sin(_age * 2.7 + _variant))
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		_turn("wing_l" if i == 0 else "wing_r", Vector3.UP,
			side * (0.10 + (0.11 + 0.42 * flight) * sin(_age * (5.1 + 15.0 * flight) + i * 0.14)))
		var blink := maxf(0.05, smoothstep(0.02, 0.12, absf(fposmod(_age + 0.63 * _variant, 3.9) - 1.8)))
		_eyes[i].scale.y = blink
		_brows[i].rotation.z = -side * (0.06 + 0.12 * smile)
		var y := 0.655 if _variant == 0 else 0.666
		_kit.stretch(_lips[i], Vector3(0, y - 0.040, 0.103),
			Vector3(side * (0.014 + 0.004 * smile), y - 0.040 + 0.010 * smile, 0.102), 0.003)
	for side: String in ["l", "r"]:
		if targets.has(side):
			var weight := reach
			if _variant == 0:
				weight *= joy if side == "l" else 1.0 - joy
			_aim(side, targets[side], weight)
	_sync_anchors()


func _turn(bone: String, axis: Vector3, angle: float) -> void:
	var index: int = _indices[bone]
	var rest := _skeleton.get_bone_global_rest(index).basis.orthonormalized()
	var rotation := _skeleton.get_bone_pose_rotation(index)
	_skeleton.set_bone_pose_rotation(index, rotation * Quaternion(rest.inverse() * axis, angle))


func _aim(side: String, world: Vector3, weight: float) -> void:
	var index: int = _indices["arm_" + side]
	var pose := _skeleton.get_bone_global_pose(index)
	var palm: Vector3 = _palm_local[side]
	var target := _skeleton.to_local(world) - pose.origin
	if target.length_squared() < 0.00001:
		return
	var local := pose.basis.inverse() * target.normalized()
	# This compact rig has one bone per arm. A small axial adjustment gives
	# its soft sleeve room to fold while the palm stays on the held surface.
	var axial := sqrt(maxf(0.0, target.length_squared() - palm.x * palm.x - palm.z * palm.z)) / maxf(absf(palm.y), 0.001)
	axial = clampf(axial, 0.72, 1.08)
	var adjusted := Vector3(palm.x, palm.y * axial, palm.z)
	var correction := Quaternion(adjusted.normalized(), local.normalized())
	var turn := Quaternion.IDENTITY.slerp(correction, clampf(weight, 0.0, 1.0))
	_skeleton.set_bone_pose_rotation(index, _skeleton.get_bone_pose_rotation(index) * turn)
	var scale := _skeleton.get_bone_pose_scale(index)
	scale.y *= lerpf(1.0, axial, clampf(weight, 0.0, 1.0))
	_skeleton.set_bone_pose_scale(index, scale)


func palm_world(side: String) -> Vector3:
	if not _palm_local.has(side):
		return global_position
	var index: int = _indices["arm_" + side]
	var local: Vector3 = _palm_local[side]
	return _skeleton.to_global(_skeleton.get_bone_global_pose(index) * local)


func _sync_anchors() -> void:
	for bone: String in _anchors:
		var index: int = _indices[bone]
		var anchor: Node3D = _anchors[bone]
		anchor.transform = _skeleton.get_bone_global_pose(index) * _skeleton.get_bone_global_rest(index).affine_inverse()
