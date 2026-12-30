extends Node3D
## Small pieces of drift at Clover Reach. The marks stay in route space while
## the passing hull nudges them. Mount at identity under the river yard.

const MAP := preload("res://features/hollow/glen/land/reach_map.gd")
const LANE := preload("res://features/hollow/glen/land/raft_lane.gd")
const PETAL := 0
const LEAF := 1
const CATKIN := 2
## Lane fraction, signed fraction of stream width, kind.
const MARKS := [
	Vector3(0.055, -0.82, PETAL), Vector3(0.12, -0.84, PETAL),
	Vector3(0.29, -0.83, LEAF), Vector3(0.41, -0.85, PETAL),
	Vector3(0.60, 0.84, PETAL), Vector3(0.74, 0.84, CATKIN),
	Vector3(0.90, 0.82, PETAL),
]
const RING_LIFE := 1.55

var _pieces: Array[Node3D] = []
var _anchors: Array[Vector3] = []
var _rings: Array[MeshInstance3D] = []
var _ring_mats: Array[StandardMaterial3D] = []
var _ring_at: Array[Vector3] = []
var _paint: StandardMaterial3D
var _clock := 0.0
var _last_t := -1.0
var _flow := 0.0
var _wave_down := false
var _age := RING_LIFE + 0.2
var _season := -1

static func _shape(t: float, u: float, leaf: bool) -> Vector3:
	var s := maxf(0.00001, sin(PI * clampf(t, 0.0, 1.0)))
	var w := (0.023 if leaf else 0.019) * pow(s, 0.70)
	w *= 0.82 + 0.30 * t
	var z := (t - 0.5) * (0.088 if leaf else 0.055)
	if not leaf:
		z -= 0.0028 * smoothstep(0.82, 1.0, t) * pow(1.0 - absf(u), 4.0)
	var x := u * w + 0.003 * s * (t - 0.35)
	var y := 0.0022 + s * (0.0020 + 0.0030 * u * u)
	y += 0.0015 * t * t
	if leaf:
		y += s * 0.0020 * pow(1.0 - absf(u), 4.0)
	return Vector3(x, y, z)

## A folded, closed lamina. The close-set middle vertices make a fine midrib.
static func _lamina(leaf: bool, tint: Color) -> ArrayMesh:
	const ROWS := 12
	const COLS := 6
	const STRIDE := COLS + 1
	const LAYER := (ROWS + 1) * STRIDE
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for underside in 2:
		for i in ROWS + 1:
			var t := float(i) / ROWS
			for j in COLS + 1:
				var u := float(j) * 2.0 / COLS - 1.0
				var p := _shape(t, u, leaf)
				var dt := _shape(minf(1.0, t + 0.002), u, leaf) - _shape(maxf(0.0, t - 0.002), u, leaf)
				var du := _shape(t, minf(1.0, u + 0.002), leaf) - _shape(t, maxf(-1.0, u - 0.002), leaf)
				var n := dt.cross(du).normalized()
				if n.length_squared() < 0.5:
					n = Vector3.UP
				if underside:
					p.y -= 0.0012
					n = -n
				var value := 0.75 + 0.20 * sin(PI * t) + 0.10 * (1.0 - absf(u))
				if leaf:
					value += 0.12 * pow(1.0 - absf(u), 4.0)
				var col := tint * value
				col.a = 1.0
				st.set_color(col)
				st.set_normal(n)
				st.add_vertex(p)
	for underside in 2:
		var start := underside * LAYER
		for i in ROWS:
			for j in COLS:
				var a := start + i * STRIDE + j
				var b := a + STRIDE
				if underside:
					for k: int in [a, b + 1, b, a, a + 1, b + 1]:
						st.add_index(k)
				else:
					for k: int in [a, b, b + 1, a, b + 1, a + 1]:
						st.add_index(k)
	for i in ROWS:
		for j: int in [0, COLS]:
			var a := i * STRIDE + j
			var b := a + STRIDE
			for k: int in [a, a + LAYER, b, b, a + LAYER, b + LAYER]:
				st.add_index(k)
	return st.commit()

