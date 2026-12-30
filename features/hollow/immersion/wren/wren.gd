extends Node3D
## A small, feet-origin wren facing -Z. Call setup after parenting, then pose.
## Geometry and materials are shared by plumage, including the folded feather layers.

const SHAPES := preload("res://features/hollow/immersion/wren/mesh.gd")
const SKIN := preload("res://features/hollow/immersion/wren/skin.gdshader")
const WING := preload("res://features/hollow/immersion/wren/wing.gdshader")
const GLOSS := preload("res://features/hollow/immersion/wren/eye.gdshader")
const BEAK_TIP := Vector3(0, .082, -.5365)
const HEAD_PIVOT := Vector3(0, 0.20, -0.24)
const EYE := Vector3(.038, .075, .078)
const BODY_PROFILE := [
	# Height, width, depth and the centre along Z, in body coordinates.
	Vector4(-0.430, 0.0005, 0.0005, 0.050), Vector4(-0.405, 0.140, 0.210, 0.050),
	Vector4(-0.355, 0.230, 0.340, 0.050), Vector4(-0.260, 0.315, 0.440, 0.052),
	Vector4(-0.140, 0.358, 0.510, 0.052), Vector4(0.000, 0.354, 0.530, 0.025),
	Vector4(0.100, 0.322, 0.500, 0.015), Vector4(0.180, 0.274, 0.470, -0.025),
	Vector4(0.250, 0.257, 0.438, -0.085), Vector4(0.320, 0.266, 0.416, -0.133),
	Vector4(0.390, 0.278, 0.350, -0.208), Vector4(0.460, 0.246, 0.277, -0.270),
	Vector4(0.520, 0.185, 0.195, -0.296), Vector4(0.575, 0.095, 0.108, -0.298),
	Vector4(0.595, 0.0005, 0.0005, -0.300),
]
const PALETTES := [
	["8c4328", "b56034", "e9c58d", "f3dba6", "703921", "c68650"],
	["95492c", "bc6a38", "edce98", "f5dfb1", "784126", "d28e52"],
	["824027", "aa582f", "dfbc83", "edd6a4", "66351f", "bd7844"],
]
static var _forms: Dictionary = {}
static var _matte: StandardMaterial3D
static var _gloss: ShaderMaterial
static var _horn: StandardMaterial3D
static var _skin_material: ShaderMaterial
static var _wing_material: ShaderMaterial

var _rig: Node3D
var _body: Node3D
var _skin: MeshInstance3D
var _head: Node3D
var _tail: Node3D
var _jaw: Node3D
var _wings: Array[Node3D] = []
var _wing_surfaces: Array[MeshInstance3D] = []
var _eyes: Array[Node3D] = []
var _lids: Array[Node3D] = []
var _legs: Array[Node3D] = []
var _feet: Array[Node3D] = []


static func _colour(value: String) -> Color:
	return Color(value)


static func _materials() -> void:
	if _matte:
		return
	_matte = StandardMaterial3D.new()
	_matte.vertex_color_use_as_albedo = true
	_matte.vertex_color_is_srgb = true
	_matte.roughness = 0.83
	_gloss = ShaderMaterial.new()
	_gloss.shader = GLOSS
	_gloss.set_shader_parameter(&"socket_radius", EYE)
	_horn = StandardMaterial3D.new()
	_horn.vertex_color_use_as_albedo = true
	_horn.vertex_color_is_srgb = true
	_horn.roughness = 0.49
	_skin_material = ShaderMaterial.new()
	_skin_material.shader = SKIN
	_wing_material = ShaderMaterial.new()
	_wing_material.shader = WING


