extends MeshInstance3D
## Low, curved moss leaves on the front of the bend. One immutable surface,
## rooted in the same triangles as the clovers. Each instance has its own tint.

const BANK := preload("res://features/hollow/immersion/rise.gd")
const SURFACE := preload("res://features/hollow/immersion/nap/nap.gdshader")
const X_RANGE := Vector2(-1.77, 1.70)
const Z_RANGE := Vector2(-1.43, -0.53)
# Leave room for the three rooted hearts and the low approach of each visitor.
const ROOTS := [Vector2(-0.84, -1.05), Vector2(0.16, -1.10), Vector2(1.44, -1.16)]
const APPROACH := [Vector2(-0.606, -1.286), Vector2(0.364, -1.322), Vector2(1.214, -1.391)]
# Centres and spreads of little patches, with open soil between their edges.
const PATCHES := [
	Vector4(-1.60,-1.25,.065,.10), Vector4(-1.46,-.99,.14,.12),
	Vector4(-1.36,-.72,.18,.075), Vector4(-1.22,-1.30,.15,.065),
	Vector4(-1.03,-.81,.13,.10), Vector4(-.82,-.63,.15,.055),
	Vector4(-.62,-.86,.13,.12), Vector4(-.48,-1.30,.13,.06),
	Vector4(-.34,-1.06,.15,.12), Vector4(-.22,-.69,.15,.075),
	Vector4(-.05,-.88,.11,.10), Vector4(.17,-.67,.13,.055),
	Vector4(.38,-.87,.14,.11), Vector4(.59,-1.25,.15,.08),
	Vector4(.72,-.74,.16,.09), Vector4(.91,-1.04,.17,.12),
	Vector4(1.04,-1.30,.13,.055), Vector4(1.08,-.65,.13,.06),
	Vector4(1.31,-.83,.14,.10), Vector4(1.57,-.69,.055,.08),
	Vector4(1.61,-1.03,.04,.09), Vector4(-1.72,-.91,.025,.10),
	Vector4(-.92,-1.37,.13,.025), Vector4(.06,-1.36,.10,.025),
]

static var _shared: ArrayMesh
var _mat: ShaderMaterial

class MossSprigs:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()

	func vertex(p: Vector3, n: Vector3, c: Color, t: float) -> void:
		points.append(p)
		normals.append(n.normalized())
		colours.append(c.srgb_to_linear())
		uv.append(Vector2(t, 0.0))

	func triangle(a: int, b: int, c: int) -> void:
		var face := (points[b] - points[a]).cross(points[c] - points[a])
		if face.dot(normals[a] + normals[b] + normals[c]) > 0.0:
			indices.append_array(PackedInt32Array([a, c, b]))
		else:
			indices.append_array(PackedInt32Array([a, b, c]))

	func finish() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colours
		arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_INDEX] = indices
		var result := ArrayMesh.new()
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return result


func setup() -> void:
	if _mat != null:
		return
	name = "MossNap"
	position = BANK.MARK
	if _shared == null:
		_shared = _build()
	mesh = _shared
	_mat = ShaderMaterial.new()
	_mat.shader = SURFACE
	material_override = _mat
	# Material defaults are also explicit on a headless renderer.
	tone(Color.WHITE, 0., 0.)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func tone(leaves: Color, chill: float, wet: float) -> void:
	if _mat == null:
		return
	var tint := Vector3(leaves.r, leaves.g, leaves.b)
	if not tint.is_finite():
		tint = Vector3.ONE
	_mat.set_shader_parameter(&"season", tint.clamp(Vector3.ZERO, Vector3.ONE))
	_mat.set_shader_parameter(&"rime", clampf(chill, 0.0, 1.0) if is_finite(chill) else 0.0)
	_mat.set_shader_parameter(&"wet", clampf(wet, 0.0, 1.0) if is_finite(wet) else 0.0)


func _reserved(at: Vector2) -> bool:
	for i in ROOTS.size():
		if at.distance_to(ROOTS[i]) < 0.073:
			return true
		var start: Vector2 = ROOTS[i]
		var end: Vector2 = APPROACH[i]
		var line := end - start
		var u := clampf((at - start).dot(line) / line.length_squared(), 0.0, 1.0)
		if at.distance_to(start + line*u) < 0.088:
			return true
	return false


func _sprig(form: MossSprigs, at: Vector2, angle: float, height: float, reach: float,
		width: float, curl: float, tip_colour: Color) -> void:
	var axis := Vector3(cos(angle), 0.0, sin(angle))
	var side := Vector3(-sin(angle), 0.0, cos(angle))
	var first := form.points.size()
	var base_colour := Color("485b25")
	for i in 5:
		var t := float(i) / 4.0
		var run := reach * (0.32*t + 0.68*t*t)
		var bend := side * (curl*t*t)
		var xz := Vector3(at.x, 0.0, at.y) + axis*run + bend
		var floor_point: Vector3 = BANK.sample_surface(xz.x, xz.z)
		# Follow the bank, then lift and curl the tip. Roots enter the surface.
		var center := floor_point + Vector3.UP * (-0.008 + height*sin(t*PI*0.50) - height*0.17*pow(t, 5.0))
		var shape := maxf(0.018, sin(PI*pow(t, 0.76)))
		var w := width * shape
		for j in 3:
			var u := float(j - 1)
			var p := center + side*(u*w) - Vector3.UP*(absf(u)*w*0.34)
			var n := (Vector3.UP + side*(u*0.40) - axis*0.21).normalized()
			var col := base_colour.lerp(tip_colour, 0.21 + 0.79*t).darkened(0.055*absf(u))
			form.vertex(p, n, col, t)
		if i > 0:
			for j in 2:
				var a := first + (i - 1)*3 + j
				form.triangle(a, a + 3, a + 1)
				form.triangle(a + 1, a + 3, a + 4)


func _build() -> ArrayMesh:
	var form := MossSprigs.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 447201
	for k in PATCHES.size():
		var patch: Vector4 = PATCHES[k]
		var heading := rng.randf_range(-0.6, 0.6) + (PI if k % 3 == 0 else 0.0)
		for clump in 5:
			var a := rng.randf_range(0.0, TAU)
			var r := sqrt(rng.randf())
			var at := Vector2(patch.x + cos(a)*r*patch.z, patch.y + sin(a)*r*patch.w)
			# The room around the outer edge includes the longest bent shoot.
			if at.x < -1.68 or at.x > 1.61 or at.y < -1.35 or at.y > -0.61 or _reserved(at):
				continue
			var hue := Color("94a63c").lerp(Color("c0b84e"), rng.randf_range(0.05, 0.76))
			var h := rng.randf_range(0.044, 0.071)
			var count := rng.randi_range(4, 5)
			for leaf in count:
				var turn := heading + (float(leaf) - (float(count)-1.0)*0.5)*0.73 + rng.randf_range(-0.15, 0.15)
				_sprig(form, at, turn, h*rng.randf_range(0.76, 1.10), rng.randf_range(0.024, 0.052),
					rng.randf_range(0.006, 0.010), rng.randf_range(-0.008, 0.008), hue)
	return form.finish()
