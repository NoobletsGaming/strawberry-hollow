extends Node3D
## A small moss cradle on the hazel's rear shoot. All coordinates
## are relative to the same bank mark as the twig. No clock or save writes.

const BASE := Vector3(0.18, 0.46, 0.60)
const RADII := Vector2(0.43, 0.31)

# A fine, softly filtered nap breaks up the broad moss surfaces at close range.
# The grain fades before it becomes smaller than a pixel.
const SURFACE := """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
varying vec3 moss_point;
instance uniform vec2 nestled = vec2(0.);
float fleck_hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}
float fleck_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(fleck_hash(i),fleck_hash(i+vec2(1,0)),f.x),
		mix(fleck_hash(i+vec2(0,1)),fleck_hash(i+vec2(1,1)),f.x),f.y);
}
void vertex() { moss_point = VERTEX; }
void fragment() {
	vec3 c = mix(COLOR.rgb/12.92, pow((COLOR.rgb+0.055)/1.055,vec3(2.4)),
		step(vec3(0.04045),COLOR.rgb));
	vec2 p = vec2(moss_point.x + moss_point.y*0.41, moss_point.z + moss_point.y*0.78);
	float footprint = max(length(dFdx(p)),length(dFdy(p)));
	float detail = 1.0-smoothstep(0.005,0.015,footprint);
	float mottling = 0.5;
	float broad = 1.0-smoothstep(0.022,0.065,footprint);
	if (broad > 0.001) { mottling = fleck_noise(p*14.0); }
	float nap = 0.5;
	if (detail > 0.001) { nap = fleck_noise(p*61.0); }
	ALBEDO = c * (1.0 + (mottling-0.5)*0.20*broad + (nap-0.5)*0.34*detail);
	// A little occlusion deep in the bowl. The outer lip stays in sun.
	float dist = length((moss_point.xz-vec2(.166,.60))*vec2(1.,.84));
	float shadow = 1.-smoothstep(.02,.10 + .23*nestled.y,dist);
	ALBEDO *= 1.-.59*shadow*nestled.x;
	ROUGHNESS = 0.96;
	SPECULAR = 0.15;
}
"""