static func _plumage(variant: int) -> Dictionary:
	var index := posmod(variant, PALETTES.size())
	if _forms.has(index):
		return _forms[index]
	var p: Array = PALETTES[index]
	var dark := _colour(p[0])
	var warm := _colour(p[1])
	var buff := _colour(p[2])
	var cream := _colour(p[3])
	var shade := _colour(p[4])
	var edge := _colour(p[5])
	var shapes := {}
	var m := SHAPES.new()
	# One continuous surface carries the face, throat, breast and belly.
	m.body(BODY_PROFILE, dark, warm, buff, cream, shade)
	shapes["body"] = m.finish()

	m = SHAPES.new()
	for j in 5:
		var fan := float(j) - 2.0
		m.feather(Vector3(fan * 0.018, 0, 0), Vector3(fan * 0.087, 0.32 - absf(fan) * 0.025, 0.555 - absf(fan) * 0.034),
			Vector3(0, 0.035, 0.008), Vector3.RIGHT, 0.064, 0.018, shade, edge, dark, 24, 8, 3)
	shapes["tail"] = m.finish()

	for side: float in [-1.0, 1.0]:
		var key := "l" if side < 0 else "r"
		m = SHAPES.new()
		# A continuous, tapered wing joins its shoulder to the long flight feathers.
		m.feather(Vector3(0, 0.01, -0.065), Vector3(side * -0.01, -0.175, 0.65),
			Vector3(side * 0.026, 0.048, 0.01), Vector3.UP, 0.158, 0.073, warm, edge, dark, 22, 10)
		for j in 5:
			var f := float(j)
			m.feather(Vector3(side * (0.046 - 0.004 * f), 0.005 - 0.038 * f, 0.20 + 0.016 * f),
				Vector3(side * (0.004 - 0.003 * f), -0.105 - 0.027 * f, 0.79 - 0.025 * f),
				Vector3(side * 0.024, 0.006, 0), Vector3.UP, 0.039, 0.012, dark, edge, shade, 22, 8, 3)
		# Two staggered rows of rounded coverts overlap the long feathers.
		for row in 2:
			for j in 4:
				var f := float(j)
				var z := 0.015 + row * 0.14 + f * 0.026
				var y := 0.083 - f * 0.059 - row * 0.022
				m.feather(Vector3(side * (0.071 + 0.004 * row), y - 0.024, z + 0.024),
					Vector3(side * (0.060 + 0.004 * row), y - 0.046, z + 0.225),
					Vector3(side * 0.009, 0.008, 0), Vector3.UP, 0.035, 0.006,
					warm if row == 0 else dark, edge, edge if row == 1 else warm, 8, 7)
		shapes["wing_" + key] = m.finish()

		m = SHAPES.new()
		# Dark eyelid seam is placed on the socket when the eye closes.
		m.cord(PackedVector3Array([
			Vector3(side * 0.005, 0.005, -0.061), Vector3(side * 0.012, -0.008, -0.022),
			Vector3(side * 0.013, -0.008, 0.019), Vector3(side * 0.004, 0.003, 0.057)]),
			PackedFloat32Array([0.001, 0.005, 0.005, 0.001]), shade, 7)
		shapes["lid_" + key] = m.finish()
		m = SHAPES.new()
		m.oval(Vector3.ZERO, EYE,
			_colour("261b16"), _colour("443024"), 20, 13)
		shapes["eye_" + key] = m.finish()

	# A gently curved bill, with a separate lower mandible for song.
	for upper in [true, false]:
		m = SHAPES.new()
		var horn := _colour("99613a") if upper else _colour("d39554")
		var tip := _colour("7c4830") if upper else _colour("a76a40")
		m.bill(upper, horn, tip)
		shapes["upper" if upper else "lower"] = m.finish()

	m = SHAPES.new()
	m.cord(PackedVector3Array([Vector3.ZERO, Vector3(0, -0.48, 0.060), Vector3(0, -1, 0)]),
		PackedFloat32Array([0.035, 0.030, 0.023]), _colour("a36f4b"), 8)
	shapes["leg"] = m.finish()

	for side: float in [-1.0, 1.0]:
		m = SHAPES.new()
		m.oval(Vector3(0, -0.002, 0), Vector3(0.034, 0.032, 0.038), _colour("926044"), _colour("b67f56"), 12, 8)
		for toe in 4:
			var lateral := float(toe - 1) if toe < 3 else -0.22 * side
			var end := Vector3(lateral * .058, -.030, -.125 + absf(lateral)*.023) if toe < 3 else Vector3(lateral * 0.03, -0.031, 0.107)
			var bend := end * 0.55 + Vector3(0,.003,0)
			m.cord(PackedVector3Array([Vector3.ZERO, bend, end]), PackedFloat32Array([.024,.019,.010]), _colour("a5724c"), 7)
			var claw := end + Vector3(lateral*.006,-.007,-.017 if toe<3 else .016)
			m.cord(PackedVector3Array([end, end.lerp(claw, 0.56) + Vector3.UP * 0.003, claw]),
				PackedFloat32Array([.010,.007,.002]), _colour("d1a471"), 7)
		shapes["foot_l" if side < 0 else "foot_r"] = m.finish()
	_forms[index] = shapes
	return shapes


func _pivot(parent: Node3D, at: Vector3) -> Node3D:
	var node := Node3D.new()
	parent.add_child(node)
	node.position = at
	return node


