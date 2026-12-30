extends Node3D
## A shallow morning runnel across the west walk. Mount at the glen origin.
## All positions, including splash positions, are in the route's local frame.

const CENTER := Vector3(35.6, 2.20, -35.4)
const SCULPT := preload("res://features/hollow/glen/land/sculpt.gd")
const MOSS := preload("res://features/hollow/glen/land/moss.gdshader")
const LEAF := preload("res://features/hollow/glen/land/leaf.gdshader")
const WATER := preload("res://features/hollow/glen/land/puddle.gdshader")
const BED := preload("res://features/hollow/glen/land/puddle_bed.gdshader")
const WAVE_COUNT := 4
const DROP_COUNT := 12
const WAVE_LIFE := 1.35

var _water: ShaderMaterial
var _drops: MultiMesh
var _waves: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()
var _next_wave := 0
var _ambient_in := 3.4
var _built := false

static func centre() -> Vector3:
	return CENTER

## Matches the water shader's shoreline, including the narrow ends of the runnel.
static func _distance(p: Vector2) -> float:
	var e := p / Vector2(0.95, 0.61)
	var a := atan2(e.y, e.x) if e.length_squared() > 0.00000001 else 0.0
	var pool := (e.length() - 1.0 - 0.045 * sin(5.0 * a + 0.4) - 0.030 * cos(9.0 * a)) * 0.61
	var z := clampf(p.y, -1.50, 0.72)
	var x := 0.20 * sin(z * 2.6) + 0.11 * sin(z * 4.7 + 0.5) + 0.34 * z
	var width := (0.14 + 0.025 * cos(z * 3.0)) * lerpf(1.0, 0.36, smoothstep(0.56, 1.50, absf(z)))
	var channel := Vector2(p.x - x, p.y - z).length() - width
	return minf(pool, channel)

## Foot positions outside the floor or the shallow water do not make a splash.
static func contains(p: Vector3) -> bool:
	if not p.is_finite() or absf(p.y - CENTER.y) > 0.55:
		return false
	return _distance(Vector2(p.x - CENTER.x, p.z - CENTER.z)) <= 0.0

func setup() -> void:
	if _built:
		return
	_built = true
	_rng.seed = 765409
	var plane := PlaneMesh.new()
	plane.size = Vector2(2.5, 3.95)
	var bed := ShaderMaterial.new()
	bed.shader = BED
	bed.render_priority = -2
	_plane(plane, bed, CENTER + Vector3.UP * 0.010, "DampEarth")
	_water = ShaderMaterial.new()
	_water.shader = WATER
	_plane(plane, _water, CENTER + Vector3.UP * 0.020, "MorningWater")
	_dress()
	_make_beads()
	_make_drops()
	for i in WAVE_COUNT:
		_waves.append({"point": Vector2.ZERO, "age": WAVE_LIFE, "strength": 0.0,
			"velocity": PackedVector3Array(), "size": PackedFloat32Array()})
	advance(0.0, 8.0, 0)

func _plane(plane: PlaneMesh, material: Material, at: Vector3, label: String) -> void:
	var item := MeshInstance3D.new()
	item.name = label
	item.mesh = plane
	item.material_override = material
	item.position = at
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(item)

## A footstep can call this on entering the water. It is safe to call outside it.
func splash(p: Vector3, strength := 1.0) -> bool:
	if not _built or not contains(p):
		return false
	var force := clampf(strength, 0.10, 1.40)
	var velocity := PackedVector3Array()
	var sizes := PackedFloat32Array()
	for i in DROP_COUNT:
		var a := TAU * (float(i) + _rng.randf_range(-0.3, 0.3)) / DROP_COUNT
		var speed := _rng.randf_range(0.28, 0.90) * force
		velocity.append(Vector3(cos(a) * speed, _rng.randf_range(0.74, 1.40) * sqrt(force), sin(a) * speed))
		sizes.append(_rng.randf_range(0.52, 1.15) * sqrt(force))
	_waves[_next_wave] = {"point": Vector2(p.x - CENTER.x, p.z - CENTER.z), "age": 0.0,
		"strength": force, "velocity": velocity, "size": sizes}
	_next_wave = (_next_wave + 1) % WAVE_COUNT
	return true

## Advance the waves and the quiet, occasional morning drips.
func advance(delta: float, hour: float, season: int) -> void:
	if not _built:
		return
	var dt := maxf(delta, 0.0)
	_ambient_in -= dt
	if _ambient_in <= 0.0:
		_ambient_in = _rng.randf_range(4.0, 7.0)
		if hour >= 5.0 and hour < 11.5:
			var at := CENTER + Vector3(_rng.randf_range(-0.45, 0.45), 0.02, _rng.randf_range(-0.25, 0.25))
			splash(at, 0.24)
	_water.set_shader_parameter("morning", 1.0 - smoothstep(9.0, 15.0, hour))
	var dry := smoothstep(10.5, 16.0, hour) * 0.30
	_water.set_shader_parameter("wetness", 1.0 - dry - (0.05 if season == 3 else 0.0))
	for i in WAVE_COUNT:
		var wave: Dictionary = _waves[i]
		var age := minf(float(wave.age) + dt, WAVE_LIFE)
		wave.age = age
		var point: Vector2 = wave.point
		var power := float(wave.strength) if age < WAVE_LIFE else 0.0
		_water.set_shader_parameter("wave%d" % i, Vector4(point.x, point.y, age / WAVE_LIFE, power))
		_update_drops(i, wave, power)

