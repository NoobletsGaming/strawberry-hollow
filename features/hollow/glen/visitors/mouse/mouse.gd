extends Node3D
## A shy cinnamon dormouse. The origin is on the ground and +Z is forward.
## The route owns placement and saved seed identity. This node owns only pose.

const FUR := preload("res://features/hollow/glen/visitors/mouse/fur.gdshader")
const BODY_DYE := Color("a95425")
const BODY_TIP := Color("df9144")
const CREAM := Color("f1c986")
const HEAD_DYE := Color("b45a25")
const HEAD_TIP := Color("e99c4a")
const HEAD_AT := Vector3(0.0, 0.321, 0.057)
const HEAD_RAD := Vector3(0.173, 0.136, 0.137)
const BODY_AT := Vector3(0.0, 0.209, -0.022)
const BODY_RAD := Vector3(0.204, 0.207, 0.169)

enum SeedPhase { EMPTY, HOLD, RECEIVE, RELEASE, GIVE, RETRACT }
enum Transfer { RECEIVED = 1, PRESENTED = 2 }

const TAKE_SECONDS := 0.80
const GIVE_SECONDS := 0.74
const RETRACT_SECONDS := 0.30
const RELEASE_SECONDS := 0.56
const HAND_REACH := 0.245

var _built := false
var _clock := 0.0
var _watch := Vector3.INF
var _trust := 0.0
var _speed := 0.0
var _startle := 0.0
var _happy := 0.0
var _dash := 0.0
var _greeting := 0.0
var _cover := 0.0
var _yaw := 0.0
var _curl := 0.0
var _wake := 0.0
var _seed_phase: int = SeedPhase.HOLD
var _seed_clock := 0.0
var _seed_line := "wild"
var _transfer_point := Vector3.ZERO
var _pending_transfer: Dictionary = {}
var _body: Node3D
var _head: Node3D
var _tail: Node3D
var _seed: Node3D
var _ears: Array[Node3D] = []
var _eyes: Array[Node3D] = []
var _closed_eyes: Array[MeshInstance3D] = []
var _irises: Array[Node3D] = []
var _hands: Array[Node3D] = []
var _arms: Array[Dictionary] = []
var _feet: Array[Node3D] = []
var _ball: SphereMesh
var _hair_mat: ShaderMaterial
var _body_fur: ShaderMaterial
var _head_fur: ShaderMaterial
var _light_fur: ShaderMaterial
var _dark_fur: ShaderMaterial
var _eye_dark: StandardMaterial3D
var _iris_mat: StandardMaterial3D
var _glint_mat: StandardMaterial3D
var _nose_mat: StandardMaterial3D
var _ear_mat: StandardMaterial3D


func setup() -> void:
	if _built:
		return
	_build()
	_pose()


func watch(target: Vector3) -> void:
	## Pass Vector3.INF to release the gaze.
	_watch = target if target.is_finite() else Vector3.INF

func curl_up(value: float) -> void:
	## The route eases this from 0 (standing) to 1 (asleep). No seed state changes.
	var next := clampf(value, 0.0, 1.0)
	if _curl > 0.55 and next <= 0.55:
		_wake = 1.0
	_curl = next
	if _built:
		_pose()


func offer(line: String) -> void:
	## Take a seed from the near side of the body and lift it for inspection.
	if line.is_empty():
		carry("")
		return
	var source := Vector3(0.0, 0.177, 0.240)
	if _built:
		source = _body.transform * source
	offer_from(line, source)


func can_reach(point: Vector3) -> bool:
	## The route can position a hand near the mouse before starting a transfer.
	if not point.is_finite():
		return false
	var p := _body.transform.affine_inverse() * point if _built else point
	if p.y < 0.008:
		return false
	return minf(p.distance_to(Vector3(-0.127, 0.240, 0.069)),
		p.distance_to(Vector3(0.127, 0.240, 0.069))) <= HAND_REACH


func offer_from(line: String, source: Vector3) -> bool:
	## Start at the actual offered seed, in mouse-local coordinates.
	if line.is_empty() or not can_reach(source):
		return false
	if _seed_line == line and _seed_phase == SeedPhase.RECEIVE:
		return true
	if _seed_line == line and _seed_phase == SeedPhase.HOLD:
		return false
	_seed_line = line
	_seed_phase = SeedPhase.RECEIVE
	_seed_clock = 0.0
	_transfer_point = source
	_pending_transfer = {}
	return true


