extends RefCounted
## Hand-shaped breakfast pieces. All dimensions are in the service's local
## space. The glaze, pulp and leaf surfaces each keep their own finish.

const SHAPES := preload("res://features/hollow/glen/visitors/shapes.gd")
const BITE_CENTER := Vector3(0.0, 0.044, -0.052)
const CUT_HALF := PI / 5.0
const BREAD_PROFILE := [Vector2(0, 0), Vector2(0.087, 0.003), Vector2(0.108, 0.027),
	Vector2(0.106, 0.036), Vector2(0.104, 0.040), Vector2(0.102, 0.044),
	Vector2(0.100, 0.048), Vector2(0.097, 0.055), Vector2(0.073, 0.078),
	Vector2(0.029, 0.087), Vector2(0, 0.088)]
var _forms := SHAPES.new()
var _juice := StandardMaterial3D.new()
var _leaf_material := StandardMaterial3D.new()
var _berry_mesh: ArrayMesh
var _berry_glaze: StandardMaterial3D

func _init() -> void:
	_leaf_material.vertex_color_use_as_albedo = true
	_leaf_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_leaf_material.roughness = 0.76
	_juice.albedo_color = Color("e95b77")
	_juice.roughness = 0.23
	_juice.emission_enabled = true
	_juice.emission = Color("f64168")
	_juice.emission_energy_multiplier = 0.19
	_berry_glaze = _forms.material(Color("d8324f"), 0.29)
	_berry_mesh = _fruit_mesh()

func _lathe(parent: Node3D, profile: Array, finish: Material, flutes := 0, amount := 0.0) -> MeshInstance3D:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(finish)
	surface.set_smooth_group(0)
	const SIDES := 48
	for row in profile.size():
		var p: Vector2 = profile[row]
		for col in SIDES:
			var a := TAU * float(col) / SIDES
			var r := maxf(0.0001, p.x) * (1.0 + amount * cos(a * flutes))
			surface.add_vertex(Vector3(r * cos(a), p.y, r * sin(a)))
		if row > 0:
			for col in SIDES:
				var a := (row - 1) * SIDES + col
				var b := (row - 1) * SIDES + (col + 1) % SIDES
				for index: int in [a, b, a + SIDES, b, b + SIDES, a + SIDES]:
					surface.add_index(index)
	surface.generate_normals()
	var mesh := MeshInstance3D.new()
	mesh.mesh = surface.commit()
	parent.add_child(mesh)
	return mesh

func _ring(parent: Node3D, radius: float, y: float, tint: Color, width: float, lobes := 0) -> void:
	var pts: Array[Vector3] = []
	for i in 49:
		var a := TAU * float(i) / 48.0
		var r := radius * (1.0 + 0.017 * cos(a * lobes)) if lobes else radius
		pts.append(Vector3(r * cos(a), y, r * sin(a)))
	_forms.tube(parent, pts, width, tint)

func leaf(parent: Node3D, base: Vector3, tip: Vector3, width: float, tint: Color, vein := true) -> void:
	var dir := tip - base
	var side := dir.cross(Vector3.UP).normalized()
	if side.is_zero_approx():
		side = Vector3.RIGHT
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(_leaf_material)
	surface.set_smooth_group(0)
	var rib: Array[Vector3] = []
	for i in 13:
		var u := float(i) / 12.0
		var arch := maxf(0.0, sin(PI * u))
		var middle := base.lerp(tip, u) + Vector3.UP * (width * 0.37 * arch)
		rib.append(middle + Vector3.UP * 0.002)
		for j in 5:
			var v := (float(j) - 2.0) * 0.5
			var p := middle + side * width * pow(arch, 0.72) * v
			p.y -= width * 0.32 * arch * v * v
			var colour := tint.lightened(0.14 * (1.0 - absf(v)) + 0.05 * u).darkened(0.12 * absf(v))
			surface.set_color(colour.srgb_to_linear())
			surface.add_vertex(p)
			if i > 0 and j > 0:
				var d := i * 5 + j
				for index: int in [d - 6, d - 5, d - 1, d - 5, d, d - 1]:
					surface.add_index(index)
	surface.generate_normals()
	var node := MeshInstance3D.new()
	node.mesh = surface.commit()
	parent.add_child(node)
	if vein:
		_forms.tube(parent, rib, minf(0.0026, width * 0.065), tint.lightened(0.26), 5)

