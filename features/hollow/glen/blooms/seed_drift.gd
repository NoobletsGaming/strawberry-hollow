extends Node3D
## Caller-driven seed down. All points, wind and the optional ground sampler
## use this node's local space. This view owns no input, rewards or save data.

signal arrived(index: int, point: Vector3)

const SHAPE := preload("res://features/hollow/glen/blooms/seed_down.gd")
const SHADE := preload("res://features/hollow/glen/blooms/seed_down.gdshader")
const BOOK := preload("res://features/hollow/glen/seed_book.gd")
const TINTS := [Color("f6a484"), Color("f3c66b"), Color("c5a7e0"),
	Color("f6e4bd"), Color("ed9cbf"), Color("a9d2a2")]
const STEP := 1.0 / 60.0
const MAX_STEPS := 240
const REST_TIME := 1.55

class Flight:
	extends RefCounted
	# 0 waits for its turn, 1 flies, 2 rests, 3 has faded.
	var state := 0
	var p := Vector3.ZERO
	var v := Vector3.ZERO
	var age := 0.0
	var rest := 0.0
	var phase := 0.0
	var size := 1.0
	var yaw := 0.0
	var lean := Vector2.ZERO

static var _shape: ArrayMesh

var _view: MultiMeshInstance3D
var _batch: MultiMesh
var _paint: ShaderMaterial
var _flights: Array[Flight] = []
var _sampler: Callable
var _floor_y := 0.0
var _clock := 0.0
var _remainder := 0.0
var _guide_index := -1
var _guide_target := Vector3.ZERO
var _guide_strength := 0.0
var _guide_speed := .76


## Safe to call before mounting or more than once. All seeds share one draw.
func setup() -> void:
	if _view != null:
		return
	if _shape == null:
		_shape = SHAPE.build()
	_batch = MultiMesh.new()
	_batch.transform_format = MultiMesh.TRANSFORM_3D
	_batch.use_custom_data = true
	_batch.mesh = _shape
	_batch.instance_count = 9
	_batch.visible_instance_count = 0
	_paint = ShaderMaterial.new()
	_paint.shader = SHADE
	_view = MultiMeshInstance3D.new()
	_view.name = "SeedDown"
	_view.multimesh = _batch
	_view.material_override = _paint
	_view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_view.visible = false
	add_child(_view)


## Supply a local surface-height function taking a Vector3. An invalid result
## falls back to the release plane. An empty Callable restores the plane.
func set_surface_sampler(sampler: Callable) -> void:
	_sampler = sampler


## Destination establishes the default ground plane. The caller can guide a
## seed to this point or any other local point, including a raised raft deck.
func release(crown: Vector3, destination: Vector3, line: String, count := 7, salt := 0) -> bool:
	if not crown.is_finite() or not destination.is_finite() or not BOOK.valid(line):
		return false
	setup()
	_flights.clear()
	_clock = 0.0
	_remainder = 0.0
	_guide_index = -1
	_guide_strength = 0.0
	_floor_y = minf(destination.y, crown.y - 0.06)
	var gene := BOOK.gene(line, BOOK.SHAPE) * 6 + BOOK.gene(line, BOOK.MARKS)
	_paint.set_shader_parameter(&"line_tint", TINTS[BOOK.gene(line, BOOK.MARKS)])
	for i in clampi(count, 5, 9):
		var f := Flight.new()
		f.phase = fposmod(float(salt) * 0.173 + float(gene) * 0.037 + float(i) * 0.61803399, 1.0)
		var a := TAU * f.phase
		f.p = crown + Vector3(cos(a), 0.0, sin(a)) * (0.006 + 0.002 * float(i))
		f.v = Vector3(cos(a) * 0.10, 0.11 + 0.055 * sin(a * 1.7), sin(a) * 0.10)
		f.age = -float(i) * 0.045
		f.state = 1 if i == 0 else 0
		f.size = 0.89 + 0.18 * fposmod(f.phase * 3.71, 1.0)
		f.yaw = a
		_flights.append(f)
	_paint.set_shader_parameter(&"clock", 0.0)
	_write()
	return true


## Only one seed is guided at a time. Repeated calls can move the target as a
## raft moves. A strength of zero releases the seed back into the wind.
func guide(index: int, target: Vector3, strength := 1.0, speed := .76) -> bool:
	if not is_finite(speed) or index < 0 or index >= _flights.size() or _flights[index].state >= 2 \
			or not target.is_finite() or not is_finite(strength):
		return false
	if strength <= 0.0:
		clear_guide()
		return true
	_guide_index = index
	_guide_target = target
	_guide_speed = clampf(speed,.76,3.2)
	_guide_strength = clampf(strength, 0.0, 1.0)
	return true


func clear_guide() -> void:
	_guide_index = -1
	_guide_strength = 0.0


func _floor(p: Vector3) -> float:
	if _sampler.is_valid():
		var value: Variant = _sampler.call(p)
		if (typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT) and is_finite(float(value)):
			return float(value)
	return _floor_y


func _land(f: Flight, at: Vector3) -> void:
	f.p = at
	f.v = Vector3.ZERO
	f.state = 2
	f.rest = 0.0


