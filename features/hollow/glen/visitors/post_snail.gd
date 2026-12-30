extends Node3D
## The postmaster carries a folded grass satchel. The spiral and the foot have
## real volume and remain readable as the snail glides across the bank.

const SHAPES := preload("res://features/hollow/glen/visitors/shapes.gd")
const SKIN := preload("res://features/hollow/glen/visitors/snail_skin.gdshader")
const SHELL := preload("res://features/hollow/glen/visitors/snail_shell.gdshader")

var _shapes := SHAPES.new()
var _feelers: Array[Node3D] = []
var _eyes: Array[Node3D] = []
var _clock := 0.0

func build() -> void:
	_make_foot()
	_make_shell()
	_make_post()
	var face := _shapes.pivot(self, Vector3(0.29, 0.30, 0.17))
	var face_skin := _shapes.oval(face, Vector3.ZERO, Vector3(0.205, 0.195, 0.185), Color("e6aa69"), 0.48)
	face_skin.material_override = _skin(false)
	for side: float in [-1.0, 1.0]:
		var eye := _shapes.pivot(face, Vector3(side * 0.086, 0.030, 0.160))
		eye.rotation.y = side * 0.20
		_shapes.oval(eye, Vector3(0, 0, -0.008), Vector3(0.045, 0.054, 0.034), Color("b87947"), 0.50)
		_shapes.oval(eye, Vector3.ZERO, Vector3(0.040, 0.049, 0.032), Color("38221b"), 0.19)
		_shapes.oval(eye, Vector3(-0.010, 0.016, 0.026), Vector3(0.008, 0.010, 0.005), Color("ffe5b4"), 0.30)
		_shapes.oval(eye, Vector3(0.009, 0.003, 0.029), Vector3.ONE * 0.0035, Color("e8bf78"), 0.34)
		_eyes.append(eye)
		var feeler := _shapes.pivot(face, Vector3(side * 0.092, 0.144, 0.015))
		var tip := Vector3(side * 0.041, 0.178, 0.020)
		_shapes.tube(feeler, _shapes.bezier(Vector3.ZERO, Vector3(side * 0.008, 0.064, 0.006),
			Vector3(side * 0.025, 0.146, 0.015), tip), 0.020, Color("d99a53"))
		_shapes.oval(feeler, tip, Vector3(0.031, 0.035, 0.031), Color("dc8a60"), 0.43)
		_feelers.append(feeler)
	var smile: Array[Vector3] = []
	for i in 11:
		var t := float(i) / 10.0
		smile.append(Vector3(lerpf(-0.057, 0.057, t), -0.041 - 0.027 * sin(PI * t), 0.171))
	_shapes.tube(face, smile, 0.0065, Color("85472e"))

func _skin(foot: bool) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SKIN
	mat.set_shader_parameter(&"foot", foot)
	return mat

func _section(t: float) -> Vector3:
	var fullness := maxf(0.012, pow(maxf(0.0, sin(PI * t)), 0.62))
	var height := (0.095 + 0.11 * smoothstep(0.42, 0.83, t)) * fullness
	return Vector3(height, 0.225 * fullness, fullness)

func _foot_center(t: float, height: float) -> Vector3:
	return Vector3(lerpf(-0.61, 0.49, t), 0.018 + height + 0.07 * smoothstep(0.60, 0.88, t),
		0.07 * t + 0.085 * smoothstep(0.56, 0.94, t))

func _make_foot() -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(_skin(true))
	surface.set_smooth_group(0)
	const LENGTH := 32
	const RINGS := 20
	for i in LENGTH + 1:
		var t := float(i) / LENGTH
		var section := _section(t)
		var height := section.x
		var width := section.y
		var center := _foot_center(t, height)
		for j in RINGS:
			var a := TAU * float(j) / RINGS
			surface.add_vertex(center + Vector3(0, height * cos(a), width * sin(a)))
		if i:
			for j in RINGS:
				var a := (i - 1) * RINGS + j
				var b := (i - 1) * RINGS + (j + 1) % RINGS
				for index: int in [a, b, a + RINGS, b, b + RINGS, a + RINGS]:
					surface.add_index(index)
	surface.generate_normals()
	var foot := MeshInstance3D.new()
	foot.mesh = surface.commit()
	add_child(foot)
	# A soft fold follows the exposed side of the gliding sole.
	var fold: Array[Vector3] = []
	for i in 28:
		var t := lerpf(0.07, 0.89, float(i) / 27.0)
		var section := _section(t)
		var center := _foot_center(t, section.x)
		fold.append(center + Vector3(0, -0.53 * section.x, 0.85 * section.y))
	_shapes.tube(self, fold, 0.006, Color("cc8b50"))

