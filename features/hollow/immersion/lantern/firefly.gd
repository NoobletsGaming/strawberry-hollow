extends Node3D
## A small, soft-capped firefly. Local -Z is forward and the six soles lie
## on Y=0. All motion and the steady lantern value come from the caller.

const SHELL := preload("res://features/hollow/immersion/lantern/firefly_shell.gdshader")
const LIGHT := preload("res://features/hollow/immersion/lantern/firefly_lantern.gdshader")
const MEMBRANE := preload("res://features/hollow/immersion/lantern/firefly_wing.gdshader")

const HEAD := Vector3(0.0, 0.082, -0.078)

## A single indexed surface per part. Curved cases and their fine ridges
## share a surface, as do all six legs and the two little eyes.
class Form:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var indices := PackedInt32Array()

	func vertex(p: Vector3, n: Vector3, c: Color) -> void:
		points.append(p)
		normals.append(n.normalized())
		colours.append(c)

	func grid(first: int, rows: int, sides: int, reverse := false) -> void:
		for i in rows:
			for j in sides:
				var a := first + i * (sides + 1) + j
				var b := a + sides + 1
				if reverse:
					indices.append_array(PackedInt32Array([a, a + 1, b, a + 1, b + 1, b]))
				else:
					indices.append_array(PackedInt32Array([a, b, a + 1, a + 1, b, b + 1]))

	func oval(at: Vector3, radius: Vector3, low: Color, high: Color, rows := 8, sides := 12,
			turn := Basis.IDENTITY) -> void:
		var first := points.size()
		for i in rows + 1:
			var t := PI * float(i) / rows
			for j in sides + 1:
				var a := TAU * float(j) / sides
				var d := Vector3(sin(t) * cos(a), cos(t), sin(t) * sin(a))
				var n := turn * Vector3(d.x / radius.x, d.y / radius.y, d.z / radius.z)
				vertex(at + turn * (d * radius), n, low.lerp(high, smoothstep(-0.76, 0.78, d.y)))
		grid(first, rows, sides)

	func cord(path: PackedVector3Array, widths: PackedFloat32Array, low: Color, high: Color, sides := 6) -> void:
		var first := points.size()
		for i in path.size():
			var tangent := (path[mini(i + 1, path.size() - 1)] - path[maxi(0, i - 1)]).normalized()
			var ref := Vector3.UP if absf(tangent.y) < 0.86 else Vector3.RIGHT
			var u := tangent.cross(ref).normalized()
			var v := tangent.cross(u).normalized()
			for j in sides + 1:
				var a := TAU * float(j) / sides
				var n := u * cos(a) + v * sin(a)
				vertex(path[i] + n * widths[i], n, low.lerp(high, 0.5 + 0.35 * cos(a)))
		grid(first, path.size() - 1, sides)

	func case_point(t: float, u: float, side: float, hinge: Vector3, underside: bool) -> Vector3:
		var full := pow(maxf(0.00001, sin(PI * t)), 0.56)
		var width := 0.039 * pow(1.0 - t, 3.0) + 0.055 * full
		var p := Vector3(side * (0.0012 + u * width),
			0.108 + 0.015 * sin(PI * t) - 0.041 * t * t - 0.042 * pow(u, 1.7) * full,
			-0.047 + 0.153 * t - 0.007 * u * u * sin(PI * t))
		if underside:
			p.y -= 0.0026
		return p - hinge

	func case_normal(t: float, u: float, side: float, hinge: Vector3) -> Vector3:
		var along := case_point(minf(1.0, t + 0.001), u, side, hinge, false) - case_point(maxf(0.0, t - 0.001), u, side, hinge, false)
		var across := case_point(t, minf(1.0, u + 0.001), side, hinge, false) - case_point(t, maxf(0.0, u - 0.001), side, hinge, false)
		return (along.cross(across) * side).normalized()

	func elytron(side: float, hinge: Vector3) -> void:
		const ROWS := 18
		const SIDES := 7
		var dark := Color("484a2b")
		var olive := Color("85834b")
		var edge := Color("b09650")
		for layer in 2:
			var underside := layer == 1
			var first := points.size()
			for i in ROWS + 1:
				var t := float(i) / ROWS
				for j in SIDES + 1:
					var u := float(j) / SIDES
					var p := case_point(t, u, side, hinge, underside)
					var n := case_normal(t, u, side, hinge) * (-1.0 if underside else 1.0)
					var c := dark.lerp(olive, 0.28 + 0.63 * sin(PI * u) * sin(PI * t))
					c = c.lerp(edge, 0.42 * maxf(smoothstep(0.84, 1.0, u), 1.0 - smoothstep(0.0, 0.11, u)))
					vertex(p, n, c.darkened(0.25) if underside else c)
			grid(first, ROWS, SIDES, (side > 0.0) != underside)
		# The narrow edge joins make the opened cases solid from below.
		for u: float in [0.0, 1.0]:
			var first := points.size()
			for i in ROWS + 1:
				var t := float(i) / ROWS
				var n := Vector3(side * (1.0 if u > 0.5 else -1.0), 0.0, 0.0)
				vertex(case_point(t, u, side, hinge, false), n, edge)
				vertex(case_point(t, u, side, hinge, true), n, dark)
			grid(first, ROWS, 1, (side > 0.0) == (u > 0.5))
		# A few low, curved ridges catch the light without a metallic stripe.
		for u: float in [0.28, 0.58, 0.82]:
			var path := PackedVector3Array()
			var widths := PackedFloat32Array()
			for i in 13:
				var t := lerpf(0.12, 0.89, float(i) / 12.0)
				var n := case_normal(t, u, side, hinge)
				path.append(case_point(t, u, side, hinge, false) + n * 0.00045)
				widths.append(0.00025 + 0.00055 * sin(PI * float(i) / 12.0))
			cord(path, widths, dark.lerp(olive, 0.36), olive.lerp(edge, 0.24), 5)

	func wing_point(t: float, u: float, side: float) -> Vector3:
		var full := pow(maxf(0.00001, sin(PI * pow(t, 0.87))), 0.72)
		return Vector3(side * (0.010 * sin(PI * t) + 0.007 * t + u * 0.027 * full),
			0.007 * sin(PI * t) - 0.007 * t - 0.002 * u * u * full,
			0.158 * t - 0.005 * u * u * full)

	func hindwing(side: float) -> void:
		const ROWS := 16
		const SIDES := 6
		var first := points.size()
		var root := Color("b38e51")
		var tip := Color("e6c988")
		for i in ROWS + 1:
			var t := float(i) / ROWS
			for j in SIDES + 1:
				var u := lerpf(-1.0, 1.0, float(j) / SIDES)
				var p := wing_point(t, u, side)
				var along := wing_point(minf(1.0, t + 0.001), u, side) - wing_point(maxf(0.0, t - 0.001), u, side)
				var across := wing_point(t, minf(1.0, u + 0.001), side) - wing_point(t, maxf(-1.0, u - 0.001), side)
				var c := root.lerp(tip, 0.30 + 0.60 * t)
				c.a = 0.40 + 0.12 * (1.0 - absf(u))
				vertex(p, along.cross(across) * side, c)
		grid(first, ROWS, SIDES, side > 0.0)
		# A midrib and two shorter veins remain on the same surface.
		for u: float in [-0.72, 0.0, 0.70]:
			var path := PackedVector3Array()
			var widths := PackedFloat32Array()
			for i in 9:
				var t := lerpf(0.06, 0.91 if u == 0.0 else 0.76, float(i) / 8.0)
				path.append(wing_point(t, u * smoothstep(0.0, 0.68, t), side) + Vector3.UP * 0.0004)
				widths.append(0.00020 + 0.00032 * sin(PI * float(i) / 8.0))
			var vein := Color("c6a366")
			vein.a = 0.72
			cord(path, widths, vein, vein, 4)

	func finish() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colours
		arrays[Mesh.ARRAY_INDEX] = indices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return mesh