func present_to(target: Vector3) -> bool:
	## Offer the held seed to an actual nearby hand. The route commits on
	## take_transfer(), then owns the seed at the receiving hand.
	if _seed_phase != SeedPhase.HOLD or _seed_line.is_empty() or not can_reach(target):
		return false
	_seed_phase = SeedPhase.GIVE
	_seed_clock = 0.0
	_transfer_point = target
	_pending_transfer = {}
	return true


func track_transfer(point: Vector3) -> bool:
	## Update a moving hand while the transfer is in progress.
	if _seed_phase not in [SeedPhase.RECEIVE, SeedPhase.GIVE] or not can_reach(point):
		return false
	_transfer_point = point
	return true


func transfer_progress() -> float:
	match _seed_phase:
		SeedPhase.RECEIVE:
			return clampf(_seed_clock / TAKE_SECONDS, 0.0, 1.0)
		SeedPhase.GIVE:
			return clampf(_seed_clock / GIVE_SECONDS, 0.0, 1.0)
		SeedPhase.RETRACT:
			return clampf(_seed_clock / RETRACT_SECONDS, 0.0, 1.0)
	return 0.0


func seed_phase() -> int:
	return _seed_phase


func has_seed() -> bool:
	return _seed_phase in [SeedPhase.HOLD, SeedPhase.RECEIVE, SeedPhase.GIVE, SeedPhase.RELEASE]


func seed_frame() -> Transform3D:
	## A rigid mouse-local frame at the centre of the seed. Check has_seed().
	if not _built:
		return Transform3D.IDENTITY
	var frame := _body.transform * _seed.transform
	frame.basis = frame.basis.orthonormalized()
	return frame


func take_transfer() -> Dictionary:
	## One event at contact, with a Transfer kind and the seed line. A save
	## can commit here and restore using carry(line) or carry("").
	var event := _pending_transfer
	_pending_transfer = {}
	return event


func carry(line: String) -> void:
	## Restore a held seed immediately. An empty line sets it down.
	if line.is_empty():
		if _seed_phase in [SeedPhase.EMPTY, SeedPhase.RELEASE, SeedPhase.RETRACT]:
			return
		_pending_transfer = {}
		_seed_phase = SeedPhase.RELEASE
		_seed_clock = 0.0
		return
	_seed_line = line
	_seed_phase = SeedPhase.HOLD
	_seed_clock = 0.0
	_pending_transfer = {}


func respond(verb: String) -> void:
	match verb.to_lower():
		"startle", "hide":
			_startle = 1.0
		"happy", "inspect":
			_happy = 1.0
		"greet":
			_happy = 0.58
			_greeting = 1.0
		"scamper":
			_dash = 1.0


func advance(delta: float, hour: float, trust: float, speed: float) -> void:
	if not _built:
		return
	var dt := maxf(delta, 0.0)
	_clock += dt * (1.03 if hour >= 18.0 or hour < 6.0 else 1.0)
	_trust = move_toward(_trust, clampf(trust, 0.0, 1.0), dt * 1.8)
	_speed = move_toward(_speed, clampf(speed, 0.0, 1.0), dt * 4.0)
	_startle = move_toward(_startle, 0.0, dt * 1.7)
	_happy = move_toward(_happy, 0.0, dt * 0.86)
	_dash = move_toward(_dash, 0.0, dt * 1.4)
	_greeting = move_toward(_greeting, 0.0, dt / 1.45)
	_wake = move_toward(_wake, 0.0, dt / 0.85)
	_cover = lerpf(_cover, clampf((1.0 - _trust) * 0.28 + _startle * 0.95, 0.0, 1.0), 1.0 - exp(-dt * 9.0))
	_advance_seed(dt)
	var focus := _watch if _watch.is_finite() else Vector3(0.0, 0.34, 1.0)
	var d := focus - HEAD_AT
	var goal := clampf(atan2(d.x, d.z), -0.59, 0.59) * lerpf(0.25, 1.0, _trust)
	goal -= 0.32 * (1.0 - _trust) + 0.25 * _startle
	_yaw = lerp_angle(_yaw, goal, 1.0 - exp(-dt * 5.5))
	_pose()


