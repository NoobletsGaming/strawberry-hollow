extends Node3D
## A tiny frog in a rain-filled acorn cap. All marks are local to this node.
## The caller supplies the time and each gesture. No scene, clock or save is
## owned here, and sampling a previous pose reverses the performance.

const WATER := preload("res://features/hollow/glen/visitors/rain/rain_water.gdshader")
const SKIN := preload("res://features/hollow/glen/visitors/rain/frog_skin.gdshader")
const EYE := preload("res://features/hollow/glen/visitors/rain/frog_eye.gdshader")
const BARK := preload("res://features/hollow/glen/visitors/rain/acorn_bark.gdshader")
const CUP_RADIUS := 0.26
const CUP_RIM := 0.212
const WATER_Y := 0.186
const BODY_LENGTH := 0.24
const HOME := Vector3(0.0, WATER_Y - 0.017, 0.0)
const DRIP := Vector3(0.080, WATER_Y + 0.001, 0.025)

static var _cap_mesh: ArrayMesh
static var _scale_mesh: ArrayMesh
static var _body_mesh: ArrayMesh
static var _head_mesh: ArrayMesh
static var _water_mesh: ArrayMesh
static var _limb_mesh: ArrayMesh
static var _hind_foot_mesh: ArrayMesh
static var _fore_foot_mesh: ArrayMesh
static var _ring_mesh: TorusMesh
static var _ball: SphereMesh

var _built := false
var _landing := Vector3(0.0, 0.0, 1.2)
var _end := Vector3(0.6, 0.0, 1.8)
var _cup: Node3D
var _cup_frame := Transform3D.IDENTITY
var _cup_visible := true
var _ride_frame := Transform3D.IDENTITY
var _ride_blend := 0.0
var _inspect_frame := Transform3D.IDENTITY
var _inspect_amount := 0.0
var _actor: Node3D
var _torso: Node3D
var _head: Node3D
var _eyes: Array[Node3D] = []
var _sockets: Array[Node3D] = []
var _pupils: Array[Node3D] = []
var _eye_globes: Array[MeshInstance3D] = []
var _limbs: Array[Dictionary] = []
var _water_mat: ShaderMaterial
var _skin_mat: ShaderMaterial
var _drip_rings: Array[MeshInstance3D] = []
var _toe_rings: Array[MeshInstance3D] = []
var _toe_drops: Array[MeshInstance3D] = []
var _hit_rings: Array[MeshInstance3D] = []
var _wake_rings: Array[MeshInstance3D] = []
var _drops: Array[MeshInstance3D] = []
var _wood: ShaderMaterial
var _bark: StandardMaterial3D
var _skin: StandardMaterial3D
var _limb_skin: StandardMaterial3D
var _gold: StandardMaterial3D
var _drop_mat: StandardMaterial3D
var _mouth_mat: StandardMaterial3D
var _lip_mat: StandardMaterial3D
var _eye_mat: ShaderMaterial

## Landing and swim_end are water-surface positions. The cap is centered at
## the origin with its underside at y=0 and its opening facing up.
func setup(landing: Vector3 = Vector3(0.0, 0.0, 1.2), swim_end: Vector3 = Vector3(0.6, 0.0, 1.8)) -> void:
	if not _built:
		_build()
	if landing.is_finite():
		_landing = landing
	if swim_end.is_finite():
		_end = swim_end
	pose(0.0, 0.0, 0.0, 0.0, -1.0, Vector3.INF)

