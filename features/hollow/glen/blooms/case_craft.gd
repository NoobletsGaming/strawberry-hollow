extends RefCounted
## Small, batched pieces of carved wood, paper, enamel and brass. Geometry is
## authored in metres, with explicit normals at the rounded edges.

const WOOD := 0.0
const BARK := 0.25
const ENAMEL := 0.50
const PAPER := 0.75
const BRASS := 1.0
const SHADE := """
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://levels/act_i/layout/first_clover/wood.gdshaderinc"
varying vec3 local_p;
varying vec3 world_p;
void vertex() {
	local_p = VERTEX;
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	float kind = COLOR.a;
	float sun = break_light(world_p * 5.0, TIME);
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.4);
	vec3 dye = COLOR.rgb;
	float rough = 0.74;
	float metal = 0.0;
	if (kind < 0.12) {
		vec2 q = vec2(local_p.x * 2.8, local_p.z * 19.0 + local_p.y * 31.0);
		float warp = tuft(q * 0.54) * 2.0 + tuft(q * 1.7) * 0.35;
		float grain = sin(q.y * 12.0 + warp * 7.0 + q.x * 2.0);
		float fine = 1.0 - smoothstep(0.02, 0.12, length(fwidth(q)));
		dye *= 0.85 + 0.22 * tuft(q * 1.3 + warp) + 0.052 * grain * fine;
		dye += vec3(0.030, 0.016, 0.004) * edge;
	} else if (kind < 0.38) {
		vec2 q = vec2((local_p.x + 0.83 * local_p.z) * 33.0, local_p.y * 4.0);
		dye *= 0.73 + 0.45 * tuft(q + tuft(q * 0.63));
		rough = 0.94;
	} else if (kind < 0.63) {
		dye += vec3(0.027, 0.029, 0.017) * edge;
		rough = 0.37;
	} else if (kind < 0.87) {
		vec2 q = local_p.xz * 92.0 + local_p.y * vec2(7.0, 13.0);
		float fine = 1.0 - smoothstep(0.02, 0.14, length(fwidth(q)));
		dye *= 0.97 + 0.08 * (tuft(q) - 0.5) * fine;
		rough = 0.91;
	} else {
		rough = 0.38;
		metal = 0.53;
	}
	ALBEDO = underwood(dye, sun);
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = 0.23;
	EMISSION = dye * (0.022 + 0.024 * edge);
}
"""

static var _material: ShaderMaterial
var _tool := SurfaceTool.new()
var _count := 0


static func material() -> ShaderMaterial:
	if _material == null:
		var shader := Shader.new()
		shader.code = SHADE
		_material = ShaderMaterial.new()
		_material.shader = shader
	return _material


func _init() -> void:
	_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	_tool.set_material(material())


func point(p: Vector3, normal: Vector3, colour: Color, kind: float) -> int:
	var c := colour.srgb_to_linear()
	_tool.set_color(Color(c.r, c.g, c.b, kind))
	_tool.set_normal(normal.normalized())
	_tool.add_vertex(p)
	var id := _count
	_count += 1
	return id


func triangle(a: int, b: int, c: int) -> void:
	_tool.add_index(a)
	_tool.add_index(b)
	_tool.add_index(c)


func join(first: int, second: int, count: int) -> void:
	for j in count:
		var k := (j + 1) % count
		triangle(first + j, first + k, second + j)
		triangle(second + j, first + k, second + k)