func _make_drops() -> void:
	var drop := SphereMesh.new()
	drop.radius = 0.012
	drop.height = 0.030
	drop.radial_segments = 8
	drop.rings = 4
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color("a4d2bd")
	paint.roughness = 0.18
	paint.metallic = 0.12
	drop.material = paint
	_drops = MultiMesh.new()
	_drops.transform_format = MultiMesh.TRANSFORM_3D
	_drops.mesh = drop
	_drops.instance_count = WAVE_COUNT * DROP_COUNT
	var item := MultiMeshInstance3D.new()
	item.name = "WaterDrops"
	item.multimesh = _drops
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(item)

func _update_drops(slot: int, wave: Dictionary, power: float) -> void:
	var point: Vector2 = wave.point
	var velocity: PackedVector3Array = wave.velocity
	var sizes: PackedFloat32Array = wave.size
	var t := float(wave.age)
	for j in DROP_COUNT:
		var transform := Transform3D(Basis.IDENTITY, Vector3(0.0, -100.0, 0.0))
		if power > 0.0 and j < velocity.size():
			var v := velocity[j]
			var y := v.y * t - 4.9 * t * t
			if y > 0.0:
				var at := CENTER + Vector3(point.x + v.x * t, 0.024 + y, point.y + v.z * t)
				var s := sizes[j]
				transform = Transform3D(Basis.from_scale(Vector3(s, s * 1.18, s)), at)
		_drops.set_instance_transform(slot * DROP_COUNT + j, transform)

## Small cushions and shoots sit outside the wet edge, with no collision.
func _dress() -> void:
	var sculpt := SCULPT.new()
	var lime := Color("89a93c").srgb_to_linear()
	var shade := Color("5d8a33").srgb_to_linear()
	# Moss grows in overlapping patches along the lip, with room for open mud.
	for i in 10:
		var a := float(i) * TAU / 10.0 + _rng.randf_range(-0.12, 0.12)
		var centre := Vector2(cos(a) * 0.95, sin(a) * 0.61) * _rng.randf_range(1.17, 1.32)
		var tangent := Vector2(-sin(a), cos(a))
		for j in 3:
			var q := centre + tangent * (float(j) - 1.0) * 0.115
			if _distance(q) < 0.015:
				continue
			var at := CENTER + Vector3(q.x, -0.012, q.y)
			var size := _rng.randf_range(0.10, 0.19)
			sculpt.cushion(at, Vector2(size, size * _rng.randf_range(0.68, 1.05)),
				_rng.randf_range(0.038, 0.072), float(i * 3 + j))
			if j == 1 and i % 2 == 0:
				sculpt.tuft(at + Vector3.UP * 0.041, _rng.randf_range(0.08, 0.14), a, shade.lerp(lime, _rng.randf()))
	for i in 10:
		var z := lerpf(-1.55, 0.79, float(i) / 9.0)
		var x := 0.20 * sin(z * 2.6) + 0.11 * sin(z * 4.7 + 0.5) + 0.34 * z
		var q := Vector2(x + (0.25 if i % 2 == 0 else -0.25), z)
		if _distance(q) < 0.015:
			continue
		var at := CENTER + Vector3(q.x, -0.012, q.y)
		sculpt.cushion(at, Vector2(0.11, 0.15), 0.042, float(i))
		if i % 2 == 0:
			sculpt.tuft(at + Vector3.UP * 0.025, 0.095, float(i), shade.lerp(lime, _rng.randf()))
	var moss := ShaderMaterial.new()
	moss.shader = MOSS
	moss.set_shader_parameter("cushions", true)
	var leaves := ShaderMaterial.new()
	leaves.shader = LEAF
	var stone := StandardMaterial3D.new()
	stone.vertex_color_use_as_albedo = true
	stone.cull_mode = BaseMaterial3D.CULL_DISABLED
	stone.roughness = 0.86
	for pair: Array in [[sculpt.moss, moss, "WetMoss"], [sculpt.herbs, leaves, "EdgeShoots"], [sculpt.stone, stone, "ShoreGrains"]]:
		var surface = pair[0]
		if surface.count == 0:
			continue
		var item := MeshInstance3D.new()
		item.name = pair[2]
		item.mesh = surface.finish(pair[1])
		item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(item)

## Small beads catch the light along the damp edge.
func _make_beads() -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 0.014
	mesh.height = 0.025
	mesh.radial_segments = 8
	mesh.rings = 4
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color("a6c18a")
	paint.roughness = 0.12
	paint.metallic = 0.22
	mesh.material = paint
	var beads := MultiMesh.new()
	beads.transform_format = MultiMesh.TRANSFORM_3D
	beads.mesh = mesh
	beads.instance_count = 22
	for i in beads.instance_count:
		var a := float(i) * 2.39996
		var q := Vector2(cos(a) * 0.95, sin(a) * 0.61) * _rng.randf_range(0.99, 1.10)
		var at := CENTER + Vector3(q.x, 0.026, q.y)
		var s := _rng.randf_range(0.65, 1.75)
		beads.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(s, s * 0.64, s)), at))
	var item := MultiMeshInstance3D.new()
	item.name = "DewAtTheEdge"
	item.multimesh = beads
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(item)