static var _meshes: Dictionary = {}
static var _shells: Array[ShaderMaterial] = []
static var _eye_material: ShaderMaterial
static var _light_material: ShaderMaterial
static var _wing_material: ShaderMaterial

var _body: Node3D
var _head: Node3D
var _legs: MeshInstance3D
var _lantern: MeshInstance3D
var _cases: Array[Node3D] = []
var _wings: Array[MeshInstance3D] = []
var _wing_joints: Array[Node3D] = []
var _feelers: Array[Node3D] = []
var _number := 0
var _last_air := -1.0
var _last_tuck := -1.0
var _last_warmth := -1.0

static func _shell_material(tint: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHELL
	mat.set_shader_parameter(&"tint", tint)
	return mat

static func _foot_tip(side: float, pair: int) -> Vector3:
	var fore := float(pair - 1)
	return Vector3(side * (0.100 + 0.006 * (1.0 - absf(fore))), 0.0,
		-0.050 + float(pair) * 0.063 + fore * 0.012)

static func _build() -> void:
	if not _meshes.is_empty():
		return
	for tint: Color in [Color.WHITE, Color("f5efd8"), Color("e4edd6")]:
		_shells.append(_shell_material(tint))
	_eye_material = _shell_material(Color.WHITE)
	_eye_material.set_shader_parameter(&"eye", true)
	_light_material = ShaderMaterial.new()
	_light_material.shader = LIGHT
	_wing_material = ShaderMaterial.new()
	_wing_material.shader = MEMBRANE
	var olive := Color("747344")
	var dark := Color("46452b")
	var amber := Color("ad8a4c")
	var f := Form.new()
	# The thorax sits above three gently overlapping ventral plates.
	f.oval(Vector3(0, 0.082, -0.044), Vector3(0.045, 0.034, 0.050), dark, olive)
	f.oval(Vector3(0, 0.070, 0.026), Vector3(0.048, 0.032, 0.088), dark, olive, 10, 14)
	for i in 3:
		var t := float(i) / 2.0
		f.oval(Vector3(0, 0.061, -0.008 + 0.032 * i), Vector3(0.046 - 0.006 * t, 0.022, 0.027),
			dark.lerp(amber, 0.16 * t), olive.lerp(amber, 0.24 * t), 6, 10)
	_meshes["body"] = f.finish()
	f = Form.new()
	f.oval(Vector3(0, 0, -0.020), Vector3(0.034, 0.025, 0.028), dark, olive, 8, 12)
	f.oval(Vector3(0, -0.010, -0.043), Vector3(0.018, 0.010, 0.012), dark, amber, 6, 10)
	_meshes["head"] = f.finish()
	f = Form.new()
	# The rounded pronotum shelters the head, with a narrow warm rim.
	f.oval(Vector3(0, 0.105, -0.077), Vector3(0.057, 0.032, 0.052),
		Color("726035"), Color("99904e"), 12, 18)
	var path := PackedVector3Array()
	var widths := PackedFloat32Array()
	for i in 33:
		var a := TAU * float(i) / 32.0
		path.append(Vector3(0.056 * cos(a), 0.105 + 0.0015 * cos(2.0 * a), -0.077 + 0.051 * sin(a)))
		widths.append(0.00125)
	f.cord(path, widths, Color("927340"), Color("b59a58"), 5)
	_meshes["cap"] = f.finish()
	f = Form.new()
	for side: float in [-1.0, 1.0]:
		f.oval(Vector3(side * 0.029, 0.005, -0.039), Vector3(0.012, 0.015, 0.014),
			Color("302219"), Color("59432a"), 8, 12)
	_meshes["eyes"] = f.finish()
	f = Form.new()
	# The light is on the underside and beyond the case tips.
	f.oval(Vector3(0, 0.051, 0.080), Vector3(0.039, 0.022, 0.036),
		Color("bd7529"), Color("f5b84b"), 9, 14)
	f.oval(Vector3(0, 0.055, 0.111), Vector3(0.036, 0.024, 0.029),
		Color("d8892f"), Color("ffe59a"), 10, 16)
	_meshes["lantern"] = f.finish()
	f = Form.new()
	for side: float in [-1.0, 1.0]:
		for pair in 3:
			var d := float(pair - 1)
			var root := Vector3(side * 0.033, 0.072, -0.060 + 0.056 * pair)
			var knee := Vector3(side * (0.069 + 0.006 * (1.0 - absf(d))), 0.047, root.z + d * 0.018)
			var ankle := Vector3(side * 0.087, 0.013, knee.z + d * 0.008)
			var toe := _foot_tip(side, pair)
			f.cord(PackedVector3Array([root, root.lerp(knee, 0.52) + Vector3.UP * 0.006, knee, ankle, toe]),
				PackedFloat32Array([0.0037, 0.0032, 0.0034, 0.0023, 0.0007]), dark, amber, 5)
			f.oval(knee, Vector3(0.0038, 0.0038, 0.0038), dark, olive, 5, 8)
			for toe_side: float in [-1.0, 1.0]:
				f.cord(PackedVector3Array([toe + Vector3(-side * 0.003, 0.002, 0), toe + Vector3(side * 0.003, 0.0, toe_side * 0.0025)]),
					PackedFloat32Array([0.0012, 0.0004]), dark, amber, 5)
	_meshes["legs"] = f.finish()
	for side: float in [-1.0, 1.0]:
		var key := "l" if side < 0 else "r"
		f = Form.new()
		var feel := PackedVector3Array([Vector3.ZERO, Vector3(side * 0.009, 0.007, -0.009),
			Vector3(side * 0.017, 0.012, -0.019), Vector3(side * 0.023, 0.014, -0.029),
			Vector3(side * 0.028, 0.011, -0.038)])
		f.cord(feel, PackedFloat32Array([0.0025, 0.0021, 0.0019, 0.0015, 0.0008]), dark, amber, 6)
		for j in [1, 2, 3]:
			f.oval(feel[j], Vector3(0.0021, 0.0021, 0.0021), dark, olive, 5, 7)
		_meshes["feeler_" + key] = f.finish()
		f = Form.new()
		var hinge := Vector3(side * 0.034, 0.101, -0.045)
		f.elytron(side, hinge)
		_meshes["case_" + key] = f.finish()
		f = Form.new()
		f.hindwing(side)
		_meshes["wing_" + key] = f.finish()

func _pivot(parent: Node3D, at: Vector3) -> Node3D:
	var node := Node3D.new()
	parent.add_child(node)
	node.position = at
	return node

func _piece(parent: Node3D, key: String, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = _meshes[key]
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node

## Call after parenting. The number selects a subtle shared pigment and
## offsets the resting gesture, without creating new mesh resources.
func setup(number: int = 0) -> void:
	if _body:
		return
	_build()
	_number = posmod(number, 3)
	var shell := _shells[_number]
	_legs = _piece(self, "legs", shell)
	_body = _pivot(self, Vector3.ZERO)
	_piece(_body, "body", shell)
	_piece(_body, "cap", shell)
	_lantern = _piece(_body, "lantern", _light_material)
	_head = _pivot(_body, HEAD)
	_piece(_head, "head", shell)
	_piece(_head, "eyes", _eye_material)
	for side: float in [-1.0, 1.0]:
		var key := "l" if side < 0 else "r"
		var feeler := _pivot(_head, Vector3(side * 0.019, 0.008, -0.036))
		_piece(feeler, "feeler_" + key, shell)
		_feelers.append(feeler)
		var case_joint := _pivot(_body, Vector3(side * 0.034, 0.101, -0.045))
		_piece(case_joint, "case_" + key, shell)
		_cases.append(case_joint)
		# A pivot keeps the thin hindwing attached beneath its case.
		var wing_joint := _pivot(_body, Vector3(side * 0.031, 0.082, -0.027))
		var wing := _piece(wing_joint, "wing_" + key, _wing_material)
		_wing_joints.append(wing_joint)
		_wings.append(wing)
	pose(0.0, Vector2.ZERO, 0.0, 0.0, 0.7, 0.0)

## Gaze is yaw/pitch in radians. Flight, warmth and greeting are fractions.
## Wing phase is in radians. An optional foot_tuck can keep the feet extended
## for landing. The default follows flight. No movement or light nodes are created.
func pose(seconds: float, gaze: Vector2, flight: float, wing_phase: float, warmth: float, greeting: float,
		foot_tuck: float = -1.0) -> void:
	if not _body:
		return
	var air := clampf(flight, 0.0, 1.0)
	var hello := clampf(greeting, 0.0, 1.0)
	var tuck := smoothstep(0.20, 0.80, air) if foot_tuck < 0.0 else clampf(foot_tuck, 0.0, 1.0)
	if not is_equal_approx(tuck, _last_tuck):
		# Compress the shared leg surface towards the body in flight. The roots
		# remain embedded in the thorax and abdomen as the feet lift and draw in.
		_legs.transform = Transform3D(Basis.from_scale(Vector3(1.0 - 0.40 * tuck,
			1.0 - 0.22 * tuck, 1.0 - 0.12 * tuck)), Vector3(0.0, 0.016 * tuck, 0.011 * tuck))
		_last_tuck = tuck
	var sway := sin(seconds * 1.8 + float(_number) * 2.1)
	_body.position.y = 0.00035 * (1.0 - air) * sway
	_body.rotation.z = 0.008 * (1.0 - air) * sway
	_head.rotation = Vector3(clampf(gaze.y, -0.55, 0.55) * 0.24 + 0.06 * hello,
		clampf(gaze.x, -1.0, 1.0) * 0.30, 0.0)
	var light := clampf(warmth, 0.0, 1.0)
	if not is_equal_approx(light, _last_warmth):
		_lantern.set_instance_shader_parameter(&"warmth", light)
		_last_warmth = light
	# Open the hard cases first. The soft wings unfold only once there is room
	# beneath them, and their upward stroke stays below the raised cases.
	var case_open := smoothstep(0.0, 0.45, air)
	var span := smoothstep(0.16, 0.85, air)
	var move_cases := not is_equal_approx(air, _last_air)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		_feelers[i].rotation = Vector3(0.11 * hello + 0.035 * sway - 0.12 * gaze.y,
			side * (0.04 * sway + 0.20 * hello) - 0.10 * gaze.x, side * 0.05 * hello)
		if move_cases:
			_cases[i].basis = Basis(Vector3.UP, side * 1.10 * case_open) * Basis(Vector3.RIGHT, -0.65 * case_open)
		var wing := _wings[i]
		var joint := _wing_joints[i]
		var show_wing := span > 0.001
		if wing.visible != show_wing:
			wing.visible = show_wing
		if show_wing:
			# Short strokes while the legs are still braced on the raised rim.
			var stroke := lerpf(0.26, 0.45, tuck)
			joint.basis = Basis(Vector3.UP, side * (0.05 + 1.25 * span)) * \
				Basis(Vector3.RIGHT, span * (0.12 - stroke * sin(wing_phase)))
			wing.set_instance_shader_parameter(&"flutter", Vector2(span, wing_phase))
		elif move_cases:
			wing.set_instance_shader_parameter(&"flutter", Vector2.ZERO)
	_last_air = air

## Points are in feet-local coordinates, including the small body sway.
func emitter() -> Vector3:
	# The exposed upper edge of the lantern is visible above the leaf from a
	# player's elevated view; the rest of the light stays below the case tips.
	return _body.transform * Vector3(0.0, 0.069, 0.119) if _body else Vector3.ZERO

func face() -> Vector3:
	return _body.transform * (_head.transform * Vector3(0.0, 0.0, -0.044)) if _head else Vector3.ZERO

func soles() -> PackedVector3Array:
	var feet := PackedVector3Array()
	for side: float in [-1.0, 1.0]:
		for pair in 3:
			var tip := _foot_tip(side, pair)
			feet.append(_legs.transform * tip if _legs else tip)
	return feet
