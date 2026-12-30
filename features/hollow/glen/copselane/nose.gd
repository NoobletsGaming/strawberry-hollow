extends Node3D
## A small woodland hedgehog, facing local -Z. No navigation, sound or saved state.
## The root stays on the ground while the coat settles and the nose reaches out.

const BURR := preload("res://features/hollow/glen/copselane/burr_mesh.gd")
const VELVET := preload("res://features/hollow/glen/copselane/burr_velvet.gdshader")
const HEAD_PIVOT := Vector3(0.0, 0.144, -0.105)
const NOSE_TIP := Vector3(0.0, 0.142, -0.2445)
const HEAD_RINGS := [
	Vector4(-0.228, 0.140, 0.012, 0.010),
	Vector4(-0.212, 0.142, 0.033, 0.020),
	Vector4(-0.190, 0.145, 0.050, 0.031),
	Vector4(-0.166, 0.151, 0.068, 0.044),
	Vector4(-0.141, 0.153, 0.079, 0.056),
	Vector4(-0.112, 0.151, 0.084, 0.060),
	Vector4(-0.083, 0.147, 0.071, 0.055),
	Vector4(-0.065, 0.144, 0.025, 0.025),
	Vector4(-0.062, 0.144, 0.001, 0.001),
]

var _built := false
var _coat: Node3D
var _head: Node3D
var _ears: Array[Node3D] = []
var _ear_frames: Array[Transform3D] = []
var _eyes: Array[Node3D] = []
var _irises: Array[Node3D] = []
var _feet: Array[Node3D] = []
var _foot_frames: Array[Transform3D] = []
var _fur: ShaderMaterial
var _sphere: SphereMesh
var _deep := Color("80543b").srgb_to_linear()
var _cinnamon := Color("ac774e").srgb_to_linear()
var _honey := Color("d7a96e").srgb_to_linear()
var _cream := Color("ead0a2").srgb_to_linear()
var _warm := Color("c39766").srgb_to_linear()

func setup() -> void:
	if _built:
		return
	_built = true
	_fur = ShaderMaterial.new()
	_fur.shader = VELVET
	_sphere = SphereMesh.new()
	_sphere.radius = 0.5
	_sphere.height = 1.0
	_sphere.radial_segments = 16
	_sphere.rings = 8
	_coat = Node3D.new()
	_coat.name = "Coat"
	add_child(_coat)
	_make_coat()
	_head = Node3D.new()
	_head.name = "Head"
	add_child(_head)
	_make_head()
	_make_feet()
	pose(0.0, 0.0, 0.0, 0.0, Vector3.INF)