## A small, ridged catkin with a short stem, partly submerged at its centre.
static func _catkin() -> ArrayMesh:
	const ROWS := 16
	const SIDES := 8
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var gold := Color("c89b50").srgb_to_linear()
	var brown := Color("76512c").srgb_to_linear()
	for i in ROWS + 1:
		var t := float(i) / ROWS
		var swell := pow(maxf(0.00001, sin(PI * t)), 0.58)
		for j in SIDES:
			var a := TAU * float(j) / SIDES
			var scale := 0.5 + 0.5 * sin(t * TAU * 6.0 + a * 2.0)
			var r := 0.0105 * swell * (0.88 + 0.23 * scale)
			var n := Vector3(cos(a), sin(a), 0.0)
			var p := Vector3(0.003 * sin(PI * t), 0.001, (t - 0.5) * 0.095) + n * r
			st.set_color(brown.lerp(gold, 0.27 + 0.65 * scale))
			st.set_normal(n)
			st.add_vertex(p)
	for i in ROWS:
		for j in SIDES:
			var a := i * SIDES + j
			var b := i * SIDES + (j + 1) % SIDES
			for k: int in [a, b, a + SIDES, b, b + SIDES, a + SIDES]:
				st.add_index(k)
	# The fine stem continues from the tapered end.
	var first := (ROWS + 1) * SIDES
	for i in 3:
		var t := float(i) * 0.5
		for j in SIDES:
			var a := TAU * float(j) / SIDES
			var n := Vector3(cos(a), sin(a), 0.0)
			var p := Vector3(0.003 * t * t, 0.001 + 0.0015 * t, 0.046 + 0.019 * t)
			p += n * lerpf(0.0018, 0.0005, t)
			st.set_color(brown)
			st.set_normal(n)
			st.add_vertex(p)
	for i in 2:
		for j in SIDES:
			var a := first + i * SIDES + j
			var b := first + i * SIDES + (j + 1) % SIDES
			for k: int in [a, b, a + SIDES, b, b + SIDES, a + SIDES]:
				st.add_index(k)
	return st.commit()

## Three broken, softly edged arcs, lying in the water plane.
static func _ring_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const STEPS := 18
	for arc in 3:
		for i in STEPS + 1:
			var t := float(i) / STEPS
			var a := TAU * (float(arc) / 3.0 + 0.29 * t)
			var taper := pow(maxf(0.00001, sin(PI * t)), 0.55)
			for j in 3:
				var r := 0.090 + (float(j) - 1.0) * 0.0035 * taper
				r += 0.0012 * sin(a * 5.0 + 0.6)
				st.set_color(Color(1.0, 1.0, 1.0, taper if j == 1 else 0.0))
				st.set_normal(Vector3.UP)
				st.add_vertex(Vector3(cos(a) * r, 0.0, sin(a) * r))
		var first := arc * (STEPS + 1) * 3
		for i in STEPS:
			for j in 2:
				var a := first + i * 3 + j
				for k: int in [a, a + 3, a + 4, a, a + 4, a + 1]:
					st.add_index(k)
	return st.commit()

func _mesh(mesh: Mesh, mat: Material, parent: Node3D) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = mat
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node

func setup() -> void:
	if not _pieces.is_empty():
		return
	_paint = StandardMaterial3D.new()
	_paint.vertex_color_use_as_albedo = true
	_paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	_paint.roughness = 0.60
	var pink := _lamina(false, Color("e9a4b8").srgb_to_linear())
	var blush := _lamina(false, Color("d888aa").srgb_to_linear())
	var leaf := _lamina(true, Color("7b9a49").srgb_to_linear())
	var seed := _catkin()
	var drop := SphereMesh.new()
	drop.radius = 1.0
	drop.height = 2.0
	drop.radial_segments = 8
	drop.rings = 4
	var dew := StandardMaterial3D.new()
	dew.albedo_color = Color("b5cfaa")
	dew.roughness = 0.16
	dew.metallic = 0.04
	for i in MARKS.size():
		var mark: Vector3 = MARKS[i]
		var z := lerpf(LANE.START_Z, LANE.END_Z, mark.x)
		var x := MAP.stream_x(z) + mark.y * MAP.stream_width(z)
		_anchors.append(Vector3(x, MAP.water_y(z), z))
		var piece := Node3D.new()
		piece.name = "Drift%d" % i
		add_child(piece)
		_pieces.append(piece)
		var kind := int(mark.z)
		_mesh(leaf if kind == LEAF else (seed if kind == CATKIN else (pink if i % 2 == 0 else blush)),
			_paint, piece)
		if kind == LEAF:
			for j in 2:
				var bead := _mesh(drop, dew, piece)
				var r := 0.0042 if j == 0 else 0.0027
				bead.position = _shape(0.42 + 0.23 * j, 0.18 if j == 0 else -0.30, true) + Vector3.UP * r * 0.54
				bead.scale = Vector3(r, r * 0.64, r)
	var ring := _ring_mesh()
	for i in 2:
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.vertex_color_use_as_albedo = true
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.albedo_color = Color("bfd0a1")
		mat.roughness = 0.42
		var node := _mesh(ring, mat, self)
		node.name = "WaveRing%d" % i
		node.visible = false
		_rings.append(node)
		_ring_mats.append(mat)
		_ring_at.append(Vector3.ZERO)
	advance(0.0, 0.0, 0.0, 0.0, 0)