func _advance_seed(delta: float) -> void:
	var remaining := delta
	while remaining > 0.0 and _seed_phase in [SeedPhase.RECEIVE, SeedPhase.RELEASE, SeedPhase.GIVE, SeedPhase.RETRACT]:
		var duration := RELEASE_SECONDS
		match _seed_phase:
			SeedPhase.RECEIVE:
				duration = TAKE_SECONDS
			SeedPhase.GIVE:
				duration = GIVE_SECONDS
			SeedPhase.RETRACT:
				duration = RETRACT_SECONDS
		var step := minf(remaining, maxf(duration - _seed_clock, 0.0))
		_seed_clock += step
		remaining -= step
		if _seed_clock < duration - 0.000001:
			break
		match _seed_phase:
			SeedPhase.RECEIVE:
				_seed_phase = SeedPhase.HOLD
				_pending_transfer = {"kind": Transfer.RECEIVED, "line": _seed_line}
			SeedPhase.GIVE:
				_pending_transfer = {"kind": Transfer.PRESENTED, "line": _seed_line}
				_seed_phase = SeedPhase.RETRACT
				_seed_line = ""
			_:
				_seed_phase = SeedPhase.EMPTY
				_seed_line = ""
		_seed_clock = 0.0


func head() -> Vector3:
	## The nose, in mouse-local space.
	return _body.transform * (_head.transform * Vector3(0.0, -0.018, 0.173)) if _built else HEAD_AT + Vector3(0.0, -0.018, 0.173)


func paws() -> Array[Vector3]:
	var points: Array[Vector3] = []
	if _built:
		for hand: Node3D in _hands:
			points.append(_body.transform * hand.position)
	return points


func _build() -> void:
	_built = true
	_ball = SphereMesh.new()
	_ball.radius = 1.0
	_ball.height = 2.0
	_ball.radial_segments = 24
	_ball.rings = 16
	_body_fur = _fur_material(BODY_DYE, BODY_TIP, 1.0)
	_head_fur = _fur_material(HEAD_DYE, HEAD_TIP, 0.0)
	_light_fur = _fur_material(Color("d49b56"), CREAM, 0.0)
	_dark_fur = _fur_material(Color("87431e"), Color("c06c2d"), 0.0)
	_hair_mat = _fur_material(BODY_DYE, BODY_TIP, 0.0)
	_hair_mat.set_shader_parameter("fringe",true)
	_eye_dark = _standard(Color("2c1a11"), 0.17)
	_iris_mat = _standard(Color("895327"), 0.27)
	_glint_mat = _standard(Color("fff1ce"), 0.20)
	_glint_mat.emission_enabled = true
	_glint_mat.emission = Color("eac985")
	_glint_mat.emission_energy_multiplier = 0.12
	_nose_mat = _standard(Color("a55b39"), 0.40)
	_ear_mat = _standard(Color("ce825b"), 0.86)
	_body = Node3D.new()
	_body.name = "Body"
	add_child(_body)
	_oval(_body, BODY_AT, BODY_RAD, _body_fur)
	_fur_patch(_body, BODY_AT, BODY_RAD, 1150, BODY_DYE, BODY_TIP, true, false)
	_head = Node3D.new()
	_head.name = "Head"
	_head.position = HEAD_AT
	_body.add_child(_head)
	_oval(_head, Vector3.ZERO, HEAD_RAD, _head_fur)
	_fur_patch(_head, Vector3.ZERO, HEAD_RAD, 850, HEAD_DYE, HEAD_TIP, false, true)
	_make_face()
	_make_tail()
	_make_arms()
	_make_seed()