static func _material(color: Color, roughness: float, metallic: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

static func _arrays(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, indices: PackedInt32Array) -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	if not c.is_empty():
		a[Mesh.ARRAY_COLOR] = c
	a[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return mesh

func _part(parent: Node3D, mesh: Mesh, mat: Material, at: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.mesh = mesh
	item.material_override = mat
	parent.add_child(item)
	item.position = at
	return item

func _oval(parent: Node3D, at: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var item := _part(parent, _ball, mat, at)
	item.scale = size
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return item

static func _profile() -> Array[Vector2]:
	# The rolled lip turns into the darker inner shell and closes at the base.
	return [Vector2(0.050, 0.018), Vector2(0.075, 0.030), Vector2(0.106, 0.044),
		Vector2(0.145, 0.063), Vector2(0.180, 0.086), Vector2(0.207, 0.114),
		Vector2(0.230, 0.147), Vector2(0.247, 0.179), Vector2(0.260, 0.198),
		Vector2(0.262, 0.206), Vector2(0.257, 0.212), Vector2(0.246, 0.214),
		Vector2(0.237, 0.207), Vector2(0.232, 0.195), Vector2(0.220, 0.168),
		Vector2(0.197, 0.130), Vector2(0.155, 0.090), Vector2(0.105, 0.064),
		Vector2(0.045, 0.052), Vector2(0.0001, 0.050)]

static func _outer_radius(y: float) -> float:
	var profile := _profile()
	for i in range(9):
		var a: Vector2 = profile[i]
		var b: Vector2 = profile[i + 1]
		if y <= b.y:
			return lerpf(a.x, b.x, clampf((y - a.y) / (b.y - a.y), 0.0, 1.0))
	return 0.262

static func _cap() -> ArrayMesh:
	var profile := _profile()
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var ix := PackedInt32Array()
	const SIDES := 64
	for i in range(profile.size()):
		var p: Vector2 = profile[i]
		var before: Vector2 = profile[maxi(0, i - 1)]
		var after: Vector2 = profile[mini(profile.size() - 1, i + 1)]
		var d := after - before
		for j in range(SIDES):
			var a := TAU * float(j) / SIDES
			var wobble := 1.0 + 0.006 * sin(a * 7.0 + 0.4) + 0.003 * sin(a * 13.0)
			v.append(Vector3(p.x * cos(a) * wobble, p.y, p.x * sin(a) * wobble))
			n.append(Vector3(cos(a) * d.y, -d.x, sin(a) * d.y).normalized())
			var tint := Color("744320").lerp(Color("b88443"), clampf(p.y / 0.22, 0.0, 1.0))
			if i >= 12:
				tint = tint.lerp(Color("69492b"), 0.38 + 0.12 * sin(a * 4.0))
			if i >= 8 and i <= 12:
				tint = tint.lerp(Color("d5a65c"), 0.34)
			c.append(tint.lerp(Color("d1a365"), 0.035 * (1.0 + sin(a * 9.0 + float(i)))))
	for i in range(profile.size() - 1):
		for j in range(SIDES):
			var a := i * SIDES + j
			var b := i * SIDES + (j + 1) % SIDES
			ix.append_array(PackedInt32Array([a, a + SIDES, b, b, a + SIDES, b + SIDES]))
	return _arrays(v, n, c, ix)

static func _scales() -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var ix := PackedInt32Array()
	# Overlapping woody scales are a single draw. Their lower tips darken
	# against the next row, while rounded centres catch the side light.
	for row in range(6):
		var row_y := 0.033 + float(row) * 0.027
		var count := 10 + row * 3
		for j in range(count):
			var seed := float(j * 31 + row * 17)
			var y0 := row_y + 0.0014 * sin(seed * 0.71)
			var angle := TAU * (float(j) + 0.5 * float(row % 2) + 0.065 * sin(seed)) / count
			var start := v.size()
			for k in range(7):
				var t := float(k) / 6.0
				var y := y0 + t * (0.032 + 0.002 * sin(seed))
				var width := (0.035 + pow(maxf(0.0, sin(PI * t)), 0.52)) * lerpf(0.72, 1.14, t)
				var radius := _outer_radius(y)
				var dr := (_outer_radius(y + 0.001) - _outer_radius(y - 0.001)) / 0.002
				for s in range(5):
					var u := float(s) * 0.5 - 1.0
					var a := angle + u * width * PI / count * 1.04
					var bulge := 0.0018 + 0.0065 * sin(PI * t) * (1.0 - u * u)
					v.append(Vector3((radius + bulge) * cos(a), y, (radius + bulge) * sin(a)))
					n.append(Vector3(cos(a), -dr + 0.16 * (2.0 * t - 1.0), sin(a)).normalized())
					var tint := Color("79502a").lerp(Color("b7894b"), 0.35 + 0.24 * sin(seed * 0.7))
					tint = tint.lerp(Color("d3a762"), 0.40 * sin(PI * t) * (1.0 - absf(u)))
					tint = tint.lerp(Color("563820"), 0.40 * (1.0 - smoothstep(0.0, 0.25, t)))
					c.append(tint)
			for k in range(6):
				for s in range(4):
					var a := start + k * 5 + s
					ix.append_array(PackedInt32Array([a, a + 5, a + 1, a + 1, a + 5, a + 6]))
			# Fine ridges follow the scales rather than floating over the shell.
			for stripe in [-0.43, 0.34]:
				var line := v.size()
				for k in 7:
					var t := lerpf(0.14, 0.85, float(k) / 6.0)
					var y := y0 + t * (0.032 + 0.002 * sin(seed))
					var radius := _outer_radius(y)
					var width := (0.035 + pow(maxf(0.0, sin(PI * t)), 0.52)) * lerpf(0.72, 1.14, t)
					var dr := (_outer_radius(y + 0.001) - _outer_radius(y - 0.001)) / 0.002
					for edge: float in [-1.0, 1.0]:
						var u: float = stripe + edge * 0.022 * sin(PI * float(k) / 6.0)
						var a := angle + u * width * PI / count * 1.04
						var bulge := 0.0021 + 0.0065 * sin(PI * t) * (1.0 - u * u)
						v.append(Vector3((radius + bulge) * cos(a), y, (radius + bulge) * sin(a)))
						n.append(Vector3(cos(a), -dr, sin(a)).normalized())
						c.append(Color("875b33").lerp(Color("b58b51"), sin(PI * t) * 0.54))
				for k in 6:
					var a := line + k * 2
					ix.append_array(PackedInt32Array([a, a + 2, a + 1, a + 1, a + 2, a + 3]))
	# Narrow fibres curl over the rim. They follow the cap profile and stay
	# inside the same batched mesh as the scales.
	for j in 58:
		var start := v.size()
		var a0 := TAU * (float(j) + 0.13 * sin(float(j) * 2.1)) / 58.0
		for k in 6:
			var t := float(k) / 5.0
			var y := lerpf(0.191 + 0.002 * sin(float(j)), 0.205, t)
			var a := a0 + 0.016 * sin(PI * t)
			var radius := _outer_radius(y)
			var dr := (_outer_radius(y + 0.0005) - _outer_radius(y - 0.0005)) / 0.001
			for edge: float in [-1.0, 1.0]:
				var aa := a + edge * 0.0035 * sin(PI * t)
				var wobble := 1.0 + 0.006 * sin(aa * 7.0 + 0.4) + 0.003 * sin(aa * 13.0)
				var r := radius * wobble + 0.0007
				v.append(Vector3(r * cos(aa), y, r * sin(aa)))
				n.append(Vector3(cos(aa), -dr, sin(aa)).normalized())
				c.append(Color("896039").lerp(Color("c09355"), 0.48 * sin(PI * t)))
		for k in 5:
			var a := start + k * 2
			ix.append_array(PackedInt32Array([a, a + 2, a + 1, a + 1, a + 2, a + 3]))
	return _arrays(v, n, c, ix)

static func _axial(t: float, a: float, skull: bool) -> Vector3:
	var shape := sqrt(maxf(0.0, 4.0 * t * (1.0 - t))) if skull else pow(maxf(0.00001, sin(PI * clampf(t, 0.0, 1.0))), 0.48)
	if skull:
		return Vector3(0.073 * shape * cos(a) * lerpf(0.91, 1.06, t),
			0.035 * shape * sin(a), lerpf(-0.045, 0.077, t))
	return Vector3(0.070 * shape * cos(a) * lerpf(0.84, 1.10, t),
		0.046 + 0.006 * sin(PI * t) + 0.040 * shape * sin(a), lerpf(-0.114, 0.076, t))

static func _axial_normal(t: float, a: float, skull: bool) -> Vector3:
	if t < 0.00001 or t > 0.99999:
		return Vector3(0.0, 0.0, -1.0 if t < 0.5 else 1.0)
	var along := _axial(minf(1.0, t + 0.001), a, skull) - _axial(maxf(0.0, t - 0.001), a, skull)
	var around := _axial(t, a + 0.001, skull) - _axial(t, a - 0.001, skull)
	return around.cross(along).normalized()

static func _axial_mesh(skull: bool) -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var ix := PackedInt32Array()
	const ROWS := 24
	const SIDES := 24
	for i in range(ROWS + 1):
		var u := float(i) / ROWS
		# Concentrate skull rings at its rounded front and back.
		var t := 0.5 - 0.5 * cos(PI * u) if skull else u
		for j in range(SIDES):
			var a := TAU * float(j) / SIDES
			v.append(_axial(t, a, skull))
			n.append(_axial_normal(t, a, skull))
			var top := sin(a)
			var mottle := 0.5 + 0.5 * sin(t * 24.0 + cos(a) * 4.0) * sin(t * 13.0 - cos(a) * 8.0)
			var col := Color("3b613c").lerp(Color("8ba455"), 0.20 + 0.43 * mottle)
			# A broken, softly coloured flank, rather than a painted stripe.
			var flank := (top - 0.02 - 0.09 * sin(t * 17.0)) * 3.0
			col = col.lerp(Color("b39a55"), 0.25 * exp(-flank * flank) * (0.65 + 0.35 * mottle))
			col = col.lerp(Color("cfc596"), 1.0 - smoothstep(-0.87, -0.23, top))
			col = col.lerp(Color("a3a85e"), 0.16 * maxf(0.0, top) * (0.5 + 0.5 * sin(t * 13.0)))
			c.append(col)
	for i in range(ROWS):
		for j in range(SIDES):
			var a := i * SIDES + j
			var b := i * SIDES + (j + 1) % SIDES
			ix.append_array(PackedInt32Array([a, a + SIDES, b, b, a + SIDES, b + SIDES]))
	return _arrays(v, n, c, ix)

static func _water_disc() -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var ix := PackedInt32Array()
	const RINGS := 22
	const SIDES := 64
	for i in range(RINGS + 1):
		var r := 0.2295 * maxf(0.00001, float(i) / RINGS)
		for j in range(SIDES):
			var a := TAU * float(j) / SIDES
			v.append(Vector3(r * cos(a), 0.0, r * sin(a)))
			n.append(Vector3.UP)
	for i in range(RINGS):
		for j in range(SIDES):
			var a := i * SIDES + j
			var b := i * SIDES + (j + 1) % SIDES
			ix.append_array(PackedInt32Array([a, b, a + SIDES, b, b + SIDES, a + SIDES]))
	return _arrays(v, n, PackedColorArray(), ix)

static func _tube(path: Array[Vector3], radii: Array[float]) -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var ix := PackedInt32Array()
	const SIDES := 8
	var last := Vector3.RIGHT
	for i in range(path.size()):
		var tangent := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		var across := last.slide(tangent).normalized()
		if across.length_squared() < 0.1:
			across = Vector3.UP.slide(tangent).normalized()
		var other := tangent.cross(across).normalized()
		last = across
		var radius := radii[mini(i, radii.size() - 1)]
		for j in range(SIDES):
			var a := TAU * float(j) / SIDES
			var normal := across * cos(a) + other * sin(a)
			v.append(path[i] + normal * radius)
			n.append(normal)
	for i in range(path.size() - 1):
		for j in range(SIDES):
			var a := i * SIDES + j
			var b := i * SIDES + (j + 1) % SIDES
			ix.append_array(PackedInt32Array([a, b, a + SIDES, b, b + SIDES, a + SIDES]))
	return _arrays(v, n, PackedColorArray(), ix)

## UV coordinates drive the continuous, jointed volume in frog_skin.gdshader.
## The proxy vertices are only a template; each limb supplies its own marks.
static func _make_limb_mesh() -> ArrayMesh:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	const ROWS := 24
	const SIDES := 12
	for i in range(ROWS + 1):
		var t := float(i) / ROWS
		for j in range(SIDES + 1):
			var a := TAU * float(j) / SIDES
			s.set_uv(Vector2(t, float(j) / SIDES))
			s.set_normal(Vector3(cos(a), 0.0, sin(a)))
			s.add_vertex(Vector3(0.02 * cos(a), 0.2 * t, 0.02 * sin(a)))
	for i in range(ROWS):
		for j in range(SIDES):
			var a := i * (SIDES + 1) + j
			var b := a + 1
			for id: int in [a, b, a + SIDES + 1, b, b + SIDES + 1, a + SIDES + 1]:
				s.add_index(id)
	return s.commit()

## A thin web blends into four curved, rounded digits. There are no separate
## spherical knuckles to read as beads when the frog is seen from the side.
static func _foot_mesh(hind: bool) -> ArrayMesh:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	s.set_smooth_group(0)
	var length := 0.060 if hind else 0.041
	var width := 0.024 if hind else 0.017
	var count := 0
	for face in 2:
		var first := count
		for row in 9:
			var t := float(row) / 8.0
			for j in 9:
				var u := float(j) / 4.0 - 1.0
				var x := u * lerpf(width * 0.43, width, sin(t * PI * 0.5))
				var z := lerpf(-0.009, length * 0.80, t) - 0.005 * pow(absf(u), 2.0) * t * t
				var thick := 0.0055 * sin(PI * t) * (1.0 - u * u)
				var y := -0.0015 + (thick if face == 0 else -thick * 0.54)
				s.set_color(Color("84914f").lerp(Color("b0a471"), 0.18 + 0.42 * t))
				s.add_vertex(Vector3(x, y, z))
				count += 1
		for row in 8:
			for j in 8:
				var a := first + row * 9 + j
				var ids: Array = [a, a + 9, a + 1, a + 1, a + 9, a + 10] if face == 0 else [a, a + 1, a + 9, a + 1, a + 10, a + 9]
				for id: int in ids:
					s.add_index(id)
	for digit in 4:
		var u := lerpf(-1.0, 1.0, float(digit) / 3.0)
		var first := count
		for row in 9:
			var t := float(row) / 8.0
			var x := u * width * lerpf(0.39, 1.15, smoothstep(0.0, 1.0, t))
			var z := lerpf(length * 0.43, length * (1.0 - 0.17 * absf(u)), t)
			var r := (0.0034 + 0.0020 * smoothstep(0.53, 0.76, t)) * sqrt(maxf(0.0001, sin(PI * t)))
			for j in 8:
				var a := TAU * float(j) / 8.0
				s.set_color(Color("85904c").lerp(Color("b2a46d"), 0.28 + 0.45 * t))
				s.add_vertex(Vector3(x + r * cos(a), -0.0015 + 0.64 * r * sin(a), z))
				count += 1
		for row in 8:
			for j in 8:
				var a := first + row * 8 + j
				var b := first + row * 8 + (j + 1) % 8
				for id: int in [a, a + 8, b, b, a + 8, b + 8]:
					s.add_index(id)
	s.generate_normals()
	return s.commit()

func _ring(parent: Node3D) -> MeshInstance3D:
	var mat := _material(Color(0.65, 0.82, 0.69, 0.5), 0.35)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var ring := _part(parent, _ring_mesh, mat)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.visible = false
	return ring

func _speckles(parent: Node3D, skull: bool) -> void:
	var groups := [[], [], []]
	for i in range(44 if skull else 80):
		var t := 0.11 + 0.80 * fposmod(float(i) * 0.618034 + 0.13, 1.0)
		var a := PI * (0.09 + 0.82 * fposmod(float(i) * 0.414214 + 0.19, 1.0))
		var p := _axial(t, a, skull)
		var normal := _axial_normal(t, a, skull)
		var r := 0.0013 + 0.0026 * fposmod(float(i) * 0.7351, 1.0)
		var basis := Basis(Quaternion(Vector3.UP, normal)) * Basis.from_scale(Vector3(r, 0.00035, r * 0.77))
		groups[i % 3].append(Transform3D(basis, p + normal * 0.00035))
	var colours := [_material(Color("919953"), 0.58), _material(Color("4e623a"), 0.60),
		_material(Color("72864a"), 0.54)]
	for i in range(3):
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = _ball
		batch.instance_count = groups[i].size()
		for j in range(groups[i].size()):
			batch.set_instance_transform(j, groups[i][j])
		var view := MultiMeshInstance3D.new()
		view.multimesh = batch
		view.material_override = colours[i]
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(view)

func _build() -> void:
	if _cap_mesh == null:
		_cap_mesh = _cap()
		_scale_mesh = _scales()
		_body_mesh = _axial_mesh(false)
		_head_mesh = _axial_mesh(true)
		_water_mesh = _water_disc()
		_limb_mesh = _make_limb_mesh()
		_hind_foot_mesh = _foot_mesh(true)
		_fore_foot_mesh = _foot_mesh(false)
		_ring_mesh = TorusMesh.new()
		_ring_mesh.inner_radius = 0.975
		_ring_mesh.outer_radius = 1.0
		_ring_mesh.rings = 48
		_ring_mesh.ring_segments = 6
		_ball = SphereMesh.new()
		_ball.radius = 1.0
		_ball.height = 2.0
		_ball.radial_segments = 18
		_ball.rings = 10
	_wood = ShaderMaterial.new()
	_wood.shader = BARK
	_eye_mat = ShaderMaterial.new()
	_eye_mat.shader = EYE
	_bark = _material(Color("78512d"), 0.65)
	_skin = _material(Color("697d43"), 0.46)
	_limb_skin = _material(Color("798747"), 0.49)
	_gold = _material(Color("c6a45d"), 0.30, 0.10)
	_mouth_mat = _material(Color("51492e"), 0.56)
	_lip_mat = _material(Color("a89b67"), 0.52)
	_drop_mat = _material(Color("9ac4ad"), 0.16, 0.08)
	_cup = Node3D.new()
	_cup.name = "AcornCup"
	add_child(_cup)
	_cup.transform = _cup_frame
	_cup.visible = _cup_visible
	_part(_cup, _cap_mesh, _wood)
	_part(_cup, _scale_mesh, _wood)
	_oval(_cup, Vector3(0.0, 0.018, 0.0), Vector3(0.052, 0.013, 0.052), _bark)
	var rim: Array[Vector3] = []
	for i in range(65):
		var a := TAU * float(i) / 64.0
		var r := 0.257 + 0.0013 * sin(a * 7.0 + 0.4)
		rim.append(Vector3(r * cos(a), 0.202 + 0.0007 * sin(a * 5.0), r * sin(a)))
	_part(_cup, _tube(rim, [0.0027]), _material(Color("b58a4e"), 0.48))
	# The short, bent stem rests on the ground beneath the cup.
	_part(_cup, _tube([Vector3(0.0, 0.030, 0.0), Vector3(-0.013, 0.018, -0.012),
		Vector3(-0.035, 0.012, -0.026), Vector3(-0.052, 0.013, -0.031)],
		[0.022, 0.020, 0.015, 0.010]), _bark)
	_oval(_cup, Vector3(-0.052, 0.013, -0.031), Vector3(0.010, 0.008, 0.010), _gold)
	_water_mat = ShaderMaterial.new()
	_water_mat.shader = WATER
	var water := _part(_cup, _water_mesh, _water_mat, Vector3.UP * WATER_Y)
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The wet line follows the inner shell just above the bath surface.
	var meniscus: Array[Vector3] = []
	for i in 65:
		var a := TAU * float(i) / 64.0
		meniscus.append(Vector3(0.229 * cos(a), WATER_Y + 0.0006, 0.229 * sin(a)))
	_part(_cup, _tube(meniscus, [0.0013]), _material(Color("77743c"), 0.51))
	for i in range(2):
		_drip_rings.append(_ring(_cup))
		_toe_rings.append(_ring(_cup))
		_hit_rings.append(_ring(self))
		_wake_rings.append(_ring(self))
	for i in 6:
		var bead := _oval(_cup, Vector3.ZERO, Vector3.ONE, _drop_mat)
		bead.visible = false
		_toe_drops.append(bead)
	for i in range(12):
		var drop := _oval(self, Vector3.ZERO, Vector3.ONE, _drop_mat)
		drop.visible = false
		_drops.append(drop)
	_actor = Node3D.new()
	_actor.name = "Frog"
	add_child(_actor)
	_skin_mat = ShaderMaterial.new()
	_skin_mat.shader = SKIN
	_torso = Node3D.new()
	_actor.add_child(_torso)
	_part(_torso, _body_mesh, _skin_mat)
	# Soft paired folds run from the shoulders toward the back of the body.
	for angle: float in [0.76, PI - 0.76]:
		var fold: Array[Vector3] = []
		var radii: Array[float] = []
		for i in range(17):
			var t := float(i) / 16.0
			var u := lerpf(0.13, 0.86, t)
			var a := angle + 0.09 * sin(PI * t)
			fold.append(_axial(u, a, false) + _axial_normal(u, a, false) * 0.0004)
			radii.append(0.0003 + 0.0010 * sin(PI * t))
		_part(_torso, _tube(fold, radii), _limb_skin)
	_speckles(_torso, false)
	_head = Node3D.new()
	_head.name = "Head"
	_head.position = Vector3(0.0, 0.048, 0.045)
	_actor.add_child(_head)
	_part(_head, _head_mesh, _skin_mat)
	_speckles(_head, true)
	_make_face()
	for side: float in [-1.0, 1.0]:
		_make_limb(side)
	_built = true

## Frontmost skull surface at an XY point. The mouth and nostrils are seated
## on the curved surface, including the corners of the smile.
static func _face_front(x: float, y: float) -> float:
	var lo := 0.5
	var hi := 1.0
	for i in 20:
		var t := (lo + hi) * 0.5
		var shape := sqrt(maxf(0.000001, 4.0 * t * (1.0 - t)))
		var rx := 0.073 * shape * lerpf(0.91, 1.06, t)
		var ry := 0.035 * shape
		if x * x / (rx * rx) + y * y / (ry * ry) < 1.0:
			lo = t
		else:
			hi = t
	return lerpf(-0.045, 0.077, (lo + hi) * 0.5)

func _make_face() -> void:
	for side: float in [-1.0, 1.0]:
		var angle := 0.70 if side > 0.0 else PI - 0.70
		var surface := _axial(0.72, angle, true)
		var normal := (_axial_normal(0.72, angle, true) + Vector3(side * 0.12, 0.0, 0.57)).normalized()
		var right := Vector3.UP.cross(normal).normalized()
		var up := normal.cross(right).normalized()
		var socket := Node3D.new()
		socket.transform = Transform3D(Basis(right, up, normal), surface - normal * 0.0060)
		_head.add_child(socket)
		_sockets.append(socket)
		_oval(socket, Vector3.ZERO, Vector3(0.0185, 0.0155, 0.011), _skin)
		var eye := Node3D.new()
		eye.position.z = 0.005
		socket.add_child(eye)
		_eyes.append(eye)
		var pupil := Node3D.new()
		eye.add_child(pupil)
		_pupils.append(pupil)
		_eye_globes.append(_oval(pupil, Vector3.ZERO, Vector3(0.0127, 0.0098, 0.0065), _eye_mat))
		var lid: Array[Vector3] = []
		var taper: Array[float] = []
		for i in 15:
			var t := float(i) / 14.0
			lid.append(Vector3(lerpf(-0.014, 0.014, t), 0.004 + 0.008 * sin(PI * t), 0.008 + 0.0028 * sin(PI * t)))
			taper.append(0.0003 + 0.0012 * sin(PI * t))
		_part(socket, _tube(lid, taper), _limb_skin)
		var nx := side * 0.020
		var ny := 0.010
		_oval(_head, Vector3(nx, ny, _face_front(nx, ny) + 0.0001), Vector3(0.0028, 0.0019, 0.0014), _mouth_mat)
	var mouth: Array[Vector3] = []
	var lip: Array[Vector3] = []
	var taper: Array[float] = []
	for i in 19:
		var u := lerpf(-1.0, 1.0, float(i) / 18.0)
		var x := 0.049 * u
		var y := -0.009 + 0.0055 * u * u
		mouth.append(Vector3(x, y, _face_front(x, y) + 0.0005))
		var lx := 0.045 * u
		var ly := y - 0.0030 * (1.0 - u * u)
		lip.append(Vector3(lx, ly, _face_front(lx, ly) + 0.0005))
		taper.append(0.00016 + 0.00055 * (1.0 - absf(u)))
	_part(_head, _tube(mouth, taper), _mouth_mat)
	_part(_head, _tube(lip, taper), _lip_mat)

func _make_limb(side: float) -> void:
	var hind_limb := _part(_actor, _limb_mesh, _skin_mat)
	var fore_limb := _part(_actor, _limb_mesh, _skin_mat)
	for item: MeshInstance3D in [hind_limb, fore_limb]:
		# The vertex shader bends the limb outside the template's bounds.
		item.custom_aabb = AABB(Vector3(-0.36, -0.10, -0.36), Vector3(0.72, 0.30, 0.60))
	hind_limb.set_instance_shader_parameter(&"limb_kind", 1.0)
	fore_limb.set_instance_shader_parameter(&"limb_kind", 2.0)
	var hind_foot := Node3D.new()
	var fore_foot := Node3D.new()
	_actor.add_child(hind_foot)
	_actor.add_child(fore_foot)
	_part(hind_foot, _hind_foot_mesh, _skin_mat)
	_part(fore_foot, _fore_foot_mesh, _skin_mat)
	_limbs.append({"side": side, "ha": hind_limb, "fa": fore_limb, "hind": hind_foot, "fore": fore_foot})

func _joint_pose(item: MeshInstance3D, hip: Vector3, knee: Vector3, ankle: Vector3) -> void:
	item.set_instance_shader_parameter(&"hip", hip)
	item.set_instance_shader_parameter(&"knee", knee)
	item.set_instance_shader_parameter(&"ankle", ankle)

## The same normalized turn samples a single toe lift and a short stretch.
## The endpoints are identical, so idle, bath and cancelled poses meet cleanly.
static func _bath_gesture(turn: float) -> Vector2:
	var t := clampf(turn, 0.0, 1.0)
	var toe := smoothstep(0.015, 0.32, t) * (1.0 - smoothstep(0.48, 0.70, t))
	var stretch := smoothstep(0.67, 0.78, t) * (1.0 - smoothstep(0.84, 0.90, t))
	return Vector2(toe, stretch)

func _pose_limbs(coil: float, air: float, swim: float, beat: float, toe: float, celebrate: float) -> void:
	for limb: Dictionary in _limbs:
		var side := float(limb.side)
		var kick := clampf(swim * (0.5 + 0.5 * sin(beat + side * 0.18)), 0.0, 1.0)
		var stretch := maxf(maxf(air, kick), 0.24 * celebrate)
		var hip := Vector3(side * 0.046, 0.047, -0.057)
		var knee := Vector3(side * (0.105 + 0.012 * coil), 0.043, 0.010 + 0.010 * coil)
		knee = knee.lerp(Vector3(side * 0.058, 0.038, -0.152), stretch)
		var ankle := Vector3(side * 0.105, 0.014, -0.108 + 0.006 * coil)
		ankle = ankle.lerp(Vector3(side * 0.043, 0.022, -0.256), stretch)
		_joint_pose(limb.ha, hip, knee, ankle)
		var hind: Node3D = limb.hind
		hind.position = ankle
		hind.rotation = Vector3(-2.35 * stretch, 0.0, side * 0.055 * stretch)
		var shoulder := Vector3(side * 0.053, 0.045, 0.038)
		var elbow := Vector3(side * (0.084 + 0.006 * coil), 0.028, 0.061)
		var wrist := Vector3(side * 0.078, 0.011, 0.099 + 0.040 * air)
		# The near forefoot opens above the rim. The elbow follows the wrist so
		# the limb remains a continuous volume through the whole gesture.
		var lift := toe if side < 0.0 else 0.0
		elbow = elbow.lerp(Vector3(side * 0.123, 0.043, 0.094), lift)
		wrist = wrist.lerp(Vector3(side * 0.164, 0.094, 0.137), lift)
		elbow = elbow.lerp(Vector3(side * 0.092, 0.035, 0.082), celebrate * 0.45)
		wrist = wrist.lerp(Vector3(side * 0.103, 0.019, 0.132), celebrate)
		_joint_pose(limb.fa, shoulder, elbow, wrist)
		var fore: Node3D = limb.fore
		fore.position = wrist
		fore.rotation = Vector3(0.35 * air - 0.92 * lift - 0.10 * celebrate,
			side * 0.76 * lift + side * 0.18 * celebrate, side * (0.05 * air - 0.10 * lift))
		fore.scale = Vector3(1.0 + 0.72 * lift + 0.20 * celebrate, 1.0, 1.0 + 0.14 * lift)

## A few beads cling to the raised toes, then fall back into two broken rings.
## Everything is sampled from the pose, so reversing time reverses the splash.
func _toe_effects(turn: float, bath: bool, launch: Transform3D) -> void:
	for ring: MeshInstance3D in _toe_rings:
		ring.visible = false
	for bead: MeshInstance3D in _toe_drops:
		bead.visible = false
	if not bath:
		return
	var to_cup := _cup_frame.affine_inverse()
	var fore: Node3D = _limbs[0].fore
	var cling := smoothstep(0.13, 0.31, turn) * (1.0 - smoothstep(0.50, 0.60, turn))
	for i in 2:
		var bead := _toe_drops[i]
		bead.visible = cling > 0.001
		if bead.visible:
			var tip := Vector3(-0.010 + 0.018 * float(i), -0.001, 0.035)
			bead.position = to_cup * (_actor.transform * (fore.transform * tip))
			bead.scale = Vector3(0.0025, 0.0035, 0.0025) * cling
	var touch := to_cup * (launch * Vector3(-0.085, 0.0, 0.139))
	touch.y = WATER_Y + 0.0016
	for i in _toe_rings.size():
		var age := (turn - 0.655 - float(i) * 0.024) / 0.20
		if age >= 0.0 and age < 1.0:
			_ring_pose(_toe_rings[i], touch, lerpf(0.012, 0.067, pow(age, 0.70)), (1.0 - age) * 0.55)
	for i in range(2, _toe_drops.size()):
		var bead := _toe_drops[i]
		var age := (turn - 0.655) / 0.16
		bead.visible = age >= 0.0 and age < 1.0
		if bead.visible:
			var a := TAU * float(i - 2) / 4.0 + 0.35
			bead.position = touch + Vector3(cos(a) * 0.033 * age,
				0.028 * 4.0 * age * (1.0 - age), sin(a) * 0.033 * age)
			bead.scale = Vector3(0.0028, 0.0037, 0.0028) * (1.0 - age)

func _ring_pose(ring: MeshInstance3D, at: Vector3, radius: float, opacity: float, stretch: float = 1.0) -> void:
	ring.visible = opacity > 0.001 and radius > 0.0001
	if not ring.visible:
		return
	ring.position = at
	ring.scale = Vector3(radius, radius * 0.55, radius * stretch)
	var mat := ring.material_override as StandardMaterial3D
	mat.albedo_color = Color(0.40, 0.62, 0.53, clampf(opacity, 0.0, 1.0))

func _effects(time: float, swim: float, splash: float, drip: float, p: Vector3) -> void:
	_water_mat.set_shader_parameter("motion_time", fposmod(time, 1024.0))
	_water_mat.set_shader_parameter("ripple_age", drip if drip >= 0.0 and drip < 1.0 else -1.0)
	# The painted contact follows the actual frog in cup space. A scaled cup on
	# the boat does not inherit a full-sized frog shadow.
	var relative := _cup_frame.affine_inverse() * _actor.transform
	var centre := Vector2(relative.origin.x, relative.origin.z)
	var forward := Vector2(relative.basis.z.x, relative.basis.z.z).normalized()
	var scale_ok := 1.0 - smoothstep(0.10, 0.35, absf(relative.basis.x.length() - 1.0))
	var contact := (1.0 - smoothstep(0.16, 0.29, centre.length()))
	contact *= (1.0 - smoothstep(0.025, 0.10, absf(relative.origin.y - HOME.y)))
	contact *= scale_ok * (1.0 - _ride_blend) if _cup_visible else 0.0
	_water_mat.set_shader_parameter("frog_center", centre)
	_water_mat.set_shader_parameter("frog_forward", forward if forward.length_squared() > 0.1 else Vector2(0.0, 1.0))
	_water_mat.set_shader_parameter("frog_contact", contact)
	for i in range(_drip_rings.size()):
		var delay := float(i) * 0.16
		var age := (drip - delay) / (1.0 - delay)
		if drip < 0.0 or age < 0.0 or age >= 1.0:
			_drip_rings[i].visible = false
		else:
			_ring_pose(_drip_rings[i], DRIP, lerpf(0.009, 0.103, pow(age, 0.72)), (1.0 - age) * 0.60)
	for i in range(_hit_rings.size()):
		var delay := float(i) * 0.12
		var age := (splash - delay) / (1.0 - delay)
		if splash < 0.0 or age < 0.0 or age >= 1.0:
			_hit_rings[i].visible = false
		else:
			_ring_pose(_hit_rings[i], _landing + Vector3.UP * 0.002,
				lerpf(0.018, 0.35, pow(age, 0.70)), (1.0 - age) * 0.68)
	for i in range(_drops.size()):
		var drop := _drops[i]
		drop.visible = splash >= 0.0 and splash < 0.85
		if not drop.visible:
			continue
		var age := clampf(splash / 0.85, 0.0, 1.0)
		var a := TAU * float(i) / _drops.size() + 0.17 * sin(float(i) * 2.3)
		var speed := 0.13 + 0.12 * fposmod(float(i) * 0.618, 1.0)
		var height := (0.075 + 0.105 * fposmod(float(i) * 0.414, 1.0)) * 4.0 * age * (1.0 - age)
		drop.position = _landing + Vector3(cos(a) * speed * age, height + 0.003, sin(a) * speed * age)
		var r := (0.005 + 0.004 * fposmod(float(i) * 0.732, 1.0)) * (1.0 - smoothstep(0.65, 1.0, age))
		drop.scale = Vector3(r, r * (1.1 + 0.8 * absf(1.0 - 2.0 * age)), r)
	for i in range(_wake_rings.size()):
		var strength := smoothstep(0.0, 0.12, swim) * (1.0 - smoothstep(0.83, 1.0, swim))
		if strength <= 0.001:
			_wake_rings[i].visible = false
		else:
			var tail := _actor.basis.orthonormalized().z
			var at := Vector3(p.x, lerpf(_landing.y, _end.y, swim) + 0.002, p.z) - tail * (0.12 + 0.06 * i)
			_ring_pose(_wake_rings[i], at, 0.08 + 0.045 * i, strength * (0.40 - 0.11 * i), 0.74)

static func _valid_frame(frame: Transform3D) -> bool:
	return (frame.origin.is_finite() and frame.basis.x.is_finite() and frame.basis.y.is_finite()
		and frame.basis.z.is_finite() and frame.basis.determinant() > 0.0000001)

## The cup is independent of the frog. The cup can be scaled down for the
## repaired boat while the frog retains its full body size.
func cup_pose(frame: Transform3D, show_cup: bool = true) -> void:
	if _valid_frame(frame):
		_cup_frame = frame
	_cup_visible = show_cup
	if _cup != null:
		_cup.transform = _cup_frame
		_cup.visible = _cup_visible

## Set the body frame on the boat seat before calling pose(). Scale is removed
## from this frame so a rocking or scaled boat cannot shrink the passenger.
func ride_pose(frame: Transform3D, blend: float = 1.0) -> void:
	if _valid_frame(frame) and is_finite(blend):
		_ride_frame = Transform3D(frame.basis.orthonormalized(), frame.origin)
		_ride_blend = clampf(blend, 0.0, 1.0)
	else:
		_ride_blend = 0.0

## Optional hop to a bank inspection point. The frame is the frog's body
## origin at rest. A 0..1 amount samples the arc, and 0 disables it.
func inspect(frame: Transform3D, amount: float = 1.0) -> void:
	if _valid_frame(frame) and is_finite(amount):
		_inspect_frame = Transform3D(frame.basis.orthonormalized(), frame.origin)
		_inspect_amount = clampf(amount, 0.0, 1.0)
	else:
		_inspect_amount = 0.0

func _launch_frame() -> Transform3D:
	# The home point follows the cup, but the actor's basis remains unit scale.
	var base := Transform3D(_cup_frame.basis.orthonormalized(), _cup_frame * HOME)
	base = base.interpolate_with(_ride_frame, _ride_blend)
	if _inspect_amount > 0.0:
		var t := _inspect_amount
		var height := minf(0.22, base.origin.distance_to(_inspect_frame.origin) * 0.32)
		base = base.interpolate_with(_inspect_frame, t)
		base.origin += Vector3.UP * (4.0 * height * t * (1.0 - t))
		base.basis = base.basis * Basis(Vector3.RIGHT, -0.26 * sin(TAU * t))
	return base

## All gesture parameters are normalized except time, splash and drip.
## Splash/drip are event ages in 0..1, or -1 when inactive. Leap is 0 at the
## configured launch (cup, seat or inspection point) and 1 at the landing.
## Swim runs from landing to swim_end after the leap.
func pose(time: float, turn: float, leap: float, swim: float, splash: float,
		look: Vector3, drip: float = -1.0) -> void:
	if not _built:
		return
	var clock := time if is_finite(time) else 0.0
	var t := clampf(turn, 0.0, 1.0) if is_finite(turn) else 0.0
	var u := clampf(leap, 0.0, 1.0) if is_finite(leap) else 0.0
	var s := clampf(swim, 0.0, 1.0) if is_finite(swim) else 0.0
	s *= smoothstep(0.92, 1.0, u)
	var launch := _launch_frame()
	# The little toe play belongs only to the full-sized cup. Other performances
	# use the original leap, swim, inspection and boat poses.
	var bath := _cup_visible and _ride_blend < 0.001 and _inspect_amount < 0.001 \
		and u < 0.001 and _cup_frame.basis.x.length() > 0.8
	var gesture := _bath_gesture(t) if bath else Vector2.ZERO
	var end_root := _end - Vector3.UP * 0.020
	var land_root := _landing - Vector3.UP * 0.020
	var travel := land_root - launch.origin
	var horizontal := Vector2(travel.x, travel.z).length()
	var height := clampf(travel.length() * 0.32, 0.22, 0.72)
	var p := launch.origin.lerp(land_root, u) + Vector3.UP * (4.0 * height * u * (1.0 - u))
	var struggle := 1.0 - smoothstep(0.0, 0.24, u)
	var cup_motion := (1.0 - _ride_blend) * (1.0 - _inspect_amount)
	if bath:
		# Shift weight onto the opposite forefoot while the near toes rise.
		p += launch.basis * Vector3(0.006 * gesture.x, 0.007 * gesture.y, -0.003 * gesture.x)
	else:
		p += launch.basis * Vector3(0.020 * sin(TAU * t), 0.0, 0.012 * sin(TAU * t + 0.8) * sin(PI * t)) * struggle * cup_motion
	var swim_dir := end_root - land_root
	var side := Vector3(swim_dir.z, 0.0, -swim_dir.x).normalized()
	p += (end_root - land_root) * s
	p += side * (0.095 + 0.009 * sin(clock * 7.0 + s * TAU)) * sin(PI * s)
	var yaw := (0.86 * sin(TAU * t) + 0.14 * sin(2.0 * TAU * t)) * struggle * cup_motion
	if bath:
		yaw = -0.10 * gesture.x + 0.07 * gesture.y
	if look.is_finite():
		var toward := launch.affine_inverse() * look
		var attention := clampf(atan2(toward.x, maxf(0.05, toward.z)), -0.8, 0.8)
		yaw += 0.18 * attention * (1.0 - smoothstep(0.0, 0.15, u))
	var out_yaw := atan2(travel.x, travel.z) if horizontal > 0.0001 else 0.0
	var facing := (launch.basis * Basis(Vector3.UP, yaw)).slerp(Basis(Vector3.UP, out_yaw), smoothstep(0.0, 0.22, u))
	var swim_yaw := atan2(swim_dir.x, swim_dir.z) if swim_dir.length_squared() > 0.0001 else out_yaw
	facing = facing.slerp(Basis(Vector3.UP, swim_yaw), smoothstep(0.0, 0.23, s))
	facing = facing * Basis(Vector3.UP, 0.045 * sin(clock * 5.5 + s * TAU) * sin(PI * s))
	var air := pow(maxf(0.0, sin(PI * u)), 0.65)
	var slope := land_root.y - launch.origin.y + 4.0 * height * (1.0 - 2.0 * u)
	var pitch := -clampf(atan2(slope, maxf(horizontal, 0.01)), -0.72, 0.72) * air
	var coil := (0.10 * gesture.x if bath else pow(maxf(0.0, sin(PI * t)), 2.0)) * struggle
	var impact := (1.0 - smoothstep(0.0, 0.25, splash)) if splash >= 0.0 else 0.0
	impact *= smoothstep(0.94, 1.0, u) * (1.0 - smoothstep(0.0, 0.14, s))
	var tilt := facing * Basis(Vector3.RIGHT, pitch + 0.10 * coil - 0.08 * gesture.y) * Basis(Vector3.BACK, 0.07 * air * sin(PI * u))
	_actor.transform = Transform3D(tilt * Basis.from_scale(Vector3(1.0 + 0.035 * impact, 1.0 - 0.14 * impact, 1.0 + 0.035 * impact)), p)
	var breath := 0.016 * sin(clock * 3.4) * (1.0 - air)
	_torso.scale.y = 1.0 + breath + 0.065 * gesture.y
	_torso.position.y = -0.006 * breath
	_pose_limbs(coil, air, smoothstep(0.88, 1.0, u) * (1.0 - smoothstep(0.88, 1.0, s)),
		clock * 8.0, gesture.x, gesture.y)
	var local_look := _actor.transform.affine_inverse() * look - _head.position if look.is_finite() else Vector3(0.0, 0.0, 1.0)
	var head_yaw := clampf(atan2(local_look.x, maxf(0.03, local_look.z)), -0.48, 0.48)
	var head_pitch := -clampf(atan2(local_look.y, Vector2(local_look.x, local_look.z).length()), -0.20, 0.20)
	head_yaw = lerpf(head_yaw, -0.44, gesture.x * 0.82)
	head_pitch = lerpf(head_pitch, 0.16, gesture.x * 0.82) - 0.10 * gesture.y
	var sniff := _inspect_amount * (1.0 - smoothstep(0.0, 0.14, u)) * sin(clock * 7.5)
	_head.rotation = Vector3(head_pitch + 0.045 * sniff, head_yaw, 0.025 * coil)
	var blink_phase := fposmod(clock + 0.67, 4.31)
	var blink := (sin(PI * blink_phase / 0.16) if blink_phase < 0.16 else 0.0) * (1.0 - 0.82 * maxf(gesture.x, gesture.y))
	for eye: Node3D in _eyes:
		eye.scale = Vector3(1.0, 1.0 - 0.94 * blink, 1.0)
	var head_look := _head.transform.affine_inverse() * (_actor.transform.affine_inverse() * look) if look.is_finite() else Vector3(0.0, 0.0, 1.0)
	for i in _pupils.size():
		var aim := _sockets[i].transform.affine_inverse() * head_look
		var unit := aim.normalized()
		_eye_globes[i].set_instance_shader_parameter(&"gaze", Vector2(unit.x * 0.12, unit.y * 0.10))
	_effects(clock, s, splash if is_finite(splash) else -1.0, drip if is_finite(drip) else -1.0, p)
	_toe_effects(t, bath, launch)

func cup_mount() -> Transform3D:
	return _cup_frame

func water_mark() -> Vector3:
	return _cup_frame * Vector3(0.0, WATER_Y, 0.0)

func leap_mark() -> Vector3:
	return _launch_frame().origin

func landing_mark() -> Vector3:
	return _landing

func swim_mark() -> Vector3:
	return _end

func frog_frame() -> Transform3D:
	return _actor.transform if _built else Transform3D(Basis.IDENTITY, Vector3.INF)

func head() -> Vector3:
	return _actor.transform * (_head.transform * Vector3(0.0, 0.005, 0.074)) if _built else Vector3.INF

## Conservative local bounds for the cup, passenger, hop, leap and effects.
func bounds() -> AABB:
	var cup_box := AABB(Vector3(-0.275, 0.0, -0.275), Vector3(0.55, 0.225, 0.55))
	var box := AABB(_cup_frame * cup_box.get_endpoint(0), Vector3.ZERO)
	for i in range(1, 8):
		box = box.expand(_cup_frame * cup_box.get_endpoint(i))
	var launch := _launch_frame().origin
	var land_root := _landing - Vector3.UP * 0.020
	var height := clampf(launch.distance_to(land_root) * 0.32, 0.22, 0.72)
	var peak_u := clampf((land_root.y - launch.y + 4.0 * height) / (8.0 * height), 0.0, 1.0)
	var peak := launch.lerp(land_root, peak_u) + Vector3.UP * (4.0 * height * peak_u * (1.0 - peak_u))
	var points: Array[Vector3] = [launch, _landing, _end, peak]
	if _ride_blend > 0.0:
		points.append(_cup_frame * HOME)
		points.append(_ride_frame.origin)
	if _inspect_amount > 0.0:
		points.append(_inspect_frame.origin)
		var base := _ride_frame.origin if _ride_blend >= 1.0 else (_cup_frame * HOME).lerp(_ride_frame.origin, _ride_blend)
		points.append(base.lerp(_inspect_frame.origin, 0.5) + Vector3.UP * 0.22)
	for point: Vector3 in points:
		box = box.merge(AABB(point - Vector3(0.48, 0.34, 0.48), Vector3(0.96, 0.80, 0.96)))
	return box
