extends Node3D
## A low, unoccupied hazel perch. All coordinates are relative to the bank.
## The two level crowns are the foot marks used by the wren's own animation.

const MOSS := preload("res://features/hollow/immersion/verge/root_moss.gd")
const LEFT_X := -1.04
const RIGHT_X := 1.04
const TWIG_MIN := -2.12
const TWIG_MAX := 2.08
const PROFILE_X := [TWIG_MIN, -1.23, -0.85, 0.85, 1.23, TWIG_MAX]
const PROFILE_Y := [0.28, 0.45, 0.45, 0.68, 0.68, 0.43]

class Geometry:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()

	func vertex(p: Vector3, n: Vector3, c: Color) -> int:
		var i := points.size()
		points.append(p)
		normals.append(n)
		colors.append(c.srgb_to_linear())
		return i

	func quad(a: int, b: int, c: int, d: int) -> void:
		indices.append_array(PackedInt32Array([a, b, c, a, c, d]))

	func triangle(a: int, b: int, c: int) -> void:
		indices.append_array(PackedInt32Array([a, b, c]))

	func mesh() -> ArrayMesh:
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = indices
		var result := ArrayMesh.new()
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return result

const FOLIAGE_SHADER := """
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform float seconds = 0.0;
uniform float breeze = 0.0;
uniform float touch_left = 0.0;
uniform float touch_right = 0.0;
uniform vec3 foliage = vec3(1.);
uniform float rime = 0.;
varying vec3 plant_position;
float grain_hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}
float grain_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(grain_hash(i), grain_hash(i + vec2(1,0)), f.x),
		mix(grain_hash(i + vec2(0,1)), grain_hash(i + vec2(1,1)), f.x), f.y);
}
void vertex() {
	plant_position = VERTEX;
	float flex = COLOR.a > 0.93 ? 0.0 : COLOR.a;
	float wave = sin(seconds * 1.45 + VERTEX.x * 2.1 + VERTEX.z * 1.7);
	float l = exp(-2.8 * distance(VERTEX.xz, vec2(-1.04, -0.048))) * touch_left;
	float r = exp(-2.8 * distance(VERTEX.xz, vec2(1.04, 0.048))) * touch_right;
	VERTEX.x += flex * (0.044 * breeze * wave - 0.16 * l + 0.16 * r);
	VERTEX.z += flex * (0.021 * breeze * sin(seconds * 1.13 + VERTEX.x) + 0.065 * (l + r));
	VERTEX.y -= flex * 0.035 * (l + r);
}
void fragment() {
	float moss = max(1.0 - smoothstep(0.22, 0.39, plant_position.y),
		1.0 - smoothstep(0.0, 0.035, COLOR.a));
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	vec2 grain_at = plant_position.xz+vec2(.27,-.58)*plant_position.y;
	float nap = grain_noise(grain_at * 57.0);
	float tuft = grain_noise(grain_at * 16.0);
	ALBEDO = COLOR.rgb * mix(1.0, mix(0.78, 1.22, nap) * mix(0.87, 1.13, tuft), 0.24 + 0.76 * moss);
	// Keep the nap quietly lit at grazing angles. Normals are in view space.
	float rim = pow(1.-clamp(dot(NORMAL,VIEW),0.,1.),2.);
	ALBEDO *= 1.+.22*rim*moss;
	float up = (INV_VIEW_MATRIX * vec4(NORMAL,0.)).y;
	float margin = smoothstep(0.22,0.90,up+nap*0.32);
	// Channels over 0.93 are reserved for the still, rounded pebble.
	float stone = step(0.93, COLOR.a);
	ALBEDO *= mix(foliage, vec3(1.0), stone * 0.88);
	// Use the same texture for fine grit and for the short moss underneath.
	// Only the rooted growth close to the bank gets this softer frost.
	float bank = 1.0-smoothstep(-0.84,-0.68,plant_position.z);
	float chill = mix(.08+.39*margin*nap*nap,.033+.24*margin*nap*nap,bank);
	ALBEDO = mix(ALBEDO,vec3(.54,.605,.66),rime*chill);
	ALBEDO *= 1.0+stone*(0.22*(nap-0.50)-0.13*rim);
	ROUGHNESS = 0.86 - .14*rime*margin - .053*stone;
	SPECULAR = 0.22;
}
"""

