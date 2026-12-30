extends Node3D
## Two small water beetles. All pose inputs and returned marks are world-space.
## +Z is the boat's heading. The caller owns the boat and the water plane.

const ROPE_STEPS := 9
const HEAD_PIVOT := Vector3(0.0, 0.013, 0.040)
const EYE_MARK := Vector3(0.025, 0.011, 0.037)
const NOSE_MARK := Vector3(0.0, -0.002, 0.042)

## Builds a few small, reusable sculpted meshes with vertex colour.
class Sculpt:
	var surface := SurfaceTool.new()
	var count := 0

	func _init() -> void:
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)

	func vertex(p: Vector3, n: Vector3, c: Color) -> int:
		var id := count
		surface.set_normal(n.normalized())
		surface.set_color(c)
		surface.add_vertex(p)
		count += 1
		return id

	func quad(a: int, b: int, c: int, d: int) -> void:
		for i: int in [a, b, c, a, c, d]:
			surface.add_index(i)

	func ellipsoid(center: Vector3, r: Vector3, high: Color, low: Color, sides: int = 16, rings: int = 9, axes: Basis = Basis.IDENTITY) -> void:
		var first := count
		for j in range(rings + 1):
			var phi := PI * float(j) / float(rings)
			for i in range(sides):
				var a := TAU * float(i) / float(sides)
				var n := Vector3(sin(phi) * cos(a), cos(phi), sin(phi) * sin(a))
				var p := center + axes * (n * r)
				var normal := axes * Vector3(n.x / r.x, n.y / r.y, n.z / r.z).normalized()
				vertex(p, normal, low.lerp(high, smoothstep(-0.8, 0.9, n.y)))
		for j in range(rings):
			for i in range(sides):
				var a := first + j * sides + i
				var b := first + j * sides + (i + 1) % sides
				quad(a, a + sides, b + sides, b)

	func tube(path: Array, radius: float, color: Color, sides: int = 6) -> void:
		var first := count
		var last := Vector3.RIGHT
		for i in range(path.size()):
			var p: Vector3 = path[i]
			var before: Vector3 = path[maxi(0, i - 1)]
			var after: Vector3 = path[mini(path.size() - 1, i + 1)]
			var tangent := (after - before).normalized()
			var across := last.slide(tangent).normalized()
			if across.length_squared() < 0.1:
				across = Vector3.UP.slide(tangent).normalized()
			var other := tangent.cross(across).normalized()
			last = across
			for j in range(sides):
				var a := TAU * float(j) / float(sides)
				var n := across * cos(a) + other * sin(a)
				vertex(p + n * radius, n, color)
		for i in range(path.size() - 1):
			for j in range(sides):
				var a := first + i * sides + j
				var b := first + i * sides + (j + 1) % sides
				quad(a, a + sides, b + sides, b)

	func mesh() -> ArrayMesh:
		return surface.commit()

static var _ready_assets := false
static var _shells: Array[ArrayMesh] = []
static var _belly: ArrayMesh
static var _head: ArrayMesh
static var _eyes: ArrayMesh
static var _oar: ArrayMesh
static var _ripple: ArrayMesh
static var _rod: CylinderMesh
static var _ball: SphereMesh
static var _shell_mat: StandardMaterial3D
static var _body_mat: StandardMaterial3D
static var _eye_mat: StandardMaterial3D
static var _water_mat: StandardMaterial3D
static var _limb_mat: StandardMaterial3D
static var _joint_mat: StandardMaterial3D
static var _rope_mat: StandardMaterial3D

var _built := false
var _bodies: Array[MeshInstance3D] = []
var _heads: Array[Node3D] = []
var _limbs: MultiMeshInstance3D
var _joints: MultiMeshInstance3D
var _oars: MultiMeshInstance3D
var _rings: MultiMeshInstance3D
var _cords: MultiMeshInstance3D
var _body_frames: Array[Transform3D] = []
var _head_frames: Array[Transform3D] = []
var _harnesses: Array[Vector3] = []
var _water_marks: Array[Vector3] = []
var _bounds := AABB()
var _world_to_local := Transform3D.IDENTITY