func _make_shell() -> void:
	var center := Vector3(-0.17, 0.42, -0.045)
	var radii := Vector3(0.36, 0.37, 0.235)
	var shell := _shapes.oval(self, center, radii, Color("a75b2c"), 0.34)
	var satin := ShaderMaterial.new()
	satin.shader = SHELL
	shell.material_override = satin
	# A low ridge follows the curved shell instead of sitting on a flat disc.
	var spiral: Array[Vector3] = []
	var glint: Array[Vector3] = []
	for i in 84:
		var t := float(i) / 83.0
		var angle := -0.9 + TAU * 2.0 * t
		var r := 0.91 * pow(1.0 - t, 0.91) + 0.015
		var p := center + Vector3(radii.x * r * cos(angle), radii.y * r * sin(angle),
			radii.z * sqrt(maxf(0.0, 1.0 - r * r)) + 0.004)
		spiral.append(p)
		glint.append(p + Vector3(0.006, 0.006, 0.005))
	_shapes.tube(self, spiral, 0.013, Color("803f22"))
	_shapes.tube(self, glint, 0.0045, Color("c77e3a"))
	var rim: Array[Vector3] = []
	for i in 49:
		var a := TAU * float(i) / 48.0
		rim.append(center + Vector3(radii.x * 0.95 * cos(a), radii.y * 0.95 * sin(a), radii.z * 0.32))
	_shapes.tube(self, rim, 0.010, Color("bf7231"))
	var growth: Array = []
	for i in 27:
		var a := TAU * float(i) / 27.0 + 0.018 * sin(i * 2.7)
		var line: Array[Vector3] = []
		for j in 5:
			var r := lerpf(0.76 + 0.05 * sin(i * 1.8), 0.93, float(j) / 4.0)
			var theta := a + 0.14 * (r - 0.79)
			line.append(center + Vector3(radii.x * r * cos(theta), radii.y * r * sin(theta),
				radii.z * sqrt(1.0 - r * r) + 0.004))
		growth.append(line)
	_shapes.threads(self, growth, 0.0026, Color("b97638"))

func _make_post() -> void:
	_make_strap()
	var bag := _shapes.pivot(self, Vector3(-0.36, 0.245, 0.166))
	_shapes.oval(bag, Vector3.ZERO, Vector3(0.141, 0.125, 0.056), Color("657437"), 0.70)
	# The folded letter peeks above the leaf flap.
	_shapes.oval(bag, Vector3(0.005, 0.099, 0.028), Vector3(0.077, 0.047, 0.012), Color("e1c58a"), 0.66)
	_shapes.oval(bag, Vector3(0.029, 0.117, 0.039), Vector3(0.013, 0.012, 0.006), Color("a84f30"), 0.42)
	_make_leaf_flap(bag)
	var stitch: Array = []
	stitch.append([Vector3(-0.022, -0.045, 0.056), Vector3(0.022, -0.017, 0.073)])
	stitch.append([Vector3(-0.022, -0.017, 0.073), Vector3(0.022, -0.045, 0.056)])
	for side: float in [-1.0, 1.0]:
		stitch.append([Vector3(side * 0.092, -0.012, 0.044), Vector3(side * 0.076, -0.042, 0.044)])
	_shapes.threads(bag, stitch, 0.005, Color("c6a45f"))
	var cap := _shapes.pivot(self, Vector3(0.29, 0.489, 0.168))
	_shapes.oval(cap, Vector3.ZERO, Vector3(0.132, 0.019, 0.105), Color("344c2d"))
	_shapes.oval(cap, Vector3(0, 0.035, 0), Vector3(0.103, 0.061, 0.083), Color("4d6637"))
	_shapes.oval(cap, Vector3(0, 0.032, 0.075), Vector3(0.024, 0.029, 0.013), Color("d2a045"), 0.44)
	_shapes.oval(cap, Vector3(0, 0.048, 0.077), Vector3(0.027, 0.012, 0.013), Color("8b652d"))

func _coloured_surface() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.70
	return mat