const BARK_SHADER := """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
varying vec3 twig_position;
uniform vec2 hop = vec2(0.0);
uniform float contact_left = 0.0;
uniform float contact_right = 0.0;
uniform vec3 young = vec3(0.);
uniform float yaw_left = -0.67;
uniform float yaw_right = 0.67;
float h3(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}
float n3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h3(i), h3(i + vec3(1,0,0)), f.x),
		mix(h3(i + vec3(0,1,0)), h3(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(h3(i + vec3(0,0,1)), h3(i + vec3(1,0,1)), f.x),
		mix(h3(i + vec3(0,1,1)), h3(i + vec3(1,1,1)), f.x), f.y), f.z);
}
float profile(float x) {
	if (x < -1.23) return mix(0.28, 0.45, smoothstep(-2.12, -1.23, x));
	if (x < -0.85) return 0.45;
	if (x < 0.85) return mix(0.45, 0.68, smoothstep(-0.85, 0.85, x));
	if (x < 1.23) return 0.68;
	return mix(0.68, 0.43, smoothstep(1.23, 2.08, x));
}
float foot_shadow(vec2 p, vec2 mark, float yaw) {
	vec2 d = p - mark;
	float c = cos(yaw);
	float s = sin(yaw);
	vec2 local = vec2(c * d.x - s * d.y, s * d.x + c * d.y);
	float foot_a = length((local - vec2(-0.135, -0.052)) / vec2(0.090, 0.145));
	float foot_b = length((local - vec2(0.135, -0.052)) / vec2(0.090, 0.145));
	float near = min(foot_a, foot_b);
	return 1.0 - smoothstep(0.28, 1.17, near);
}
void vertex() {
	twig_position = VERTEX;
}
void fragment() {
	vec3 p = twig_position;
	float cy = profile(p.x) - 0.18;
	float cz = 0.049 * sin(p.x * 1.42);
	vec3 wood = vec3(p.x, p.y - cy, p.z - cz);
	// At the two forks the grain turns into the rising branch.
	vec3 root = p.x > 1.2 ? vec3(1.55, 0.36, 0.02) : vec3(-0.42, 0.31, 0.02);
	vec3 axis = normalize(p.x > 1.2 ? vec3(0.27, -0.15, 0.38) : vec3(0.42, -0.08, 0.57));
	vec3 side = normalize(cross(axis, vec3(0., 1., 0.)));
	vec3 up = normalize(cross(side, axis));
	vec3 rel = p - root;
	vec3 fork = vec3(root.x + dot(rel, axis),
		root.y - (profile(root.x) - 0.18) + dot(rel, up),
		root.z - 0.049 * sin(root.x * 1.42) + dot(rel, side));
	float branch_radius = length(rel - axis * dot(rel, axis));
	float branch_weight = smoothstep(0.18, 0.35, p.z)
		* (1.0 - smoothstep(0.12, 0.25, branch_radius));
	wood = mix(wood, fork, branch_weight);
	// Old buds interrupt the fibres on the face, never the foot plateaus.
	// Keeping the scar on the actual wood also keeps its outline whole in profile.
	vec4 bud = wood.x < -1.21 ? vec4(-1.77, 0.057, 0.90, 0.092)
		: (wood.x < -0.22 ? vec4(-0.65, 0.016, 0.72, -0.055)
		: (wood.x < 0.87 ? vec4(0.22, 0.086, 1.0, 0.040) : vec4(1.52, 0.041, 0.77, -0.085)));
	vec2 q = (wood.xy - bud.xy) / bud.z;
	q.y -= q.x * bud.w + q.x * q.x * 0.21;
	// The outer grain curves around a smaller, slightly off-centre eye.
	float face = 1.0 - smoothstep(-0.15, -0.04, wood.z);
	float shoulder = face * (1.0 - smoothstep(0.04, 1.0, length(q / vec2(0.35, 0.13))));
	wood.y -= q.y * shoulder * 0.68 * bud.z;
	// Long, wavering fibres carry shorter, interrupted clefts.
	float warmth = n3(wood * vec3(1.9, 8.0, 8.0));
	vec3 fibre = wood * vec3(2.5, 39.0, 39.0);
	fibre.yz += warmth * vec2(2.6, 1.9);
	float footprint = max(length(dFdx(fibre)), length(dFdy(fibre)));
	float resolve = 1.0 - smoothstep(0.65, 1.8, footprint);
	float raw = n3(fibre);
	float grain = mix(0.5, raw, resolve);
	float cleft = (1.0 - smoothstep(0.016, 0.085, abs(raw - 0.49)))
		* smoothstep(0.35, 0.68, warmth) * resolve;
	float lip = (1.0 - smoothstep(0.018, 0.090, abs(raw - 0.59)))
		* smoothstep(0.38, 0.70, warmth) * resolve;
	vec3 tiny = wood * vec3(19.0, 94.0, 94.0);
	float fine_resolve = 1.0 - smoothstep(0.48, 1.45, max(length(dFdx(tiny)), length(dFdy(tiny))));
	float flake = (n3(tiny + warmth * 2.0) - 0.5) * fine_resolve;
	vec3 tone = mix(vec3(0.84, 0.81, 0.76), vec3(1.18, 1.11, 0.96), warmth);
	ALBEDO = COLOR.rgb * tone * (0.89 + 0.22 * grain) * (1.0 - 0.28 * cleft);
	ALBEDO *= mix(vec3(1.0), vec3(1.14, 1.075, 0.97), lip * 0.65);
	ALBEDO *= 1.0 + 0.22 * flake;
	vec2 eye = (q - vec2(-0.012, 0.004) + vec2(0.011, 0.009) * (warmth - 0.5)) / vec2(0.096, 0.043);
	float ring = length(eye) * (1.0 + 0.08 * clamp(eye.x, -1.0, 1.0));
	float scar = shoulder * resolve * (0.43 * (1.0 - smoothstep(0.17, 0.72, ring))
		+ 0.28 * (1.0 - smoothstep(0.05, 0.28, abs(ring - 1.0))));
	float peach = shoulder * resolve * (1.0 - smoothstep(0.07, 0.43, abs(ring - 1.31)))
		* (1.0 - smoothstep(-0.94, 0.52, eye.y));
	ALBEDO *= vec3(1.0 - scar) + vec3(0.33, 0.22, 0.11) * peach;
	float crown = 1.0 - smoothstep(0.025, 0.080, profile(p.x) - p.y);
	float shade = max(contact_left * foot_shadow(p.xz, vec2(-1.04 + hop.x, -0.048), yaw_left),
		contact_right * foot_shadow(p.xz, vec2(1.04 + hop.y, 0.048), yaw_right));
	if (young.x > 0.001 && abs(p.x) < 0.32) {
		float claws = foot_shadow((p.xz - vec2(-0.07, -0.00486)) / max(0.33, young.z), vec2(0.), young.y);
		shade = max(shade, young.x * claws);
	}
	ALBEDO *= 1.0 - 0.58 * shade * crown;
	ROUGHNESS = mix(0.78, 0.94, grain);
	SPECULAR = 0.19;
	float h = 0.50 * grain - 0.33 * cleft + 0.09 * flake + 0.08 * lip - 0.36 * scar + 0.14 * peach;
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec3 r1 = cross(dy, NORMAL);
	vec3 r2 = cross(NORMAL, dx);
	float det = dot(dx, r1);
	vec3 grad = sign(det) * (dFdx(h) * r1 + dFdy(h) * r2);
	NORMAL = normalize(NORMAL - 0.0032 * grad / max(abs(det), 0.00000001));
}
"""

