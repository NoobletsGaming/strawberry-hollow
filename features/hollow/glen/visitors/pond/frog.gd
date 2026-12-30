extends Node3D
## A small bank frog and the leaf that holds its perch.
## All positions, including the water surface supplied to setup(), are local
## to this node. +Z faces the water. The route decides when to call jump().

enum Phase { REST, COIL, OUTBOUND, SPLASH, RETURN, SETTLE }

const DURATIONS := [0.0, 0.48, 0.72, 0.25, 0.86, 0.55]
const HOME := Vector3(0.0, 0.050, 0.0)
const HEAD := Vector3(0.0, 0.155, 0.218)
const TAU_F := 6.28318530718
const SKIN_SHADER := preload("res://features/hollow/glen/visitors/pond/frog_skin.gdshader")

var _built := false
var _landing := Vector3(0.0, 0.0, 1.5)
var _phase: int = Phase.REST
var _phase_time := 0.0
var _clock := 0.0
var _splash_pending := false
var _look := Vector3.INF
var _look_yaw := 0.0
var _out_yaw := 0.0
var _back_yaw := PI
var _wet := 0.0
var _film := 0.0
var _frog: Node3D
var _throat: MeshInstance3D
var _eyes: Array[Node3D] = []
var _limbs: Array[Dictionary] = []
var _unit: SphereMesh
var _skin: ShaderMaterial
var _body_skin: StandardMaterial3D
var _light_skin: ShaderMaterial
var _throat_skin: ShaderMaterial
var _gold: StandardMaterial3D
var _dark: StandardMaterial3D
var _spark: StandardMaterial3D
var _contact: MeshInstance3D
var _contact_mat: StandardMaterial3D
var _wet_beads: Node3D
var _dews: Array[MeshInstance3D] = []
var _dew_sizes: Array[Vector3] = []


func setup(landing: Vector3) -> void:
	if not _built:
		_build()
	if landing.is_finite():
		_landing = landing
	_phase = Phase.REST
	_phase_time = 0.0
	_splash_pending = false
	_clock = 0.0
	_look = Vector3.INF
	_look_yaw = 0.0
	_wet = 0.0
	_film = 0.0
	var direction := _landing - HOME
	_out_yaw = atan2(direction.x, direction.z)
	_back_yaw = atan2(-direction.x, -direction.z)
	_render_pose()


func jump() -> bool:
	if not _built or _phase != Phase.REST or _landing.distance_to(HOME) < 0.05:
		return false
	_phase = Phase.COIL
	_phase_time = 0.0
	return true


func phase() -> int:
	return _phase


func phase_progress() -> float:
	if _phase == Phase.REST:
		return 0.0
	return clampf(_phase_time / float(DURATIONS[_phase]), 0.0, 1.0)


func busy() -> bool:
	return _phase != Phase.REST


func take_splash() -> bool:
	var hit := _splash_pending
	_splash_pending = false
	return hit


func head() -> Vector3:
	return _frog.transform * HEAD if _built else HOME + HEAD


func watch(target: Vector3) -> void:
	## Vector3.INF releases the gaze back toward the water.
	_look = target if target.is_finite() else Vector3.INF


func advance(delta: float, hour: float, damp: bool) -> void:
	if not _built:
		return
	var dt := maxf(delta, 0.0)
	_clock += dt * (1.06 if hour < 6.0 or hour >= 18.0 else 1.0)
	_film = move_toward(_film, 0.0, dt * 0.18)
	var aim := _look if _look.is_finite() else _landing
	var aim_dir := aim - (HOME + HEAD)
	var goal := clampf(atan2(aim_dir.x, aim_dir.z), -0.23, 0.23)
	_look_yaw = lerpf(_look_yaw, goal, 1.0 - exp(-dt * 5.0))
	# Consume time across phase boundaries so a slow frame still emits exactly
	# one water contact and does not skip the return or settle.
	var remaining := dt
	while remaining > 0.0 and _phase != Phase.REST:
		var duration: float = DURATIONS[_phase]
		var step := minf(remaining, maxf(duration - _phase_time, 0.0))
		_phase_time += step
		remaining -= step
		if _phase_time >= duration - 0.000001:
			if _phase == Phase.OUTBOUND:
				_splash_pending = true
				_film = maxf(_film, 1.0 - remaining * 0.18)
			_phase = Phase.REST if _phase == Phase.SETTLE else _phase + 1
			_phase_time = 0.0
	_wet = move_toward(_wet, maxf(_film, 0.24 if damp else 0.0), dt * 2.0)
	_skin.set_shader_parameter("wet", _wet)
	_light_skin.set_shader_parameter("wet", _wet)
	_throat_skin.set_shader_parameter("wet", _wet)
	_body_skin.roughness = lerpf(0.55, 0.25, _wet)
	_render_pose()


