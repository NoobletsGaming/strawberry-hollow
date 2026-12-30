extends Node3D
## A folded, four-winged visitor. Its dorsal surfaces face +Z when invited to
## paint. All markings follow the hinges, including the interaction points.

const SHAPES := preload("res://features/hollow/glen/visitors/shapes.gd")
const WING := preload("res://features/hollow/glen/visitors/wing.gdshader")
const VELVET := preload("res://features/hollow/glen/visitors/velvet.gdshader")
const INKS := ["ffe5a0", "ed5b60", "f29baa", "b08ae1", "62bee3", "91c85b", "ef8b36", "fff0d1"]
const MARKS := [Vector2(0.48, 0.22), Vector2(0.51, 0.50), Vector2(0.53, 0.78),
	Vector2(0.73, 0.21), Vector2(0.74, 0.50), Vector2(0.76, 0.79)]

var _shapes := SHAPES.new()
var _hinges: Array[Node3D] = []
var _sides: Array[float] = []
var _dots: Array[MeshInstance3D] = []
var _eyes: Array[Node3D] = []
var _feelers: Array[Node3D] = []
var _last_inks: Array[int] = []
var _clock := 0.0
var _moon := false
var _wing_material: ShaderMaterial
var _velvet: Dictionary = {}

func _velvet_oval(parent: Node3D, at: Vector3, radii: Vector3, tint: Color) -> void:
	var key := str(tint)
	if not _velvet.has(key):
		var finish := ShaderMaterial.new()
		finish.shader = VELVET
		finish.set_shader_parameter(&"dye", tint)
		_velvet[key] = finish
	var oval := _shapes.oval(parent, at, radii, tint)
	oval.material_override = _velvet[key]

func build(moon := false) -> void:
	_moon = moon
	_wing_material = ShaderMaterial.new()
	_wing_material.shader = WING
	_wing_material.set_shader_parameter(&"light_panel", Color("a2e5db") if moon else Color("ffbc35"))
	_wing_material.set_shader_parameter(&"deep_panel", Color("637ab5") if moon else Color("ce4912"))
	_wing_material.set_shader_parameter(&"binding", Color("556888") if moon else Color("69301b"))
	for side: float in [-1.0, 1.0]:
		var hinge := _shapes.pivot(self, Vector3(side * 0.035, 0.035, -0.038))
		_hinges.append(hinge)
		_sides.append(side)
		var wing := _shapes.pivot(hinge, Vector3.ZERO)
		wing.scale.x = side
		for part in 2:
			_make_wing(wing, part)
		if not moon:
			for mark: Vector2 in MARKS:
				var p := _surface_point(0, mark.x, mark.y) + Vector3(0, 0, 0.008)
				_shape_mark(wing, p)
	_build_body()

func _surface_point(part: int, u: float, v: float) -> Vector3:
	var angle := lerpf(0.025, 0.89, v) if part == 0 else lerpf(-0.81, -0.035, v)
	var reach := lerpf(0.88, 1.06, v) + 0.035 * sin(PI * v) if part == 0 else lerpf(0.80, 0.89, v)
	# Round the corners where the outer scallop meets the leading edges.
	reach *= 0.88 + 0.12 * smoothstep(0.0, 0.48, sin(PI * v))
	reach += 0.012 * (0.5 - 0.5 * cos(v * TAU * 5.0))
	var x := reach * u * cos(angle)
	var y := reach * u * sin(angle) + 0.054 * sin(PI * u) * v
	var z := 0.076 * sin(PI * u) * (1.0 - pow(2.0 * v - 1.0, 2.0)) + 0.022 * u * u
	return Vector3(x, y, z)