var _foliage_material: ShaderMaterial
var _bark_material: ShaderMaterial
var _built := false
# Geometry and shader code are immutable. Contact, season and wind parameters
# belong to each instance's material and are never written to these resources.
static var _wood_mesh: ArrayMesh
static var _plants_mesh: ArrayMesh
static var _wood_shader: Shader
static var _plants_shader: Shader


func setup() -> void:
	if _built:
		return
	_built = true
	if not _wood_mesh:
		var wood := Geometry.new()
		_twig(wood)
		_branch(wood, PackedVector3Array([
			Vector3(-0.42, 0.31, 0.02), Vector3(-0.31, 0.32, 0.23),
			Vector3(-0.18, 0.28, 0.45), Vector3(0.00, 0.23, 0.59)
		]), PackedFloat32Array([0.11, 0.085, 0.055, 0.033]))
		_branch(wood, PackedVector3Array([
			Vector3(1.55, 0.36, 0.02), Vector3(1.64, 0.30, 0.23),
			Vector3(1.82, 0.21, 0.40)
		]), PackedFloat32Array([0.085, 0.055, 0.027]))
		_wood_mesh = wood.mesh()
	if not _plants_mesh:
		var plants := Geometry.new()
		_pocket(plants)
		_foxtails(plants)
		_bark_growth(plants)
		_velvet(plants)
		MOSS.lay(plants)
		_plants_mesh = plants.mesh()
	if not _wood_shader:
		_wood_shader = Shader.new()
		_wood_shader.code = BARK_SHADER
	if not _plants_shader:
		_plants_shader = Shader.new()
		_plants_shader.code = FOLIAGE_SHADER
	_bark_material = ShaderMaterial.new()
	_bark_material.shader = _wood_shader
	_foliage_material = ShaderMaterial.new()
	_foliage_material.shader = _plants_shader
	_add_mesh("HazelTwig", _wood_mesh, _bark_material)
	_add_mesh("LeafPocket", _plants_mesh, _foliage_material)


func perch(index: int) -> Vector3:
	if index != 0 and index != 1:
		return Vector3.ZERO
	var x := LEFT_X if index == 0 else RIGHT_X
	return Vector3(x, _height(x), _center_z(x))


func foothold() -> Vector3:
	return _twig_point(-.07,PI*.5)


func young_contact(amount: float, turn: float, maturity: float) -> void:
	if _bark_material:
		var size := lerpf(.33,.625,clampf(maturity,.0,1.))
		_bark_material.set_shader_parameter("young",Vector3(amount,turn,size))


func tone(leaves:Color, chill:float) -> void:
	_foliage_material.set_shader_parameter("foliage",Vector3(leaves.r,leaves.g,leaves.b))
	_foliage_material.set_shader_parameter("rime",chill)


func advance(seconds: float, breeze: float, left: float, right: float) -> void:
	if _foliage_material == null:
		return
	_foliage_material.set_shader_parameter("seconds", seconds if is_finite(seconds) else 0.0)
	_foliage_material.set_shader_parameter("breeze", clampf(breeze, 0.0, 1.0) if is_finite(breeze) else 0.0)
	_foliage_material.set_shader_parameter("touch_left", clampf(left, 0.0, 1.0) if is_finite(left) else 0.0)
	_foliage_material.set_shader_parameter("touch_right", clampf(right, 0.0, 1.0) if is_finite(right) else 0.0)


## Optional contact shading follows the birds while they are on the twig.
func set_contacts(left: float, right: float, yaw_left: float = -0.67, yaw_right: float = 0.67, offset := Vector2.ZERO) -> void:
	if _bark_material == null:
		return
	_bark_material.set_shader_parameter("hop", offset)
	_bark_material.set_shader_parameter("contact_left", clampf(left, 0.0, 1.0) if is_finite(left) else 0.0)
	_bark_material.set_shader_parameter("contact_right", clampf(right, 0.0, 1.0) if is_finite(right) else 0.0)
	_bark_material.set_shader_parameter("yaw_left", yaw_left if is_finite(yaw_left) else 0.0)
	_bark_material.set_shader_parameter("yaw_right", yaw_right if is_finite(yaw_right) else 0.0)