func flower(parent: Node3D, at: Vector3, radius: float) -> void:
	var petals: Array[Vector3] = []
	for i in 5:
		var a := TAU * float(i) / 5.0
		petals.append(at + Vector3(cos(a), 0.08, sin(a)) * radius * 0.60)
	_forms.beads(parent, petals, Vector3(radius * 0.47, radius * 0.22, radius * 0.47), Color("fff1cf"))
	_forms.oval(parent, at + Vector3.UP * radius * 0.15, Vector3(radius * 0.32, radius * 0.24, radius * 0.32), Color("eeb640"), 0.48)

func _fruit_mesh() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(_berry_glaze)
	surface.set_smooth_group(0)
	const SIDES := 24
	for row in 17:
		var t := float(row) / 16.0
		var r := maxf(0.0002, 0.058 * pow(maxf(0.0, sin(PI * pow(t, 0.72))), 0.72))
		for col in SIDES:
			var a := TAU * float(col) / SIDES
			var w := r * (1.0 + 0.025 * cos(5.0 * a + 2.0 * t))
			surface.add_vertex(Vector3(w * cos(a), 0.103 * t, w * sin(a)))
		if row:
			for col in SIDES:
				var a := (row - 1) * SIDES + col
				var b := (row - 1) * SIDES + (col + 1) % SIDES
				for index: int in [a, b, a + SIDES, b, b + SIDES, a + SIDES]:
					surface.add_index(index)
	surface.generate_normals()
	return surface.commit()

func berry(parent: Node3D, at: Vector3, size := 1.0) -> void:
	var root := _forms.pivot(parent, at)
	root.scale = Vector3.ONE * size
	var fruit := MeshInstance3D.new()
	fruit.mesh = _berry_mesh
	root.add_child(fruit)
	var seeds: Array[Vector3] = []
	for i in 22:
		var t := 0.18 + 0.67 * float(i) / 21.0
		var a := float(i) * 2.39996
		var r := 0.058 * pow(maxf(0.0, sin(PI * pow(t, 0.72))), 0.72)
		seeds.append(Vector3((r + 0.001) * cos(a), 0.103 * t, (r + 0.001) * sin(a)))
	_forms.beads(root, seeds, Vector3(0.0035, 0.005, 0.0035), Color("ffd376"))
	_calyx(root)

func _calyx(parent: Node3D) -> void:
	# Five tiny sepals share a surface, keeping the fruit inexpensive to draw.
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(_leaf_material)
	surface.set_smooth_group(0)
	for petal in 5:
		var a := TAU * float(petal) / 5.0
		var dir := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-sin(a), 0, cos(a))
		for row in 7:
			var u := float(row) / 6.0
			var arch := maxf(0.0, sin(PI * u))
			var middle := (Vector3.UP * 0.107).lerp(dir * 0.047 + Vector3.UP * 0.099, u)
			middle.y += 0.008 * arch
			for col in 3:
				var v := float(col - 1)
				var p := middle + side * (0.014 * arch * v) - Vector3.UP * (0.004 * arch * absf(v))
				surface.set_color(Color("70a449").lightened(0.10 * (1.0 - absf(v))).srgb_to_linear())
				surface.add_vertex(p)
				if row > 0 and col > 0:
					var d := petal * 21 + row * 3 + col
					for index: int in [d - 4, d - 3, d - 1, d - 3, d, d - 1]:
						surface.add_index(index)
	surface.generate_normals()
	var node := MeshInstance3D.new()
	node.mesh = surface.commit()
	parent.add_child(node)

func plate(parent: Node3D, size: float) -> void:
	var root := _forms.pivot(parent, Vector3.ZERO)
	root.scale = Vector3.ONE * size
	_lathe(root, [Vector2(0, 0.003), Vector2(0.10, 0.003), Vector2(0.155, 0.014),
		Vector2(0.188, 0.035), Vector2(0.193, 0.042), Vector2(0.184, 0.047),
		Vector2(0.147, 0.027), Vector2(0.09, 0.020), Vector2(0, 0.020)],
		_forms.material(Color("d8c48c"), 0.43), 12, 0.012)
	_ring(root, 0.183, 0.046, Color("a5a151"), 0.004)
	_ring(root, 0.144, 0.028, Color("ac8a48"), 0.0025)

