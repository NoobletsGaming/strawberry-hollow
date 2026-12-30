extends Node3D
## Transient, bank-local soil displaced by the slide and landing. The caller
## supplies the posed support point, never a body origin or a screen position.

const TRACE := preload("res://features/hollow/bank/earth_contact.gdshader")
const MAX_STAMPS := 16
const MAX_CHIPS := 48
const FLOOR_Y := 0.001 # WoodlandFloor is 0.10 cm in the 20x bank frame.
const CARVING := Vector2(-0.713, 0.095)
const SEED := 23091
const SLIDE_CENTRES := [-5.25, -3.75, -2.25]

var _height: Callable
var _trace: MultiMesh
var _chips: MultiMesh
var _trace_material: ShaderMaterial
var _rng := RandomNumberGenerator.new()
var _last := Vector3.INF
var _last_time := -1.0
var _time := -1.0
var _stamps := 0
var _zones := 0
var _landing := false
var _flying: Array[Dictionary] = []


## Add this node to BankSlope first. Height takes bank-local X and Z.
func mount(height: Callable) -> bool:
	if not height.is_valid() or _height.is_valid():
		return false
	_height = height
	_trace_material = ShaderMaterial.new()
	_trace_material.shader = TRACE
	var bank := get_parent() as Node3D
	_trace_material.set_shader_parameter(&"bank_inverse", bank.global_transform.affine_inverse() if bank else Transform3D.IDENTITY)
	_trace = _batch("SoilScuffs", _scuff_mesh(), _trace_material, MAX_STAMPS, true)
	var clay := StandardMaterial3D.new()
	clay.albedo_color = Color.WHITE
	clay.vertex_color_use_as_albedo = true
	clay.roughness = 0.98
	clay.metallic_specular = 0.0
	_chips = _batch("FallingLoam", _chip_mesh(), clay, MAX_CHIPS, false)
	reset()
	return true


func _batch(label: String, shape: Mesh, material: Material, capacity: int, custom: bool) -> MultiMesh:
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = custom
	# Colors must be enabled before allocating the instance buffer.
	batch.use_colors = not custom
	batch.mesh = shape
	batch.instance_count = capacity
	batch.visible_instance_count = 0
	batch.custom_aabb = AABB(Vector3(-6.8, -0.5, -1.3), Vector3(7.7, 3.5, 2.6))
	var draw := MultiMeshInstance3D.new()
	draw.name = label
	draw.multimesh = batch
	draw.material_override = material
	draw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(draw)
	return batch


func reset() -> void:
	_last = Vector3.INF
	_last_time = -1.0
	_time = -1.0
	_stamps = 0
	_zones = 0
	_landing = false
	_flying.clear()
	_rng.seed = SEED
	if _trace:
		_trace.visible_instance_count = 0
	if _chips:
		_chips.visible_instance_count = 0
	if _trace_material:
		_trace_material.set_shader_parameter(&"elapsed", 0.0)


## The hand, sigil, and standing recovery leave no fresh marks.
static func wants_contact(t: float) -> bool:
	return (t >= 0.10 and t <= 1.80) or (t >= 4.95 and t <= 6.10)


## Point is in BankSlope coordinates. Actor scale is the scene's 20x to 1x
## scale, not the bank transform. INF represents no support this frame.
func advance(t: float, contact := Vector3.INF, actor_scale := 20.0) -> void:
	if not _trace or not is_finite(t):
		return
	if _time >= 0.0 and t < _time - 0.0001:
		reset()
	_time = t
	_trace_material.set_shader_parameter(&"elapsed", t)
	var size := clampf(actor_scale / 20.0, 0.05, 1.0) if is_finite(actor_scale) else 0.0
	var usable := wants_contact(t) and size > 0.0 and contact.is_finite()
	if usable:
		usable = contact.x >= -6.45 and contact.x <= 0.5 and absf(contact.z) < 1.0
	if usable:
		var floor_y := _surface(contact.x, contact.z)
		usable = is_finite(floor_y) and absf(contact.y - floor_y) <= 0.035 * size + 0.0003
	if not usable:
		_last = Vector3.INF
		_last_time = -1.0
	else:
		_sample(t, contact, size)
	_update_chips(t)


func _surface(x: float, z: float) -> float:
	var h := float(_height.call(x, z))
	return maxf(FLOOR_Y, h) if is_finite(h) else INF