func _piece(parent: Node3D, mesh: Mesh, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node


func setup(variant: int) -> void:
	if _rig:
		_rig.free()
	_wings.clear()
	_wing_surfaces.clear()
	_eyes.clear()
	_lids.clear()
	_legs.clear()
	_feet.clear()
	_materials()
	var forms := _plumage(variant)
	_rig = _pivot(self, Vector3.ZERO)
	_body = _pivot(_rig, Vector3(0, 0.60, 0))
	_skin = _piece(_body, forms["body"], _skin_material)
	_skin.extra_cull_margin = 0.3
	_head = _pivot(_body, HEAD_PIVOT)
	var upper := _pivot(_head, Vector3(0, .091, -.300))
	upper.scale = Vector3(1.035,1.,.86)
	_piece(upper, forms["upper"], _horn)
	_jaw = _pivot(_head, Vector3(0, 0.084, -0.300))
	_jaw.scale = upper.scale
	_piece(_jaw, forms["lower"], _horn)
	_tail = _pivot(_body, Vector3(0, -0.035, 0.42))
	_piece(_tail, forms["tail"], _matte)
	for side: float in [-1.0, 1.0]:
		var key := "l" if side < 0 else "r"
		var wing := _pivot(_body, Vector3(side * 0.250, 0.15, -0.13))
		var surface := _piece(wing, forms["wing_" + key], _wing_material)
		surface.extra_cull_margin = 0.40
		_wing_surfaces.append(surface)
		_wings.append(wing)
		var eye := _pivot(_head, Vector3(side * .184, .149, -.233))
		eye.rotation.y = side * .83
		_piece(eye, forms["eye_" + key], _gloss)
		_eyes.append(eye)
		var lid := _pivot(_head, eye.position)
		lid.rotation.y = eye.rotation.y
		_piece(lid, forms["lid_" + key], _matte)
		_lids.append(lid)
		var leg := _pivot(_rig, Vector3.ZERO)
		_piece(leg, forms["leg"], _horn)
		_legs.append(leg)
		var foot := _pivot(_rig, Vector3.ZERO)
		_piece(foot, forms["foot_" + key], _horn)
		_feet.append(foot)
	pose(0, 0, 0, 0, 0, 0, 0, 0, 0)


func pose(time: float, look_yaw: float, look_pitch: float, peck: float, flight: float,
		flap: float, song: float, blink: float, crouch: float) -> void:
	if not _rig:
		return
	peck = clampf(peck, 0, 1)
	flight = clampf(flight, 0, 1)
	song = clampf(song, 0, 1)
	blink = clampf(blink, 0, 1)
	crouch = clampf(crouch, 0, 1)
	var breath := sin(time * 2.7)
	_body.position.y = 0.60 - 0.050 * peck - 0.080 * crouch + 0.004 * breath * (1.0 - flight)
	_body.rotation.x = -0.60 * peck - 0.10 * crouch + 0.10 * flight
	_head.rotation = Vector3(look_pitch * (1.0 - peck) - 0.79 * peck + 0.10 * song,
		look_yaw * (1.0 - 0.75 * peck), 0.075 * sin(time * 1.63) * (1.0 - peck) * (1.0 - flight))
	_skin.set_instance_shader_parameter(&"head_turn", _head.rotation)
	_jaw.rotation.x = -0.27 * song
	_tail.rotation = Vector3(0.035 * sin(time * 2.2) - 0.17 * flight + 0.13 * crouch,
		0.035 * sin(time * 1.7), 0)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		# Turn the folded vane toward the sky as it spreads, then sweep it up and down.
		var sweep := Basis(Vector3.BACK, side * flight * (0.12 + 0.80 * sin(flap)))
		var spread := Basis(Vector3.UP, side * 1.28 * flight)
		var turn := Basis(Vector3.BACK, side * 1.40 * flight)
		_wings[i].basis = sweep * spread * turn
		_wings[i].scale = Vector3(1, 1, 1.0 + 0.35 * flight)
		# The vane opens on the downstroke and folds on the return. The
		# per-instance values keep the two birds independent of the shared mesh.
		var downstroke := 0.5 - 0.5 * cos(flap)
		_wing_surfaces[i].set_instance_shader_parameter(&"wing_pose", Vector4(flight, downstroke, 0.0, side))
		_eyes[i].visible = blink < 0.64
		_eyes[i].scale.y = maxf(0.16, 1.0 - 1.35 * blink)
		_lids[i].visible = blink >= 0.64
		var hip: Vector3 = _body.transform * Vector3(side * 0.135, -0.32, 0.03)
		_feet[i].position = Vector3(side * (0.135 - 0.020 * flight), 0.036 + 0.255 * flight, -0.015 + 0.21 * flight)
		_feet[i].rotation.x = 1.80 * flight
		var span: Vector3 = _feet[i].position - hip
		_legs[i].position = hip
		_legs[i].basis = Basis(Quaternion(Vector3.DOWN, span.normalized())) * Basis.from_scale(Vector3(1, span.length(), 1))


## Local bill tip and two local sole contact points, including the current pose.
func beak() -> Vector3:
	return _body.transform * (_head.transform * BEAK_TIP) if _rig else Vector3.ZERO


func grip() -> Transform3D:
	# Between the closed faces of the two mandibles. The hinge itself is
	# further back and the upper bill projects past the lower one.
	var local:=Transform3D(Basis.IDENTITY,Vector3(0,.082,-.485))
	return _body.transform*_head.transform*local


func soles() -> PackedVector3Array:
	var points := PackedVector3Array()
	if _rig:
		for foot in _feet:
			points.append(foot.transform * Vector3(0, -0.036, -0.025))
	return points