func saucer(parent: Node3D, size: float) -> void:
	var root := _forms.pivot(parent, Vector3.ZERO)
	root.scale = Vector3.ONE * size
	_lathe(root, [Vector2(0, 0.002), Vector2(0.075, 0.002), Vector2(0.114, 0.015),
		Vector2(0.120, 0.021), Vector2(0.111, 0.025), Vector2(0.070, 0.013), Vector2(0, 0.013)],
		_forms.material(Color("d8c48c"), 0.43), 10, 0.012)
	_ring(root, 0.113, 0.024, Color("a5a151"), 0.004)

func pastry(parent: Node3D, at: Vector3) -> void:
	var root := _forms.pivot(parent, at)
	_bread_part(root, false, Vector3.ZERO)
	_bread_swirl(root, false, Vector3.ZERO)
	berry(root, Vector3(0.018, 0.086, 0.005), 0.43)

## The matching piece starts fitted into the bun. Its origin is the grip point.
func bite(parent: Node3D) -> void:
	_bread_part(parent, true, -BITE_CENTER)
	_bread_swirl(parent, true, -BITE_CENTER)

func _in_bite(angle: float) -> bool:
	return absf(wrapf(angle + PI * 0.5, -PI, PI)) < CUT_HALF

func _bread_part(parent: Node3D, slice: bool, offset: Vector3) -> void:
	var start := -PI * 0.5 - CUT_HALF if slice else -PI * 0.5 + CUT_HALF
	var span := CUT_HALF * 2.0 if slice else TAU - CUT_HALF * 2.0
	var sides := 12 if slice else 48
	var crust := SurfaceTool.new()
	crust.begin(Mesh.PRIMITIVE_TRIANGLES)
	crust.set_material(_forms.material(Color("d68a38"), 0.61))
	crust.set_smooth_group(0)
	for row in BREAD_PROFILE.size():
		var p: Vector2 = BREAD_PROFILE[row]
		for col in sides + 1:
			var a := start + span * float(col) / sides
			var r := maxf(p.x, 0.0001) * (1.0 + 0.040 * cos(a * 10.0))
			crust.add_vertex(offset + Vector3(r * cos(a), p.y, r * sin(a)))
			if row > 0 and col > 0:
				var d := row * (sides + 1) + col
				for index: int in [d - sides - 2, d - sides - 1, d - 1, d - sides - 1, d, d - 1]:
					crust.add_index(index)
	crust.generate_normals()
	var skin := MeshInstance3D.new()
	skin.mesh = crust.commit()
	parent.add_child(skin)
	# Both cut faces reveal a soft crumb and a thin layer of berry filling.
	for angle: float in [start, start + span]:
		_bread_cut(parent, angle, offset)

func _bread_cut(parent: Node3D, angle: float, offset: Vector3) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(_leaf_material)
	surface.set_smooth_group(0)
	var dir := Vector3(cos(angle), 0, sin(angle))
	var radius_scale := 1.0 + 0.040 * cos(angle * 10.0)
	const ACROSS := 9
	for row in BREAD_PROFILE.size():
		var p: Vector2 = BREAD_PROFILE[row]
		for col in ACROSS:
			var u := float(col) / (ACROSS - 1)
			var jam := (1.0 - smoothstep(0.003, 0.009, absf(p.y - 0.044))) * (1.0 - smoothstep(0.68, 0.92, u))
			var tint := Color("efb96b").lerp(Color("b96c30"), smoothstep(0.81, 1.0, u))
			tint = tint.lerp(Color("bd4954"), 0.85 * jam)
			surface.set_color(tint.srgb_to_linear())
			surface.add_vertex(offset + dir * maxf(p.x, 0.0001) * radius_scale * u + Vector3.UP * p.y)
			if row > 0 and col > 0:
				var d := row * ACROSS + col
				for index: int in [d - ACROSS - 1, d - ACROSS, d - 1, d - ACROSS, d, d - 1]:
					surface.add_index(index)
	surface.generate_normals()
	var cut := MeshInstance3D.new()
	cut.mesh = surface.commit()
	parent.add_child(cut)
	var pores: Array[Vector3] = []
	for i in 13:
		var u := 0.15 + 0.66 * fposmod(float(i) * 0.618, 1.0)
		var y := 0.014 + 0.058 * fposmod(float(i) * 0.414 + 0.17, 1.0)
		if absf(y - 0.044) > 0.009:
			pores.append(offset + dir * (0.098 * u) + Vector3.UP * y)
	_forms.beads(parent, pores, Vector3(0.0028, 0.0020, 0.0028), Color("c7803c"))