func _add_mesh(label: String, shared_mesh: ArrayMesh, material: Material) -> void:
	var instance := MeshInstance3D.new()
	instance.name = label
	instance.mesh = shared_mesh
	instance.material_override = material
	# The shader only bends the tops of the plants by a few centimetres.
	instance.extra_cull_margin = 0.22
	add_child(instance)


func _center_z(x: float) -> float:
	return 0.049 * sin(x * 1.42)


func _height(x: float) -> float:
	# The two broad plateaus keep both toes on the same rounded crown.
	for i in range(PROFILE_X.size() - 1):
		if x <= PROFILE_X[i + 1]:
			var t := clampf((x - PROFILE_X[i]) / (PROFILE_X[i + 1] - PROFILE_X[i]), 0.0, 1.0)
			return lerpf(PROFILE_Y[i], PROFILE_Y[i + 1], t * t * (3.0 - 2.0 * t))
	return PROFILE_Y[-1]


func _twig_point(x: float, a: float) -> Vector3:
	var s := sin(a)
	var c := cos(a)
	var end_weight := maxf(0.0, 1.0 - minf(x - TWIG_MIN, TWIG_MAX - x) / 0.13)
	var ry := 0.18 + 0.012 * cos(x * 2.3)
	var rz := 0.205 + 0.018 * cos(x * 1.8)
	var bark_ridge := 1.0 + (0.040 * sin(a * 7.0 + x * 1.5) + 0.026 * sin(a * 13.0 - x)) * (1.0 - pow(maxf(0.0, s), 8.0))
	var sy := signf(s) * pow(absf(s), 0.34 if s > 0.0 else 0.62)
	var chip := end_weight * (0.035 * sin(a * 3.0 + 0.5) + 0.018 * sin(a * 7.0))
	return Vector3(x + chip, _height(x) - ry + ry * sy * bark_ridge, _center_z(x) + rz * c * bark_ridge)


func _twig(g: Geometry) -> void:
	const LENGTH := 72
	const SIDES := 24
	var first := g.points.size()
	for i in range(LENGTH + 1):
		var x := lerpf(TWIG_MIN, TWIG_MAX, float(i) / LENGTH)
		for j in range(SIDES):
			var a := TAU * float(j) / SIDES
			var p := _twig_point(x, a)
			var dx := _twig_point(minf(TWIG_MAX, x + 0.001), a) - _twig_point(maxf(TWIG_MIN, x - 0.001), a)
			var da := _twig_point(x, a + 0.001) - _twig_point(x, a - 0.001)
			var n := dx.cross(da).normalized()
			var col := _bark_colour(x, a)
			g.vertex(p, n, col)
	for i in range(LENGTH):
		for j in range(SIDES):
			var a := first + i * SIDES + j
			var d := first + i * SIDES + (j + 1) % SIDES
			g.quad(a, d, d + SIDES, a + SIDES)
	_end_grain(g, TWIG_MIN, -1.0, SIDES)
	_end_grain(g, TWIG_MAX, 1.0, SIDES)


func _bark_colour(x: float, a: float) -> Color:
	var warmth := 0.50 + 0.15 * sin(a * 3.0 + x * 1.1) + 0.08 * sin(a * 5.0 - x * 2.4)
	var col := Color("694831").lerp(Color("99734b"), warmth)
	return col.lerp(Color("ae8a59"), 0.18 * pow(maxf(0.0, sin(a)), 9.0))


func _end_grain(g: Geometry, x: float, direction: float, sides: int) -> void:
	var center := Vector3(x, _height(x) - 0.18, _center_z(x))
	var normal := Vector3(direction, 0.0, 0.0)
	var start := g.points.size()
	for ring in range(5):
		var radius := 1.0 - float(ring) / 4.0
		for j in range(sides):
			var a := TAU * float(j) / sides
			var outer := _twig_point(x, a)
			var p := center.lerp(outer, radius)
			p.x += direction * 0.012 * (1.0 - radius)
			var c := Color("705033") if ring == 0 else (Color("ae8250") if ring % 2 == 1 else Color("c39762"))
			g.vertex(p, normal, c)
	for ring in range(4):
		for j in range(sides):
			var a := start + ring * sides + j
			var b := start + ring * sides + (j + 1) % sides
			if direction > 0.0:
				g.quad(a, b, b + sides, a + sides)
			else:
				g.quad(a, a + sides, b + sides, b)


func _branch(g: Geometry, points: PackedVector3Array, radii: PackedFloat32Array) -> void:
	_tube(g, points, radii, Color("755638"), 9)
	var end := points[-1]
	var axis := (end - points[-2]).normalized()
	var u := axis.cross(Vector3.UP).normalized()
	var v := u.cross(axis).normalized()
	var middle := g.vertex(end + axis * 0.002, axis, Color("bf9560"))
	for i in range(9):
		var a := TAU * float(i) / 9.0
		var b := TAU * float(i + 1) / 9.0
		var ia := g.vertex(end + (u * cos(a) + v * sin(a)) * radii[-1], axis, Color("ad8050"))
		var ib := g.vertex(end + (u * cos(b) + v * sin(b)) * radii[-1], axis, Color("ad8050"))
		g.triangle(middle, ia, ib)