func _step(events: Array) -> void:
	_clock += STEP
	for i in _flights.size():
		var f := _flights[i]
		if f.state == 0:
			f.age += STEP
			if f.age >= 0.0:
				f.state = 1
			continue
		if f.state == 2:
			f.rest += STEP
			if f.rest >= REST_TIME:
				f.state = 3
			continue
		if f.state != 1:
			continue
		f.age += STEP
		var a := f.phase * TAU
		var gust := sin(_clock * 1.72 + a) * 0.045
		var natural := _wind * 0.76 + Vector3(cos(a + _clock * 0.83) * 0.055 + gust,
			-0.18 + 0.034 * sin(_clock * 2.0 + a), sin(a + _clock * 0.69) * 0.055)
		var desired := natural
		var guided := i == _guide_index and _guide_strength > 0.0
		if guided:
			var flat := _guide_target - f.p
			flat.y = 0.0
			var distance := flat.length()
			var side := Vector3.UP.cross(flat.normalized()) if distance > 0.0001 else Vector3.RIGHT
			var wiggle := side * sin(_clock * 3.3 + a) * minf(0.16, distance * 0.34)
			var hover := 0.055 + smoothstep(0.07, 0.55, distance) * (0.09 + 0.025 * sin(_clock * 2.1 + a))
			var aim := _guide_target + Vector3.UP * hover + wiggle
			# The last few centimetres descend onto the actual contact surface.
			aim.y = _guide_target.y + hover * smoothstep(0.015, 0.18, distance)
			# A stronger puff carries the lead seed in an arc over the river.
			# As the husk approaches its bank the same slow landing takes over.
			var breeze := smoothstep(.15,1.6,distance)*smoothstep(.76,2.5,_guide_speed)
			aim.y += breeze*.38
			desired = natural.lerp(((aim - f.p) * 2.6).limit_length(_guide_speed), _guide_strength)
		f.v = f.v.lerp(desired, 1.0 - exp(-4.6 * STEP))
		var next := f.p + f.v * STEP
		var floor_y := _floor(next)
		if guided:
			var flat := Vector2(next.x - _guide_target.x, next.z - _guide_target.z).length()
			var contact_y := maxf(_guide_target.y, _floor(_guide_target))
			if flat < 0.045 and next.y <= contact_y + 0.058 and next.y >= contact_y - 0.08:
				var contact := Vector3(_guide_target.x, contact_y, _guide_target.z)
				_land(f, contact)
				events.append({"index": i, "point": contact})
				clear_guide()
				continue
			var clearance := 0.055 * smoothstep(0.05, 0.30, flat) * _guide_strength
			if next.y < floor_y + clearance:
				next.y = floor_y + clearance
				f.v.y = maxf(0.0, f.v.y)
		elif next.y <= floor_y:
			next.y = floor_y
			_land(f, next)
			continue
		f.p = next
		f.lean.x = lerpf(f.lean.x, clampf(f.v.z * 1.7 + sin(_clock * 2.8 + a) * 0.16, -0.65, 0.65), 0.09)
		f.lean.y = lerpf(f.lean.y, clampf(-f.v.x * 1.7 + cos(_clock * 2.4 + a) * 0.13, -0.65, 0.65), 0.09)
		f.yaw += STEP * (0.8 + 0.24 * sin(_clock + a))


var _wind := Vector3.ZERO

## Fixed steps make equal wind samples independent of frame rate. A single
## call accepts at most four seconds, so a pause cannot cause a long catch-up.
func advance(delta: float, wind: Vector3) -> void:
	if _view == null or not _view.visible or not is_finite(delta) or delta < 0.0 or not wind.is_finite():
		return
	_wind = wind.limit_length(1.5)
	_remainder += minf(delta, STEP * MAX_STEPS)
	var steps := mini(MAX_STEPS, floori((_remainder + 0.0000001) / STEP))
	var events: Array = []
	for i in steps:
		_step(events)
	_remainder = maxf(0.0, _remainder - steps * STEP)
	_paint.set_shader_parameter(&"clock", _clock)
	_write()
	# Dispatch after the batch is coherent. A listener may release a new set.
	for event: Dictionary in events:
		arrived.emit(event.index, event.point)


func _write() -> void:
	if _batch == null:
		return
	_batch.visible_instance_count = _flights.size()
	var visible_count := 0
	for i in _flights.size():
		var f := _flights[i]
		var fade := 1.0
		if f.state == 0 or f.state == 3:
			fade = 0.000001
		elif f.state == 2:
			fade = 1.0 - smoothstep(REST_TIME - 0.44, REST_TIME, f.rest)
		if fade > 0.001:
			visible_count += 1
		var basis := Basis(Vector3.RIGHT, f.lean.x) * Basis(Vector3.BACK, f.lean.y) * Basis(Vector3.UP, f.yaw)
		basis = basis.scaled_local(Vector3.ONE * maxf(0.000001, f.size * fade))
		_batch.set_instance_transform(i, Transform3D(basis, f.p))
		_batch.set_instance_custom_data(i, Color(f.phase, 0, 0, 1))
	_view.visible = visible_count > 0


## Stable release-order indices. Positions are the husk tips used for contact.
func positions() -> PackedVector3Array:
	var out := PackedVector3Array()
	for f: Flight in _flights:
		out.append(f.p)
	return out


func flying(index: int) -> bool:
	return index >= 0 and index < _flights.size() and _flights[index].state == 1