static func _material(c: Color, rough: float, metal: float = 0.0, vertex_color: bool = false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = c
	mat.roughness = rough
	mat.metallic = metal
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = vertex_color
	mat.vertex_color_is_srgb = vertex_color
	return mat

## A domed, split wing case with a rounded lip and a tapered rear.
static func _shell_point(u: float, theta: float, side: float) -> Vector3:
	var v := maxf(0.0, sin(PI * u))
	var w := 0.046 * pow(v, 0.60) * lerpf(0.92, 1.04, u)
	var h := 0.037 * pow(v, 0.66)
	var gap := 0.0011 * v
	return Vector3(side * (gap + w * sin(theta)), 0.009 + 0.003 * v + h * cos(theta), lerpf(-0.073, 0.047, u))

static func _shell_normal(u: float, theta: float, side: float) -> Vector3:
	var e := 0.0003
	var du := _shell_point(minf(0.9999, u + e), theta, side) - _shell_point(maxf(0.0001, u - e), theta, side)
	var dv := _shell_point(u, minf(PI * 0.5, theta + e), side) - _shell_point(u, maxf(0.0, theta - e), side)
	return (du.cross(dv) * side).normalized()

static func _shell_vertex(s: Sculpt, u: float, theta: float, side: float, tint: Color, lift: float = 0.0) -> int:
	var n := _shell_normal(u, theta, side)
	return s.vertex(_shell_point(u, theta, side) + n * lift, n, tint)

static func _stripe(s: Sculpt, side: float, u0: float, u1: float, angle: float, bend: float, width: float, tint: Color) -> void:
	var first := s.count
	for i in range(25):
		var t := float(i) / 24.0
		var u := lerpf(u0, u1, t)
		var a := angle + bend * sin(PI * t)
		var w := width * pow(maxf(0.001, sin(PI * t)), 0.55)
		_shell_vertex(s, u, clampf(a - w, 0.0, PI * 0.5), side, tint, 0.00025)
		_shell_vertex(s, u, clampf(a + w, 0.0, PI * 0.5), side, tint, 0.00025)
	for i in range(24):
		var a := first + i * 2
		if side > 0.0:
			s.quad(a, a + 1, a + 3, a + 2)
		else:
			s.quad(a, a + 2, a + 3, a + 1)

static func _spot(s: Sculpt, side: float, u: float, theta: float, du: float, dt: float, tint: Color, edge: Color) -> void:
	var first := s.count
	_shell_vertex(s, u, theta, side, tint, 0.00035)
	for ring in range(1, 4):
		var r := float(ring) / 3.0
		for i in range(18):
			var a := TAU * float(i) / 18.0
			_shell_vertex(s, u + du * r * cos(a), theta + dt * r * sin(a), side, tint.lerp(edge, r * r), 0.00035)
	for i in range(18):
		s.surface.add_index(first)
		var a := first + 1 + i
		var b := first + 1 + (i + 1) % 18
		s.surface.add_index(b if side > 0.0 else a)
		s.surface.add_index(a if side > 0.0 else b)
	for ring in range(2):
		for i in range(18):
			var a := first + 1 + ring * 18 + i
			var b := first + 1 + ring * 18 + (i + 1) % 18
			if side > 0.0:
				s.quad(a, b, b + 18, a + 18)
			else:
				s.quad(a, a + 18, b + 18, b)

static func _case_mesh(which: int) -> ArrayMesh:
	var s := Sculpt.new()
	var dark: Color = Color("173c4b") if which == 0 else Color("303765")
	var mid: Color = Color("278a91") if which == 0 else Color("555cab")
	var light: Color = Color("66b5a1") if which == 0 else Color("7b8cc0")
	for side: float in [-1.0, 1.0]:
		var first := s.count
		for j in range(37):
			var u := lerpf(0.0001, 0.9999, float(j) / 36.0)
			for i in range(17):
				var a := PI * 0.5 * float(i) / 16.0
				var c := dark.lerp(mid, 0.30 + 0.66 * cos(a))
				c = c.lerp(light, 0.17 * sin(PI * u) * cos(a * 0.8))
				_shell_vertex(s, u, a, side, c)
		for j in range(36):
			for i in range(16):
				var a := first + j * 17 + i
				if side > 0.0:
					s.quad(a, a + 1, a + 18, a + 17)
				else:
					s.quad(a, a + 17, a + 18, a + 1)
		# Shallow lengthwise grooves and a soft warm rim.
		for k in range(5):
			_stripe(s, side, 0.07 + 0.025 * k, 0.96 - 0.015 * k, 0.19 + 0.25 * k,
				0.045 * sin(float(k) + 0.6), 0.009, mid.lerp(dark, 0.42))
		var rim: Array = []
		for i in range(37):
			var u := lerpf(0.002, 0.998, float(i) / 36.0)
			rim.append(_shell_point(u, PI * 0.5, side))
		s.tube(rim, 0.0013, Color("9a8652"))
		var seam: Array = []
		for i in range(37):
			seam.append(_shell_point(lerpf(0.002, 0.998, float(i) / 36.0), 0.0, side))
		s.tube(seam, 0.00075, dark.lerp(light, 0.35))
		if which == 0:
			_spot(s, side, 0.73, 0.78, 0.068, 0.23, Color("c2a55f"), Color("648d79"))
			_spot(s, side, 0.64, 1.02, 0.024, 0.085, Color("d0b476"), mid)
			_spot(s, side, 0.30, 0.99, 0.044, 0.16, Color("77b5a7"), mid)
		else:
			_spot(s, side, 0.69, 0.62, 0.057, 0.18, Color("9ebac2"), mid)
			_spot(s, side, 0.52, 0.91, 0.037, 0.13, Color("b5ad83"), mid)
			_spot(s, side, 0.32, 0.68, 0.048, 0.15, Color("8ca4b8"), mid)
		# A woven sling crosses the rear of the case and meets the copper eye.
		var band := s.count
		for i in range(19):
			var a := PI * 0.5 * float(i) / 18.0
			_shell_vertex(s, 0.205, a, side, Color("71865c"), 0.0008)
			_shell_vertex(s, 0.267, a, side, Color("a8a16b"), 0.0008)
		for i in range(18):
			var a := band + i * 2
			if side > 0.0:
				s.quad(a, a + 2, a + 3, a + 1)
			else:
				s.quad(a, a + 1, a + 3, a + 2)
	var ring: Array = []
	var c := _harness_center()
	for i in range(25):
		var a := TAU * float(i) / 24.0
		ring.append(c + Vector3(0.006 * sin(a), 0.0, 0.006 * cos(a)))
	s.tube(ring, 0.0015, Color("c39754"), 8)
	return s.mesh()

static func _harness_center() -> Vector3:
	var p := _shell_point(0.237, 0.0, 1.0)
	return Vector3(0.0, p.y + 0.0018, p.z)

static func _harness_mark() -> Vector3:
	return _harness_center() + Vector3(0.0, 0.0, -0.006)

static func _body_mesh() -> ArrayMesh:
	var s := Sculpt.new()
	s.ellipsoid(Vector3(0.0, -0.001, -0.007), Vector3(0.046, 0.020, 0.067), Color("665b43"), Color("333e32"), 24, 12)
	for z: float in [-0.044, -0.020, 0.004]:
		s.ellipsoid(Vector3(0.0, -0.008, z), Vector3(0.041, 0.013, 0.018), Color("72674b"), Color("42442f"))
	s.ellipsoid(Vector3(0.0, 0.005, 0.029), Vector3(0.039, 0.025, 0.027), Color("557768"), Color("494937"), 22, 11)
	return s.mesh()

static func _eye_axes(side: float) -> Basis:
	var forward := Vector3(side * 0.70, 0.30, 0.68).normalized()
	var right := Vector3.UP.cross(forward).normalized()
	return Basis(right, forward.cross(right).normalized(), forward)

static func _head_mesh() -> ArrayMesh:
	var s := Sculpt.new()
	s.ellipsoid(Vector3(0.0, 0.0, 0.017), Vector3(0.030, 0.024, 0.026), Color("54766b"), Color("66533b"), 22, 12)
	for side: float in [-1.0, 1.0]:
		# A low, sloping socket follows the head rather than a round button.
		var axes := _eye_axes(side)
		s.ellipsoid(Vector3(side * 0.023, 0.009, 0.030), Vector3(0.0115, 0.0105, 0.0060),
			Color("aa8755"), Color("544933"), 18, 9, axes)
		var brow: Array = []
		for i in 11:
			var t := float(i) / 10.0
			brow.append(Vector3(side * 0.023, 0.009, 0.030) + axes * Vector3(
				lerpf(-0.009, 0.009, t), 0.007 + 0.003 * sin(PI * t), 0.0035))
		s.tube(brow, 0.00085, Color("988252"))
		var feeler: Array = []
		for i in range(9):
			var t := float(i) / 8.0
			feeler.append(Vector3(side * (0.012 + 0.016 * t), 0.009 + 0.010 * sin(PI * t), 0.035 + 0.025 * t))
		s.tube(feeler, 0.00115, Color("90774e"))
		s.ellipsoid(feeler[8], Vector3(0.0023, 0.0025, 0.0035), Color("c3a263"), Color("76613b"), 10, 6)
	var mouth: Array = []
	for i in range(9):
		var x := lerpf(-0.009, 0.009, float(i) / 8.0)
		mouth.append(Vector3(x, -0.008 + 0.002 * pow(x / 0.009, 2.0), 0.041 - absf(x) * 0.15))
	s.tube(mouth, 0.0008, Color("403b29"))
	return s.mesh()

static func _eye_mesh() -> ArrayMesh:
	var s := Sculpt.new()
	for side: float in [-1.0, 1.0]:
		var axes := _eye_axes(side)
		var at := Vector3(side * 0.025, 0.010, 0.034)
		s.ellipsoid(at, Vector3(0.0087, 0.0088, 0.0057), Color("51492d"), Color("222d29"), 20, 10, axes)
		s.ellipsoid(at + axes * Vector3(-0.0022, 0.0032, 0.0050), Vector3(0.0018, 0.0015, 0.0009),
			Color("e9ce94"), Color("baa16d"), 12, 6, axes)
		s.ellipsoid(at + axes * Vector3(0.0027, -0.0014, 0.0052), Vector3(0.00075, 0.00075, 0.0006),
			Color("d3bb83"), Color("9d895f"), 10, 6, axes)
	return s.mesh()

static func _oar_mesh() -> ArrayMesh:
	var s := Sculpt.new()
	# The folded paddle is broad at its tip and pinches into the leg.
	var first := s.count
	for j in range(13):
		var t := float(j) / 12.0
		var w := 0.0080 * pow(maxf(0.0001, sin(PI * t)), 0.65) * lerpf(0.65, 1.16, t)
		for i in range(8):
			var a := TAU * float(i) / 8.0
			var p := Vector3(w * cos(a), 0.0017 * sin(a) * sin(PI * t), 0.030 * t)
			var n := Vector3(cos(a) * 0.25, sin(a), 0.10 * (2.0 * t - 1.0)).normalized()
			s.vertex(p, n, Color("82966a").lerp(Color("b8a16c"), t * 0.6))
	for j in range(12):
		for i in range(8):
			var a := first + j * 8 + i
			var b := first + j * 8 + (i + 1) % 8
			s.quad(a, a + 8, b + 8, b)
	for side: float in [-1.0, 0.0, 1.0]:
		var rib: Array = [Vector3(0.0, 0.0010, 0.003), Vector3(side * 0.002, 0.0020, 0.015), Vector3(side * 0.004, 0.0012, 0.024)]
		s.tube(rib, 0.00032, Color("b6aa77"), 5)
	return s.mesh()

static func _ripple_mesh() -> ArrayMesh:
	var s := Sculpt.new()
	for arc in range(2):
		var first := s.count
		for i in range(27):
			var t := float(i) / 26.0
			var a := TAU * (float(arc) * 0.51 + t * 0.40)
			var fade := pow(maxf(0.0, sin(PI * t)), 0.6)
			for r: float in [0.027, 0.029]:
				var c := Color(0.68, 0.83, 0.73, 0.42 * fade)
				s.vertex(Vector3(r * cos(a), 0.0, r * sin(a) * 0.78), Vector3.UP, c)
		for i in range(26):
			var a := first + i * 2
			s.quad(a, a + 1, a + 3, a + 2)
	return s.mesh()

static func _assets() -> void:
	if _ready_assets:
		return
	_shells.append(_case_mesh(0))
	_shells.append(_case_mesh(1))
	_belly = _body_mesh()
	_head = _head_mesh()
	_eyes = _eye_mesh()
	_oar = _oar_mesh()
	_ripple = _ripple_mesh()
	_shell_mat = _material(Color.WHITE, 0.28, 0.12, true)
	_shell_mat.clearcoat_enabled = true
	_shell_mat.clearcoat = 0.32
	_shell_mat.clearcoat_roughness = 0.29
	_body_mat = _material(Color.WHITE, 0.58, 0.04, true)
	_eye_mat = _material(Color.WHITE, 0.13, 0.12, true)
	_water_mat = _material(Color.WHITE, 0.50, 0.0, true)
	_water_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_water_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_limb_mat = _material(Color("796148"), 0.52, 0.05)
	_joint_mat = _material(Color("a58955"), 0.48, 0.05)
	_rope_mat = _material(Color("b5a06c"), 0.72)
	_rod = CylinderMesh.new()
	_rod.top_radius = 0.70
	_rod.bottom_radius = 1.0
	_rod.height = 1.0
	_rod.radial_segments = 7
	_rod.rings = 1
	_rod.cap_top = false
	_rod.cap_bottom = false
	_ball = SphereMesh.new()
	_ball.radius = 1.0
	_ball.height = 2.0
	_ball.radial_segments = 10
	_ball.rings = 6
	_ready_assets = true

func _mesh_node(mesh: Mesh, mat: Material, parent: Node3D, shadow: bool = false) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = mat
	if not shadow:
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(n)
	return n

func _multi(mesh: Mesh, mat: Material, count: int) -> MultiMeshInstance3D:
	var n := MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = count
	n.multimesh = mm
	n.material_override = mat
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)
	return n