func _color_flex(c: Color, y: float, flexible: bool) -> Color:
	return Color(c.r, c.g, c.b, clampf(y * 0.72, 0.0, 0.85) if flexible else 0.0)


func _tube(g: Geometry, points: PackedVector3Array, radii: PackedFloat32Array, color: Color, sides: int, flexible: bool = false) -> void:
	var first := g.points.size()
	for i in range(points.size()):
		var axis := (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized()
		var u := axis.cross(Vector3.UP).normalized()
		if u.length_squared() < 0.01:
			u = axis.cross(Vector3.RIGHT).normalized()
		var v := u.cross(axis).normalized()
		for j in range(sides):
			var a := TAU * float(j) / sides
			var n := u * cos(a) + v * sin(a)
			var p := points[i] + n * radii[i]
			g.vertex(p, n, _color_flex(color, p.y, flexible))
	for i in range(points.size() - 1):
		for j in range(sides):
			var a := first + i * sides + j
			var d := first + i * sides + (j + 1) % sides
			g.quad(a, d, d + sides, a + sides)


func _oval(g: Geometry, center: Vector3, radii: Vector3, basis: Basis, color: Color, flexible: bool, sides: int = 8, rings: int = 5) -> void:
	var first := g.points.size()
	for i in range(rings + 1):
		var phi := -PI * 0.5 + PI * float(i) / rings
		for j in range(sides):
			var theta := TAU * float(j) / sides
			var d := Vector3(cos(phi) * cos(theta), sin(phi), cos(phi) * sin(theta))
			var p := center + basis * (d * radii)
			var n := basis * Vector3(d.x / radii.x, d.y / radii.y, d.z / radii.z).normalized()
			var c := color.lerp(Color("d0ac68") if flexible else Color("a0a35b"), 0.10 * maxf(0.0, d.y))
			g.vertex(p, n, _color_flex(c, p.y, flexible))
	for i in range(rings):
		for j in range(sides):
			var a := first + i * sides + j
			var b := first + i * sides + (j + 1) % sides
			g.quad(a, b, b + sides, a + sides)


func _leaf_point(start: Vector3, axis: Vector3, side: Vector3, length: float, width: float, lift: float, arch: float, fold: float, t: float, u: float, upper: bool) -> Vector3:
	var shape := pow(maxf(0.0, sin(PI * t)), 0.72)
	var belly := (1.0 - u * u) * shape
	var p := start + axis * (length * t) + side * (width * shape * u)
	p.y += lift * t + arch * sin(PI * t) + fold * belly
	if not upper:
		p.y -= minf(0.028, width * 0.15) * belly
	return p


func _leaf(g: Geometry, start: Vector3, angle: float, length: float, width: float, lift: float, arch: float, color: Color) -> void:
	var axis := Vector3(cos(angle), 0.0, sin(angle))
	var side := Vector3(-sin(angle), 0.0, cos(angle))
	const LENGTH := 8
	const WIDTH := 6
	var fold := width * 0.31
	for upper in [true, false]:
		var first := g.points.size()
		for i in range(LENGTH + 1):
			var t := float(i) / LENGTH
			for j in range(WIDTH + 1):
				var u := -1.0 + 2.0 * float(j) / WIDTH
				var p := _leaf_point(start, axis, side, length, width, lift, arch, fold, t, u, upper)
				var tc := clampf(t, 0.002, 0.998)
				var du := _leaf_point(start, axis, side, length, width, lift, arch, fold, tc, minf(1.0, u + 0.001), upper) - _leaf_point(start, axis, side, length, width, lift, arch, fold, tc, maxf(-1.0, u - 0.001), upper)
				var dt := _leaf_point(start, axis, side, length, width, lift, arch, fold, minf(1.0, tc + 0.001), u, upper) - _leaf_point(start, axis, side, length, width, lift, arch, fold, maxf(0.0, tc - 0.001), u, upper)
				var n := du.cross(dt).normalized()
				if not upper:
					n = -n
				var c := color.lerp(Color("a6ad58"), 0.20 * absf(u)) if upper else color.darkened(0.18)
				g.vertex(p, n, _color_flex(c, p.y, true))
		for i in range(LENGTH):
			for j in range(WIDTH):
				var a := first + i * (WIDTH + 1) + j
				var b := a + WIDTH + 1
				if upper:
					g.quad(a, b, b + 1, a + 1)
				else:
					g.quad(a, a + 1, b + 1, b)

	# A raised midrib and paired short veins follow the folded upper surface.
	var mid := PackedVector3Array()
	var radii := PackedFloat32Array()
	for i in range(7):
		var t := 0.07 + 0.83 * float(i) / 6.0
		mid.append(_leaf_point(start, axis, side, length, width, lift, arch, fold, t, 0.0, true) + Vector3.UP * 0.004)
		radii.append(0.009 * (1.0 - t) + 0.002)
	_tube(g, mid, radii, Color("a2a456"), 5, true)
	for origin_t in [0.29, 0.50, 0.69]:
		for sign_side in [-1.0, 1.0]:
			var vein := PackedVector3Array()
			for j in range(4):
				var s := float(j) / 3.0
				vein.append(_leaf_point(start, axis, side, length, width, lift, arch, fold, origin_t + 0.16 * s, sign_side * 0.79 * s, true) + Vector3.UP * 0.003)
			_tube(g, vein, PackedFloat32Array([0.005, 0.004, 0.003, 0.001]), Color("92984d"), 4, true)


func _pocket(g: Geometry) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9362
	# Soft, irregular moss pads spread beneath the twig and settle into the soil.
	var pads := [
		Vector3(-1.79, 0.21, 0.11), Vector3(-1.35, 0.19, 0.22),
		Vector3(-0.29, 0.25, 0.17), Vector3(0.17, 0.27, 0.22),
		Vector3(1.35, 0.24, 0.19), Vector3(1.79, 0.22, 0.16)
	]
	for i in range(pads.size()):
		var p: Vector3 = pads[i]
		_moss_pad(g, Vector3(p.x, 0.0, p.z), Vector2(p.y, p.z * 0.82 + 0.13),
			0.22 + 0.025 * (i % 3), float(i) * 1.74, rng)
	# A cupped pocket of folded leaves behind the left end.
	for i in range(9):
		var a := TAU * float(i) / 9.0 + 0.18
		var base := Vector3(-1.64 + cos(a) * 0.09, 0.09, 0.31 + sin(a) * 0.05)
		_leaf(g, base, a, rng.randf_range(0.42, 0.64), rng.randf_range(0.13, 0.19),
			rng.randf_range(0.09, 0.22), rng.randf_range(0.05, 0.12),
			Color("6e843b") if i % 3 else Color("829344"))
	for i in range(5):
		var a := 0.35 + float(i) * 0.72
		_leaf(g, Vector3(0.02, 0.10, 0.22), a, 0.40 + 0.045 * i, 0.13,
			0.14, 0.10, Color("71863e") if i % 2 else Color("869448"))
	# A few fallen, dry husks nestle in the moss.
	for i in range(7):
		var p := Vector3(rng.randf_range(-1.98, -1.28), rng.randf_range(0.14, 0.21), rng.randf_range(0.15, 0.48))
		var rot := Basis(Quaternion(Vector3.UP, Vector3(0.85, 0.25, 0.36).normalized()))
		_oval(g, p, Vector3(0.035, 0.090, 0.031), rot, Color("b58b4b") if i % 2 else Color("c19b57"), true, 6, 4)
	# Little cream flowers grow in the open soil at the ends of the perch.
	_blossom(g, Vector3(-1.94, 0.0, -0.31), 0.27, -0.3)
	_blossom(g, Vector3(-1.61, 0.0, -0.36), 0.34, 0.7)
	_blossom(g, Vector3(1.71, 0.0, -0.35), 0.28, 1.4)


func _moss_point(center: Vector3, radii: Vector2, height: float, phase: float, r: float, a: float) -> Vector3:
	var edge := 1.0 + 0.10 * sin(3.0 * a + phase) + 0.05 * sin(5.0 * a - phase)
	var dome := pow(maxf(0.0, 1.0 - r * r), 0.72)
	var ripple := 1.0 + 0.05 * r * sin(4.0 * a + phase)
	return center + Vector3(radii.x * r * cos(a) * edge, -0.035 + height * dome * ripple, radii.y * r * sin(a) * edge)


func _moss_pad(g: Geometry, center: Vector3, radii: Vector2, height: float, phase: float, rng: RandomNumberGenerator) -> void:
	const RINGS := 7
	const SIDES := 18
	var first := g.points.size()
	for i in range(RINGS + 1):
		var r := sin(PI * 0.5 * float(i) / RINGS)
		for j in range(SIDES):
			var a := TAU * float(j) / SIDES
			var p := _moss_point(center, radii, height, phase, r, a)
			var slope := height * 1.44 * r * pow(maxf(0.015, 1.0 - r * r), -0.28)
			var n := Vector3(slope * cos(a) / radii.x, 1.0, slope * sin(a) / radii.y).normalized()
			var c := Color("60733a").lerp(Color("899a4d"), 0.50 + 0.23 * sin(a * 3.0 + phase) * r + 0.16 * (1.0 - r))
			g.vertex(p, n, _color_flex(c, p.y, false))
	for i in range(RINGS):
		for j in range(SIDES):
			var a := first + i * SIDES + j
			var b := first + i * SIDES + (j + 1) % SIDES
			g.quad(a, a + SIDES, b + SIDES, b)
	# Short forked tips catch light on the moss without hiding the wood.
	for i in range(18):
		var r := sqrt(rng.randf_range(0.04, 0.91))
		var a := rng.randf_range(0.0, TAU)
		var base := _moss_point(center, radii, height, phase, r, a)
		for leaf in range(3):
			var heading := a + TAU * float(leaf) / 3.0 + rng.randf_range(-0.2, 0.2)
			_moss_tip(g, base, heading, rng.randf_range(0.035, 0.065))


func _moss_tip(g: Geometry, base: Vector3, angle: float, height: float) -> void:
	var axis := Vector3(cos(angle), 0.0, sin(angle))
	var side := Vector3(-sin(angle), 0.0, cos(angle))
	var n := (-axis * 0.70 + Vector3.UP * 0.60).normalized()
	var first := g.points.size()
	for i in range(4):
		var t := float(i) / 3.0
		var p := base + Vector3.UP * (height * t) + axis * (0.035 * t * t)
		var w: float = 0.009 * [0.35, 1.0, 0.78, 0.06][i]
		var c := Color("667b3a").lerp(Color("a2a955"), t * 0.75)
		for j in range(3):
			var u := float(j) - 1.0
			var q := p + side * (w * u) + Vector3.UP * (0.003 * (1.0 - absf(u)))
			g.vertex(q, n, _color_flex(c, q.y, false))
	for i in range(3):
		for j in range(2):
			var a := first + i * 3 + j
			g.quad(a, a + 3, a + 4, a + 1)


func _blossom(g: Geometry, base: Vector3, height: float, turn: float) -> void:
	var head := base + Vector3(0.025 * cos(turn), height, 0.025 * sin(turn))
	_tube(g, PackedVector3Array([base, base.lerp(head, 0.48) + Vector3(0.008, 0.0, 0.0), head]),
		PackedFloat32Array([0.012, 0.010, 0.007]), Color("71843f"), 6, true)
	for leaf in range(2):
		_leaf(g, base + Vector3.UP * (0.055 + 0.022 * leaf), turn + leaf * PI,
			0.16, 0.040, 0.045, 0.025, Color("778d43"))
	for petal in range(5):
		var a := turn + TAU * float(petal) / 5.0
		var axis := Vector3(cos(a), 0.0, sin(a))
		var side := Vector3(-sin(a), 0.0, cos(a))
		var first := g.points.size()
		for i in range(7):
			var t := float(i) / 6.0
			var shape := pow(maxf(0.0, sin(PI * t)), 0.62) * (0.65 + 0.5 * t)
			for j in range(5):
				var u := float(j) * 0.5 - 1.0
				var p := head + axis * (0.112 * t) + side * (0.046 * shape * u)
				p.y += 0.030 * sin(PI * t * 0.78) + 0.012 * u * u * shape
				var n := (Vector3.UP - axis * (0.30 * cos(PI * t)) - side * (0.20 * u)).normalized()
				var c := Color("d5b967").lerp(Color("eee2bc"), smoothstep(0.05, 0.52, t))
				g.vertex(p, n, _color_flex(c, p.y, true))
		for i in range(6):
			for j in range(4):
				var p := first + i * 5 + j
				g.quad(p, p + 5, p + 6, p + 1)
	_oval(g, head + Vector3.UP * 0.022, Vector3(0.031, 0.022, 0.031), Basis.IDENTITY,
		Color("c89a43"), true, 8, 4)


func _bark_growth(g: Geometry) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 65184
	# Lichen gathers in sheltered patches, away from the two clean footholds.
	for cluster: Vector2 in [
		Vector2(-1.87, 2.32), Vector2(-0.51, 2.54),
		Vector2(0.59, 2.77), Vector2(1.86, 2.53)
	]:
		for j in range(3):
			var x := clampf(cluster.x + rng.randf_range(-0.10, 0.10), TWIG_MIN + 0.12, TWIG_MAX - 0.12)
			var a := cluster.y + rng.randf_range(-0.18, 0.18)
			_bark_patch(g, x, a, rng.randf_range(0.038, 0.073), rng.randf_range(0.095, 0.169), float(j) + x * 5.0)
		for j in range(8):
			var x := clampf(cluster.x + rng.randf_range(-0.17, 0.17), TWIG_MIN + 0.02, TWIG_MAX - 0.02)
			var a := cluster.y + rng.randf_range(-0.29, 0.29)
			var p := _twig_point(x, a)
			var dx := _twig_point(x + 0.001, a) - _twig_point(x - 0.001, a)
			var da := _twig_point(x, a + 0.001) - _twig_point(x, a - 0.001)
			var n := dx.cross(da).normalized()
			var frame := Basis(Quaternion(Vector3.UP, n))
			_oval(g, p + n * 0.010, Vector3(0.018, 0.008, 0.015), frame,
				Color("929455") if j % 2 else Color("a69a64"), false, 6, 3)


func _bark_patch(g: Geometry, x: float, angle: float, length: float, width: float, phase: float) -> void:
	const SIDES := 14
	const RINGS := 4
	var first := g.points.size()
	for i in range(RINGS + 1):
		var r := float(i) / RINGS
		for j in range(SIDES):
			var a := TAU * float(j) / SIDES
			var lobe := 1.0 + 0.17 * sin(3.0 * a + phase) + 0.08 * sin(5.0 * a)
			var xx := x + length * r * cos(a) * lobe
			var aa := angle + width * r * sin(a) * lobe
			var p := _twig_point(xx, aa)
			var dx := _twig_point(xx + 0.001, aa) - _twig_point(xx - 0.001, aa)
			var da := _twig_point(xx, aa + 0.001) - _twig_point(xx, aa - 0.001)
			var n := dx.cross(da).normalized()
			p += n * (0.004 + 0.016 * (1.0 - r * r))
			var c := Color("718343").lerp(Color("9a9b57"), 0.34 + 0.25 * sin(3.0 * a + phase) * r)
			g.vertex(p, n, _color_flex(c, p.y, false))
	for i in range(RINGS):
		for j in range(SIDES):
			var a := first + i * SIDES + j
			var b := first + i * SIDES + (j + 1) % SIDES
			g.quad(a, b, b + SIDES, a + SIDES)


func _foxtails(g: Geometry) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1448
	# Kept on the far side of the perch so both silhouettes remain readable.
	var clumps := PackedFloat32Array([-2.02, -1.78, -1.48, -0.87, -0.66, 0.92, 1.55, 1.88])
	for i in range(8):
		var x := clumps[i] + rng.randf_range(-0.035, 0.035)
		var z := rng.randf_range(0.59, 0.84) + (.18 if i in [3,4,5] else 0.)
		var h := rng.randf_range(0.57, 0.96)
		var lean := rng.randf_range(-0.18, 0.18)
		var base := Vector3(x, 0.01, z)
		var stem := PackedVector3Array()
		for j in range(5):
			var t := float(j) / 4.0
			stem.append(base + Vector3(lean * t * t, h * t, 0.055 * t * t))
		_tube(g, stem, PackedFloat32Array([0.018, 0.016, 0.013, 0.011, 0.008]), Color("899044"), 5, true)
		var tip := stem[-1]
		var axis := Vector3(lean * 1.6, 0.28, 0.04).normalized()
		var side := axis.cross(Vector3.RIGHT).normalized()
		var other := axis.cross(side).normalized()
		for row in range(4):
			var t := float(row) / 3.0
			for j in range(3):
				var a := TAU * float(j) / 3.0 + row * 0.85
				var out := side * cos(a) + other * sin(a)
				var p := tip + axis * (0.035 + 0.19 * t) + out * (0.035 * sin(PI * t) + 0.018)
				var seed_axis := (axis * 0.88 + out * 0.46).normalized()
				var seed_basis := Basis(Quaternion(Vector3.UP, seed_axis))
				_oval(g, p, Vector3(0.025, 0.055, 0.023), seed_basis,
					Color("b69a4d") if row % 2 else Color("c5a957"), true, 5, 3)
		var top := tip + axis * 0.26
		_tube(g, PackedVector3Array([tip + axis * 0.17, top, top + axis * 0.065]),
			PackedFloat32Array([0.009, 0.006, 0.001]), Color("c1a354"), 4, true)
		# One narrow, curved blade attaches to the lower stem.
		_leaf(g, stem[1], rng.randf_range(0.0, TAU), 0.26, 0.035, 0.13, 0.065, Color("889344"))

## The exposed crown stays bare where the feet land. Moss gathers beside
## those clearings, follows the bark ridges and trails a little over the lip.
func _velvet(g: Geometry) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 94913
	for strip: Vector4 in [Vector4(-1.99,-1.44,1.93,.46),
			Vector4(-.70,-.36,2.20,.46),Vector4(-.35,.21,2.54,.46),
			Vector4(.216,.68,2.17,.48),Vector4(1.40,1.94,1.84,.53)]:
		var first := g.points.size()
		var phase := strip.x*7.35
		for i in 17:
			var t := i/16.
			var x := lerpf(strip.x,strip.y,t)
			var edge := pow(maxf(.001,sin(t*PI)),.47)
			var a := strip.z+.18*sin(5.*t+phase)+.05*cos(23.*t)
			var breadth := strip.w*edge*(1.+.17*sin(t*21.+phase))
			for j in 7:
				var u := j/3.-1.
				var angle := a+u*breadth
				var at := _twig_point(x,angle)
				var along := (_twig_point(x+.002,angle)-_twig_point(x-.002,angle)).normalized()
				var side := (_twig_point(x,angle+.002)-_twig_point(x,angle-.002)).normalized()
				var up := along.cross(side).normalized()
				var rise := edge*(1.-u*u)
				var height := rise*(.039+.011*sin(2.*i+3.*j+phase)+rng.randf_range(-.005,.008))-.007
				var face := (up+side*(u*.57)+along*rng.randf_range(-.16,.16)).normalized()
				var tint := Color("465228").lerp(Color("97ab49"),clampf(rise*.88+rng.randf_range(-.17,.14),.0,1.))
				g.vertex(at+up*height,face,_color_flex(tint,0.,false))
		for i in 16:
			for j in 6:
				var k := first+i*7+j
				g.quad(k,k+1,k+8,k+7)
		for blade in 59:
			var k := first+7*rng.randi_range(2,14)+rng.randi_range(1,5)
			var n := g.normals[k]
			var p := g.points[k]-n*.004
			var dir := (n+Vector3(rng.randf_range(-.36,.36),0.,rng.randf_range(-.36,.36))).normalized()
			var tip := p+dir*rng.randf_range(.014,.039)
			var axis := Vector3.RIGHT.rotated(Vector3.UP,rng.randf_range(.0,TAU))
			var span := dir.cross(axis).normalized()*.005
			var face := dir.cross(span).normalized()
			var leaf := _color_flex(Color("81943f"),0.,false)
			var light := _color_flex(Color("bac75c"),0.,false)
			var ia := g.vertex(p-span*.7,face,leaf)
			g.vertex(p+span*.7,face,leaf)
			g.vertex(tip+span,face,light)
			g.vertex(tip-span*.47,face,light)
			g.quad(ia,ia+1,ia+2,ia+3)
			if blade%12==0:
				var head := tip+dir*.048+Vector3(.016,0,0)
				_tube(g,PackedVector3Array([p,tip,head]),PackedFloat32Array([.004,.003,.002]),Color("928331"),4)
				_oval(g,head,Vector3(.007,.014,.007),Basis(Quaternion(Vector3.UP,dir)),Color("c3a349"),false,5,3)
