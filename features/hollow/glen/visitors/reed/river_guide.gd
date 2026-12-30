extends Node3D
## A blue damselfly. +Z is forward. The origin is the rail contact plane.
## All landmarks and the gaze target are in this node's local space.

const WING_SHADER := preload("res://features/hollow/glen/visitors/reed/river_wing.gdshader")
const SHELL_SHADER := preload("res://features/hollow/glen/visitors/reed/river_shell.gdshader")
const SEG_LENGTH := 0.019
const RADII := [0.0118, 0.0107, 0.0097, 0.0088, 0.0078, 0.0068, 0.0059, 0.0049]
const HEAD_AT := Vector3(0.0, 0.052, 0.101)

static var _membranes: Array[ArrayMesh] = []
static var _veins: Array[ArrayMesh] = []
static var _segments: Array[ArrayMesh] = []
var _built := false
var _form: Node3D
var _head: Node3D
var _wings: Array[Node3D] = []
var _legs: Array[Node3D] = []
var _toe: Array[Vector3] = []
var _tail: Array[Node3D] = []
var _ball := SphereMesh.new()
var _blue: ShaderMaterial
var _jade: ShaderMaterial
var _eye: ShaderMaterial
var _silk: ShaderMaterial
var _vein_mat: StandardMaterial3D
var _segment_mat: StandardMaterial3D
var _dark: StandardMaterial3D
var _gold: StandardMaterial3D
var _glint: StandardMaterial3D
var _clock := 0.0
var _fold := 1.0
var _air := 0.0
var _greet := 0.0
var _fold_goal := 1.0
var _air_goal := 0.0
var _greet_goal := 0.0
var _look := Vector3.INF
var _head_angle := Vector3.ZERO

func setup() -> void:
	if _built:
		return
	_built = true
	_ball.radius = 1.0
	_ball.height = 2.0
	_ball.radial_segments = 24
	_ball.rings = 12
	_blue = _shell(Color("123756"), Color("287fa5"))
	_jade = _shell(Color("15534f"), Color("73c4ac"))
	_eye = _shell(Color("102c47"), Color("398e9a"), 1.0)
	_silk = ShaderMaterial.new()
	_silk.shader = WING_SHADER
	_silk.set_shader_parameter("pearl", Color("a0d6cf"))
	_silk.set_shader_parameter("amber", Color("edc27c"))
	_vein_mat = _painted()
	_segment_mat = _painted()
	_dark = _solid(Color("234958"), 0.43, 0.10)
	_gold = _solid(Color("d9b477"), 0.38, 0.24)
	_glint = _solid(Color("d2f0d5"), 0.24, 0.04)
	_glint.emission_enabled = true
	_glint.emission = Color("a7d9cc")
	_glint.emission_energy_multiplier = 0.12
	if _membranes.is_empty():
		for kind in range(2):
			_membranes.append(_wing_mesh(kind))
			_veins.append(_vein_mesh(kind))
		for radius: float in RADII:
			_segments.append(_segment_mesh(radius))
	_form = _joint(self, Vector3.ZERO)
	_make_body()
	_make_tail()
	_make_legs()
	_make_wings()
	_pose(0.0, 0.0)

func _shell(low: Color, high: Color, facets := 0.0) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHELL_SHADER
	mat.set_shader_parameter("low", low)
	mat.set_shader_parameter("high", high)
	mat.set_shader_parameter("compound", facets)
	return mat