func setup() -> void:
	if _built:
		return
	_assets()
	for i in range(2):
		var body := Node3D.new()
		add_child(body)
		_mesh_node(_belly, _body_mat, body)
		_bodies.append(_mesh_node(_shells[i], _shell_mat, body, true))
		# The shell's parent carries the complete body transform.
		var head := Node3D.new()
		add_child(head)
		_mesh_node(_head, _body_mat, head)
		_mesh_node(_eyes, _eye_mat, head)
		_heads.append(head)
	_limbs = _multi(_rod, _limb_mat, 24)
	_joints = _multi(_ball, _joint_mat, 24)
	_oars = _multi(_oar, _body_mat, 8)
	_rings = _multi(_ripple, _water_mat, 8)
	_cords = _multi(_rod, _rope_mat, 2 * ROPE_STEPS)
	_built = true
	hide()

static func _segment(a: Vector3, b: Vector3, radius: float) -> Transform3D:
	var d := b - a
	var length := d.length()
	if length < 0.00001:
		return Transform3D(Basis.from_scale(Vector3.ONE * 0.00001), a)
	var basis := Basis(Quaternion(Vector3.UP, d / length)) * Basis.from_scale(Vector3(radius, length + radius * 0.45, radius))
	return Transform3D(basis, (a + b) * 0.5)

