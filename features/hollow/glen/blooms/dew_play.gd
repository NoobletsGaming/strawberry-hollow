extends Node3D
## Close-up, glen-local pollen and dew. The caller advances this view. It has
## no world clock, collision, inventory or gameplay random state.

const GRAINS := 24
const DROPS := 36
const GRAIN_SHADER := """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://levels/act_i/layout/first_clover/wood.gdshaderinc"
varying vec3 p;
varying vec3 tint;
varying vec3 wood;
void vertex() {
	p = VERTEX;
	tint = COLOR.rgb;
	wood = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz * 5.0;
}
void fragment() {
	float rib = 0.5 + 0.5 * cos(p.y * 29.0 + sin(p.x * 9.0));
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.3);
	vec3 dye = tint * (0.91 + 0.10 * rib);
	ALBEDO = underwood(dye, break_light(wood, TIME));
	ROUGHNESS = 0.62;
	SPECULAR = 0.24;
	EMISSION = dye * (0.045 + 0.085 * edge);
}
"""
const DEW_SHADER := """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://levels/act_i/layout/first_clover/wood.gdshaderinc"
varying vec3 tint;
varying vec3 wood;
void vertex() {
	tint = COLOR.rgb;
	wood = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz * 5.0;
}
void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.8);
	float shine = pow(max(0.0, dot(normalize(NORMAL),
		normalize(VIEW + vec3(-0.40, 0.70, 0.24)))), 32.0);
	ALBEDO = underwood(mix(tint * 0.71, vec3(0.78, 0.91, 0.72), 0.36 * rim + 0.25 * shine),
		break_light(wood, TIME));
	ROUGHNESS = 0.19;
	SPECULAR = 0.48;
	EMISSION = vec3(0.20, 0.26, 0.15) * rim + vec3(0.58, 0.65, 0.43) * shine * 0.42;
}
"""

class Particle extends RefCounted:
	var active := false
	var age := 0.0
	var delay := 0.0
	var travel := 0.0
	var rest := 0.0
	var fade := 0.0
	var start := Vector3.ZERO
	var end := Vector3.ZERO
	var arc := 0.0
	var size := 0.0
	var spin := 0.0
	var colour := Color.WHITE
	var bead := false

static var _grain_mesh: ArrayMesh
static var _drop_mesh: ArrayMesh
static var _grain_mat: ShaderMaterial
static var _drop_mat: ShaderMaterial

var _grains: Array[Particle] = []
var _drops: Array[Particle] = []
var _grain_view: MultiMeshInstance3D
var _drop_view: MultiMeshInstance3D
var _ready_fx := false
var _live := 0
var _burst := 0


func setup() -> void:
	if _ready_fx:
		return
	_ready_fx = true
	if _grain_mesh == null:
		_grain_mesh = _shape(false)
		_drop_mesh = _shape(true)
		_grain_mat = _material(GRAIN_SHADER)
		_drop_mat = _material(DEW_SHADER)
	_grain_view = _view(_grain_mesh, _grain_mat, GRAINS, "Pollen")
	_drop_view = _view(_drop_mesh, _drop_mat, DROPS, "Dew")
	for i in GRAINS:
		_grains.append(Particle.new())
	for i in DROPS:
		_drops.append(Particle.new())


static func _material(code: String) -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = code
	var material := ShaderMaterial.new()
	material.shader = shader
	return material


func _view(mesh: ArrayMesh, material: ShaderMaterial, count: int, title: String) -> MultiMeshInstance3D:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = mesh
	batch.instance_count = count
	batch.visible_instance_count = 0
	var view := MultiMeshInstance3D.new()
	view.name = title
	view.multimesh = batch
	view.material_override = material
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)
	return view


func puff(point: Vector3, colour: Color, force: float = 1.0) -> void:
	if not _ready_fx or not point.is_finite() or not is_finite(force) or force <= 0.0:
		return
	var strength := clampf(force, 0.15, 1.5)
	_burst += 1
	var count := clampi(roundi(6.0 * strength), 2, 9)
	for i in count:
		var p := _claim(_grains)
		if p == null:
			break
		var a := _angle(i, point)
		var r := (0.10 + 0.13 * _hash(i + 11, point)) * strength
		var dir := Vector3(cos(a), 0.0, sin(a))
		p.start = point + dir * 0.009
		p.end = point + dir * r + Vector3.UP * (0.012 - 0.075 * _hash(i + 21, point))
		p.arc = (0.055 + 0.055 * _hash(i + 31, point)) * strength
		p.delay = i * 0.018
		p.travel = 0.53 + 0.26 * _hash(i + 41, point)
		p.rest = 0.0
		p.fade = 0.0
		p.size = (0.011 + 0.008 * _hash(i + 51, point)) * sqrt(strength)
		p.spin = a
		p.colour = colour.lerp(Color("f5cd83"), 0.35 + 0.38 * _hash(i + 61, point)).srgb_to_linear()
		p.bead = false
		p.age = 0.0
		p.active = true
		_live += 1