func _mount(parent: Node3D, mesh: Mesh, material: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = material
	parent.add_child(part)
	return part

func _orb(parent: Node3D, at: Vector3, radii: Vector3, material: Material, frame := Basis.IDENTITY) -> MeshInstance3D:
	var part := _mount(parent, _sphere, material)
	part.position = at
	part.basis = frame
	part.scale = radii * 2.0
	return part

func _mat(tint: String, roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(tint)
	mat.roughness = roughness
	return mat

## The shell is an egg with a low hind end. The separate scallops follow its
## surface and overlap toward the rump, as short rounded quills.
static func _shell(t: float, a: float) -> Vector3:
	var u := clampf(t, 0.00001, 0.99999)
	var r := sqrt(maxf(0.0, 1.0 - pow(2.0 * u - 1.0, 2.0)))
	return Vector3(0.137 * r * cos(a), 0.171 - 0.030 * u + 0.112 * r * sin(a),
		lerpf(-0.125, 0.232, u))

static func _shell_normal(t: float, a: float) -> Vector3:
	var du := _shell(minf(0.99999, t + 0.0002), a) - _shell(maxf(0.00001, t - 0.0002), a)
	var dv := _shell(t, a + 0.0002) - _shell(t, a - 0.0002)
	return dv.cross(du).normalized()

func _make_coat() -> void:
	var core := BURR.new()
	var points := PackedVector3Array()
	var tints := PackedColorArray()
	for i in 29:
		var t := float(i) / 28.0
		for j in 33:
			var a := TAU * float(j) / 32.0
			points.append(_shell(t, a))
			var top := smoothstep(-0.78, 0.38, sin(a))
			var belly := _cream.lerp(_warm, 0.29 + 0.08 * sin(PI * t))
			var mantle := _deep.lerp(_cinnamon, 0.45 + 0.08 * sin(t * 9.0 + a * 2.0))
			var tint := belly.lerp(mantle, top)
			tints.append(tint)
	core.patch(points, tints, 29, 33, true)
	core.oval(Vector3(0.0, 0.091, 0.046), Vector3(0.119, 0.065, 0.164), _warm, _cream, 12, 20)
	_mount(_coat, core.finish(), _fur)

	var quills := BURR.new()
	var starts := [0.025, 0.15, 0.275, 0.40, 0.525, 0.65, 0.775, 0.885]
	var counts := [6, 10, 12, 13, 13, 12, 10, 7]
	for row in starts.size():
		var count: int = counts[row]
		for col in count:
			var seed := 0.5 + 0.5 * sin(float(row * 43 + col * 17) * 1.618)
			var angle := -0.18 + (float(col) + 0.5 + (0.17 if row % 2 else -0.17)) * (PI + 0.36) / float(count)
			var start: float = starts[row]
			start += (seed - 0.5) * 0.008
			var span := minf(0.167, 0.995 - start)
			var half_width := (PI + 0.36) / float(count) * 0.58
			var qp := PackedVector3Array()
			var qc := PackedColorArray()
			var qn := PackedVector3Array()
			for k in 9:
				var u := float(k) / 8.0
				var t := clampf(start + span * u, 0.0001, 0.9999)
				var width := maxf(0.025, pow(maxf(0.0, sin(PI * (0.20 + 0.80 * u))), 0.55))
				for h in 6:
					var v := float(h) / 5.0 * 2.0 - 1.0
					var a := angle + v * half_width * width
					a += signf(angle - PI * 0.5) * 0.025 * u
					var n := _shell_normal(t, a)
					var crown := 0.0012 + 0.0105 * sin(PI * u) * (1.0 - v * v)
					crown += 0.0030 * smoothstep(0.55, 1.0, u)
					crown *= minf(1.0, sin(PI * t) * 3.4)
					qp.append(_shell(t, a) + n * crown)
					qn.append(n)
					var tint := _deep.lerp(_cinnamon, 0.52 + seed * 0.12 + 0.17 * sin(PI * u))
					tint = tint.lerp(_honey, smoothstep(0.63, 1.0, u) * (0.32 + 0.12 * seed))
					tint = tint.lerp(_deep, pow(absf(v), 3.0) * 0.055)
					qc.append(tint)
			quills.patch(qp, qc, 9, 6, false, false, qn, 0.60, 1.0)
	_mount(_coat, quills.finish(), _fur)

## Cubic interpolation keeps the wedge continuous through cheek, brow and muzzle.
static func _head_ring(t: float) -> Vector4:
	var s := clampf(t, 0.0, 1.0) * float(HEAD_RINGS.size() - 1)
	var k := mini(floori(s), HEAD_RINGS.size() - 2)
	var f := s - float(k)
	var a: Vector4 = HEAD_RINGS[maxi(0, k - 1)]
	var b: Vector4 = HEAD_RINGS[k]
	var c: Vector4 = HEAD_RINGS[k + 1]
	var d: Vector4 = HEAD_RINGS[mini(HEAD_RINGS.size() - 1, k + 2)]
	return 0.5 * ((2.0 * b) + (-a + c) * f + (2.0 * a - 5.0 * b + 4.0 * c - d) * f * f
		+ (-a + 3.0 * b - 3.0 * c + d) * f * f * f)

static func _cheek(t: float, a: float) -> Vector3:
	var r := _head_ring(t)
	return Vector3(maxf(0.0001, r.z) * cos(a), r.y + maxf(0.0001, r.w) * sin(a), r.x)

static func _cheek_normal(t: float, a: float) -> Vector3:
	var du := _cheek(minf(1.0, t + 0.0002), a) - _cheek(maxf(0.0, t - 0.0002), a)
	var dv := _cheek(t, a + 0.0002) - _cheek(t, a - 0.0002)
	return dv.cross(du).normalized()

static func _frame(normal: Vector3) -> Basis:
	var z := normal.normalized()
	var ref := Vector3.UP if absf(z.dot(Vector3.UP)) < 0.94 else Vector3.RIGHT
	var x := ref.cross(z).normalized()
	return Basis(x, z.cross(x).normalized(), z)

func _make_head() -> void:
	var face := BURR.new()
	var points := PackedVector3Array()
	var tints := PackedColorArray()
	for i in 41:
		var t := float(i) / 40.0
		for j in 33:
			var a := TAU * float(j) / 32.0
			points.append(_cheek(t, a) - HEAD_PIVOT)
			var pale := (1.0 - smoothstep(-0.35, 0.80, sin(a))) * (0.92 - 0.25 * t)
			pale = maxf(pale, (1.0 - smoothstep(0.16, 0.60, t)) * 0.78)
			var tint := _cinnamon.lerp(_warm, 0.50 + 0.12 * sin(a))
			tints.append(tint.lerp(_cream.lerp(_warm, 0.16), pale))
	face.patch(points, tints, 41, 33, true, false, PackedVector3Array(), 0.0, 2.0)
	# Mouth line follows the actual underside of the muzzle.
	var line := PackedVector3Array()
	var line_r := PackedFloat32Array()
	for i in 13:
		var u := float(i) / 12.0
		var v := 2.0 * u - 1.0
		var t := 0.105 + 0.040 * absf(v)
		var a := -PI * 0.5 + v * 0.92
		line.append(_cheek(t, a) + _cheek_normal(t, a) * 0.0004 - HEAD_PIVOT)
		line_r.append(0.00075 * (0.20 + 0.80 * sin(PI * u)))
	face.tube(line, line_r, _deep, 6)
	# A few fine whiskers, with warm roots rather than white wire.
	for side: float in [-1.0, 1.0]:
		for j in 3:
			var t := 0.18 + float(j) * 0.038
			var a := (0.02 + float(j) * 0.09) if side > 0.0 else (PI - 0.02 - float(j) * 0.09)
			var root := _cheek(t, a) - HEAD_PIVOT
			var path := PackedVector3Array()
			var radii := PackedFloat32Array()
			for k in 6:
				var u := float(k) / 5.0
				path.append(root + Vector3(side * (0.035 + 0.006 * float(j)) * u,
					(0.005 - 0.006 * float(j)) * u + 0.004 * sin(PI * u), 0.012 * u * u))
				radii.append(0.00070 * (1.0 - 0.89 * u))
			face.tube(path, radii, _warm.lerp(_cream, 0.40), 5)
	_mount(_head, face.finish(), _fur)

	var nose_mat := _mat("76503e", 0.27)
	var nostril := _mat("493127", 0.43)
	var glint := _mat("efd8ac", 0.21)
	_orb(_head, Vector3(0.0, 0.142, -0.232) - HEAD_PIVOT, Vector3(0.016, 0.0105, 0.0125), nose_mat)
	for side: float in [-1.0, 1.0]:
		_orb(_head, Vector3(side * 0.008, 0.143, -0.242) - HEAD_PIVOT,
			Vector3(0.0031, 0.0021, 0.0015), nostril)
	_orb(_head, Vector3(-0.0045, 0.1505, -0.239) - HEAD_PIVOT,
		Vector3(0.0034, 0.0015, 0.0018), glint)

	var lid := _mat("a36a47", 0.78)
	var dark := _mat("38251a", 0.19)
	var iris := _mat("241b15", 0.20)
	var shine := _mat("f3d8a9", 0.17)
	for side: float in [-1.0, 1.0]:
		var a := 0.38 if side > 0.0 else PI - 0.38
		var p := _cheek(0.375, a) - HEAD_PIVOT
		var n := _cheek_normal(0.375, a)
		var f := _frame(n)
		var eye := Node3D.new()
		_head.add_child(eye)
		eye.position = p - n * 0.001
		eye.basis = f
		# The warm lid closes with the cornea, leaving a single fine crease.
		_orb(eye, Vector3(0.0, 0.0, -0.0035), Vector3(0.0225, 0.0245, 0.0075), lid)
		_orb(eye, Vector3(0.0, 0.0, 0.0015), Vector3(0.0187, 0.0205, 0.0077), dark)
		var pupil := Node3D.new()
		eye.add_child(pupil)
		_orb(pupil, Vector3(0.0, 0.0, 0.0083), Vector3(0.0102, 0.0130, 0.0025), iris)
		_orb(eye, Vector3(-0.0052, 0.0075, 0.0087), Vector3(0.0032, 0.0035, 0.0016), shine)
		_orb(eye, Vector3(0.0049, 0.0026, 0.0090), Vector3(0.0012, 0.0013, 0.0009), shine)
		_eyes.append(eye)
		_irises.append(pupil)
		_make_ear(side)

func _make_ear(side: float) -> void:
	var ear := Node3D.new()
	_head.add_child(ear)
	var f := _frame(Vector3(side * 0.56, 0.35, -0.78))
	ear.transform = Transform3D(f, Vector3(side * 0.077, 0.184, -0.112) - HEAD_PIVOT)
	_ear_frames.append(ear.transform)
	_ears.append(ear)
	var shape := BURR.new()
	shape.oval(Vector3(0.0, 0.0, -0.004), Vector3(0.023, 0.026, 0.008), _cinnamon, _warm, 10, 16)
	var points := PackedVector3Array()
	var tints := PackedColorArray()
	var blush := Color("ad7058").srgb_to_linear()
	for i in 9:
		var r := 0.001 + 0.998 * float(i) / 8.0
		for j in 17:
			var a := TAU * float(j) / 16.0
			var z := 0.0045 + 0.0055 * exp(-pow((r - 0.80) / 0.20, 2.0)) - 0.007 * smoothstep(0.90, 1.0, r)
			points.append(Vector3(0.0215 * r * cos(a), 0.0245 * r * sin(a), z))
			tints.append(blush.lerp(_warm, smoothstep(0.47, 0.89, r)))
	shape.patch(points, tints, 9, 17, true, true)
	_mount(ear, shape.finish(), _fur)

func _make_feet() -> void:
	for hind: bool in [false, true]:
		var shape := BURR.new()
		shape.oval(Vector3(0.0, 0.014, 0.007), Vector3(0.027, 0.044, 0.030), _cinnamon, _warm, 10, 14)
		shape.oval(Vector3(0.0, -0.023, -0.008), Vector3(0.032, 0.023, 0.041), _cinnamon, _warm, 10, 14)
		for toe in 3:
			var x := (float(toe) - 1.0) * 0.013
			shape.oval(Vector3(x, -0.025, -0.031 + absf(x) * 0.24),
				Vector3(0.010, 0.013, 0.018), _cinnamon, _warm, 6, 10)
		var mesh := shape.finish()
		for side: float in [-1.0, 1.0]:
			var foot := Node3D.new()
			add_child(foot)
			foot.position = Vector3(side * (0.082 if hind else 0.073), 0.048, 0.157 if hind else -0.105)
			_foot_frames.append(foot.transform)
			_feet.append(foot)
			_mount(foot, mesh, _fur)

## All motion is sampled from the caller's age and amounts. A cancelled pose
## can be sampled backwards without advancing a private clock.
func pose(age: float, reveal: float, smell: float, sneeze: float, look: Vector3) -> void:
	if not _built:
		return
	var t := age if is_finite(age) else 0.0
	var r := smoothstep(0.0, 1.0, clampf(reveal, 0.0, 1.0))
	var sniff := clampf(smell, 0.0, 1.0)
	var sneeze_amt := clampf(sneeze, 0.0, 1.0)
	var breath := sin(t * 2.35) * 0.004
	var twitch := sin(t * 10.6) * sniff
	_coat.scale = Vector3(1.0, lerpf(0.73, 1.0, r) + breath, 1.0)
	_coat.position.y = -0.017 * (1.0 - r)
	var gaze := Vector3.ZERO
	if look.is_finite():
		gaze = (look - HEAD_PIVOT).normalized()
	_head.position = HEAD_PIVOT + Vector3(0.0, -0.043 * (1.0 - r) - 0.008 * sneeze_amt,
		0.030 * (1.0 - r) - 0.012 * sniff + 0.018 * sneeze_amt + 0.0012 * twitch)
	_head.rotation = Vector3(-0.22 * (1.0 - r) + r * (0.30 * gaze.y + 0.075 * sniff + 0.012 * twitch)
		- 0.34 * sneeze_amt, -0.48 * gaze.x * r, 0.045 * gaze.x * r)
	var phase := fposmod(t + 0.71, 5.83)
	var blink := 1.0 - smoothstep(0.030, 0.115, absf(phase - 3.27))
	var shut := maxf(blink, smoothstep(0.43, 0.92, sneeze_amt))
	for i in _eyes.size():
		_eyes[i].scale = Vector3(1.0, lerpf(1.0, 0.045, shut), 1.0)
		var f := _eyes[i].basis.orthonormalized()
		var local_gaze := f.transposed() * gaze
		_irises[i].position = Vector3(local_gaze.x * 0.0018, local_gaze.y * 0.0014, 0.0)
	for i in _ears.size():
		var frame := _ear_frames[i]
		var side := -1.0 if i == 0 else 1.0
		var flick := sin(t * 2.1 + float(i) * 1.3) * 0.035 + sneeze_amt * 0.20
		frame.basis = frame.basis * Basis(Vector3.BACK, side * flick)
		_ears[i].transform = frame
	for i in _feet.size():
		var frame := _foot_frames[i]
		var side := -1.0 if i % 2 == 0 else 1.0
		frame.origin.z += 0.013 * (1.0 - r)
		frame.origin.x -= side * 0.004 * (1.0 - r)
		frame.basis = Basis(Vector3.RIGHT, 0.025 * sniff * sin(t * 5.3 + float(i)))
		_feet[i].transform = frame

func nose_local() -> Vector3:
	if not _built:
		return NOSE_TIP
	return _head.transform * (NOSE_TIP - HEAD_PIVOT)