func _standard(color: Color, rough: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = rough
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


func _fur_material(dye: Color, tip: Color, bib: float) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = FUR
	mat.set_shader_parameter("dye", dye)
	mat.set_shader_parameter("tip", tip)
	mat.set_shader_parameter("cream", CREAM)
	mat.set_shader_parameter("bib_strength", bib)
	return mat


func _oval(parent: Node3D, at: Vector3, radii: Vector3, mat: Material) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.mesh = _ball
	item.material_override = mat
	item.position = at
	item.scale = radii
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(item)
	return item


func _mesh(parent: Node3D, geometry: Mesh, mat: Material) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.mesh = geometry
	item.material_override = mat
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(item)
	return item


func _arrays(vertices: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray, indices: PackedInt32Array) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	if not colors.is_empty():
		arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _fur_patch(parent: Node3D, center: Vector3, radii: Vector3, count: int, dye: Color, tip: Color, bib: bool, face: bool) -> void:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	# Short curved ribbons lift just off the surface at the edge of the fur.
	# Fibonacci placement avoids a visible grid on the cheeks and belly.
	for i in range(count):
		var y := 1.0 - 2.0 * (float(i) + 0.5) / count
		var a := float(i) * 2.3999632297
		var ring := sqrt(maxf(1.0 - y * y, 0.0))
		var n := Vector3(cos(a) * ring, y, sin(a) * ring)
		var p := center + n * radii
		if face and n.z > 0.35:
			var eye_dx := (absf(p.x) - 0.077) / 0.041
			var eye_dy := (p.y - 0.020) / 0.046
			if eye_dx * eye_dx + eye_dy * eye_dy < 1.15 or (absf(p.x) < 0.085 and p.y < 0.012):
				continue
		var normal := Vector3(n.x / radii.x, n.y / radii.y, n.z / radii.z).normalized()
		var flow := Vector3(n.x * 0.33, -0.85, -0.35) if not face else Vector3(n.x * 0.66, -0.42, -0.50)
		var tangent := flow.slide(normal).normalized()
		if tangent.length_squared() < 0.1:
			tangent = normal.cross(Vector3.RIGHT).normalized()
		var side := normal.cross(tangent).normalized()
		var jitter := fposmod(float(i) * 0.61803399, 1.0)
		var length := 0.0060 + 0.0070 * jitter
		var width := 0.00048 + 0.00047 * fposmod(float(i) * 0.75487766, 1.0)
		var col := dye.lerp(tip, 0.30 + 0.24 * jitter)
		if bib:
			var mask := smoothstep(0.29, 0.67, n.z) * (1.0 - smoothstep(0.46, 0.88, absf(n.x)))
			mask *= 1.0 - smoothstep(0.42, 0.90, n.y)
			col = col.lerp(CREAM, mask)
		var start := vertices.size()
		for j in range(4):
			var t := float(j) / 3.0
			var at := p + tangent * length * t + normal * (-0.0015 + 0.0029 * sin(PI * t) + 0.0034 * t)
			var w := width * (1.0 - 0.94 * t)
			vertices.append(at - side * w)
			vertices.append(at + side * w)
			normals.append(normal)
			normals.append(normal)
			colors.append(col.lerp(tip, t * 0.18))
			colors.append(col.lerp(tip, t * 0.18))
			if j > 0:
				var k := start + (j - 1) * 2
				indices.append_array(PackedInt32Array([k, k + 1, k + 2, k + 1, k + 3, k + 2]))
	_mesh(parent, _arrays(vertices, normals, colors, indices), _hair_mat)


func _make_face() -> void:
	for side: float in [-1.0, 1.0]:
		var ear := Node3D.new()
		ear.position = Vector3(side * 0.125, 0.097, -0.018)
		_head.add_child(ear)
		_ears.append(ear)
		_oval(ear, Vector3(0.0, 0.0, -0.006), Vector3(0.067, 0.073, 0.029), _head_fur)
		var ear_color := _standard(Color.WHITE, 0.87)
		ear_color.vertex_color_use_as_albedo = true
		ear_color.vertex_color_is_srgb = true
		_mesh(ear, _ear_bowl(), ear_color)
		var rim := PackedVector3Array()
		for j in range(33):
			var a := TAU * float(j) / 32.0
			rim.append(Vector3(0.058 * cos(a), 0.065 * sin(a), 0.025 + 0.001 * cos(a)))
		_mesh(ear, _tube_mesh([rim], [0.0065], false), _head_fur)
		var folds: Array = []
		for k in range(2):
			var fold := PackedVector3Array()
			for j in range(9):
				var t := float(j) / 8.0
				fold.append(Vector3(side * (0.010 + 0.021 * t + k * 0.006), -0.041 + 0.035 * t, 0.018 + 0.004 * t))
			folds.append(fold)
		_mesh(ear, _tube_mesh(folds, [0.0025, 0.0017], true), _ear_mat)
		var eye := Node3D.new()
		eye.position = Vector3(side * 0.077, 0.020, 0.115)
		_head.add_child(eye)
		_eyes.append(eye)
		# A curved lid replaces the eye at full sleep, following the face surface.
		var lid := PackedVector3Array()
		for j in range(13):
			var t := float(j) / 12.0
			var x := side * 0.077 + (t - 0.5) * 0.064
			var y := 0.020 - 0.010 * sin(PI * t)
			var z := HEAD_RAD.z * sqrt(maxf(0.0, 1.0 - pow(x / HEAD_RAD.x, 2.0) - pow(y / HEAD_RAD.y, 2.0)))
			lid.append(Vector3(x, y, z + 0.002))
		var closed := _mesh(_head, _tube_mesh([lid], [0.0035], false), _eye_dark)
		closed.visible = false
		_closed_eyes.append(closed)
		_oval(eye, Vector3(0.0, 0.0, 0.002), Vector3(0.037, 0.041, 0.020), _dark_fur)
		var iris := Node3D.new()
		iris.position = Vector3(0.0, 0.0, 0.010)
		eye.add_child(iris)
		_irises.append(iris)
		_oval(iris, Vector3.ZERO, Vector3(0.030, 0.034, 0.020), _iris_mat)
		_oval(iris, Vector3(0.0, 0.001, 0.011), Vector3(0.022, 0.028, 0.015), _eye_dark)
		_oval(iris, Vector3(-0.009, 0.016, 0.024), Vector3(0.008, 0.007, 0.004), _glint_mat)
		_oval(iris, Vector3(0.010, 0.003, 0.026), Vector3(0.0032, 0.0032, 0.0025), _glint_mat)
		var cheek := Vector3(side * 0.040, -0.034, 0.111)
		_oval(_head, cheek, Vector3(0.059, 0.042, 0.046), _light_fur)
		_fur_patch(_head, cheek, Vector3(0.059, 0.042, 0.046), 130, Color("d49b56"), CREAM, false, false)
	_oval(_head, Vector3(0.0, -0.012, 0.153), Vector3(0.023, 0.016, 0.019), _nose_mat)
	var mouth := PackedVector3Array()
	for j in range(13):
		var t := float(j) / 12.0
		var x := lerpf(-0.038, 0.038, t)
		mouth.append(Vector3(x, -0.048 - 0.006 * sin(PI * t), 0.149 - 0.008 * absf(2.0 * t - 1.0)))
	_mesh(_head, _tube_mesh([mouth], [0.0017], true), _nose_mat)
	var whiskers: Array = []
	var widths: Array = []
	for side: float in [-1.0, 1.0]:
		for k in range(5):
			var path := PackedVector3Array()
			var base := Vector3(side * (0.032 + 0.006 * k), -0.026 - 0.003 * k, 0.151 - 0.003 * k)
			for j in range(9):
				var t := float(j) / 8.0
				path.append(base + Vector3(side * (0.100 + k * 0.011) * t, (0.026 - k * 0.012) * t + 0.008 * sin(PI * t), -0.018 * t * t))
			whiskers.append(path)
			widths.append(0.00125 if k < 3 else 0.00093)
	_mesh(_head, _tube_mesh(whiskers, widths, true), _standard(Color("f0c690"), .93))


func _ear_bowl() -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	const RINGS := 9
	const SIDES := 32
	for i in range(RINGS + 1):
		var r := maxf(float(i) / RINGS, 0.0001)
		for j in range(SIDES):
			var a := TAU * float(j) / SIDES
			var x := r * cos(a)
			var y := r * sin(a)
			vertices.append(Vector3(x * 0.057, y * 0.064, 0.010 + 0.015 * r * r))
			normals.append(Vector3(-0.030 * x / 0.057, -0.030 * y / 0.064, 1.0).normalized())
			colors.append(Color("ad6144").lerp(Color("dd996c"), smoothstep(0.08, 0.96, r)))
	for i in range(RINGS):
		for j in range(SIDES):
			var a := i * SIDES + j
			var b := i * SIDES + (j + 1) % SIDES
			indices.append_array(PackedInt32Array([a, b, a + SIDES, b, b + SIDES, a + SIDES]))
	return _arrays(vertices, normals, colors, indices)


func _tail_point(t: float) -> Vector3:
	var q := 1.0 - t
	return Vector3.ZERO * (q * q * q) + Vector3(0.21, -0.045, -0.14) * (3.0 * q * q * t) \
		+ Vector3(0.27, -0.020, 0.18) * (3.0 * q * t * t) + Vector3(0.12, 0.018, 0.24) * (t * t * t)


func _tail_frame(t: float) -> Basis:
	var tangent := (_tail_point(minf(t + 0.001, 1.0)) - _tail_point(maxf(t - 0.001, 0.0))).normalized()
	var x := tangent.cross(Vector3.UP).normalized()
	var y := tangent.cross(x).normalized()
	return Basis(x, y, tangent)


func _tail_radius(t: float) -> float:
	return 0.032 * (1.0 - t) + 0.023 * pow(maxf(sin(PI * t), 0.0), 0.80) + 0.0015


func _make_tail() -> void:
	_tail = Node3D.new()
	_tail.name = "Tail"
	_tail.position = Vector3(0.090, 0.080, -0.115)
	_body.add_child(_tail)
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	const ROWS := 28
	const SIDES := 14
	for i in range(ROWS + 1):
		var t := float(i) / ROWS
		var frame := _tail_frame(t)
		for j in range(SIDES):
			var a := TAU * float(j) / SIDES
			var n := frame.x * cos(a) + frame.y * sin(a)
			vertices.append(_tail_point(t) + n * _tail_radius(t))
			normals.append(n)
	for i in range(ROWS):
		for j in range(SIDES):
			var a := i * SIDES + j
			var b := i * SIDES + (j + 1) % SIDES
			indices.append_array(PackedInt32Array([a, a + SIDES, b, b, a + SIDES, b + SIDES]))
	_mesh(_tail, _arrays(vertices, normals, PackedColorArray(), indices), _head_fur)
	# Short hairs follow the tail around its bend.
	vertices = PackedVector3Array()
	normals = PackedVector3Array()
	indices = PackedInt32Array()
	var colors := PackedColorArray()
	for i in range(330):
		var t := 0.03 + 0.92 * fposmod(float(i) * 0.61803399, 1.0)
		var a := TAU * fposmod(float(i) * 0.41421356, 1.0)
		var frame := _tail_frame(t)
		var n := frame.x * cos(a) + frame.y * sin(a)
		var p := _tail_point(t) + n * (_tail_radius(t) - 0.0012)
		var width := n.cross(frame.z).normalized() * 0.0007
		var base := vertices.size()
		for j in range(4):
			var u := float(j) / 3.0
			var at := p + frame.z * (0.009 * u) + n * (0.0025 * sin(PI * u) + 0.0015 * u)
			vertices.append(at - width * (1.0 - u * 0.96))
			vertices.append(at + width * (1.0 - u * 0.96))
			normals.append(n)
			normals.append(n)
			var col := HEAD_DYE.lerp(HEAD_TIP, 0.35 + 0.15 * u)
			colors.append(col)
			colors.append(col)
			if j > 0:
				var k := base + (j - 1) * 2
				indices.append_array(PackedInt32Array([k, k + 1, k + 2, k + 1, k + 3, k + 2]))
	_mesh(_tail, _arrays(vertices, normals, colors, indices), _hair_mat)


func _make_arms() -> void:
	for side: float in [-1.0, 1.0]:
		var upper := _oval(_body, Vector3.ZERO, Vector3.ONE, _head_fur)
		var lower := _oval(_body, Vector3.ZERO, Vector3.ONE, _light_fur)
		var hand := Node3D.new()
		_body.add_child(hand)
		_hands.append(hand)
		_oval(hand, Vector3.ZERO, Vector3(0.032, 0.032, 0.029), _light_fur)
		_arms.append({"side": side, "upper": upper, "lower": lower})
		var foot := Node3D.new()
		_body.add_child(foot)
		_feet.append(foot)
		_oval(foot, Vector3(0.0, 0.0, 0.018), Vector3(0.045, 0.027, 0.064), _light_fur)


func _segment(item: MeshInstance3D, a: Vector3, b: Vector3, radius: float) -> void:
	var d := b - a
	var length := d.length()
	if length < 0.00001:
		return
	item.position = (a + b) * 0.5
	item.basis = Basis(Quaternion(Vector3.UP, d / length)) * Basis.from_scale(Vector3(radius, length * 0.5 + radius * 0.75, radius))


func _make_seed() -> void:
	_seed = Node3D.new()
	_seed.name = "Seed"
	_body.add_child(_seed)
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	const ROWS := 24
	const SIDES := 36
	for i in range(ROWS + 1):
		var t := float(i) / ROWS
		var r := pow(maxf(sin(PI * clampf(t, 0.0001, 0.9999)), 0.0), 0.70) * (1.18 - 0.32 * t)
		for j in range(SIDES):
			var a := TAU * float(j) / SIDES
			var stripe := pow(maxf(cos(6.0 * a + 0.15 * sin(PI * t)), 0.0), 7.0)
			var ridge := 1.0 + 0.025 * stripe
			vertices.append(Vector3(0.013 * r * cos(a) * ridge, lerpf(-0.026, 0.026, t), 0.009 * r * sin(a) * ridge))
			normals.append(Vector3(cos(a) / 0.013, (t - 0.5) * 35.0, sin(a) / 0.009).normalized())
			colors.append(Color("ad5c16").lerp(Color("f6bc36"), 0.14 + 0.70 * stripe))
	for i in range(ROWS):
		for j in range(SIDES):
			var a := i * SIDES + j
			var b := i * SIDES + (j + 1) % SIDES
			indices.append_array(PackedInt32Array([a, b, a + SIDES, b, b + SIDES, a + SIDES]))
	var mat := _standard(Color.WHITE, 0.55)
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	_mesh(_seed, _arrays(vertices, normals, colors, indices), mat)


func _pose() -> void:
	if not _built:
		return
	var breath := sin(_clock * 3.8)
	var run := maxf(_speed, _dash)
	# Motion and seed exchanges always keep their original reach and pose.
	var curl := _curl * (1.0 - smoothstep(0.12, 0.45, run))
	if _seed_phase not in [SeedPhase.HOLD, SeedPhase.EMPTY]:
		curl = 0.0
	_body.position = Vector3(0.0, run * absf(sin(_clock * 17.0)) * 0.013 - curl * .022, 0.0)
	_body.rotation = Vector3(0.08 * run + 0.06 * _startle + 0.025 * curl, 0.0, 0.025 * run * sin(_clock * 13.0))
	_body.scale = Vector3(1.0 + 0.025 * _startle + 0.018 * curl,
		1.0 + 0.007 * breath - 0.12 * _startle - 0.28 * curl + 0.012 * curl * sin(_clock * 2.05),
		1.0 + 0.02 * _startle + 0.035 * curl)
	var greet_t := 1.0 - _greeting
	var greet := smoothstep(0.0, 0.18, greet_t) * (1.0 - smoothstep(0.68, 1.0, greet_t)) * (1.0 - curl)
	greet *= smoothstep(0.45, 0.80, _trust)
	if _seed_phase not in [SeedPhase.HOLD, SeedPhase.EMPTY]:
		greet = 0.0
	var inspect := 1.0 if _seed_phase == SeedPhase.RECEIVE else _happy * 0.55
	_head.position = HEAD_AT + Vector3(0.006, -0.018, 0.010) * curl
	_head.rotation = Vector3(0.04 * sin(_clock * 2.1) + inspect * 0.16 * sin(_clock * 5.0) + greet * 0.10 * sin(greet_t * TAU * 2.0) + 0.235 * curl - 0.12 * _wake + 0.035 * run * sin(_clock * 8.0), lerpf(_yaw, 0.48, curl),
		-0.18 * (1.0 - _trust) + 0.035 * sin(_clock * 1.7) + 0.08 * _happy + greet * 0.08 - 0.22 * curl)
	var focus := _watch if _watch.is_finite() else Vector3(0.0, 0.34, 1.0)
	var local_focus := _head.transform.affine_inverse() * (_body.transform.affine_inverse() * focus)
	var eye_x := clampf(local_focus.x * 0.013, -0.0036, 0.0036) * lerpf(0.4, 1.0, _trust)
	var eye_y := clampf((local_focus.y - 0.02) * 0.012, -0.003, 0.003)
	var blink_t := fposmod(_clock + 0.83, 4.2)
	var blink := 0.0
	if blink_t < 0.17:
		blink = sin(PI * blink_t / 0.17)
	for i in range(2):
		var side := -1.0 if i == 0 else 1.0
		var twitch := pow(maxf(0.0, sin(_clock * 1.43 + i * 2.0)), 32.0) * curl
		_ears[i].rotation = Vector3(0.03 + _startle * 0.35 + 0.10 * curl - 0.18 * _wake - 0.12 * run + 0.14 * twitch,
			_yaw * 0.27, -side * (0.20 + 0.06 * _startle - 0.08 * _happy - 0.06 * greet + 0.12 * curl))
		_eyes[i].rotation.y = side * 0.30
		_eyes[i].scale.y = lerpf(1.0 - 0.988 * blink, 0.012, curl)
		_eyes[i].visible = curl < 0.91
		_irises[i].visible = curl < 0.80
		_closed_eyes[i].visible = curl >= 0.84
		_irises[i].position = Vector3(eye_x, eye_y, 0.010)
		var gait := _clock * 17.0 + PI * i
		_feet[i].position = Vector3(side * 0.092, 0.028 + run * maxf(sin(gait), 0.0) * 0.018,
			0.028 + run * cos(gait) * 0.038)
	_tail.rotation.y = 0.045 * sin(_clock * 2.0) + 0.12 * run * sin(_clock * 12.0) - 0.43 * curl
	var held := _head.transform * Vector3(-0.055 * _cover - 0.035 * greet, -0.086, 0.186)
	held = held.lerp(_head.transform * Vector3(0.0, -0.094, 0.147), curl * 0.72)
	held.x = clampf(held.x, -0.060, 0.060)
	var transfer := _body.transform.affine_inverse() * _transfer_point
	var seed_pos := held
	var seed_scale := 1.0
	match _seed_phase:
		SeedPhase.EMPTY, SeedPhase.RETRACT:
			seed_scale = 0.0
		SeedPhase.RECEIVE:
			var u := smoothstep(0.0, TAKE_SECONDS, _seed_clock)
			seed_pos = transfer.lerp(held, u) + Vector3.UP * (0.012 * sin(PI * u))
		SeedPhase.GIVE:
			var u := smoothstep(0.0, GIVE_SECONDS, _seed_clock)
			seed_pos = held.lerp(transfer, u) + Vector3.UP * (0.012 * sin(PI * u))
		SeedPhase.RELEASE:
			var u := smoothstep(0.0, RELEASE_SECONDS, _seed_clock)
			seed_pos = held.lerp(Vector3(0.0, 0.027, 0.213), u)
			seed_scale = 1.0 - smoothstep(0.78, 1.0, u)
	_seed.position = seed_pos
	_seed.visible = seed_scale > 0.005
	_seed.scale = Vector3.ONE * maxf(seed_scale, 0.001)
	_seed.rotation = Vector3(0.10 * sin(_clock * 3.0), 0.14 * sin(_clock * 2.0), 0.16 * sin(_clock * 3.4))
	var is_holding := has_seed()
	for i in range(2):
		var side := -1.0 if i == 0 else 1.0
		var rest := Vector3(side * 0.080, 0.159, 0.130)
		var hand_at := seed_pos + Vector3(side * 0.041, -0.011, -0.008) if is_holding else rest
		if not is_holding:
			var tucked := _head.transform * Vector3(side * 0.051, -0.104, 0.072)
			hand_at = hand_at.lerp(tucked, curl)
		if _seed_phase == SeedPhase.RETRACT:
			var u := smoothstep(0.0, RETRACT_SECONDS, _seed_clock)
			hand_at = (transfer + Vector3(side * 0.041, -0.011, -0.008)).lerp(rest, u)
		if i == 1:
			var cover_at := _head.transform * Vector3(0.071, 0.015, 0.142)
			hand_at = hand_at.lerp(cover_at, _cover)
			var wave_at := _head.transform * Vector3(0.158 + 0.024 * sin(greet_t * TAU * 3.0),
				0.018 + 0.010 * cos(greet_t * TAU * 3.0), 0.105)
			hand_at = hand_at.lerp(wave_at, greet)
		if _seed_phase in [SeedPhase.RECEIVE, SeedPhase.GIVE, SeedPhase.RELEASE, SeedPhase.RETRACT] or greet > 0.0:
			var shoulder_at := Vector3(side * 0.127, 0.240, 0.069)
			hand_at = shoulder_at + (hand_at - shoulder_at).limit_length(HAND_REACH)
		var hand := _hands[i]
		hand.position = hand_at
		hand.rotation = Vector3(0.16, side * 0.12, -side * 0.16)
		var shoulder := Vector3(side * 0.127, 0.240, 0.069)
		var elbow := shoulder.lerp(hand_at, 0.52) + Vector3(side * 0.022, -0.020, 0.010)
		_segment(_arms[i]["upper"], shoulder, elbow, 0.038)
		_segment(_arms[i]["lower"], elbow, hand_at, 0.029)


func _tube_mesh(paths: Array, widths: Array, taper: bool) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	const SIDES := 7
	for path_i in range(paths.size()):
		var path: PackedVector3Array = paths[path_i]
		if path.size() < 2:
			continue
		var start := vertices.size()
		for i in range(path.size()):
			var tangent := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
			var ref := Vector3.UP if absf(tangent.dot(Vector3.UP)) < 0.90 else Vector3.RIGHT
			var x := tangent.cross(ref).normalized()
			var y := tangent.cross(x).normalized()
			var t := float(i) / float(path.size() - 1)
			var radius: float = float(widths[path_i]) * (lerpf(1.0, 0.10, t) if taper else 1.0)
			for j in range(SIDES):
				var a := TAU * float(j) / SIDES
				var n := x * cos(a) + y * sin(a)
				vertices.append(path[i] + n * radius)
				normals.append(n)
		for i in range(path.size() - 1):
			for j in range(SIDES):
				var a := start + i * SIDES + j
				var b := start + i * SIDES + (j + 1) % SIDES
				indices.append_array(PackedInt32Array([a, a + SIDES, b, b, a + SIDES, b + SIDES]))
	return _arrays(vertices, normals, PackedColorArray(), indices)