func _sample(t: float, point: Vector3, size: float) -> void:
	var p := Vector3(point.x, 0.0, point.z)
	if t >= 4.95 and not _landing:
		_landing = true
		_squidge(p, Vector3.RIGHT, t, size, true)
	if t >= 1.8:
		_last = p
		_last_time = t
		return
	if not _last.is_finite():
		_near_centre(p, t, size)
		_last = p
		_last_time = t
		return
	var delta := p - _last
	var distance := delta.length()
	if distance < 0.00001:
		return
	# A different support part may become lowest during the roll. Do not join
	# unrelated contacts. Only three short patches are exposed along the slide.
	if distance > 0.90 * size or t - _last_time > 0.38:
		_near_centre(p, t, size)
		_last = p
		_last_time = t
		return
	var direction := delta / distance
	if absf(delta.x) > 0.00001:
		for i in SLIDE_CENTRES.size():
			if _zones & (1 << i):
				continue
			var f := (float(SLIDE_CENTRES[i]) - _last.x) / delta.x
			if f >= 0.0 and f <= 1.0:
				_zones |= 1 << i
				_squidge(_last.lerp(p, f), direction, lerpf(_last_time, t, f), size, false)
	_last = p
	_last_time = t


func _near_centre(p: Vector3, t: float, size: float) -> void:
	for i in SLIDE_CENTRES.size():
		if not (_zones & (1 << i)) and absf(p.x - float(SLIDE_CENTRES[i])) < 0.12 * size:
			_zones |= 1 << i
			_squidge(p, Vector3.RIGHT, t, size, false)


func _squidge(p: Vector3, direction: Vector3, t: float, size: float, impact: bool) -> void:
	var across := Vector3(-direction.z, 0.0, direction.x)
	# A loose start, a pressed centre and a short fan of displaced soil.
	# The smaller landing spreads sideways instead of sliding downhill.
	var scatter := -1.0 if _rng.randf() < 0.5 else 1.0
	var lobes := [Vector3(-.145, -.035, .72), Vector3(.01, .012, 1.), Vector3(.137, -.018, .63)]
	if impact:
		lobes = [Vector3(-.075,.056,.60), Vector3(.0,-.014,.90), Vector3(.045,-.09,.57)]
	for lobe: Vector3 in lobes:
		var q := p + (direction * lobe.x + across * lobe.y * scatter) * size
		var axis := direction.rotated(Vector3.UP, _rng.randf_range(-.24,.24) + lobe.x * scatter)
		_stamp(q, axis, t, size * lobe.z, impact)
	var amount := 3 if impact else 4
	for i in amount:
		var q := p + across * _rng.randf_range(-0.045, 0.045) * size
		var h := _surface(q.x, q.z)
		if is_finite(h):
			_chip(Vector3(q.x, h, q.z), direction, t, size, impact)


func _stamp(p: Vector3, direction: Vector3, t: float, size: float, impact: bool) -> void:
	var xz := Vector2(p.x, p.z)
	if xz.distance_to(CARVING) < 0.22 + 0.32 * size:
		return
	var h := _surface(p.x, p.z)
	if not is_finite(h):
		return
	if _stamps < MAX_STAMPS:
		var dx := (_surface(p.x + 0.001, p.z) - _surface(p.x - 0.001, p.z)) / 0.002
		var dz := (_surface(p.x, p.z + 0.001) - _surface(p.x, p.z - 0.001)) / 0.002
		if not is_finite(dx) or not is_finite(dz):
			return
		var normal := Vector3(-dx, 1.0, -dz).normalized()
		var along := (direction - normal * direction.dot(normal)).normalized()
		if along.length_squared() < 0.5:
			return
		var side := along.cross(normal).normalized()
		var reach := _rng.randf_range(.19,.25) if not impact else .16
		var spread := _rng.randf_range(.094,.132) if not impact else .165
		var frame := Basis(along, normal, side).scaled_local(Vector3(reach*size, 1.0, spread*size))
		var origin := Vector3(p.x, h + maxf(0.00012, 0.0018 * size), p.z)
		_trace.set_instance_transform(_stamps, Transform3D(frame, origin))
		_trace.set_instance_custom_data(_stamps, Color(_rng.randf(), clampf(t / 12.0, 0.0, 1.0),
			_rng.randf(), 1.0 if impact else 0.0))
		_stamps += 1
		_trace.visible_instance_count = _stamps