func _start_rings(p: Vector3) -> void:
	var side := -1.0 if p.x > MAP.stream_x(p.z) else 1.0
	for i in 2:
		var z := p.z + (-0.16 if i == 0 else 0.16)
		_ring_at[i] = Vector3(MAP.stream_x(z) + side * 0.82 * MAP.stream_width(z),
			MAP.water_y(z) + 0.009, z)
	_age = 0.0

## speed and wave are 0-1 intensities. A new wave starts one pair of rings.
## The direction is inferred from successive lane fractions on either trip.
func advance(delta: float, t: float, speed: float, wave: float, season: int) -> void:
	if _pieces.is_empty():
		return
	var dt := maxf(0.0, delta) if is_finite(delta) else 0.0
	var u := clampf(t, 0.0, 1.0) if is_finite(t) else 0.0
	var v := clampf(absf(speed), 0.0, 1.0) if is_finite(speed) else 0.0
	var w := clampf(wave, 0.0, 1.0) if is_finite(wave) else 0.0
	_clock = fposmod(_clock + dt, 4096.0)
	var direction := signf(u - _last_t) if _last_t >= 0.0 and absf(u - _last_t) > 0.000001 else 0.0
	_flow = move_toward(_flow, direction * v, dt * 3.5)
	_last_t = u
	if w >= 0.16 and not _wave_down:
		_start_rings(LANE.position(u))
		_wave_down = true
	elif w < 0.08:
		_wave_down = false
	_age = minf(RING_LIFE + 0.2, _age + dt)
	var hull := LANE.pose(u)
	var inv := hull.affine_inverse()
	var along := LANE.tangent(u)
	along.y = 0.0
	along = along.normalized()
	var align := Basis(Quaternion(Vector3.UP, LANE.water_plane().normal))
	for i in _pieces.size():
		var anchor := _anchors[i]
		var local := inv * anchor
		var near := 1.0 - smoothstep(0.75, 1.85, absf(local.z))
		var side := signf(anchor.x - MAP.stream_x(anchor.z))
		var at := anchor - along * (_flow * 0.055 * near)
		at.x += side * 0.012 * absf(_flow) * near
		at.y = MAP.water_y(at.z) + 0.0015 + 0.0008 * sin(_clock * 1.35 + float(i) * 2.4)
		var yaw := float(i) * 2.39996 + 0.045 * sin(_clock * 0.65 + float(i))
		var rock := Basis(Vector3.RIGHT, 0.028 * sin(_clock * 1.1 + float(i)))
		_pieces[i].transform = Transform3D(align * Basis(Vector3.UP, yaw) * rock, at)
	for i in 2:
		var phase := clampf((_age - float(i) * 0.16) / RING_LIFE, 0.0, 1.0)
		var opacity := sin(PI * phase) * 0.40
		_rings[i].visible = opacity > 0.002
		var spread := lerpf(0.32, 1.10, smoothstep(0.0, 1.0, phase))
		_rings[i].transform = Transform3D(align * Basis.from_scale(Vector3(spread * 0.48, 1.0, spread)), _ring_at[i])
		var col := Color("bfd0a1")
		col.a = opacity
		_ring_mats[i].albedo_color = col
	var s := clampi(season, 0, 3)
	if _season != s:
		_season = s
		_paint.albedo_color = Color.WHITE.lerp(Color("e4c894"), [0.0, 0.035, 0.13, 0.07][s])
