extends Node3D
## Two thin, curved flight surfaces. Local -Z is forward, +Y is up.
## The coloured membrane, branching veins and faint swept fan share a draw
## per wing. No light, particles or time source is created here.

const MEMBRANE := preload("res://features/hollow/immersion/orchard/wing_membrane.gdshader")
const HINGE := Vector3(0.030, 0.033, 0.003)
const LENGTH := 0.2005

class Surface:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var tags := PackedVector2Array()
	var indices := PackedInt32Array()

	func vertex(p: Vector3, n: Vector3, c: Color, tag: Vector2) -> void:
		points.append(p)
		normals.append(n.normalized())
		colours.append(c)
		tags.append(tag)

	# Godot's front faces wind clockwise. Mirroring a wing reverses its order.
	func grid(first: int, rows: int, cols: int, mirrored: bool) -> void:
		for i in rows:
			for j in cols:
				var a := first + i * (cols + 1) + j
				var b := a + cols + 1
				if mirrored:
					indices.append_array(PackedInt32Array([a, a + 1, b, a + 1, b + 1, b]))
				else:
					indices.append_array(PackedInt32Array([a, b, a + 1, a + 1, b, b + 1]))

	func mesh() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colours
		arrays[Mesh.ARRAY_TEX_UV2] = tags
		arrays[Mesh.ARRAY_INDEX] = indices
		var result := ArrayMesh.new()
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return result

static var _meshes: Array[ArrayMesh] = []
static var _material: ShaderMaterial
var _wings: Array[MeshInstance3D] = []
var _last_sweep := -10.0
var _last_stroke := -10.0
var _last_flight := -1.0

static func width_at(t: float) -> float:
	# Broad towards the middle, with a narrow root and a rounded tip.
	var wave := maxf(0.0, sin(PI * pow(clampf(t, 0.0, 1.0), 0.82)))
	return 0.00015 + 0.039 * pow(wave, 0.68)

static func wing_point(t: float, u: float, side: float) -> Vector3:
	var s := sin(PI * t)
	return Vector3(side * LENGTH * t,
		0.0065 * s + 0.004 * (1.0 - u * u) * s + 0.003 * u * s - 0.004 * t * t,
		-0.010 * s + 0.009 * t * t + u * width_at(t))

static func normal_at(t: float, u: float, side: float) -> Vector3:
	var along := wing_point(minf(1.0, t + 0.001), u, side) - wing_point(maxf(0.0, t - 0.001), u, side)
	var across := wing_point(t, minf(1.0, u + 0.001), side) - wing_point(t, maxf(-1.0, u - 0.001), side)
	return (across.cross(along) * side).normalized()

static func _membrane(f: Surface, side: float) -> void:
	const ROWS := 20
	const COLS := 8
	var root := Color("ac7738")
	var pearl := Color("d1d2ae")
	var tip := Color("b6cebc")
	var first := f.points.size()
	for i in ROWS + 1:
		var t := float(i) / ROWS
		for j in COLS + 1:
			var u := lerpf(-1.0, 1.0, float(j) / COLS)
			var edge := 1.0 - smoothstep(0.72, 1.0, absf(u))
			var c := root.lerp(pearl, smoothstep(0.0, 0.31, t)).lerp(tip, 0.44 * t)
			c.a = (0.035 + 0.35 * edge) * (0.68 + 0.32 * sin(PI * t))
			f.vertex(wing_point(t, u, side), normal_at(t, u, side), c, Vector2.ZERO)
	f.grid(first, ROWS, COLS, side < 0.0)

static func _rib(f: Surface, side: float, t0: float, t1: float, u0: float, u1: float,
		bow: float, width: float, segments: int) -> void:
	var first := f.points.size()
	var amber := Color("88522a")
	var cream := Color("ffdd88")
	for i in segments + 1:
		var q := float(i) / segments
		var t := lerpf(t0, t1, q)
		var u := lerpf(u0, u1, q) + bow * sin(PI * q)
		# Width is measured in metres, not in fractions of the chord.
		var du := width * (0.39 + 0.99 * sin(PI * q)) / maxf(width_at(t), 0.001)
		for edge: float in [-1.0, 1.0]:
			var v := clampf(u + edge * du, -1.0, 1.0)
			var n := normal_at(t, v, side)
			var c := amber.lerp(cream, smoothstep(0.10, 0.95, t))
			c.a = 0.74 * (0.70 + 0.30 * sin(PI * q))
			f.vertex(wing_point(t, v, side) + n * 0.00042, n, c, Vector2(0.0, 1.0))
	f.grid(first, segments, 1, side < 0.0)

