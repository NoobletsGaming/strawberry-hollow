extends Node3D
## A hand-thrown Wellspring vessel. The caller moves the whole node. Its water
## stays level in the caller's signed local X rotation, and never drives state.

const SURFACE := preload("res://features/hollow/glen/rain/well_bowl.gdshader")
const PROFILE := [Vector2(0.0001, 0.011), Vector2(0.052, 0.010), Vector2(0.066, 0.007),
	Vector2(0.071, 0.002), Vector2(0.075, 0.000), Vector2(0.079, 0.003),
	Vector2(0.079, 0.011), Vector2(0.075, 0.018), Vector2(0.082, 0.025),
	Vector2(0.100, 0.037), Vector2(0.121, 0.054), Vector2(0.143, 0.077),
	Vector2(0.159, 0.103), Vector2(0.171, 0.133), Vector2(0.178, 0.161),
	Vector2(0.181, 0.185), Vector2(0.184, 0.197), Vector2(0.188, 0.202),
	Vector2(0.189, 0.207), Vector2(0.186, 0.212), Vector2(0.180, 0.214),
	Vector2(0.174, 0.212), Vector2(0.170, 0.207), Vector2(0.169, 0.197),
	Vector2(0.165, 0.177), Vector2(0.157, 0.149), Vector2(0.145, 0.119),
	Vector2(0.127, 0.092), Vector2(0.106, 0.072), Vector2(0.080, 0.054),
	Vector2(0.050, 0.046), Vector2(0.0001, 0.044)]
const HANDLE := [Vector3(0, 0.060, 0.116), Vector3(0, 0.055, 0.164),
	Vector3(0, 0.075, 0.213), Vector3(0, 0.115, 0.246), Vector3(0, 0.163, 0.253),
	Vector3(0, 0.193, 0.234), Vector3(0, 0.204, 0.203), Vector3(0, 0.193, 0.177),
	Vector3(0, 0.173, 0.164)]
const CLAY := Color("85523f")
const GLAZE := Color("427d70")
const LIGHT := Color("9bb39b")
const DEEP := Color("345c53")
const GOLD := Color("bc975b")

## Indexed surfaces with explicit smooth normals. UV2.x carries the profile
## coordinate, or a negative value for the handle and the inlaid details.
class ClayMesh:
	var tool := SurfaceTool.new()
	var count := 0
	func _init() -> void:
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	func point(p: Vector3, n: Vector3, uv: Vector2, detail: float, colour: Color) -> int:
		tool.set_normal(n.normalized())
		tool.set_uv(uv)
		tool.set_uv2(Vector2(detail, 0))
		tool.set_color(colour.srgb_to_linear())
		tool.add_vertex(p)
		count += 1
		return count - 1
	func quad(a: int, b: int, c: int, d: int) -> void:
		tool.add_index(a)
		tool.add_index(b)
		tool.add_index(c)
		tool.add_index(a)
		tool.add_index(c)
		tool.add_index(d)
	func tri(a: int, b: int, c: int) -> void:
		tool.add_index(a)
		tool.add_index(b)
		tool.add_index(c)
	func finish() -> ArrayMesh:
		return tool.commit()

static var _bowl_mesh: ArrayMesh
static var _water_mesh: ArrayMesh
var _bowl: MeshInstance3D
var _water: MeshInstance3D
var _clay_mat: ShaderMaterial
var _water_mat: ShaderMaterial
var _fill := 0.0
var _tilt := 0.0
var _season := 0
var _phase := 0.0