func _make_strap() -> void:
	var path := _shapes.bezier(Vector3(-0.48, 0.23, 0.05), Vector3(-0.40, 0.70, 0.13),
		Vector3(-0.02, 0.76, 0.17), Vector3(0.10, 0.30, 0.08), 26)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(_coloured_surface())
	surface.set_smooth_group(0)
	for i in path.size():
		var tangent := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		var across := Vector3(0, 0, 1).cross(tangent).normalized()
		for j in 5:
			var v := (float(j) - 2.0) * 0.5
			var tint := Color("667b39").lerp(Color("9da750"), 1.0 - absf(v) * 0.82)
			surface.set_color(tint.srgb_to_linear())
			surface.add_vertex(path[i] + across * v * 0.025 + Vector3(0, 0, 1) * (1.0 - absf(v)) * 0.006)
		if i:
			for j in 4:
				var k := (i - 1) * 5 + j
				for index: int in [k, k + 1, k + 5, k + 1, k + 6, k + 5]:
					surface.add_index(index)
	surface.generate_normals()
	var leaf := MeshInstance3D.new()
	leaf.mesh = surface.commit()
	add_child(leaf)
	var wraps: Array = []
	for k: int in [1, 2, 24, 25]:
		var tangent := (path[k + 1] - path[k - 1]).normalized()
		var across := Vector3(0, 0, 1).cross(tangent).normalized()
		var loop: Array[Vector3] = []
		for j in 13:
			var a := TAU * float(j) / 12.0
			loop.append(path[k] + across * 0.027 * cos(a) + Vector3(0, 0, 1) * (0.008 * sin(a) + 0.002))
		wraps.append(loop)
	_shapes.threads(self, wraps, 0.0032, Color("b89b55"))

func _leaf_point(u: float, v: float) -> Vector3:
	var arch := maxf(0.0, sin(PI * u))
	var width := 0.118 * pow(maxf(0.012, sin(PI * (0.16 + 0.84 * u))), 0.70)
	return Vector3(v * width, 0.111 - 0.151 * u, 0.069 + 0.016 * (1.0 - v * v) * arch)

func _make_leaf_flap(bag: Node3D) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(_coloured_surface())
	surface.set_smooth_group(0)
	for i in 13:
		var u := float(i) / 12.0
		for j in 9:
			var v := (float(j) - 4.0) * 0.25
			var tint := Color("72813c").lerp(Color("a4a653"), (1.0 - absf(v)) * 0.75 + u * 0.12)
			surface.set_color(tint.srgb_to_linear())
			surface.add_vertex(_leaf_point(u, v))
		if i:
			for j in 8:
				var k := (i - 1) * 9 + j
				for index: int in [k, k + 1, k + 9, k + 1, k + 10, k + 9]:
					surface.add_index(index)
	surface.generate_normals()
	var flap := MeshInstance3D.new()
	flap.mesh = surface.commit()
	bag.add_child(flap)
	var veins: Array = []
	var midrib: Array[Vector3] = []
	for i in 13:
		midrib.append(_leaf_point(float(i) / 12.0, 0.0) + Vector3(0, 0, 0.0015))
	veins.append(midrib)
	for i in 4:
		var u := 0.19 + float(i) * 0.16
		for side: float in [-1.0, 1.0]:
			veins.append([_leaf_point(u, 0.0) + Vector3(0, 0, 0.002),
				_leaf_point(u + 0.07, side * 0.45) + Vector3(0, 0, 0.002),
				_leaf_point(u + 0.13, side * 0.86) + Vector3(0, 0, 0.002)])
	_shapes.threads(bag, veins, 0.0025, Color("a4a355"))

func pose(dt: float, reaction: float, focused: bool, recognition := 0.0) -> void:
	_clock += maxf(0.0, dt)
	for i in _feelers.size():
		var side := -1.0 if i == 0 else 1.0
		var hello := recognition * 0.11 * pow(maxf(0.0, sin(_clock * 1.1)), 6.0)
		_feelers[i].rotation.z = side * (0.045 * sin(_clock * 2.3) + 0.31 * reaction + hello)
	var blink := 1.0 - 0.91 * (1.0 - smoothstep(0.015, 0.10, absf(fposmod(_clock, 4.8) - 2.7)))
	for eye in _eyes:
		eye.scale.y = blink
	rotation.z = 0.025 * sin(_clock * 2.0) * (0.0 if focused else 1.0)