func _chip(p: Vector3, direction: Vector3, t: float, size: float, impact: bool) -> void:
	if _flying.size() >= MAX_CHIPS:
		return
	var side := Vector3(-direction.z, 0.0, direction.x)
	var speed := sqrt(size)
	var velocity := (-direction * _rng.randf_range(0.10, 0.32)
		+ side * _rng.randf_range(-0.17, 0.17)) * speed
	if impact:
		velocity = (direction * _rng.randf_range(-0.12, 0.12)
			+ side * _rng.randf_range(-0.19, 0.19)) * speed
	velocity.y = _rng.randf_range(0.15, 0.32) * speed
	var radius := _rng.randf_range(0.0035, 0.0105) * size
	p.y += radius * 0.55 + 0.00015
	# Find the first intersection with the actual slope, including the flat
	# woodland floor. Freeze at that point instead of sliding through it.
	var lo := 0.0
	var hi := 1.25
	for i in 10:
		var mid := (lo + hi) * 0.5
		var q := p + velocity * mid - Vector3.UP * (0.45 * mid * mid)
		var h := _surface(q.x, q.z)
		if is_finite(h) and q.y > h + radius * 0.55:
			lo = mid
		else:
			hi = mid
	var spin := Vector3(_rng.randf_range(-5.0, 5.0), _rng.randf_range(-5.0, 5.0), _rng.randf_range(-5.0, 5.0))
	var tint := Color("a77c54").lerp(Color("bd986a"), _rng.randf())
	_flying.append({"point": p, "velocity": velocity, "birth": t, "flight": hi,
		"radius": radius, "spin": spin, "tint": tint})


func _update_chips(t: float) -> void:
	var visible_count := 0
	for i in range(_flying.size() - 1, -1, -1):
		var chip: Dictionary = _flying[i]
		var age := t - float(chip.birth)
		var flight := float(chip.flight)
		if age > flight + 0.75:
			_flying.remove_at(i)
			continue
		if age < 0.0:
			continue
		var travel := minf(age, flight)
		var p: Vector3 = chip.point + chip.velocity * travel - Vector3.UP * (0.45 * travel * travel)
		var h := _surface(p.x, p.z)
		if not is_finite(h):
			continue
		p.y = maxf(p.y, h + float(chip.radius) * 0.55)
		var fade := smoothstep(0.0, 0.035, age) * (1.0 - smoothstep(flight + 0.18, flight + 0.75, age))
		var radius := float(chip.radius) * fade
		if radius <= 0.00001:
			continue
		var spin: Vector3 = chip.spin
		var basis := Basis.from_euler(spin * travel).scaled_local(Vector3(radius, radius * 0.64, radius * 0.82))
		_chips.set_instance_transform(visible_count, Transform3D(basis, p))
		_chips.set_instance_color(visible_count, chip.tint)
		visible_count += 1
	_chips.visible_instance_count = visible_count


static func _scuff_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rim := PackedVector2Array([
		Vector2(1.0, 0.0), Vector2(0.74, 0.59), Vector2(0.22, 0.91),
		Vector2(-0.39, 0.79), Vector2(-0.83, 0.39), Vector2(-0.95, -0.19),
		Vector2(-0.64, -0.70), Vector2(-0.05, -0.86), Vector2(0.56, -0.65)])
	for i in rim.size():
		for q: Vector2 in [Vector2.ZERO, rim[i], rim[(i + 1) % rim.size()]]:
			st.set_normal(Vector3.UP)
			st.set_uv(q * 0.5 + Vector2.ONE * 0.5)
			st.add_vertex(Vector3(q.x, 0.0, q.y))
	return st.commit()


static func _chip_mesh() -> ArrayMesh:
	var phi := (1.0 + sqrt(5.0)) * 0.5
	var points := [Vector3(-1, phi, 0), Vector3(1, phi, 0), Vector3(-1, -phi, 0), Vector3(1, -phi, 0),
		Vector3(0, -1, phi), Vector3(0, 1, phi), Vector3(0, -1, -phi), Vector3(0, 1, -phi),
		Vector3(phi, 0, -1), Vector3(phi, 0, 1), Vector3(-phi, 0, -1), Vector3(-phi, 0, 1)]
	var faces := [0,11,5, 0,5,1, 0,1,7, 0,7,10, 0,10,11, 1,5,9, 5,11,4, 11,10,2,
		10,7,6, 7,1,8, 3,9,4, 3,4,2, 3,2,6, 3,6,8, 3,8,9, 4,9,5, 2,4,11, 6,2,10, 8,6,7, 9,8,1]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for index: int in faces:
		var p: Vector3 = points[index]
		st.set_color(Color.WHITE)
		st.add_vertex(p.normalized())
	st.generate_normals()
	return st.commit()