## Safe to call more than once, including after present().
func setup() -> void:
	if _bowl != null:
		return
	if _bowl_mesh == null:
		_bowl_mesh = _make_bowl()
	if _water_mesh == null:
		_water_mesh = _make_water()
	_clay_mat = ShaderMaterial.new()
	_clay_mat.shader = SURFACE
	_water_mat = ShaderMaterial.new()
	_water_mat.shader = SURFACE
	_water_mat.set_shader_parameter(&"water_mode", true)
	_bowl = MeshInstance3D.new()
	_bowl.name = "EtchedGlazedClay"
	_bowl.mesh = _bowl_mesh
	_bowl.material_override = _clay_mat
	add_child(_bowl)
	_water = MeshInstance3D.new()
	_water.name = "LevelWater"
	_water.mesh = _water_mesh
	_water.material_override = _water_mat
	_water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The vertex shader counter-rotates the plane before clipping it to the bowl.
	_water.custom_aabb = AABB(Vector3(-0.25, -0.50, -0.25), Vector3(0.50, 1.0, 0.50))
	add_child(_water)
	_apply()

## Tilt is the signed local X angle in radians. Negative tilts the -Z spout
## down. Fill is a normalized level between the lowest interior and spill lip.
func present(fill: float, tilt: float, season: int) -> void:
	_fill = clampf(fill, 0.0, 1.0) if is_finite(fill) else 0.0
	_tilt = clampf(tilt, -1.42, 1.42) if is_finite(tilt) else 0.0
	_season = clampi(season, 0, 3)
	if _bowl != null:
		_apply()

func advance(delta: float, hour: float) -> void:
	if not is_finite(delta) or delta < 0.0:
		return
	var day := fposmod(hour, 24.0) if is_finite(hour) else 12.0
	_phase = fposmod(_phase + minf(delta, 0.5) * (0.71 + 0.04 * cos(TAU * day / 24.0)), TAU)
	if _water_mat != null:
		_water_mat.set_shader_parameter(&"phase", _phase)

func _apply() -> void:
	_clay_mat.set_shader_parameter(&"season", _season)
	_water_mat.set_shader_parameter(&"season", _season)
	_water_mat.set_shader_parameter(&"tilt", _tilt)
	var limits := _water_limits(_tilt)
	var level := lerpf(limits.x, limits.y, _fill)
	_water_mat.set_shader_parameter(&"water_level", level)
	_water.visible = _fill > 0.001 and limits.y > limits.x + 0.0005

## Right-hand frame on the outer arch of the +Z thumb loop.
func grip_pose() -> Transform3D:
	var p: Vector3 = HANDLE[4]
	var after: Vector3 = HANDLE[5]
	var before: Vector3 = HANDLE[3]
	var y := (after - before).normalized()
	var z := Vector3.BACK.slide(y).normalized()
	var x := y.cross(z).normalized()
	return Transform3D(Basis(x, y, z), p + z * 0.003)

## Exit at the lowest, outer edge of the pinched -Z spout.
func spout() -> Vector3:
	return _body_point(18.0, PI)

func bounds() -> AABB:
	return AABB(Vector3(-0.195, -0.004, -0.240), Vector3(0.39, 0.234, 0.525))

static func _profile(s: float) -> Vector2:
	var q := clampf(s, 0.0, float(PROFILE.size() - 1))
	var i := mini(PROFILE.size() - 2, floori(q))
	var a: Vector2 = PROFILE[i]
	return a.cubic_interpolate(PROFILE[i + 1], PROFILE[maxi(0, i - 1)],
		PROFILE[mini(PROFILE.size() - 1, i + 2)], q - float(i))

static func _body_point(s: float, a: float) -> Vector3:
	var p := _profile(s)
	var spout_weight := pow(maxf(0.0, -cos(a)), 24.0)
	var radius := maxf(0.0001, p.x) * (1.0 + (1.0 - spout_weight) *
		(0.006 * sin(3.0 * a + 0.4) + 0.003 * sin(7.0 * a - 0.7)))
	radius += 0.043 * spout_weight * smoothstep(0.12, 0.205, p.y)
	var y := maxf(0.0, p.y) - 0.012 * spout_weight * smoothstep(0.16, 0.212, p.y)
	return Vector3(sin(a) * radius, y, cos(a) * radius)