class Forms:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var indices := PackedInt32Array()

	func vertex(p: Vector3, n: Vector3, c: Color) -> void:
		vertices.append(p)
		normals.append(n.normalized())
		colours.append(c)

	func grid(first: int, rows: int, sides: int, reverse := false) -> void:
		for row in rows:
			for side in sides:
				var a := first + row * (sides + 1) + side
				var b := a + sides + 1
				if reverse:
					indices.append_array(PackedInt32Array([a, a + 1, b, a + 1, b + 1, b]))
				else:
					indices.append_array(PackedInt32Array([a, b, a + 1, a + 1, b, b + 1]))

	func shell_point(base: Vector3, radii: Vector2, section: Vector2, a: float, height: float) -> Vector3:
		var r := section.x
		var wave := 1.0 + 0.080 * sin(3.0 * a + 0.7) + 0.055 * cos(5.0 * a - 0.8) + 0.025 * sin(9.0 * a)
		var x := radii.x * r * wave * cos(a) + 0.027 * r * r * sin(a + 0.3)
		var z := radii.y * r * wave * sin(a)
		var lip := r * r * (0.019 * cos(a - 0.5) + 0.012 * sin(3.0 * a + 0.6))
		return base + Vector3(x, height * section.y + lip * section.y, z)

	func shell(base: Vector3, radii: Vector2, profile: Array, height: float,
			low: Color, high: Color, lining: Color, full: bool) -> void:
		const SIDES := 40
		var first := vertices.size()
		for row in profile.size():
			var section: Vector2 = profile[row]
			var below: Vector2 = profile[maxi(0, row - 1)]
			var above: Vector2 = profile[mini(profile.size() - 1, row + 1)]
			for j in SIDES + 1:
				var a := TAU * float(j) / SIDES
				var p := shell_point(base, radii, section, a, height)
				var along := shell_point(base, radii, above, a, height) - shell_point(base, radii, below, a, height)
				var around := shell_point(base, radii, section, a + 0.001, height) - shell_point(base, radii, section, a - 0.001, height)
				var fleck := 0.13 * sin(7.0 * a + row * 1.43) + 0.08 * cos(13.0 * a - row * 0.72)
				var light := clampf(0.14 + 0.68 * section.y + 0.12 * sin(5.0 * a + row * 0.43) + fleck, 0.0, 1.0)
				var c := low.lerp(high, light)
				if full:
					var inside := smoothstep(4.0, 7.0, float(row))
					c = c.lerp(lining, 0.66 * inside)
				vertex(p, along.cross(around), c)
		grid(first, profile.size() - 1, SIDES, true)

	func oval(at: Vector3, radius: Vector3, yaw: float, low: Color, high: Color) -> void:
		const SIDES := 8
		const RINGS := 5
		var first := vertices.size()
		var turn := Basis(Vector3.UP, yaw)
		for i in RINGS + 1:
			var v := PI * float(i) / RINGS
			for j in SIDES + 1:
				var a := TAU * float(j) / SIDES
				var d := Vector3(sin(v) * cos(a), cos(v), sin(v) * sin(a))
				var n := turn * Vector3(d.x / radius.x, d.y / radius.y, d.z / radius.z)
				var c := low.lerp(high, smoothstep(-0.72, 0.70, d.y))
				vertex(at + turn * (d * radius), n, c)
		grid(first, RINGS, SIDES)
	# A shallow, irregular cushion grows into the moss below it. Its lobes
	# follow the tangent of the rim and soften the silhouette between patches.
	func cushion(at: Vector3, radius: Vector3, yaw: float, phase: float, low: Color, high: Color) -> void:
		const SIDES := 12
		const RINGS := 5
		var first := vertices.size()
		var turn := Basis(Vector3.UP, yaw)
		for i in RINGS + 1:
			var v := PI * float(i) / RINGS
			for j in SIDES + 1:
				var a := TAU * float(j) / SIDES
				var d := Vector3(sin(v) * cos(a), cos(v), sin(v) * sin(a))
				var lobe := 1.0 + 0.16 * sin(3.0 * a + phase) + 0.09 * cos(5.0 * a - phase)
				var p := Vector3(d.x * lobe, d.y * (1.0 + 0.10 * sin(2.0 * a + phase) * sin(v)), d.z * lobe)
				var n := turn * Vector3(d.x / radius.x, d.y / radius.y, d.z / radius.z)
				var tone := clampf(smoothstep(-0.82, 0.80, d.y) + 0.09 * sin(3.0 * a + phase) * sin(v), 0.0, 1.0)
				vertex(at + turn * (p * radius), n, low.lerp(high, tone))
		grid(first, RINGS, SIDES)

	func tube(points: PackedVector3Array, radii: PackedFloat32Array, low: Color, high: Color, sides := 5) -> void:
		var first := vertices.size()
		for i in points.size():
			var tangent := (points[mini(i + 1, points.size() - 1)] - points[maxi(0, i - 1)]).normalized()
			var ref := Vector3.UP if absf(tangent.y) < 0.88 else Vector3.RIGHT
			var u := tangent.cross(ref).normalized()
			var v := tangent.cross(u).normalized()
			for j in sides + 1:
				var a := TAU * float(j) / sides
				var n := u * cos(a) + v * sin(a)
				var c := low.lerp(high, 0.5 + 0.35 * cos(a))
				vertex(points[i] + n * radii[i], n, c)
		grid(first, points.size() - 1, sides)

	func mesh() -> ArrayMesh:
		var data := []
		data.resize(Mesh.ARRAY_MAX)
		data[Mesh.ARRAY_VERTEX] = vertices
		data[Mesh.ARRAY_NORMAL] = normals
		data[Mesh.ARRAY_COLOR] = colours
		data[Mesh.ARRAY_INDEX] = indices
		var result := ArrayMesh.new()
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
		return result


## Only immutable resources are shared. Each cradle owns its visibility,
## transforms and seasonal state, including the moving strand.
static var _material: ShaderMaterial
static var _wisp_mesh_shared: ArrayMesh
static var _nest_cache: Dictionary = {}
static var _cache_order: Array[int] = []
var _nest: MeshInstance3D
var _wisp: MeshInstance3D
var _season := 0
var _stage := 0
var _built := -1