func shower(point: Vector3, toward: Vector3) -> void:
	if not _ready_fx or not point.is_finite() or not toward.is_finite():
		return
	_burst += 1
	var reach := (toward - point).limit_length(1.12)
	if reach.length() < 0.20:
		reach = Vector3(0.0, -0.08, 0.53)
	var sideways := Vector3.UP.cross(reach).normalized()
	if sideways.is_zero_approx():
		sideways = Vector3.RIGHT
	for i in 13:
		var p := _claim(_drops)
		if p == null:
			break
		var a := _angle(i, point)
		var dir := Vector3(cos(a), 0.0, sin(a))
		var on_leaf := i >= 8
		p.start = point + dir * 0.014
		if on_leaf:
			# Nearby foliage catches a few drops close to the flower.
			p.end = point + dir * (0.13 + 0.19 * _hash(i + 3, point))
			p.end.y -= 0.08 + 0.11 * _hash(i + 13, point)
		else:
			var spread := (float(i) / 7.0 - 0.5) * 0.20
			p.end = point + reach * (0.79 + 0.21 * _hash(i + 3, point))
			p.end += sideways * spread + Vector3.UP * (0.06 * sin(a))
		p.arc = (0.10 if on_leaf else 0.15) + 0.10 * _hash(i + 23, point)
		p.delay = i * 0.025
		p.travel = (0.48 if on_leaf else 0.56) + 0.17 * _hash(i + 33, point)
		p.rest = 1.05 + 0.62 * _hash(i + 43, point) if on_leaf else 0.12
		p.fade = 0.52 if on_leaf else 0.30
		p.size = 0.014 + 0.010 * _hash(i + 53, point)
		p.spin = a
		p.colour = Color("b3dbca").lerp(Color("dfdfb0"), 0.22 * _hash(i + 63, point)).srgb_to_linear()
		p.bead = on_leaf
		p.age = 0.0
		p.active = true
		_live += 1


static func _claim(pool: Array[Particle]) -> Particle:
	for particle in pool:
		if not particle.active:
			return particle
	return null


func _angle(i: int, point: Vector3) -> float:
	return i * 2.39996 + _burst * 0.67 + point.x * 0.83 + point.z * 0.37


static func _hash(i: int, point: Vector3) -> float:
	return fposmod(sin(float(i) * 12.9898 + point.x * 4.31 + point.z * 9.17) * 43758.5453, 1.0)


func advance(delta: float) -> void:
	if not _ready_fx or _live == 0 or delta <= 0.0 or not is_finite(delta):
		return
	_live = 0
	_live += _update(_grains, _grain_view.multimesh, delta)
	_live += _update(_drops, _drop_view.multimesh, delta)


func _update(pool: Array[Particle], batch: MultiMesh, delta: float) -> int:
	var live := 0
	var drawn := 0
	var bounds := AABB()
	for p in pool:
		if not p.active:
			continue
		p.age += delta
		var t := p.age - p.delay
		var total := p.travel + p.rest + p.fade
		if t >= total:
			p.active = false
			continue
		live += 1
		if t < 0.0:
			continue
		var u := clampf(t / p.travel, 0.0, 1.0)
		var pos := p.start.lerp(p.end, u) + Vector3.UP * (4.0 * p.arc * u * (1.0 - u))
		var scale := p.size
		var basis := Basis.IDENTITY
		var stretch := Vector3.ONE
		if p.fade > 0.0:
			scale *= 1.0 - smoothstep(p.travel + p.rest, total, t)
			scale *= smoothstep(0.0, 0.045, t)
			var velocity := p.end - p.start + Vector3.UP * (4.0 * p.arc * (1.0 - 2.0 * u))
			if u < 1.0 and velocity.length_squared() > 0.00001:
				basis = Basis(Quaternion(Vector3.UP, -velocity.normalized()))
				stretch.y = 1.22
			elif p.bead:
				stretch.y = 0.78
		else:
			scale *= smoothstep(0.0, 0.14, u) * (1.0 - smoothstep(0.48, 1.0, u))
			basis = Basis(Vector3.UP, p.spin + u * 2.0) * Basis(Vector3.RIGHT, p.spin * 0.7)
			stretch = Vector3(0.78, 1.10, 0.78)
		if scale <= 0.0001:
			continue
		batch.set_instance_transform(drawn, Transform3D(basis.scaled_local(stretch * scale), pos))
		batch.set_instance_color(drawn, p.colour)
		var box := AABB(pos - Vector3.ONE * 0.05, Vector3.ONE * 0.10)
		bounds = box if drawn == 0 else bounds.merge(box)
		drawn += 1
	batch.visible_instance_count = drawn
	if drawn > 0:
		batch.custom_aabb = bounds
	return live


static func _shape(water: bool) -> ArrayMesh:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	var sides := 10
	var rows := 8
	for i in rows + 1:
		var t := float(i) / rows
		var radius := _radius(t, water)
		var slope := (_radius(minf(1.0, t + 0.001), water) - _radius(maxf(0.0, t - 0.001), water)) / 0.002
		for j in sides:
			var a := TAU * j / sides
			points.append(Vector3(cos(a) * radius, t - 0.5, sin(a) * radius))
			var n := Vector3(cos(a), -slope, sin(a)).normalized()
			if i == 0:
				n = Vector3.DOWN
			elif i == rows:
				n = Vector3.UP
			normals.append(n)
			if i > 0:
				var first := (i - 1) * sides
				var a0 := first + j
				var b0 := first + (j + 1) % sides
				indices.append_array(PackedInt32Array([a0, b0, a0 + sides, a0 + sides, b0, b0 + sides]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _radius(t: float, water: bool) -> float:
	var r := 0.5 * pow(maxf(0.00001, sin(PI * t)), 0.72 if water else 0.88)
	return r * (1.24 - 0.64 * t) if water else r