static func _body_normal(s: float, a: float) -> Vector3:
	var da := _body_point(s, a + 0.001) - _body_point(s, a - 0.001)
	var ds := _body_point(minf(float(PROFILE.size() - 1), s + 0.001), a) - \
		_body_point(maxf(0.0, s - 0.001), a)
	return da.cross(ds).normalized()

static func _clay_colour(s: float, a: float) -> Color:
	var y := _profile(s).y
	var c := CLAY.lerp(Color("b47a56"), 0.19 + 0.12 * sin(5.0 * a + s * 0.31))
	if s >= 7.0:
		c = DEEP.lerp(GLAZE, 0.67 + 0.16 * sin(3.0 * a + y * 13.0))
	if s >= 16.0 and s <= 23.0:
		c = c.lerp(LIGHT, 0.30 + 0.23 * sin(PI * clampf((s - 16.0) / 7.0, 0.0, 1.0)))
	if s > 23.0:
		c = DEEP.lerp(GLAZE, 0.25 + 0.33 * clampf(y / 0.20, 0.0, 1.0))
	return c

static func _level(p: Vector3, tilt: float) -> float:
	return cos(tilt) * p.y - sin(tilt) * p.z

## The first spill point is on the lower lip. The lower limit follows the inner
## wall, so a steeply tipped empty bowl cannot leave a floating water disc.
static func _water_limits(tilt: float) -> Vector2:
	var a := PI if tilt < 0.0 else 0.0
	var low := INF
	for i in 23:
		low = minf(low, _level(_body_point(20.0 + float(i) * 0.5, a), tilt))
	var high := minf(_level(_body_point(20.0, 0.0), tilt), _level(_body_point(20.0, PI), tilt))
	return Vector2(low, high)

static func _handle_point(t: float) -> Vector3:
	var q := clampf(t, 0.0, 1.0) * float(HANDLE.size() - 1)
	var i := mini(HANDLE.size() - 2, floori(q))
	var p: Vector3 = HANDLE[i]
	return p.cubic_interpolate(HANDLE[i + 1], HANDLE[maxi(0, i - 1)],
		HANDLE[mini(HANDLE.size() - 1, i + 2)], q - float(i))

static func _handle_radii(t: float) -> Vector2:
	var thick := 0.90 + 0.10 * sin(PI * t) + 0.26 * (1.0 - smoothstep(0.0, 0.15, minf(t, 1.0 - t)))
	return Vector2(0.022, 0.016) * thick

## A curved oval tube. X is the broad thumb surface, while the second axis
## follows the inside of the loop. The same helper makes its inlaid lines.
static func _tube(out: ClayMesh, path: Array[Vector3], widths: Array[Vector2], colour: Color, detail: float, sides: int) -> void:
	var previous := -1
	var across := Vector3.RIGHT
	for i in path.size():
		var tangent := (path[mini(path.size() - 1, i + 1)] - path[maxi(0, i - 1)]).normalized()
		across = across.slide(tangent).normalized()
		if across.length_squared() < 0.1:
			across = Vector3.UP.slide(tangent).normalized()
		var other := tangent.cross(across).normalized()
		var start := -1
		for j in sides:
			var a := TAU * float(j) / float(sides)
			var p := path[i] + across * cos(a) * widths[i].x + other * sin(a) * widths[i].y
			var n := (across * cos(a) / widths[i].x + other * sin(a) / widths[i].y).normalized()
			var id := out.point(p, n, Vector2(float(i) / float(path.size() - 1), float(j) / float(sides)), detail, colour)
			if j == 0:
				start = id
		if previous >= 0:
			for j in sides:
				var k := (j + 1) % sides
				out.quad(previous + j, start + j, start + k, previous + k)
		previous = start

static func _band(out: ClayMesh, s: float, width: float) -> void:
	var previous := -1
	for row in 3:
		var q := s + (float(row) - 1.0) * width
		var start := -1
		for j in 73:
			var a := TAU * float(j) / 72.0
			var n := _body_normal(q, a)
			var p := _body_point(q, a) + n * (0.00035 + 0.00025 * sin(PI * float(row) / 2.0))
			var id := out.point(p, n, Vector2(float(j) / 72.0, float(row) / 2.0), -2.0, GOLD)
			if j == 0:
				start = id
		if previous >= 0:
			for j in 72:
				out.quad(previous + j, start + j, start + j + 1, previous + j + 1)
		previous = start