func setup() -> void:
	if _nest != null:
		return
	if _material == null:
		var shader := Shader.new()
		shader.code = SURFACE
		_material = ShaderMaterial.new()
		_material.shader = shader
	_nest = _instance("MossCradle")
	_wisp = _instance("CarriedGrass")
	if _wisp_mesh_shared == null:
		_wisp_mesh_shared = _wisp_mesh()
	_wisp.mesh = _wisp_mesh_shared
	_wisp.visible = false
	_refresh()


func _instance(label: String) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	node.material_override = _material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


## Seasons follow the calendar order spring, summer, autumn, winter. A spring
## has 21 days. The completed cradle persists through summer and thins in autumn.
func season(index: int, day_in_season: int) -> void:
	_season = posmod(index, 4)
	var day := clampi(day_in_season, 0, 20)
	match _season:
		0:
			_stage = 0 if day < 4 else (1 if day < 9 else (2 if day < 15 else 3))
		1:
			_stage = 3
		2:
			_stage = 3 if day < 5 else (2 if day < 11 else (1 if day < 16 else 0))
		3:
			_stage = 0
	_refresh()


## Resting point inside the cup, in bank-local coordinates.
func target() -> Vector3:
	var floor_height := 0.102
	if _stage >= 2:
		floor_height = (0.190 if _stage == 2 else 0.235) * 0.39 + 0.007
	return BASE + Vector3(-0.014, floor_height, 0.0)


## The bird's bill grips the middle of a short grass fibre, along axis.
func carry(local_tip: Vector3, axis: Vector3, amount: float) -> void:
	if _wisp == null:
		return
	var size := clampf(amount, 0.0, 1.0) if is_finite(amount) else 0.0
	_wisp.visible = size > 0.001 and local_tip.is_finite() and axis.is_finite()
	if not _wisp.visible:
		return
	var direction := axis.normalized() if axis.length_squared() > 0.000001 else Vector3.RIGHT
	var turn := Basis(Quaternion(Vector3.RIGHT, direction))
	_wisp.transform = Transform3D(turn * Basis.from_scale(Vector3.ONE * size), local_tip)


func shade(amount: float, maturity: float) -> void:
	if _nest:
		_nest.set_instance_shader_parameter(&"nestled",Vector2(amount,maxf(.0,maturity)))


func _refresh() -> void:
	if _nest == null:
		return
	var key := 4 * _season + _stage
	if key == _built:
		return
	_built = key
	if _nest_cache.has(key):
		_nest.mesh = _nest_cache[key]
		_cache_order.erase(key)
		_cache_order.append(key)
		return
	var mesh := _nest_mesh()
	_nest.mesh = mesh
	_nest_cache[key] = mesh
	_cache_order.append(key)
	# A handful of recent stages covers ordinary reloads without retaining
	# every seasonal mesh for the lifetime of the game.
	if _cache_order.size() > 6:
		_nest_cache.erase(_cache_order.pop_front())


func _inner_level(r: float) -> float:
	if r < 0.18:
		return 0.39
	if r < 0.50:
		return lerpf(0.39, 0.45, (r - 0.18) / 0.32)
	if r < 0.66:
		return lerpf(0.45, 0.77, (r - 0.50) / 0.16)
	return lerpf(0.77, 1.0, clampf((r - 0.66) / 0.13, 0.0, 1.0))


func _outer_radius(level: float) -> float:
	if level < 0.55:
		return lerpf(0.87, 1.0, clampf((level - 0.20) / 0.35, 0.0, 1.0))
	if level < 0.88:
		return lerpf(1.0, 0.96, (level - 0.55) / 0.33)
	return lerpf(0.96, 0.79, clampf((level - 0.88) / 0.12, 0.0, 1.0))