func _make_wing(parent: Node3D, part: int) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(_wing_material)
	surface.set_smooth_group(0)
	const ROWS := 18
	const COLS := 24
	for i in ROWS + 1:
		var u := lerpf(0.006, 1.0, float(i) / ROWS)
		for j in COLS + 1:
			var v := float(j) / COLS
			surface.set_uv(Vector2(u, v))
			surface.add_vertex(_surface_point(part, u, v))
			if i > 0 and j > 0:
				var d := i * (COLS + 1) + j
				var a := d - (COLS + 1) - 1
				var b := d - (COLS + 1)
				var c := d - 1
				for index: int in [a, b, c, b, d, c]:
					surface.add_index(index)
	surface.generate_normals()
	var mesh := MeshInstance3D.new()
	mesh.mesh = surface.commit()
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mesh)
	# Silk veins branch from the shoulder, with small binding stitches at the rim.
	var veins: Array = []
	for tip: float in [0.13, 0.37, 0.63, 0.87]:
		var path: Array[Vector3] = []
		for k in 13:
			var t := float(k) / 12.0
			var u := lerpf(0.05, 0.86, t)
			var v := lerpf(0.5, tip, smoothstep(0.0, 1.0, t))
			path.append(_surface_point(part, u, v) + Vector3(0, 0, 0.007))
		veins.append(path)
		var fork: Array[Vector3] = []
		for k in 7:
			var t := float(k) / 6.0
			var u := lerpf(0.50, 0.76, t)
			var v := lerpf(lerpf(0.5, tip, 0.48), clampf(tip + 0.09, 0.02, 0.98), t)
			fork.append(_surface_point(part, u, v) + Vector3(0, 0, 0.008))
		veins.append(fork)
	_shapes_threads(parent, veins, 0.006, Color("ffe4a2") if _moon else Color("f7bd52"))
	var stitches: Array = []
	for k in 14:
		var v := (float(k) + 0.5) / 14.0
		stitches.append([
			_surface_point(part, 0.866, clampf(v - 0.009, 0, 1)) + Vector3(0, 0, 0.008),
			_surface_point(part, 0.893, clampf(v + 0.009, 0, 1)) + Vector3(0, 0, 0.008)])
	_shapes_threads(parent, stitches, 0.0035, Color("e3d0ac") if _moon else Color("d69349"))
	var beads: Array[Vector3] = []
	for k in 9:
		var v := (float(k) + 0.5) / 9.0
		beads.append(_surface_point(part, 0.935, v) + Vector3(0, 0, 0.008))
	_shapes.beads(parent, beads, Vector3(0.017, 0.020, 0.008), Color("ffe5ad"))

func _shapes_threads(parent: Node3D, paths: Array, width: float, tint: Color) -> void:
	_shapes.threads(parent, paths, width, tint)

func _shape_mark(parent: Node3D, p: Vector3) -> void:
	_shapes.oval(parent, p, Vector3(0.049, 0.046, 0.012), Color("985024"), 0.7)
	var dot := _shapes.oval(parent, p + Vector3(0, 0, 0.007), Vector3(0.039, 0.036, 0.011), Color(INKS[0]), 0.55)
	_dots.append(dot)
	_last_inks.append(0)

func _build_body() -> void:
	var brown := Color("995029") if not _moon else Color("688589")
	var gold := Color("d1843b") if not _moon else Color("a4c2bc")
	_shapeless_body(brown, gold)