static func _bead(out: ClayMesh, s: float, a: float, size: float) -> void:
	var normal := _body_normal(s, a)
	var centre := _body_point(s, a) + normal * size * 0.15
	var up := Vector3.UP.slide(normal).normalized()
	var side := up.cross(normal).normalized()
	var previous := -1
	for row in 7:
		var t := PI * float(row) / 6.0
		var start := -1
		for j in 10:
			var angle := TAU * float(j) / 10.0
			var n := normal * cos(t) + (side * cos(angle) + up * sin(angle)) * sin(t)
			var p := centre + normal * (size * 0.68 * cos(t)) + side * (size * cos(angle) * sin(t)) \
				+ up * (size * 1.35 * sin(angle) * sin(t))
			var id := out.point(p, n, Vector2(float(j) / 10.0, float(row) / 6.0), -3.0, Color("a7c6ac"))
			if j == 0:
				start = id
		if previous >= 0:
			for j in 10:
				var k := (j + 1) % 10
				out.quad(previous + j, previous + k, start + k, start + j)
		previous = start

static func _make_bowl() -> ArrayMesh:
	var out := ClayMesh.new()
	var previous := -1
	const SIDES := 72
	const SUB := 3
	var rows := (PROFILE.size() - 1) * SUB
	for row in rows + 1:
		var s := float(row) / float(SUB)
		var y := _profile(s).y
		var start := -1
		for j in SIDES + 1:
			var u := float(j) / float(SIDES)
			var a := TAU * u
			var id := out.point(_body_point(s, a), _body_normal(s, a), Vector2(u, y), s, _clay_colour(s, a))
			if j == 0:
				start = id
		if previous >= 0:
			for j in SIDES:
				out.quad(previous + j, start + j, start + j + 1, previous + j + 1)
		previous = start
	var path: Array[Vector3] = []
	var widths: Array[Vector2] = []
	for i in 41:
		var t := float(i) / 40.0
		path.append(_handle_point(t))
		widths.append(_handle_radii(t))
	_tube(out, path, widths, GLAZE.lerp(LIGHT, 0.18), -1.0, 12)
	# Fine hand-painted lines follow both shoulders of the thumb loop.
	for side: float in [-1.0, 1.0]:
		var line: Array[Vector3] = []
		var thin: Array[Vector2] = []
		for i in 29:
			var t := lerpf(0.13, 0.88, float(i) / 28.0)
			line.append(_handle_point(t) + Vector3.RIGHT * side * _handle_radii(t).x)
			thin.append(Vector2.ONE * 0.0008)
		_tube(out, line, thin, GOLD, -2.0, 6)
	_band(out, 9.8, 0.045)
	_band(out, 15.5, 0.055)
	for mark: Vector3 in [Vector3(15.0, 0.72, 0.0035), Vector3(14.4, 0.82, 0.0020),
			Vector3(15.5, 2.12, 0.0030), Vector3(14.7, 4.82, 0.0025)]:
		_bead(out, mark.x, mark.y, mark.z)
	return out.finish()

static func _make_water() -> ArrayMesh:
	var out := ClayMesh.new()
	var mid := out.point(Vector3.ZERO, Vector3.UP, Vector2.ZERO, -4.0, Color.WHITE)
	var ring := -1
	for j in 73:
		var a := TAU * float(j) / 72.0
		var p := Vector3(sin(a) * 0.238, 0, cos(a) * 0.238)
		var id := out.point(p, Vector3.UP, Vector2(p.x, p.z), -4.0, Color.WHITE)
		if j == 0:
			ring = id
		if j > 0:
			out.tri(mid, ring + j, ring + j - 1)
	return out.finish()