func box(center: Vector3, size: Vector3, radius: float, colour: Color, kind := WOOD) -> void:
	var half := size * 0.5
	var r := minf(radius, minf(half.x, minf(half.y, half.z)) * 0.93)
	r = maxf(r, 0.0002)
	var ys := [-half.y, -half.y + r * 0.293, -half.y + r, half.y - r, half.y - r * 0.293, half.y]
	var insets := [r, r * 0.293, 0.0, 0.0, r * 0.293, r]
	var ny := [-1.0, -0.707, 0.0, 0.0, 0.707, 1.0]
	var signs := [Vector2(1, 1), Vector2(-1, 1), Vector2(-1, -1), Vector2(1, -1)]
	var sides := 24
	var first := _count
	for row in 6:
		var start := _count
		for corner in 4:
			var sign: Vector2 = signs[corner]
			for j in 6:
				var a := (float(corner) + float(j) / 5.0) * PI * 0.5
				var cx := sign.x * (half.x - r)
				var cz := sign.y * (half.z - r)
				var p := center + Vector3(cx + cos(a) * (r - insets[row]), ys[row],
					cz + sin(a) * (r - insets[row]))
				var h := sqrt(maxf(0.0, 1.0 - float(ny[row]) * float(ny[row])))
				point(p, Vector3(cos(a) * h, ny[row], sin(a) * h), colour, kind)
		if row > 0:
			join(start - sides, start, sides)
	# Separate cap vertices preserve the broad, quiet planes of the lid.
	for top in [false, true]:
		var y: float = half.y if top else -half.y
		var normal := Vector3.UP if top else Vector3.DOWN
		var mid := point(center + Vector3.UP * y, normal, colour, kind)
		var ring := _count
		for corner in 4:
			var sign: Vector2 = signs[corner]
			for j in 6:
				var a := (float(corner) + float(j) / 5.0) * PI * 0.5
				var p := center + Vector3(sign.x * (half.x - r), y, sign.y * (half.z - r))
				p += Vector3(cos(a), 0.0, sin(a)) * 0.0002
				point(p, normal, colour, kind)
		for j in sides:
			var k := (j + 1) % sides
			if top:
				triangle(mid, ring + j, ring + k)
			else:
				triangle(mid, ring + k, ring + j)


func oval(center: Vector3, radii: Vector3, colour: Color, kind: float, basis := Basis.IDENTITY) -> void:
	var sides := 12
	var rows := 8
	for i in rows + 1:
		var v := PI * float(i) / rows
		var start := _count
		for j in sides:
			var a := TAU * j / sides
			var q := Vector3(cos(a) * maxf(0.001, sin(v)), -cos(v), sin(a) * maxf(0.001, sin(v)))
			var normal := Vector3(q.x / radii.x, q.y / radii.y, q.z / radii.z)
			point(center + basis * (q * radii), basis * normal.normalized(), colour, kind)
		if i > 0:
			join(start - sides, start, sides)


func tube(path: Array, radii: Array, colour: Color, kind: float, sides := 8) -> void:
	var across := Vector3.RIGHT
	for i in path.size():
		var a: Vector3 = path[maxi(0, i - 1)]
		var b: Vector3 = path[mini(path.size() - 1, i + 1)]
		var axis := (b - a).normalized()
		across = across.slide(axis).normalized()
		if across.is_zero_approx():
			across = Vector3.BACK.slide(axis).normalized()
		var side := across.cross(axis).normalized()
		var r := float(radii[mini(i, radii.size() - 1)])
		var start := _count
		for j in sides:
			var t := TAU * j / sides
			var n := across * cos(t) + side * sin(t)
			point(path[i] + n * r, n, colour, kind)
		if i > 0:
			join(start - sides, start, sides)


func loop(center: Vector3, x: Vector3, z: Vector3, radius: float, colour: Color, kind: float) -> void:
	var path := []
	for i in 25:
		var a := TAU * i / 24.0
		path.append(center + x * cos(a) + z * sin(a))
	tube(path, [radius], colour, kind, 6)


func face(a: Vector3, b: Vector3, c: Vector3, colour: Color, kind: float) -> void:
	var normal := (c - a).cross(b - a).normalized()
	var i := point(a, normal, colour, kind)
	point(b, normal, colour, kind)
	point(c, normal, colour, kind)
	triangle(i, i + 1, i + 2)


func star(center: Vector3, radius: float, basis: Basis, colour: Color, kind: float) -> void:
	var outline := []
	for i in 10:
		var a := TAU * i / 10.0 - PI * 0.5
		var r := radius * (1.0 if i % 2 == 0 else 0.45)
		outline.append(center + basis * Vector3(cos(a) * r, 0.0, sin(a) * r))
	var peak := center + basis * Vector3.UP * radius * 0.13
	for i in 10:
		face(peak, outline[i], outline[(i + 1) % 10], colour, kind)


func finish() -> ArrayMesh:
	return _tool.commit()
