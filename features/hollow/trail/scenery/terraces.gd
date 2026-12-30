extends Node3D
## The traversal owner supplies collision. Keep the landing edges at the
## measured marks and grow the bevels, turf and cut banks outside them.

const SKIN := preload("res://features/hollow/trail/scenery/bank.gdshader")
const WALK := preload("res://features/hollow/trail/scenery/moss_walk.gd")
var _walk: WALK
var _soil := ShaderMaterial.new()
var _surface := SurfaceTool.new()

func setup(earth: ShaderMaterial) -> void:
	_extend_loam(earth)
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	# The ascent, with a level run-out into the branch.
	_shelf(-2.15, 2.15, 4.0, 7.0, 1.10)
	_shelf(-1.8, 1.8, 7.0, 9.95, 2.20)
	_shelf(1.8, 4.2, 7.25, 9.0, 2.20)
	_shelf(2.2, 4.2, 9.0, 14.0, 2.20, 0.02)
	# The second return path tails off in the shallows.
	_shelf(-1.8, 1.8, 15.55, 19.0, 2.20)
	_shelf(1.8, 4.2, 15.60, 17.0, 2.20)
	_shelf(2.2, 4.2, 17.0, 23.0, 2.20, 0.02)
	_shelf(-2.35, 2.35, 26.75, 30.5, 2.20)
	_shelf(-4.8, 4.8, 30.50, 36.0, 2.20)
	_shelf(4.8, 10.0, 31.15, 34.35, 2.20)
	_shelf(10.0, 18.0, 29.0, 36.0, 2.20)
	_shelf(18.0, 24.0, 29.7, 32.3, 2.20)
	_shelf(24.0, 31.5, 29.7, 45.5, 2.20)
	# A continuation under the oak, with its front edge behind the gathering.
	_shelf(-7.0, 7.0, 36.0, 45.0, 2.20)
	for side: float in [-1.0, 1.0]:
		_shore(side)
	_soil.shader = SKIN
	_soil.set_shader_parameter("home_path", true)
	_surface.set_material(_soil)
	_surface.generate_normals()
	var bank := MeshInstance3D.new()
	bank.name = "MossAndRoots"
	bank.mesh = _surface.commit()
	add_child(bank)
	_surface.clear()
	_walk = WALK.new()
	_walk.name = "WalkingMoss"
	add_child(_walk)
	_walk.plant()

func set_breeze(amount:float)->void:
	if _walk:_walk.set_breeze(amount)

func follow(feet: Vector3) -> void:
	_soil.set_shader_parameter("foot", feet)
	if _walk:
		_walk.follow(feet)

func _extend_loam(earth: ShaderMaterial) -> void:
	# Before the north skirt starts to fold away, continue the same surface
	# underneath. Keep VERTEX in study metres for First Clover's moss grain.
	var skin := MeshInstance3D.new()
	skin.name = "UnderTheCrossing"
	add_child(skin)
	skin.position = Vector3(-44, 0, 11)
	skin.scale = Vector3.ONE * 20.0
	var plane := PlaneMesh.new()
	plane.center_offset = Vector3(2.20, 0.0008, -2.065)
	plane.size = Vector2(1.5, 1.47)
	skin.mesh = plane
	skin.material_override = earth
	skin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _shelf(left: float, right: float, near_d: float, far_d: float, low: float, high := -1.0) -> void:
	var bottom := low if high < 0.0 else high
	var center := Vector3((left + right) * 0.5, (low + bottom) * 0.5, -(near_d + far_d) * 0.5)
	var corners := [
		Vector3(left, low, -near_d), Vector3(left, bottom, -far_d),
		Vector3(right, bottom, -far_d), Vector3(right, low, -near_d),
	]
	var ramp := 1.0 if high >= 0.0 else 0.0
	var rim := PackedVector3Array()
	for i in 4:
		var a: Vector3 = corners[i]
		var b: Vector3 = corners[(i + 1) % 4]
		var steps := ceili(a.distance_to(b) * 4.5)
		for j in steps:
			rim.append(a.lerp(b, float(j) / float(steps)))
	for i in rim.size():
		var a := rim[i]
		var b := rim[(i + 1) % rim.size()]
		_point(center, 0.0, ramp)
		_point(a, 0.0, ramp)
		_point(b, 0.0, ramp)
		var lip := _profile(a, center)
		var next := _profile(b, center)
		for j in lip.size() - 1:
			_point(lip[j], a.y - lip[j].y, ramp)
			_point(lip[j + 1], a.y - lip[j + 1].y, ramp)
			_point(next[j], b.y - next[j].y, ramp)
			_point(next[j], b.y - next[j].y, ramp)
			_point(lip[j + 1], a.y - lip[j + 1].y, ramp)
			_point(next[j + 1], b.y - next[j + 1].y, ramp)

func _profile(top: Vector3, center: Vector3) -> PackedVector3Array:
	var out := Vector3(top.x - center.x, 0.0, top.z - center.z).normalized()
	var w := 0.5 + 0.32 * sin(top.x * 6.1 + top.z * 2.4) + 0.18 * cos(top.z * 11.6 - top.x * 5.0)
	var heel := Vector3(top.x, -0.38, top.z)
	return PackedVector3Array([
		top,
		top + out * (0.036 + w * 0.030) - Vector3.UP * 0.045,
		top + out * (0.055 + w * 0.064) - Vector3.UP * (0.095 + w * 0.14),
		top.lerp(heel, 0.39) + out * (0.061 - w * 0.081),
		top.lerp(heel, 0.71) + out * (0.032 + w * 0.11),
		heel + out * (0.21 + w * 0.13),
	])

func _point(point: Vector3, depth: float, ramp: float) -> void:
	_surface.set_uv(Vector2(depth, ramp))
	_surface.add_vertex(point)

func _shore(side: float) -> void:
	# An irregular sloping bed covers the two lateral edges of the water
	# plane. Nothing crosses the return slope on the east side.
	for i in 35:
		var a := 14.0 + i * 0.55
		var b := a + 0.55
		var first := _shore_row(a, side)
		var second := _shore_row(b, side)
		for j in first.size() - 1:
			for p: Vector3 in [first[j], second[j], first[j + 1], first[j + 1], second[j], second[j + 1]]:
				_point(p, 0.0, 0.0)

func _shore_row(d: float, side: float) -> PackedVector3Array:
	var curl := 0.11 * sin(1.9 * d + side) + 0.085 * sin(4.1 * d - side)
	var swell := smoothstep(14.0, 18.8, d) * (1.0 - smoothstep(27.1, 33.0, d))
	return PackedVector3Array([
		Vector3(side * (4.56 + curl), -0.06, -d),
		Vector3(side * (4.82 + curl * 0.5), 0.03 + swell * 0.63, -d),
		Vector3(side * (5.56 + curl), 0.27 + swell * (0.93 + curl), -d),
		Vector3(side * 7.6, 0.45 + swell * (0.34 - curl), -d),
		Vector3(side * 10.0, -0.46, -d),
	])