func _shapeless_body(brown: Color, gold: Color) -> void:
	_velvet_oval(self, Vector3(0, 0.025, 0.016), Vector3(0.085, 0.15, 0.083), brown)
	# The soft collar overlaps the thorax and follows the head's roundness.
	for i in 7:
		var a := TAU * float(i) / 7.0
		_velvet_oval(self, Vector3(0.060 * cos(a), 0.115 + 0.009 * sin(a), 0.020 + 0.049 * sin(a)),
			Vector3(0.031, 0.034, 0.032), brown.lerp(gold, 0.48))
	for k in 4:
		var y := -0.09 - 0.057 * k
		var r := 0.066 - 0.009 * k
		_velvet_oval(self, Vector3(0, y, 0.004), Vector3(r, 0.055, r * 0.88), brown.lerp(gold, 0.18 * k))
	var head := _shapes.pivot(self, Vector3(0, 0.192, 0.055))
	_velvet_oval(head, Vector3.ZERO, Vector3(0.092, 0.086, 0.081), gold)
	for side: float in [-1.0, 1.0]:
		var eye := _shapes.pivot(head, Vector3(side * 0.047, 0.008, 0.064))
		_shapes.oval(eye, Vector3.ZERO, Vector3(0.032, 0.040, 0.027), Color("33221d"), 0.18)
		_shapes.oval(eye, Vector3(-0.008, 0.013, 0.024), Vector3.ONE * 0.009, Color("fff2d1"), 0.3)
		_eyes.append(eye)
		var feeler := _shapes.pivot(head, Vector3(side * 0.035, 0.064, 0.0))
		var tip := Vector3(side * 0.125, 0.19, 0.012)
		_shapes.tube(feeler, _shapes.bezier(Vector3.ZERO, Vector3(side * 0.03, 0.10, 0.015),
			Vector3(side * 0.08, 0.17, 0.01), tip), 0.010, brown)
		_shapes.oval(feeler, tip, Vector3(0.024, 0.033, 0.023), gold, 0.45)
		_feelers.append(feeler)
		if _moon:
			# Soft, feathered antennae distinguish the dusk visitor in silhouette.
			var barbs: Array = []
			for j in 5:
				var t := 0.22 + 0.13 * j
				var a := Vector3(side * 0.125 * t, 0.19 * t, 0.012 * t)
				barbs.append([a, a + Vector3(side * 0.031, 0.024, 0)])
			_shapes.threads(feeler, barbs, 0.0045, gold)
	var legs: Array = []
	for side: float in [-1.0, 1.0]:
		for i in 3:
			var y := 0.07 - 0.074 * i
			legs.append(_shapes.bezier(Vector3(side * 0.046, y, 0.025),
				Vector3(side * 0.13, y - 0.02, 0.10), Vector3(side * 0.14, y - 0.07, 0.10),
				Vector3(side * 0.115, y - 0.09, 0.072), 6))
	_shapes_threads(self, legs, 0.008, brown)

func pose(dt: float, flying: float, focused: bool, reaction: float, paint: Array, recognition := 0.0) -> void:
	_clock += maxf(0.0, dt)
	var beat := sin(_clock * (7.5 if _moon else 10.8))
	for i in _hinges.size():
		var side := _sides[i]
		var fold := 0.045 + (0.018 * sin(_clock * 2.3) if focused else 0.08 + flying * 0.70 * (0.5 + 0.5 * beat))
		if _moon and not focused:
			fold += 0.43 * (1.0 - flying)
		var wave := recognition * 0.035 * pow(maxf(0.0, sin(_clock * 1.15)), 8.0) if not focused else 0.0
		_hinges[i].rotation.y = side * (fold + wave)
	for i in _feelers.size():
		_feelers[i].rotation.z = (1.0 if i else -1.0) * (0.045 * sin(_clock * 2.8) + 0.19 * reaction)
	var blink := 1.0 - 0.92 * (1.0 - smoothstep(0.015, 0.095, absf(fposmod(_clock, 4.1) - 2.1)))
	for eye in _eyes:
		eye.scale.y = blink
	if not _moon:
		for i in _dots.size():
			var ink := clampi(int(paint[i]) if i < paint.size() else 0, 0, INKS.size() - 1)
			if _last_inks[i] != ink:
				_last_inks[i] = ink
				_dots[i].material_override = _shapes.material(Color(INKS[ink]), 0.55)

func paint_sites() -> Array[Vector3]:
	var sites: Array[Vector3] = []
	for dot in _dots:
		sites.append(dot.to_global(Vector3(0, 0, 1.0)))
	return sites