func _build() -> void:
	_built = true
	_unit = SphereMesh.new()
	_unit.radius = 1.0
	_unit.height = 2.0
	_unit.radial_segments = 16
	_unit.rings = 10
	_skin = _skin_material(Color("527b43"), Color("90a85d"))
	_light_skin = _skin_material(Color("819a57"), Color("b5ba75"))
	_throat_skin = _skin_material(Color("d3ba7b"), Color("f1dfad"))
	_gold = _material(Color("a98645"), 0.34)
	_dark = _material(Color("252b24"), 0.24)
	_spark = _material(Color("fff0bb"), 0.18)
	_spark.emission_enabled = true
	_spark.emission = Color("eacc8a")
	_spark.emission_energy_multiplier = 0.18
	_make_leaf()
	_frog = Node3D.new()
	_frog.name = "Frog"
	add_child(_frog)
	_body_skin = _material(Color.WHITE, 0.55)
	_body_skin.vertex_color_use_as_albedo = true
	_body_skin.vertex_color_is_srgb = true
	var body := MeshInstance3D.new()
	body.name = "Body"
	body.mesh = _body_mesh()
	body.material_override = _body_skin
	_frog.add_child(body)
	_throat = _oval(_frog, Vector3(0.0, 0.066, 0.145), Vector3(0.133, 0.055, 0.103), _throat_skin)
	_make_face()
	_make_freckles()
	_make_wet_beads()
	for side: float in [-1.0, 1.0]:
		_make_limbs(side)