func _solid(tint: Color, roughness: float, metal := 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = tint
	mat.roughness = roughness
	mat.metallic = metal
	return mat

func _painted() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.40
	mat.metallic = 0.13
	return mat

func _joint(parent: Node3D, at: Vector3) -> Node3D:
	var node := Node3D.new()
	parent.add_child(node)
	node.position = at
	return node

func _oval(parent: Node3D, at: Vector3, size: Vector3, mat: Material, turn := Vector3.ZERO) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = _ball
	node.material_override = mat
	parent.add_child(node)
	node.position = at
	node.scale = size
	node.rotation = turn
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node

func _mesh(parent: Node3D, shape: Mesh, mat: Material, shadow := false) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = shape
	node.material_override = mat
	if not shadow:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node

static func _tube(s: SurfaceTool, path: Array[Vector3], radius: float, tint: Color, offset: int, sides := 5) -> int:
	var last := Vector3.RIGHT
	for i in range(path.size()):
		var tangent := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		var x := last.slide(tangent).normalized()
		if x.length_squared() < 0.1:
			x = Vector3.UP.slide(tangent).normalized()
		var y := tangent.cross(x).normalized()
		last = x
		var taper := 0.78 + 0.22 * sin(PI * float(i) / maxf(1.0, float(path.size() - 1)))
		for j in range(sides):
			var a := TAU * float(j) / sides
			var n := x * cos(a) + y * sin(a)
			s.set_normal(n)
			s.set_color(tint)
			s.add_vertex(path[i] + n * radius * taper)
		if i > 0:
			for j in range(sides):
				var a := offset + (i - 1) * sides + j
				var b := offset + (i - 1) * sides + (j + 1) % sides
				for index: int in [a, a + sides, b, b, a + sides, b + sides]:
					s.add_index(index)
	return offset + path.size() * sides

static func _arc(a: Vector3, b: Vector3, c: Vector3, d: Vector3, steps: int) -> Array[Vector3]:
	var points: Array[Vector3] = []
	for i in range(steps + 1):
		points.append(a.bezier_interpolate(b, c, d, float(i) / steps))
	return points

func _make_body() -> void:
	# The tapered thorax carries a dorsal saddle and two softly curved stripes.
	var thorax := _oval(_form, Vector3(0, 0.046, 0.026), Vector3(0.016, 0.020, 0.037), _blue)
	thorax.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_oval(_form, Vector3(0, 0.059, 0.027), Vector3(0.011, 0.007, 0.030), _jade)
	_oval(_form, Vector3(0, 0.049, 0.065), Vector3(0.011, 0.012, 0.020), _dark)
	_oval(_form, Vector3(0, 0.053, 0.069), Vector3(0.012, 0.010, 0.006), _jade)
	var trim := SurfaceTool.new()
	trim.begin(Mesh.PRIMITIVE_TRIANGLES)
	var offset := 0
	for side: float in [-1.0, 1.0]:
		var stripe := _arc(Vector3(side * 0.012, 0.048, -0.005),
			Vector3(side * 0.017, 0.055, 0.012), Vector3(side * 0.014, 0.057, 0.041),
			Vector3(side * 0.008, 0.052, 0.058), 16)
		offset = _tube(trim, stripe, 0.0015, Color("b3c986"), offset, 6)
		var flank := _arc(Vector3(side * 0.013, 0.040, 0.002),
			Vector3(side * 0.017, 0.043, 0.020), Vector3(side * 0.015, 0.044, 0.043),
			Vector3(side * 0.009, 0.046, 0.057), 14)
		offset = _tube(trim, flank, 0.0010, Color("63ad9e"), offset, 5)
	_mesh(_form, trim.commit(), _vein_mat)
	_head = _joint(_form, HEAD_AT)
	var skull := _oval(_head, Vector3.ZERO, Vector3(0.026, 0.018, 0.020), _blue)
	skull.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_oval(_head, Vector3(0, -0.006, 0.014), Vector3(0.015, 0.010, 0.009), _jade)
	_oval(_head, Vector3(0, -0.012, 0.014), Vector3(0.008, 0.004, 0.005), _gold)
	for side: float in [-1.0, 1.0]:
		_oval(_head, Vector3(side * 0.020, 0.003, 0.004), Vector3(0.014, 0.018, 0.017),
			_eye, Vector3(0, side * 0.16, side * 0.05))
		_oval(_head, Vector3(side * 0.027, 0.013, 0.014), Vector3(0.0024, 0.0025, 0.0018), _glint)
		_oval(_head, Vector3(side * 0.012, 0.015, 0.008), Vector3(0.0022, 0.0020, 0.0022), _gold)
	_oval(_head, Vector3(0, 0.017, 0.002), Vector3(0.0020, 0.0018, 0.0020), _gold)
	var feelers := SurfaceTool.new()
	feelers.begin(Mesh.PRIMITIVE_TRIANGLES)
	offset = 0
	for side: float in [-1.0, 1.0]:
		var feel := _arc(Vector3(side * 0.007, 0.011, 0.012), Vector3(side * 0.010, 0.018, 0.017),
			Vector3(side * 0.015, 0.020, 0.025), Vector3(side * 0.018, 0.018, 0.029), 8)
		offset = _tube(feelers, feel, 0.00065, Color("b6ad75"), offset)
	_mesh(_head, feelers.commit(), _vein_mat)

static func _profile(t: float, radius: float) -> float:
	return radius * (0.78 + 0.22 * pow(maxf(0.0, sin(PI * t)), 0.65)) * (1.0 - 0.12 * t)

static func _segment_mesh(radius: float) -> ArrayMesh:
	const ROWS := 10
	const SIDES := 16
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(ROWS + 1):
		var t := float(i) / ROWS
		var r := _profile(t, radius)
		var dr := (_profile(minf(1.0, t + 0.001), radius) - _profile(maxf(0.0, t - 0.001), radius))
		var step := minf(1.0, t + 0.001) - maxf(0.0, t - 0.001)
		for j in range(SIDES):
			var a := TAU * float(j) / SIDES
			var n := Vector3(cos(a), sin(a), dr / (step * SEG_LENGTH)).normalized()
			var dorsal := pow(maxf(0.0, sin(a)), 5.0)
			var color := Color("124c70").lerp(Color("58bdb4"), 0.12 + 0.70 * dorsal)
			var collar := 1.0 - smoothstep(0.025, 0.115, absf(t - 0.11))
			color = color.lerp(Color("a8c58a"), 0.70 * collar)
			s.set_normal(n)
			s.set_color(color)
			s.add_vertex(Vector3(r * cos(a), r * sin(a), -SEG_LENGTH * t))
	for i in range(ROWS):
		for j in range(SIDES):
			var p := i * SIDES + j
			var q := i * SIDES + (j + 1) % SIDES
			for index: int in [p, q, p + SIDES, q, q + SIDES, p + SIDES]:
				s.add_index(index)
	return s.commit()

func _make_tail() -> void:
	var parent := _form
	for i in range(RADII.size()):
		var at := Vector3(0, 0.040, -0.009) if i == 0 else Vector3(0, 0, -SEG_LENGTH)
		var joint := _joint(parent, at)
		_tail.append(joint)
		_mesh(joint, _segments[i], _segment_mat, true)
		parent = joint
	var tips := SurfaceTool.new()
	tips.begin(Mesh.PRIMITIVE_TRIANGLES)
	var offset := 0
	for side: float in [-1.0, 1.0]:
		var tip := _arc(Vector3(side * 0.002, 0, -SEG_LENGTH + 0.001),
			Vector3(side * 0.005, 0.001, -SEG_LENGTH - 0.003),
			Vector3(side * 0.005, 0.001, -SEG_LENGTH - 0.009),
			Vector3(side * 0.003, 0, -SEG_LENGTH - 0.012), 8)
		offset = _tube(tips, tip, 0.0018, Color("799d84"), offset, 6)
	_mesh(parent, tips.commit(), _vein_mat)

func _make_legs() -> void:
	var hips := [0.052, 0.024, -0.005]
	var toes := [0.071, 0.025, -0.024]
	for pair in range(3):
		for side: float in [-1.0, 1.0]:
			var hip := Vector3(side * 0.011, 0.040, hips[pair])
			var tip := Vector3(side * 0.026, 0.0008, toes[pair])
			var leg := _joint(_form, hip)
			_legs.append(leg)
			_toe.append(tip - hip)
			var knee := Vector3(side * 0.038, 0.024, lerpf(hip.z, tip.z, 0.72))
			var ankle := tip + Vector3(side * 0.001, 0.004, -0.003)
			var bent := _arc(Vector3.ZERO, (knee - hip) * 0.38 + Vector3.UP * 0.002,
				knee - hip, ankle - hip, 9)
			var shape := SurfaceTool.new()
			shape.begin(Mesh.PRIMITIVE_TRIANGLES)
			var offset := _tube(shape, bent, 0.0021, Color("467985"), 0, 6)
			for finger: float in [-1.0, 0.0, 1.0]:
				var end := tip + Vector3(finger * 0.0026, 0.0, absf(finger) * -0.0015)
				var hook := _arc(ankle - hip, ankle - hip + Vector3(0, -0.001, 0.002),
					end - hip + Vector3(0, 0.0015, 0.0005), end - hip, 5)
				offset = _tube(shape, hook, 0.00085, Color("a7a77b"), offset, 5)
			_mesh(leg, shape.commit(), _vein_mat)
			_oval(leg, knee - hip, Vector3.ONE * 0.0026, _gold)

static func _wing_point(kind: int, u: float, t: float) -> Vector3:
	var length := 0.195 if kind == 0 else 0.178
	var width := 0.00025 + (0.0155 if kind == 0 else 0.0170) * pow(maxf(0.0, sin(PI * t)), 0.63)
	width *= 0.71 + 0.29 * smoothstep(0.12, 0.48, t)
	return Vector3(length * t, 0.0018 * sin(PI * t) * (1.0 - u * u),
		width * u + 0.0018 * sin(PI * t))

static func _wing_mesh(kind: int) -> ArrayMesh:
	const ROWS := 32
	const COLS := 6
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(ROWS + 1):
		var t := float(i) / ROWS
		for j in range(COLS + 1):
			var u := 2.0 * float(j) / COLS - 1.0
			var du := _wing_point(kind, minf(1.0, u + 0.001), t) - _wing_point(kind, maxf(-1.0, u - 0.001), t)
			var dt := _wing_point(kind, u, minf(1.0, t + 0.001)) - _wing_point(kind, u, maxf(0.0, t - 0.001))
			s.set_normal(du.cross(dt).normalized())
			s.set_uv(Vector2(t, (u + 1.0) * 0.5))
			s.add_vertex(_wing_point(kind, u, t))
	for i in range(ROWS):
		for j in range(COLS):
			var a := i * (COLS + 1) + j
			var b := a + COLS + 1
			for index: int in [a, b, a + 1, a + 1, b, b + 1]:
				s.add_index(index)
	return s.commit()

static func _vein_mesh(kind: int) -> ArrayMesh:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var offset := 0
	var fine := Color("83b5aa")
	var rim := Color("bbbc81")
	for u: float in [-0.96, -0.35, 0.30, 0.96]:
		var path: Array[Vector3] = []
		for i in range(25):
			var t := float(i) / 24.0
			var bend := u + (1.0 - absf(u)) * 0.16 * sin(t * PI * 1.3)
			path.append(_wing_point(kind, bend, t) + Vector3.UP * 0.00015)
		offset = _tube(s, path, 0.00062 if absf(u) > 0.9 else 0.00042,
			rim if absf(u) > 0.9 else fine, offset)
	# Staggered cross veins branch into small, irregular cells.
	for side: float in [-1.0, 1.0]:
		for i in range(9):
			var t := 0.16 + float(i) * 0.084 + (0.018 if side > 0.0 else 0.0)
			var path: Array[Vector3] = []
			for j in range(5):
				var f := float(j) / 4.0
				var u := side * lerpf(0.08, 0.94, f)
				var at := minf(0.99, t + 0.052 * sin(f * PI * 0.5))
				path.append(_wing_point(kind, u, at) + Vector3.UP * 0.00015)
			offset = _tube(s, path, 0.00034, fine.lerp(rim, 0.25), offset)
	# A warm pterostigma is a short thickened patch on the leading margin.
	var stigma: Array[Vector3] = []
	for i in range(7):
		stigma.append(_wing_point(kind, 0.78, 0.79 + 0.095 * float(i) / 6.0) + Vector3.UP * 0.0003)
	_tube(s, stigma, 0.0011, Color("d8ad65"), offset, 6)
	return s.commit()

func _make_wings() -> void:
	for kind in range(2):
		for side: float in [-1.0, 1.0]:
			var at := Vector3(side * (0.013 if kind == 0 else 0.010),
				0.057 if kind == 0 else 0.054, 0.047 if kind == 0 else 0.014)
			var hinge := _joint(_form, at)
			_wings.append(hinge)
			_mesh(hinge, _membranes[kind], _silk)
			_mesh(hinge, _veins[kind], _vein_mat)
			_oval(_form, at, Vector3(0.0035, 0.0030, 0.0045), _gold)

## rest and greet keep the feet on the rail. fly uses amount as flight
## weight. settle uses amount as the progress from flight to a full grip.
func act(mode: String, amount: float, look: Vector3 = Vector3.INF) -> void:
	if not is_finite(amount):
		return
	var a := clampf(amount, 0.0, 1.0)
	match mode:
		"rest":
			_fold_goal = 1.0
			_air_goal = 0.0
			_greet_goal = 0.0
		"fly":
			_fold_goal = 1.0 - a
			_air_goal = a
			_greet_goal = 0.0
		"settle":
			_fold_goal = a
			_air_goal = 1.0 - a
			_greet_goal = 0.0
		"greet":
			_fold_goal = 1.0
			_air_goal = 0.0
			_greet_goal = a
		_:
			return
	_look = look if look.is_finite() else Vector3.INF

func advance(delta: float, hour: float) -> void:
	if not _built or not is_finite(delta) or delta < 0.0:
		return
	var dt := minf(delta, 0.1)
	_clock = fposmod(_clock + dt, 1024.0)
	var follow := 1.0 - exp(-dt * 8.0)
	_fold = lerpf(_fold, _fold_goal, follow)
	_air = lerpf(_air, _air_goal, follow)
	_greet = lerpf(_greet, _greet_goal, follow)
	var breeze := 0.7 + 0.15 * sin(hour * 0.48) if is_finite(hour) else 0.7
	_pose(breeze, dt)

func _pose(breeze: float, dt: float) -> void:
	_form.rotation.x = 0.075 * _air
	var gaze := _look - HEAD_AT if _look.is_finite() else Vector3.ZERO
	var yaw := clampf(atan2(gaze.x, gaze.z), -0.72, 0.72) if gaze.length_squared() > 0.0001 else 0.09 * sin(_clock * 1.5)
	var pitch := -clampf(atan2(gaze.y, Vector2(gaze.x, gaze.z).length()), -0.35, 0.35) if gaze.length_squared() > 0.0001 else 0.0
	var wanted := Vector3(pitch, yaw, _greet * (0.20 + 0.10 * sin(_clock * 2.4)))
	_head_angle = _head_angle.lerp(wanted, 1.0 - exp(-dt * 9.0))
	_head.rotation = _head_angle
	for i in range(_tail.size()):
		var wave := _clock * (1.8 + _air * 1.2) - float(i) * 0.53
		_tail[i].rotation.y = (0.012 + 0.027 * _air) * sin(wave)
		_tail[i].rotation.x = (0.009 + 0.020 * _air) * cos(wave * 0.93)
	for i in range(_legs.size()):
		var lift := 0.74 * _greet if i < 2 else 0.0
		var side := -1.0 if i % 2 == 0 else 1.0
		var tuck := 1.45 if i < 2 else (1.05 if i < 4 else 0.65)
		# The toes first sweep outward and up, then fold back beneath the
		# thorax. A single forward rotation drives the front toes into the rail.
		var sweep := 0.72 * sin(PI * _air) - 0.12 * _air
		_legs[i].basis = Basis.from_euler(Vector3(tuck * _air - lift, 0.0, side * sweep))
	var fold := smoothstep(0.0, 1.0, _fold)
	for i in range(_wings.size()):
		var side := -1.0 if i % 2 == 0 else 1.0
		var kind := int(i / 2)
		var open := Vector3(side, 0.045, -0.18 if kind == 0 else -0.37).normalized()
		var closed := Vector3(side * (0.10 if kind == 0 else 0.035), 0.18 if kind == 0 else 0.10, -1.0).normalized()
		var direction := open.lerp(closed, fold).normalized()
		var chord := Vector3(0, side * fold, side * (1.0 - fold)).slide(direction).normalized()
		var normal := chord.cross(direction).normalized()
		var stroke := _air * (0.46 + 0.12 * sin(_clock * 3.1)) * sin(_clock * TAU * 7.1 + kind * 0.55)
		stroke += (1.0 - _air) * breeze * 0.018 * sin(_clock * 2.0 + kind * 0.7)
		_wings[i].basis = Basis(direction, normal, chord) * Basis(Vector3.BACK, stroke)

## The rail is flat. Fingers give six different footholds. On arrival,
## pivot each leg about its own hip and shorten the reach along the shank,
## preserving its width. The ordinary flight pose resets each frame.
func grip(index: int, world_tip: Vector3, amount: float) -> void:
	if index < 0 or index >= _legs.size() or not world_tip.is_finite() or amount <= .0:
		return
	var leg: Node3D = _legs[index]
	var arch := _toe[index]
	var desired := _form.to_local(world_tip) - leg.position
	if desired.length_squared() < .0001 or desired.length_squared() > .0072:
		return
	var reach := (leg.basis*arch).lerp(desired,clampf(amount,.0,1.0))
	var along := arch.normalized()
	var turn := Basis(Quaternion(along,reach.normalized()))
	var rise := along * (reach.length()/arch.length()-1.0)
	leg.basis = turn * Basis(Vector3.RIGHT+rise*along.x, Vector3.UP+rise*along.y, Vector3.BACK+rise*along.z)

func face_point() -> Vector3:
	return _form.transform * (_head.transform * Vector3(0, 0, 0.021)) if _built else Vector3.INF

func foot_point(index: int) -> Vector3:
	if not _built or index < 0 or index >= _legs.size():
		return Vector3.INF
	return _form.transform * (_legs[index].transform * _toe[index])

func feet() -> Array[Vector3]:
	## Front left/right, middle left/right, hind left/right.
	var points: Array[Vector3] = []
	for i in range(_legs.size()):
		points.append(foot_point(i))
	return points