static func _flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0.0, v.z)

## The first beetle glances, the second answers a little later. As they look
## together, their paddle rhythms briefly line up before drifting apart again.
static func _glance(time: float, index: int) -> float:
	return smoothstep(0.35, 0.90, cos(time * TAU / 5.2 - float(index) * 0.42))

static func _stroke_phase(time: float, index: int) -> float:
	var offset := lerpf(float(index) * 1.23, 0.0, _glance(time, index))
	return time * TAU * 1.56 + offset + 0.16 * sin(time * 1.9 + float(index))

func _cover(p: Vector3, radius: float) -> void:
	var box := AABB(p - Vector3.ONE * radius, Vector3.ONE * radius * 2.0)
	_bounds = box if _bounds.size == Vector3.ZERO else _bounds.merge(box)

func _set_multi_world(node: MultiMeshInstance3D, index: int, frame: Transform3D) -> void:
	# Every multimesh is an identity child, even under a rotated route.
	node.multimesh.set_instance_transform(index, _world_to_local * frame)

func _multi_frame(node: MultiMeshInstance3D, index: int) -> Transform3D:
	return global_transform * node.multimesh.get_instance_transform(index)

## `bow_moorings` contains the actual left and right eyelet positions in world
## space. Speed, effort and spread are in 0..1. The default water height is the
## boat frame origin. Pass `water_y` explicitly for a bobbing hull.
func pose(time: float, boat_frame: Transform3D, bow_moorings: Array, speed: float, effort: float,
		look_at: Vector3 = Vector3.INF, towing: bool = true, spread: float = 0.0, water_y: float = INF) -> void:
	setup()
	if not is_finite(time) or not boat_frame.origin.is_finite() or not boat_frame.basis.z.is_finite():
		finish()
		return
	var forward := _flat(boat_frame.basis.z).normalized()
	if forward.length_squared() < 0.1:
		finish()
		return
	var right := Vector3.UP.cross(forward).normalized()
	var water := water_y if is_finite(water_y) else boat_frame.origin.y
	_world_to_local = global_transform.affine_inverse()
	var bow := boat_frame * Vector3(0.0, 0.0, 0.295)
	var eyelets: Array[Vector3] = []
	for i in range(2):
		var p := bow + right * (-0.012 if i == 0 else 0.012)
		if i < bow_moorings.size() and typeof(bow_moorings[i]) == TYPE_VECTOR3 and bow_moorings[i].is_finite():
			p = bow_moorings[i]
		eyelets.append(p)
	var bow_center := (eyelets[0] + eyelets[1]) * 0.5
	var push := clampf(speed, 0.0, 1.0) * (0.30 + 0.70 * clampf(effort, 0.0, 1.0))
	var splay := clampf(spread, 0.0, 1.0)
	_body_frames.clear()
	_head_frames.clear()
	_harnesses.clear()
	_water_marks.clear()
	_bounds = AABB()
	for i in range(2):
		var side := -1.0 if i == 0 else 1.0
		var phase := _stroke_phase(time, i)
		var sway := sin(time * 2.1 + float(i) * 2.4)
		var p := bow_center + forward * (0.218 + 0.009 * sin(phase) * push + 0.018 * splay)
		p += right * side * (0.092 + 0.053 * splay + 0.002 * sway)
		p.y = water + 0.0012 * sin(phase * 0.5)
		var yaw := side * (0.035 + 0.12 * splay) + 0.023 * sway * push
		var heading := atan2(forward.x, forward.z) + yaw
		var basis := Basis(Vector3.UP, heading) * Basis(Vector3.RIGHT, 0.018 * cos(phase) * push) * Basis(Vector3.BACK, 0.024 * sin(phase) * push)
		var frame := Transform3D(basis, p)
		_body_frames.append(frame)
		var body_parent := _bodies[i].get_parent() as Node3D
		body_parent.global_transform = frame
		var glance := _glance(time, i)
		var head_yaw := -side * 0.48 * glance
		var head_pitch := -0.05 * glance
		if look_at.is_finite():
			var local_look := frame.affine_inverse() * look_at - HEAD_PIVOT
			var desired_yaw := clampf(atan2(local_look.x, maxf(0.035, local_look.z)), -0.82, 0.82)
			var desired_pitch := clampf(atan2(local_look.y, maxf(0.035, _flat(local_look).length())), -0.36, 0.36)
			var attention := 0.83 - 0.55 * glance
			head_yaw = lerpf(head_yaw, desired_yaw, attention)
			head_pitch = lerpf(head_pitch, -desired_pitch, attention)
		var head_frame := frame * Transform3D(Basis(Vector3.UP, head_yaw) * Basis(Vector3.RIGHT, head_pitch), HEAD_PIVOT)
		_heads[i].global_transform = head_frame
		_head_frames.append(head_frame)
		_harnesses.append(frame * _harness_mark())
		_water_marks.append(Vector3(p.x, water, p.z))
		_cover(p, 0.125)
	# Water-contact limb motion is expressed in each body's frame. The oars skim
	# the surface on the return stroke and push back through it on the power stroke.
	var limb_id := 0
	var joint_id := 0
	var oar_id := 0
	var ring_id := 0
	for i in range(2):
		var frame := _body_frames[i]
		for side: float in [-1.0, 1.0]:
			# The inside feet tuck in while towing abreast in the narrow channel.
			# Their outer neighbours keep a full stroke. Wider water opens the feet.
			var tuck := 1.0 - splay if side * (-1.0 if i == 0 else 1.0) < 0.0 else 0.0
			for leg in range(3):
				var phase := _stroke_phase(time, i) + float(leg) * 1.85 + side * 0.22
				var stroke := sin(phase)
				var active := (0.18 + 0.82 * push) * (1.0 - 0.10 * _glance(time, i))
				var z: float = [0.027, -0.001, -0.033][leg]
				var hip := frame * Vector3(side * 0.030, 0.000, z)
				var knee := frame * Vector3(side * (lerpf(0.047, 0.041, tuck) + 0.004 * active * cos(phase)), 0.002 + 0.005 * maxf(0.0, -stroke), z + 0.010 * active * stroke)
				var tip := frame * Vector3(side * (lerpf(0.069, 0.052, tuck) + 0.006 * active * cos(phase)), 0.0, z - 0.023 * active * stroke + (0.010 if leg == 0 else -0.008))
				tip.y = water + 0.0005 + 0.0025 * maxf(0.0, -stroke) * active
				_set_multi_world(_limbs, limb_id, _segment(hip, knee, 0.0032 if leg == 0 else 0.0036))
				_set_multi_world(_limbs, limb_id + 1, _segment(knee, tip, 0.0024))
				limb_id += 2
				_set_multi_world(_joints, joint_id, Transform3D(Basis.from_scale(Vector3.ONE * 0.0038), knee))
				_set_multi_world(_joints, joint_id + 1, Transform3D(Basis.from_scale(Vector3.ONE * 0.0025), tip))
				joint_id += 2
				if leg > 0:
					var ox := lerpf(0.74 + 0.14 * cos(phase), 0.31 + 0.06 * cos(phase), tuck)
					var oz := lerpf(-0.68 + 0.21 * stroke, -0.96 + 0.12 * stroke, tuck)
					var outward := (frame.basis * Vector3(side * ox, 0.0, oz)).normalized()
					var angle := atan2(outward.x, outward.z)
					_set_multi_world(_oars, oar_id, Transform3D(Basis(Vector3.UP, angle), tip))
					oar_id += 1
					var r := 0.34 + 0.56 * active * (0.5 + 0.5 * stroke)
					var ring_pos := Vector3(tip.x, water + 0.0015, tip.z)
					var ring_basis := Basis(Vector3.UP, angle) * Basis.from_scale(Vector3(r, 1.0, r))
					_set_multi_world(_rings, ring_id, Transform3D(ring_basis, ring_pos))
					ring_id += 1
				_cover(tip, 0.035)
	# A continuous, gently sagging line meets each real eyelet and dorsal sling.
	_rings.visible = true
	_cords.visible = towing
	if towing:
		for i in range(2):
			var a := eyelets[i]
			var b := _harnesses[i]
			var sag := minf(0.024, a.distance_to(b) * 0.13)
			var prev := a
			for j in range(1, ROPE_STEPS + 1):
				var t := float(j) / float(ROPE_STEPS)
				var p := a.lerp(b, t)
				p.y -= sag * sin(PI * t)
				if j < ROPE_STEPS:
					p.y = maxf(p.y, water + 0.0018)
				_set_multi_world(_cords, i * ROPE_STEPS + j - 1, _segment(prev, p, 0.00165))
				_cover(p, 0.002)
				prev = p
			_cover(a, 0.002)
	show()