func _nest_mesh() -> ArrayMesh:
	var form := Forms.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 18473
	var low := Color("404a2c")
	var high := Color("78854a")
	var tip := Color("a5a164")
	var straw := Color("b19a61")
	var bark := Color("655035")
	var lining := Color("927b49")
	if _season == 1:
		low = Color("535332")
		high = Color("8e914b")
		tip = Color("b1a65b")
		lining = Color("b39a5d")
	elif _season == 2:
		low = Color("54452d")
		high = Color("807744")
		tip = Color("9d8a4b")
		lining = Color("967b4b")
	elif _season == 3:
		low = Color("445137")
		high = Color("78864e")
		tip = Color("9ca35f")
	var open := _stage >= 2
	var height := (0.190 if _stage == 2 else 0.235) if open else 0.105
	var profile := [Vector2(0.001, 0.0), Vector2(0.55, 0.03), Vector2(0.87, 0.20),
		Vector2(1.0, 0.55), Vector2(0.96, 0.88), Vector2(0.79, 1.0),
		Vector2(0.66, 0.77), Vector2(0.50, 0.45), Vector2(0.18, 0.39), Vector2(0.001, 0.39)] if open else [
		Vector2(0.001, 0.0), Vector2(0.57, 0.03), Vector2(0.89, 0.25), Vector2(1.0, 0.53),
		Vector2(0.80, 0.80), Vector2(0.41, 0.96), Vector2(0.001, 1.0)]
	form.shell(BASE, RADII, profile, height, low, high, lining, open)
	# The fork rises from the existing shoot and cradles the moss from below.
	form.tube(PackedVector3Array([Vector3(0.0, 0.224, 0.59), Vector3(0.045, 0.296, 0.61),
		Vector3(0.105, 0.383, 0.615), Vector3(0.18, 0.463, 0.60), Vector3(0.27, 0.47, 0.58)]),
		PackedFloat32Array([0.024, 0.021, 0.018, 0.014, 0.005]), bark, straw, 6)
	form.tube(PackedVector3Array([Vector3(0.083, 0.35, 0.614), Vector3(0.18, 0.412, 0.68),
		Vector3(0.32, 0.465, 0.70)]), PackedFloat32Array([0.014, 0.012, 0.004]), bark, straw, 5)

	# Broad overlapping patches sit low on the sheltered side. Gaps expose
	# woven stems, and a few patches drape down the outside of the fork.
	var patch_angles := [0.07, 0.42, 0.88, 1.43, 1.68, 2.13, 2.64, 2.93,
		3.49, 4.03, 4.30, 4.94, 5.49, 5.86]
	for i in patch_angles.size():
		var a: float = patch_angles[i] + rng.randf_range(-0.035, 0.035)
		var r := rng.randf_range(0.81, 1.00) if open else sqrt(rng.randf_range(0.03, 0.89))
		var level := lerpf(1.0, 0.56, smoothstep(0.79, 1.01, r)) if open else (1.0 - 0.72 * r * r)
		var p := form.shell_point(BASE, RADII, Vector2(r, level), a, height) - Vector3.UP * 0.008
		var tangent := Vector2(-RADII.x * sin(a), RADII.y * cos(a)).normalized()
		var yaw := atan2(-tangent.y, tangent.x)
		var size := Vector3(rng.randf_range(0.052, 0.101), rng.randf_range(0.020, 0.037),
			rng.randf_range(0.030, 0.055))
		form.cushion(p, size, yaw, rng.randf_range(0.0, TAU), low.lerp(high, 0.16),
			high.lerp(tip, rng.randf_range(0.03, 0.22)))
	if open:
		for a: float in [0.31, 2.52, 4.68]:
			var p := form.shell_point(BASE, RADII, Vector2(0.98, 0.51), a, height)
			var tangent := Vector2(-RADII.x * sin(a), RADII.y * cos(a)).normalized()
			form.cushion(p, Vector3(0.078, 0.026, 0.040), atan2(-tangent.y, tangent.x), a * 2.1,
				low, high.lerp(tip, 0.09))

	# Fine shoots rise in irregular groups instead of tracing a uniform ring.
	for i in 25:
		var patch: float = patch_angles[i % patch_angles.size()]
		var a := patch + rng.randf_range(-0.12, 0.12)
		var level := rng.randf_range(0.55, 0.91) if open else rng.randf_range(0.50, 0.83)
		var r := _outer_radius(level) - 0.008 if open else lerpf(1.0, 0.76, (level - 0.50) / 0.33)
		var p := form.shell_point(BASE, RADII, Vector2(r, level), a, height)
		var lean := Vector3(cos(a) * 0.017 + rng.randf_range(-0.008, 0.008),
			rng.randf_range(0.013, 0.040), sin(a) * 0.014)
		form.tube(PackedVector3Array([p, p + lean * 0.58 + Vector3.UP * 0.004, p + lean]),
			PackedFloat32Array([0.004, 0.003, 0.0006]), high, tip, 4)

	if _stage >= 1:
		# Stagger the ends of crossing stems so the rim is woven, never a ring.
		var count := 3 if _stage == 1 else (5 if _stage == 2 else 7)
		for i in count:
			var a0 := TAU * float(i) / float(count) + rng.randf_range(-0.18, 0.18)
			var arc := rng.randf_range(0.51 * PI, 1.23 * PI)
			var pts := PackedVector3Array()
			var widths := PackedFloat32Array()
			for j in 23:
				var t := float(j) / 22.0
				var a := a0 + arc * t
				var y := (0.56 + 0.42 * float(i) / float(maxi(1, count - 1))) if open else 0.55
				y = clampf(y + 0.075 * sin(a * 2.0 + float(i)), 0.50, 1.0)
				var r := _outer_radius(y) + 0.012 if open else 0.88 + 0.10 * sin(3.0 * t + float(i))
				pts.append(form.shell_point(BASE, RADII, Vector2(r, y), a, height))
				widths.append(0.0015 + 0.0065 * pow(maxf(0.0, sin(PI * t)), 0.42))
			form.tube(pts, widths, bark if i % 2 == 0 else low.lerp(bark, 0.70), straw, 5)

	if open:
		# Short upright fibres catch the arcs at different heights.
		for i in 12:
			var a := TAU * float(i) / 12.0 + rng.randf_range(-0.09, 0.09)
			var pts := PackedVector3Array()
			var widths := PackedFloat32Array()
			for j in 6:
				var t := float(j) / 5.0
				var r := lerpf(0.66, 1.03, sin(PI * t * 0.80))
				pts.append(form.shell_point(BASE, RADII, Vector2(r, 0.12 + 0.81 * t), a + 0.16 * t, height))
				widths.append(0.003 + 0.004 * sin(PI * t))
			form.tube(pts, widths, bark, straw, 5)
	if _stage >= 2:
		# Fine, crossed fibres rest against the inside of the bowl. Short
		# uneven ends and a few dark strands show the depth between them.
		for i in (16 if _stage == 3 else 8):
			var a := rng.randf_range(-PI, PI)
			var b := a + rng.randf_range(1.15, 2.8) * (-1.0 if i % 2 else 1.0)
			var start := Vector2(cos(a), sin(a)) * rng.randf_range(0.42, 0.73)
			var end := Vector2(cos(b), sin(b)) * rng.randf_range(0.22, 0.67)
			var line := end - start
			var bow := Vector2(-line.y, line.x).normalized() * rng.randf_range(-0.065, 0.065)
			var pts := PackedVector3Array()
			var widths := PackedFloat32Array()
			var thickness := rng.randf_range(0.0028, 0.0047)
			for j in 13:
				var t := float(j) / 12.0
				var q := start.lerp(end, t) + bow * sin(PI * t)
				var r := q.length()
				var p := form.shell_point(BASE, RADII, Vector2(r, _inner_level(r)), atan2(q.y, q.x), height)
				pts.append(p + Vector3.UP * (0.0035 + 0.0015 * sin(PI * t)))
				widths.append(0.0007 + thickness * sin(PI * t))
			var dark_fibre := lining.lerp(bark, 0.38) if i % 3 == 0 else lining
			form.tube(pts, widths, dark_fibre, straw.lerp(tip, 0.31 if i % 2 else 0.08), 4)
	return form.mesh()


func _wisp_mesh() -> ArrayMesh:
	var form := Forms.new()
	var ochre := Color("a58b50")
	var straw := Color("ddc484")
	# The middle of this gently curled grass flake lies exactly at the grip.
	form.tube(PackedVector3Array([Vector3(-0.21, 0.022, -0.019), Vector3(-0.12, 0.008, -0.008),
		Vector3.ZERO, Vector3(0.105, 0.016, 0.018), Vector3(0.21, 0.052, 0.030)]),
		PackedFloat32Array([0.0011, 0.009, 0.010, 0.009, 0.0012]), ochre, straw, 6)
	form.oval(Vector3(-0.064, 0.008, -0.005), Vector3(0.095, 0.0055, 0.018), -0.13, ochre, straw)
	form.tube(PackedVector3Array([Vector3(0.015, 0.002, 0.001), Vector3(0.12, 0.023, 0.028),
		Vector3(0.18, 0.056, 0.045)]), PackedFloat32Array([0.004, 0.003, 0.0007]), ochre, straw, 4)
	return form.mesh()