func _material(color: Color, roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


func _skin_material(dye: Color, warm: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SKIN_SHADER
	mat.set_shader_parameter("dye", dye)
	mat.set_shader_parameter("warm", warm)
	mat.set_shader_parameter("wet", 0.0)
	return mat


func _oval(parent: Node3D, center: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.mesh = _unit
	item.material_override = mat
	item.position = center
	item.scale = size
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(item)
	return item


func _body_point(t: float, theta: float) -> Vector3:
	var s := pow(maxf(sin(PI * clampf(t, 0.0001, 0.9999)), 0.0), 0.52)
	var w := 0.183 * s * lerpf(0.75, 1.18, t)
	var h := 0.105 * s * lerpf(1.06, 0.90, t)
	return Vector3(cos(theta) * w, 0.104 + 0.014 * sin(PI * t) - 0.012 * t + sin(theta) * h, lerpf(-0.225, 0.250, t))


func _body_normal(t: float, theta: float) -> Vector3:
	var along := _body_point(minf(t + 0.001, 1.0), theta) - _body_point(maxf(t - 0.001, 0.0), theta)
	var around := _body_point(t, theta + 0.001) - _body_point(t, theta - 0.001)
	return around.cross(along).normalized()


func _body_mesh() -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var back := Color("426f3b")
	var shoulder := Color("83a357")
	var cream := Color("e6d3a0")
	var flank := Color("879346")
	const LENGTH := 24
	const RING := 24
	for i in range(LENGTH + 1):
		var t := float(i) / LENGTH
		for j in range(RING):
			var theta := TAU_F * float(j) / RING
			vertices.append(_body_point(t, theta))
			normals.append(_body_normal(t, theta))
			var top := sin(theta)
			var color := back.lerp(shoulder, 0.38 + 0.26 * sin(17.0 * t + 2.4 * cos(theta)))
			color = color.lerp(flank, 0.62 * exp(-pow((top - 0.04) * 5.0, 2.0)))
			color = color.lerp(cream, 1.0 - smoothstep(-0.76, -0.20, top))
			var shade := lerpf(0.72, 1.06, smoothstep(-0.78, 0.80, top))
			color = Color(color.r * shade, color.g * shade, color.b * shade, 1.0)
			colors.append(color)
	for i in range(LENGTH):
		for j in range(RING):
			var a := i * RING + j
			var b := i * RING + (j + 1) % RING
			var c := (i + 1) * RING + j
			var d := (i + 1) * RING + (j + 1) % RING
			indices.append_array(PackedInt32Array([a, c, b, b, c, d]))
	return _array_mesh(vertices, normals, colors, indices)


func _array_mesh(vertices: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray, indices: PackedInt32Array) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	if not colors.is_empty():
		arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _make_face() -> void:
	# Gold-rimmed eyes sit above the head rather than inside the muzzle.
	for side: float in [-1.0, 1.0]:
		var eye := Node3D.new()
		eye.position = Vector3(side * 0.104, 0.185, 0.143)
		_frog.add_child(eye)
		_eyes.append(eye)
		_oval(eye, Vector3.ZERO, Vector3(0.061, 0.058, 0.060), _skin)
		_oval(eye, Vector3(0.0, 0.004, 0.041), Vector3(0.046, 0.037, 0.025), _gold)
		_oval(eye, Vector3(0.0, 0.005, 0.061), Vector3(0.034, 0.020, 0.013), _dark)
		_oval(eye, Vector3(-0.013, 0.020, 0.071), Vector3(0.009, 0.007, 0.005), _spark)
		_oval(eye, Vector3(0.015, 0.010, 0.073), Vector3(0.004, 0.004, 0.003), _spark)
		# The small tympanum is set behind the eye, on the cheek.
		_oval(_frog, Vector3(side * 0.167, 0.133, 0.051), Vector3(0.014, 0.040, 0.043), _gold)
		_oval(_frog, Vector3(side * 0.177, 0.133, 0.051), Vector3(0.010, 0.030, 0.031), _light_skin)
		_oval(_frog, Vector3(side * 0.054, 0.146, 0.233), Vector3(0.012, 0.008, 0.008), _dark)
		_oval(_frog, Vector3(side * 0.069, 0.092, 0.186), Vector3(0.063, 0.039, 0.049), _throat_skin)
		var brow := PackedVector3Array()
		for j in range(13):
			var u := float(j) / 12.0
			brow.append(Vector3(side * (0.050 + 0.110 * u), 0.194 + 0.030 * sin(PI * u), 0.135 - 0.030 * u))
		_add_tubes(_frog, [brow], [0.008], _skin, "Brow")
	var mouth := PackedVector3Array()
	for i in range(13):
		var x := lerpf(-0.110, 0.110, float(i) / 12.0)
		var k := x / 0.110
		mouth.append(Vector3(x, 0.096 + 0.020 * k * k, 0.247 - 0.052 * k * k))
	_add_tubes(_frog, [mouth], [0.0032], _dark, "Mouth")


func _make_freckles() -> void:
	var russet := _material(Color("98813d"), 0.72)
	var pale := _material(Color("c4bd70"), 0.70)
	var groups := [[], []]
	for i in range(30):
		var t := 0.15 + 0.64 * fposmod(float(i) * 0.6180339, 1.0)
		var theta := PI * (0.13 + 0.74 * fposmod(float(i) * 0.4142135 + 0.19, 1.0))
		var p := _body_point(t, theta)
		var normal := _body_normal(t, theta)
		var r := 0.0035 + 0.0060 * fposmod(float(i) * 0.7351, 1.0)
		var basis := Basis(Quaternion(Vector3.UP, normal)) * Basis.from_scale(Vector3(r, 0.0012, r * 0.79))
		groups[0 if i % 3 == 0 else 1].append(Transform3D(basis, p + normal * 0.0005))
	# Batch the small skin marks so the close-up does not need thirty draws.
	for group_i in range(2):
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = _unit
		batch.instance_count = groups[group_i].size()
		for i in range(groups[group_i].size()):
			batch.set_instance_transform(i, groups[group_i][i])
		var view := MultiMeshInstance3D.new()
		view.multimesh = batch
		view.material_override = pale if group_i == 0 else russet
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_frog.add_child(view)


func _make_wet_beads() -> void:
	_wet_beads = Node3D.new()
	_wet_beads.name = "WaterBeads"
	_frog.add_child(_wet_beads)
	var water := _material(Color("a2b67d"), 0.16)
	water.metallic = 0.10
	for i in range(7):
		var t := 0.24 + 0.46 * fposmod(float(i) * 0.618034, 1.0)
		var theta := PI * (0.27 + 0.46 * fposmod(float(i) * 0.414214 + 0.2, 1.0))
		var normal := _body_normal(t, theta)
		var r := 0.006 + 0.006 * fposmod(float(i) * 0.7351, 1.0)
		var size := Vector3(r, r * 0.52, r * 1.12)
		var bead := _oval(_wet_beads, _body_point(t, theta) + normal * 0.001, size, water)
		bead.basis = Basis(Quaternion(Vector3.UP, normal)) * Basis.from_scale(size)
		_oval(bead, Vector3(-0.30, 0.87, 0.15), Vector3(0.23, 0.12, 0.23), _spark)
		_dews.append(bead)
		_dew_sizes.append(size)


func _make_contact(leaf: Node3D) -> void:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	const RINGS := 10
	const SIDES := 36
	for i in range(RINGS + 1):
		var r := maxf(float(i) / RINGS, 0.0001)
		for j in range(SIDES):
			var a := TAU * float(j) / SIDES
			var x := 0.265 * r * cos(a)
			var z := -0.012 + 0.255 * r * sin(a)
			var t := clampf((z + 0.50) / 1.04, 0.0, 1.0)
			var arch := maxf(sin(PI * t), 0.0)
			var width := 0.465 * pow(arch, 0.65) * lerpf(0.82, 1.14, t)
			var center := 0.018 * arch * sin(PI * t * 1.4)
			var v := clampf((x - center) / maxf(width, 0.001), -1.0, 1.0)
			vertices.append(_leaf_point(t, v) + Vector3.UP * 0.002)
			normals.append(Vector3.UP)
			colors.append(Color(0.045, 0.105, 0.050, 0.55 * (1.0 - smoothstep(0.30, 1.0, r))))
	for i in range(RINGS):
		for j in range(SIDES):
			var a := i * SIDES + j
			var b := i * SIDES + (j + 1) % SIDES
			indices.append_array(PackedInt32Array([a, b, a + SIDES, b, b + SIDES, a + SIDES]))
	_contact_mat = _material(Color.WHITE, 1.0)
	_contact_mat.vertex_color_use_as_albedo = true
	_contact_mat.vertex_color_is_srgb = true
	_contact_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_contact_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_contact = MeshInstance3D.new()
	_contact.name = "ContactVeil"
	_contact.mesh = _array_mesh(vertices, normals, colors, indices)
	_contact.material_override = _contact_mat
	_contact.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	leaf.add_child(_contact)


func _make_limbs(side: float) -> void:
	var hind_upper := _oval(_frog, Vector3.ZERO, Vector3.ONE, _skin)
	var hind_lower := _oval(_frog, Vector3.ZERO, Vector3.ONE, _light_skin)
	var fore_upper := _oval(_frog, Vector3.ZERO, Vector3.ONE, _skin)
	var fore_lower := _oval(_frog, Vector3.ZERO, Vector3.ONE, _light_skin)
	var knee := _oval(_frog, Vector3.ZERO, Vector3(0.042, 0.039, 0.042), _skin)
	var hind_foot := Node3D.new()
	var fore_foot := Node3D.new()
	_frog.add_child(hind_foot)
	_frog.add_child(fore_foot)
	_make_foot(hind_foot, side, true)
	_make_foot(fore_foot, side, false)
	_limbs.append({"side": side, "hu": hind_upper, "hl": hind_lower, "fu": fore_upper, "fl": fore_lower, "hk": knee, "hf": hind_foot, "ff": fore_foot})


func _make_foot(parent: Node3D, side: float, hind: bool) -> void:
	# Webbed, rounded feet keep the gesture clear even at a distance.
	var length := 0.060 if hind else 0.041
	var width := 0.038 if hind else 0.029
	_oval(parent, Vector3(side * 0.004, -0.001, length * 0.65), Vector3(width, 0.015, length), _light_skin)
	for lobe: float in [-1.0, 0.0, 1.0]:
		_oval(parent, Vector3(lobe * width * 0.55 + side * 0.004, -0.003, length * (1.17 - absf(lobe) * 0.12)),
			Vector3(width * 0.43, 0.010, length * 0.47), _light_skin)


func _segment(item: MeshInstance3D, a: Vector3, b: Vector3, rx: float, rz: float) -> void:
	var direction := b - a
	var length := direction.length()
	if length < 0.00001:
		return
	item.position = (a + b) * 0.5
	item.basis = Basis(Quaternion(Vector3.UP, direction / length)) * Basis.from_scale(Vector3(rx, length * 0.5 + minf(rx, rz) * 0.6, rz))


func _pose_limbs(coil: float, air: float) -> void:
	for limb: Dictionary in _limbs:
		var s: float = limb["side"]
		var hip := Vector3(s * 0.124, 0.104, -0.133)
		var knee := Vector3(s * lerpf(0.215 + 0.015 * coil, 0.158, air), lerpf(0.101, 0.084, air) - coil * 0.007, lerpf(0.025 + 0.012 * coil, -0.302, air))
		var ankle := Vector3(s * lerpf(0.218, 0.140, air), lerpf(0.022, 0.075, air), lerpf(-0.181 + 0.013 * coil, -0.460, air))
		(limb["hk"] as MeshInstance3D).position = knee
		_segment(limb["hu"], hip, knee, 0.056, 0.063)
		_segment(limb["hl"], knee, ankle, 0.032, 0.034)
		var hf: Node3D = limb["hf"]
		hf.position = ankle
		hf.rotation = Vector3(-2.55 * air, 0.0, s * 0.03 * air)
		var shoulder := Vector3(s * 0.125, 0.112, 0.096)
		var elbow := Vector3(s * (0.176 + 0.015 * coil), 0.067 + 0.015 * air, 0.121 + 0.026 * air)
		var wrist := Vector3(s * 0.165, 0.019 + 0.045 * air, 0.190 + 0.086 * air)
		_segment(limb["fu"], shoulder, elbow, 0.030, 0.031)
		_segment(limb["fl"], elbow, wrist, 0.024, 0.025)
		var ff: Node3D = limb["ff"]
		ff.position = wrist
		ff.rotation = Vector3(0.38 * air, 0.0, s * 0.07 * air)


func _arc(a: Vector3, b: Vector3, u: float, height: float) -> Vector3:
	return a.lerp(b, u) + Vector3.UP * (4.0 * height * u * (1.0 - u))


func _arc_pitch(a: Vector3, b: Vector3, u: float, height: float) -> float:
	var horizontal := Vector2(b.x - a.x, b.z - a.z).length()
	var slope := b.y - a.y + 4.0 * height * (1.0 - 2.0 * u)
	return clampf(-atan2(slope, maxf(horizontal, 0.01)), -0.72, 0.72) * pow(maxf(sin(PI * u), 0.0), 0.65)


func _render_pose() -> void:
	if not _built:
		return
	var u := phase_progress()
	var p := HOME
	var yaw := _look_yaw
	var pitch := 0.0
	var roll := 0.0
	var coil := 0.0
	var air := 0.0
	var squash := 0.0
	var height := clampf(HOME.distance_to(_landing) * 0.34, 0.28, 0.78)
	match _phase:
		Phase.COIL:
			coil = sin(u * PI * 0.5)
			squash = coil * 0.70
			p.y -= 0.016 * coil
			yaw = lerp_angle(_look_yaw, _out_yaw, smoothstep(0.0, 1.0, u))
			pitch = 0.11 * coil
		Phase.OUTBOUND:
			p = _arc(HOME, _landing, u, height)
			yaw = _out_yaw
			pitch = _arc_pitch(HOME, _landing, u, height)
			air = pow(maxf(sin(PI * u), 0.0), 0.65)
			coil = 1.0 - smoothstep(0.0, 0.20, u)
			squash = 0.70 * coil
			roll = 0.10 * sin(PI * u)
		Phase.SPLASH:
			p = _landing - Vector3.UP * (0.045 * sin(PI * u))
			yaw = lerp_angle(_out_yaw, _back_yaw, smoothstep(0.0, 1.0, u))
			squash = 0.65 * sin(PI * u)
		Phase.RETURN:
			p = _arc(_landing, HOME, u, height * 1.12)
			yaw = _back_yaw
			pitch = _arc_pitch(_landing, HOME, u, height * 1.12)
			air = pow(maxf(sin(PI * u), 0.0), 0.65)
			roll = -0.10 * sin(PI * u)
		Phase.SETTLE:
			yaw = lerp_angle(_back_yaw, _look_yaw, smoothstep(0.0, 1.0, u))
			squash = 0.75 * (1.0 - u) * (1.0 - u)
			coil = squash * 0.6
	_frog.position = p
	_frog.rotation = Vector3(pitch, yaw, roll)
	_frog.scale = Vector3(1.0 + squash * 0.04, 1.0 - squash * 0.13, 1.0 + squash * 0.05)
	var contact_strength := 1.0 - smoothstep(0.045, 0.34, p.distance_to(HOME))
	_contact.visible = contact_strength > 0.01
	_contact_mat.albedo_color = Color(1.0, 1.0, 1.0, contact_strength)
	_wet_beads.visible = _film > 0.08
	for i in range(_dews.size()):
		_dews[i].scale = _dew_sizes[i] * (0.68 + 0.32 * _film)
	_pose_limbs(coil, air)
	var breath := sin(_clock * 4.5)
	_throat.position.y = 0.066 - 0.002 * breath
	_throat.scale = Vector3(0.133, 0.055 * (1.0 + 0.11 * breath), 0.103 * (1.0 + 0.045 * breath))
	var blink_t := fposmod(_clock + 0.81, 4.73)
	var blink := 0.0
	if blink_t < 0.18:
		blink = sin(PI * blink_t / 0.18)
	var gaze := _frog.transform.affine_inverse() * (_look if _look.is_finite() else _landing)
	for i in range(_eyes.size()):
		var eye := _eyes[i]
		var d := gaze - eye.position
		var ey := clampf(atan2(d.x, d.z), -0.38, 0.38)
		var ep := clampf(-atan2(d.y, Vector2(d.x, d.z).length()), -0.25, 0.25)
		eye.rotation = Vector3(ep * 0.75, ey * 0.65 + (-0.13 if i == 0 else 0.13), 0.0)
		eye.scale = Vector3(1.0, 1.0 - 0.965 * blink, 1.0)


func _leaf_point(t: float, v: float) -> Vector3:
	var arch := maxf(sin(PI * clampf(t, 0.0, 1.0)), 0.0)
	var width := 0.465 * pow(arch, 0.65) * lerpf(0.82, 1.14, t)
	var x := v * width + 0.018 * arch * sin(PI * t * 1.4)
	var y := 0.025 + 0.018 * arch + 0.052 * arch * v * v
	y += 0.005 * arch * pow(absf(v), 3.0) * sin(t * 13.0 + v * 2.0)
	return Vector3(x, y, lerpf(-0.50, 0.54, t))


func _leaf_normal(t: float, v: float) -> Vector3:
	var along := _leaf_point(minf(t + 0.001, 1.0), v) - _leaf_point(maxf(t - 0.001, 0.0), v)
	var across := _leaf_point(t, minf(v + 0.001, 1.0)) - _leaf_point(t, maxf(v - 0.001, -1.0))
	var normal := along.cross(across)
	return normal.normalized() if normal.length_squared() > 0.00000000000000000001 else Vector3.UP


func _make_leaf() -> void:
	var leaf := Node3D.new()
	leaf.name = "Leaf"
	add_child(leaf)
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	var jade := Color("315f3b")
	var light := Color("65944d")
	var copper := Color("9e753f")
	const LENGTH := 30
	const WIDTH := 12
	for i in range(LENGTH + 1):
		var t := float(i) / LENGTH
		for j in range(WIDTH + 1):
			var v := lerpf(-1.0, 1.0, float(j) / WIDTH)
			vertices.append(_leaf_point(t, v))
			normals.append(_leaf_normal(t, v))
			var shade := jade.lerp(light, 0.37 + 0.23 * sin(PI * t) + 0.10 * cos(18.0 * t + 4.0 * absf(v)))
			shade = shade.lerp(copper, 0.76 * smoothstep(0.88, 1.0, absf(v)))
			colors.append(shade)
	for i in range(LENGTH):
		for j in range(WIDTH):
			var a := i * (WIDTH + 1) + j
			var b := a + 1
			var c := a + WIDTH + 1
			var d := c + 1
			indices.append_array(PackedInt32Array([a, b, c, b, d, c]))
	var surface := MeshInstance3D.new()
	surface.name = "CuppedBlade"
	surface.mesh = _array_mesh(vertices, normals, colors, indices)
	var leaf_mat := _material(Color.WHITE, 0.57)
	leaf_mat.vertex_color_use_as_albedo = true
	leaf_mat.vertex_color_is_srgb = true
	surface.material_override = leaf_mat
	leaf.add_child(surface)
	var underside := PackedVector3Array()
	var down := PackedVector3Array()
	for i in range(vertices.size()):
		underside.append(vertices[i] - Vector3.UP * 0.012)
		down.append(-normals[i])
	var bottom := MeshInstance3D.new()
	bottom.name = "BladeUnderside"
	bottom.mesh = _array_mesh(underside, down, PackedColorArray(), indices)
	bottom.material_override = _material(Color("4b653c"), 0.70)
	leaf.add_child(bottom)
	var rim_paths: Array = []
	for side: float in [-1.0, 1.0]:
		var rim := PackedVector3Array()
		for i in range(33):
			rim.append(_leaf_point(float(i) / 32.0, side) - Vector3.UP * 0.0055)
		rim_paths.append(rim)
	_add_tubes(leaf, rim_paths, [0.008, 0.008], _material(Color("8c713d"), 0.63), "RoundedCopperRim")
	_make_contact(leaf)
	var vein_mat := _material(Color("7d914a"), 0.66)
	var paths: Array = []
	var radii: Array = []
	var mid := PackedVector3Array()
	for i in range(25):
		mid.append(_leaf_point(float(i) / 24.0, 0.0) + Vector3.UP * 0.003)
	paths.append(mid)
	radii.append(0.0038)
	for side: float in [-1.0, 1.0]:
		for i in range(6):
			var base := 0.12 + float(i) * 0.118
			var rib := PackedVector3Array()
			for j in range(8):
				var u := float(j) / 7.0
				var t := minf(base + 0.15 * u, 0.98)
				var v := side * pow(u, 0.82) * 0.92
				rib.append(_leaf_point(t, v) + Vector3.UP * 0.002)
			paths.append(rib)
			radii.append(0.0016)
	paths.append(PackedVector3Array([Vector3(-0.13, -0.085, -0.76), Vector3(-0.09, -0.055, -0.69), Vector3(-0.04, -0.020, -0.60), _leaf_point(0.0, 0.0), _leaf_point(0.08, 0.0)]))
	radii.append(0.016)
	_add_tubes(leaf, paths, radii, vein_mat, "VeinsAndStem")
	# A few dew beads sit on the rim, leaving the frog's contact area clear.
	var dew := _material(Color("b4ce97"), 0.16)
	for spec: Vector3 in [Vector3(0.24, 0.92, 0.020), Vector3(0.48, -0.87, 0.025), Vector3(0.71, 0.88, 0.016)]:
		var p := _leaf_point(spec.x, spec.y)
		var r := spec.z
		_oval(leaf, p + Vector3.UP * (r * 0.38), Vector3(r, r * 0.61, r * 0.87), dew)
		_oval(leaf, p + Vector3(-r * 0.27, r * 0.88, r * 0.20), Vector3(r * 0.21, r * 0.13, r * 0.19), _spark)


func _add_tubes(parent: Node3D, paths: Array, radii: Array, mat: Material, label: String) -> void:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	const SIDES := 6
	for path_i in range(paths.size()):
		var path: PackedVector3Array = paths[path_i]
		if path.size() < 2:
			continue
		var start := vertices.size()
		for i in range(path.size()):
			var tangent := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
			var ref := Vector3.UP if absf(tangent.dot(Vector3.UP)) < 0.90 else Vector3.RIGHT
			var a := tangent.cross(ref).normalized()
			var b := tangent.cross(a).normalized()
			var t := float(i) / float(path.size() - 1)
			var radius: float = float(radii[path_i]) * lerpf(0.52, 1.0, pow(maxf(sin(PI * t), 0.0), 0.35))
			for j in range(SIDES):
				var angle := TAU_F * float(j) / SIDES
				var normal := a * cos(angle) + b * sin(angle)
				vertices.append(path[i] + normal * radius)
				normals.append(normal)
		for i in range(path.size() - 1):
			for j in range(SIDES):
				var a := start + i * SIDES + j
				var b := start + i * SIDES + (j + 1) % SIDES
				var c := start + (i + 1) * SIDES + j
				var d := start + (i + 1) * SIDES + (j + 1) % SIDES
				indices.append_array(PackedInt32Array([a, c, b, b, c, d]))
	var tube := MeshInstance3D.new()
	tube.name = label
	tube.mesh = _array_mesh(vertices, normals, PackedColorArray(), indices)
	tube.material_override = mat
	tube.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(tube)