## Shore work uses two supplied world frames. +Z faces the work and each
## origin is the ground under the feet. This presentation has no water rings
## or towing lines. It is safe to sample in either time direction.
func helper_pose(time: float, frames: Array, effort: float, look_at: Vector3) -> void:
	setup()
	if not is_finite(time) or frames.size() != 2:
		finish()
		return
	for value: Variant in frames:
		if typeof(value) != TYPE_TRANSFORM3D:
			finish()
			return
		var f: Transform3D = value
		if not f.origin.is_finite() or not f.basis.x.is_finite() or not f.basis.y.is_finite() or not f.basis.z.is_finite() or f.basis.determinant() < 0.000001:
			finish()
			return
	var work := clampf(effort, 0.0, 1.0) if is_finite(effort) else 0.0
	_world_to_local = global_transform.affine_inverse()
	_body_frames.clear()
	_head_frames.clear()
	_harnesses.clear()
	_water_marks.clear()
	_bounds = AABB()
	_cords.hide()
	_rings.hide()
	var ground: Array[Transform3D] = []
	for f: Transform3D in frames:
		ground.append(Transform3D(f.basis.orthonormalized(), f.origin))
	for i in 2:
		var base := ground[i]
		var beat := time * TAU * 1.12 + float(i) * PI
		# The lower belly clears the ground; the little feet carry the weight.
		var body := base * Transform3D(Basis(Vector3.BACK, 0.025 * sin(beat) * work),
			Vector3(0.002 * cos(beat) * work, 0.024 + 0.001 * sin(beat) * work, 0.0))
		_body_frames.append(body)
		(_bodies[i].get_parent() as Node3D).global_transform = body
		var partner := ground[1 - i].origin + ground[1 - i].basis.y * 0.045
		var target := look_at if look_at.is_finite() else partner
		target = target.lerp(partner, 0.52 * _glance(time, i))
		var toward := body.affine_inverse() * target - HEAD_PIVOT
		var yaw := clampf(atan2(toward.x, maxf(0.035, toward.z)), -0.82, 0.82)
		var pitch := -clampf(atan2(toward.y, maxf(0.035, _flat(toward).length())), -0.35, 0.35)
		var head := body * Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch), HEAD_PIVOT)
		_heads[i].global_transform = head
		_head_frames.append(head)
		_harnesses.append(body * _harness_mark())
		_water_marks.append(base.origin)
		_cover(body.origin, 0.11)
	var limb_id := 0
	var joint_id := 0
	var oar_id := 0
	for i in 2:
		var body := _body_frames[i]
		var base := ground[i]
		for side: float in [-1.0, 1.0]:
			for leg in 3:
				var beat := time * TAU * 1.12 + float(i) * PI + float(leg) * 2.09 + side * 1.57
				var lift := maxf(0.0, sin(beat)) * work
				var stride := cos(beat) * lift * 0.012
				var z: float = [0.027, -0.001, -0.033][leg]
				var hip := body * Vector3(side * 0.030, 0.0, z)
				var knee_local := Vector3(side * (0.048 + 0.004 * lift), 0.018 + 0.005 * lift, z + stride * 0.55)
				var tip_local := Vector3(side * 0.061, 0.003 + 0.012 * lift, z + stride + (0.009 if leg == 0 else -0.007))
				if leg == 0 and look_at.is_finite():
					# The front feet reach to the shared work, then settle back
					# onto the bank. The other four keep the body supported.
					var target := base.affine_inverse() * look_at
					var reach := smoothstep(0.0, 0.90, sin(beat)) * work
					var touch := Vector3(clampf(target.x, -0.036, 0.036) + side * 0.012,
						0.015, clampf(target.z, 0.044, 0.082))
					tip_local = tip_local.lerp(touch, reach)
					knee_local = knee_local.lerp(Vector3(side * 0.046, 0.024, 0.049), reach * 0.65)
				var knee := base * knee_local
				var tip := base * tip_local
				_set_multi_world(_limbs, limb_id, _segment(hip, knee, 0.0032))
				_set_multi_world(_limbs, limb_id + 1, _segment(knee, tip, 0.0024))
				limb_id += 2
				_set_multi_world(_joints, joint_id, Transform3D(Basis.from_scale(Vector3.ONE * 0.0038), knee))
				_set_multi_world(_joints, joint_id + 1, Transform3D(Basis.from_scale(Vector3.ONE * 0.0025), tip))
				joint_id += 2
				if leg > 0:
					var direction := (base.basis * Vector3(side * 0.42, 0.0, -0.90)).normalized()
					var right := base.basis.y.cross(direction).normalized()
					var oar_basis := Basis(right, base.basis.y, direction)
					_set_multi_world(_oars, oar_id, Transform3D(oar_basis, tip))
					oar_id += 1
				_cover(tip, 0.035)
	show()

## `kind` may be harness, eye, nose or water. Invalid marks return Vector3.INF.
func mark(index: int, kind: String) -> Vector3:
	if index < 0 or index >= _body_frames.size():
		return Vector3.INF
	match kind:
		"harness": return _harnesses[index]
		"eye": return _head_frames[index] * Vector3((-1.0 if index == 0 else 1.0) * EYE_MARK.x, EYE_MARK.y, EYE_MARK.z)
		"nose": return _head_frames[index] * NOSE_MARK
		"water": return _water_marks[index]
		"ground": return _water_marks[index]
	return Vector3.INF

func bounds() -> AABB:
	return _bounds

func finish() -> void:
	hide()
	_body_frames.clear()
	_head_frames.clear()
	_harnesses.clear()
	_water_marks.clear()
	_bounds = AABB()