static func _fan_point(t: float, s: float, side: float) -> Vector3:
	var p := wing_point(t, -0.20, side)
	var rot := Basis(Vector3.BACK, side * s * 0.23)
	p = rot * p
	p.z += s * 0.010 * sin(PI * t)
	return p

static func _fan(f: Surface, side: float) -> void:
	const ROWS := 8
	const COLS := 6
	var first := f.points.size()
	for i in ROWS + 1:
		var t := float(i) / ROWS
		for j in COLS + 1:
			var s := lerpf(-1.0, 1.0, float(j) / COLS)
			var along := _fan_point(minf(1.0, t + 0.001), s, side) - _fan_point(maxf(0.0, t - 0.001), s, side)
			var across := _fan_point(t, minf(1.0, s + 0.001), side) - _fan_point(t, maxf(-1.0, s - 0.001), side)
			var n := across.cross(along) * side
			n = n.normalized() if n.length_squared() > 0.000000000000000001 else Vector3.UP
			var c := Color("c4d3b6")
			c.a = 0.070 * maxf(0.0, sin(PI * t)) * maxf(0.0, cos(PI * s * 0.5))
			f.vertex(_fan_point(t, s, side), n, c, Vector2(1.0, 0.0))
	f.grid(first, ROWS, COLS, side < 0.0)

static func _make(side: float) -> ArrayMesh:
	var f := Surface.new()
	_membrane(f, side)
	# Radial vein, a few forks and two short cross veins follow the camber.
	_rib(f, side, 0.025, 0.965, -0.24, -0.34, -0.08, 0.00078, 16)
	_rib(f, side, 0.055, 0.94, -0.93, -0.91, -0.02, 0.00055, 14)
	_rib(f, side, 0.23, 0.87, 0.94, 0.93, 0.02, 0.00048, 14)
	_rib(f, side, 0.18, 0.43, -0.26, -0.91, -0.05, 0.00047, 7)
	_rib(f, side, 0.38, 0.64, -0.29, -0.92, -0.07, 0.00043, 7)
	_rib(f, side, 0.59, 0.86, -0.31, -0.90, -0.05, 0.00037, 7)
	_rib(f, side, 0.16, 0.48, -0.25, 0.81, 0.11, 0.00052, 7)
	_rib(f, side, 0.46, 0.77, -0.30, 0.89, 0.08, 0.00042, 7)
	_rib(f, side, 0.47, 0.53, 0.76, 0.94, 0.0, 0.00032, 4)
	_rib(f, side, 0.72, 0.80, 0.75, 0.94, 0.0, 0.00030, 4)
	_fan(f, side)
	return f.mesh()

## Safe to call more than once. Pairs share meshes and the shader material.
func setup() -> void:
	if not _wings.is_empty():
		return
	if _meshes.is_empty():
		_build_meshes()
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var wing := MeshInstance3D.new()
		wing.mesh = _meshes[i]
		wing.material_override = _material
		wing.position = Vector3(side * HINGE.x, HINGE.y, HINGE.z)
		wing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(wing)
		_wings.append(wing)
	pose(0.0, 0.0, 0.0)

static func _build_meshes() -> void:
	_meshes.append(_make(-1.0))
	_meshes.append(_make(1.0))
	_material = ShaderMaterial.new()
	_material.shader = MEMBRANE

## Phase is in radians. Air and sip are continuous fractions. The wing tips
## remain separate over the abdomen when settled, including while drinking.
func pose(phase: float, air: float, sip: float) -> void:
	if _wings.is_empty():
		return
	var flight := smoothstep(0.0, 1.0, clampf(air, 0.0, 1.0))
	var drink := clampf(sip, 0.0, 1.0)
	var sweep := lerpf(deg_to_rad(55.0 + 5.0 * drink), deg_to_rad(5.0), flight)
	var stroke := flight * (0.06 + 0.31 * sin(phase))
	var move := not is_equal_approx(sweep, _last_sweep) or not is_equal_approx(stroke, _last_stroke)
	var change_flight := not is_equal_approx(flight, _last_flight)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		if move:
			_wings[i].basis = Basis(Vector3.UP, -side * sweep) * Basis(Vector3.BACK, side * stroke)
		if change_flight:
			_wings[i].set_instance_shader_parameter(&"flight", flight)
	_last_sweep = sweep
	_last_stroke = stroke
	_last_flight = flight