func _bread_swirl(parent: Node3D, slice: bool, offset: Vector3) -> void:
	var swirl: Array[Vector3] = []
	for i in 145:
		var t := float(i) / 144.0
		var a := TAU * 1.55 * t
		var r := 0.082 * (1.0 - t)
		if _in_bite(a) == slice:
			swirl.append(offset + Vector3(r * cos(a), 0.065 + 0.027 * t, r * sin(a)))
		else:
			if swirl.size() > 1:
				_forms.tube(parent, swirl, 0.008, Color("f6bc67"))
			swirl = []
	if swirl.size() > 1:
		_forms.tube(parent, swirl, 0.008, Color("f6bc67"))

func cup(parent: Node3D) -> void:
	# A folded, fluted leaf bowl with a narrow golden rolled lip.
	_lathe(parent, [Vector2(0, 0.005), Vector2(0.045, 0.005), Vector2(0.05, 0.012),
		Vector2(0.035, 0.024), Vector2(0.065, 0.038), Vector2(0.085, 0.075),
		Vector2(0.091, 0.125), Vector2(0.086, 0.132), Vector2(0.079, 0.123),
		Vector2(0.069, 0.071), Vector2(0.043, 0.044), Vector2(0, 0.041)],
		_forms.material(Color("849d53"), 0.40), 10, 0.025)
	_ring(parent, 0.087, 0.130, Color("e4bc68"), 0.006)
	_ring(parent, 0.045, 0.015, Color("c6a65d"), 0.004)
	var handle := _forms.bezier(Vector3(0.077, 0.111, 0), Vector3(0.155, 0.135, 0),
		Vector3(0.156, 0.034, 0), Vector3(0.061, 0.045, 0), 16)
	_forms.tube(parent, handle, 0.011, Color("a5ab59"))
	var liquid := _lathe(parent, [Vector2(0.078, 0.117), Vector2(0, 0.117)], _juice)
	liquid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_forms.oval(parent, Vector3(-0.025, 0.120, 0.020), Vector3(0.020, 0.0015, 0.005), Color("ffc6a1"), 0.29)
	var sugar: Array[Vector3] = []
	for i in 5:
		var a := TAU * float(i) / 5.0
		sugar.append(Vector3(0.046 * cos(a), 0.121, 0.046 * sin(a)))
	_forms.beads(parent, sugar, Vector3(0.003, 0.002, 0.003), Color("ffb678"))

func centerpiece(parent: Node3D) -> void:
	var platter := _forms.pivot(parent, Vector3.ZERO)
	_lathe(platter, [Vector2(0, 0.004), Vector2(0.17, 0.004), Vector2(0.265, 0.021),
		Vector2(0.285, 0.034), Vector2(0.273, 0.041), Vector2(0.22, 0.024), Vector2(0, 0.024)],
		_forms.material(Color("d4bb80"), 0.43), 12, 0.015)
	_ring(platter, 0.272, 0.037, Color("82944e"), 0.005)
	_lathe(platter, [Vector2(0, 0.026), Vector2(0.19, 0.026), Vector2(0.225, 0.049),
		Vector2(0.229, 0.085), Vector2(0.20, 0.095), Vector2(0, 0.086)],
		_forms.material(Color("c77a32"), 0.63), 18, 0.045)
	var jam := _lathe(platter, [Vector2(0.20, 0.092), Vector2(0, 0.092)], _juice)
	jam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in 7:
		var a := TAU * float(i) / 7.0
		berry(platter, Vector3(0.135 * cos(a), 0.092, 0.135 * sin(a)), 0.83)
	berry(platter, Vector3(0, 0.092, 0), 1.0)
	for i in 3:
		var a := TAU * float(i) / 3.0
		flower(platter, Vector3(0.23 * cos(a), 0.055, 0.23 * sin(a)), 0.026)
