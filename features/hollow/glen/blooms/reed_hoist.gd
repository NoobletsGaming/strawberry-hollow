extends Node3D
## A willow pole and woven cradles for the ferry handover. The caller owns
## the pots, hands and timing. All pose inputs and returned marks are world-space.

const SHAFT_PARTS := 18
const GRIP_A := Vector3(0.0, 0.54, -0.25)
const GRIP_B := Vector3(0.0, 0.61, -0.34)
const HOLDER_Y := 0.040
const HOLDER_RADIUS := 0.251
const RIM_Y := 0.183
const RIM_RADIUS := 0.350
const GUIDE_RADIUS := 0.395
const MID_RADIUS := 0.335
const MID_Y := 0.115

static var _pole_mesh: ArrayMesh
static var _holder_mesh: ArrayMesh
static var _cord_mesh: CylinderMesh
static var _wrap_mesh: TorusMesh
static var _tab_mesh: ArrayMesh

var _built := false
var _visible_loads := 0
var _shaft: Array[MeshInstance3D] = []
var _holders: Array[MeshInstance3D] = []
var _branches: Array[MeshInstance3D] = []
var _lines: Array = []
var _wraps: Array[MeshInstance3D] = []
var _tab: MeshInstance3D
var _grips: Array[Vector3] = []
var _forks: Array[Vector3] = []
var _attachments: Array = []
var _bounds := AABB()
var _willow: StandardMaterial3D
var _flax: StandardMaterial3D
var _woven: StandardMaterial3D
var _binding: StandardMaterial3D
var _pink: StandardMaterial3D

static func _material(color: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

static func _vertex_material(rough: float) -> StandardMaterial3D:
	var m := _material(Color.WHITE, rough)
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	return m

static func _willow_geometry() -> ArrayMesh:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SIDES := 12
	for row in range(4):
		var t := float(row) / 3.0
		for j in range(SIDES):
			var a := TAU * float(j) / SIDES
			var r := lerpf(1.0, 0.95, t)
			var grain := 0.5 + 0.5 * sin(a * 5.0 + 0.13 * t)
			var col := Color("536d39").lerp(Color("97a264"), 0.22 + 0.48 * grain)
			s.set_color(col)
			s.set_normal(Vector3(cos(a), 0.05, sin(a)).normalized())
			s.add_vertex(Vector3(r * cos(a), t - 0.5, r * sin(a)))
	for row in range(3):
		for j in range(SIDES):
			var a := row * SIDES + j
			var b := row * SIDES + (j + 1) % SIDES
			for id: int in [a, a + SIDES, b, b, a + SIDES, b + SIDES]:
				s.add_index(id)
	return s.commit()

static func _tube(s: SurfaceTool, path: Array[Vector3], radius: float, color: Color, offset: int) -> int:
	const SIDES := 6
	var last := Vector3.RIGHT
	for i in range(path.size()):
		var tangent := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		var across := last.slide(tangent).normalized()
		if across.length_squared() < 0.1:
			across = Vector3.UP.slide(tangent).normalized()
		var other := tangent.cross(across).normalized()
		last = across
		for j in range(SIDES):
			var a := TAU * float(j) / SIDES
			var n := across * cos(a) + other * sin(a)
			s.set_color(color)
			s.set_normal(n)
			s.add_vertex(path[i] + n * radius)
	for i in range(path.size() - 1):
		for j in range(SIDES):
			var a := offset + i * SIDES + j
			var b := offset + i * SIDES + (j + 1) % SIDES
			for id: int in [a, b, a + SIDES, b, b + SIDES, a + SIDES]:
				s.add_index(id)
	return offset + path.size() * SIDES

static func _cradle_geometry() -> ArrayMesh:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var at := 0
	# Three strands twist around the lower wall and join the under-basket.
	for strand in range(3):
		var path: Array[Vector3] = []
		for i in range(97):
			var a := TAU * float(i) / 96.0
			var twist := a * 19.0 + TAU * float(strand) / 3.0
			var r := HOLDER_RADIUS + 0.0042 * cos(twist)
			path.append(Vector3(r * cos(a), HOLDER_Y + 0.0042 * sin(twist), r * sin(a)))
		var tint: Color = [Color("a08b54"), Color("c5aa6d"), Color("73804d")][strand]
		at = _tube(s, path, 0.0042, tint, at)
	for i in range(4):
		var a := TAU * float(i) / 4.0 + PI * 0.25
		var dir := Vector3(cos(a), 0.0, sin(a))
		var path: Array[Vector3] = [dir * HOLDER_RADIUS + Vector3.UP * HOLDER_Y,
			dir * 0.240 + Vector3.UP * 0.019, dir * 0.204 - Vector3.UP * 0.004,
			dir * 0.10 - Vector3.UP * 0.007, -Vector3.UP * 0.008]
		at = _tube(s, path, 0.0065, Color("a9985c") if i % 2 == 0 else Color("849057"), at)
	return s.commit()

static func _tab_geometry() -> ArrayMesh:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(9):
		var t := float(i) / 8.0
		for j in range(3):
			var u := float(j) - 1.0
			var tip := (1.0 - absf(u)) * smoothstep(0.80, 1.0, t) * 0.014
			var p := Vector3(u * 0.012 * (1.0 - 0.25 * t), -0.115 * t + tip,
				0.016 * sin(PI * t) + 0.004 * u * u)
			s.set_normal(Vector3(0.0, 0.0, 1.0))
			s.add_vertex(p)
	for i in range(8):
		for j in range(2):
			var a := i * 3 + j
			for id: int in [a, a + 3, a + 1, a + 1, a + 3, a + 4]:
				s.add_index(id)
	return s.commit()

func _instance(mesh: Mesh, material: Material, shadows: bool = false) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.mesh = mesh
	item.material_override = material
	if not shadows:
		item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(item)
	item.visible = false
	return item

func setup() -> void:
	if _built:
		return
	if _pole_mesh == null:
		_pole_mesh = _willow_geometry()
		_holder_mesh = _cradle_geometry()
		_tab_mesh = _tab_geometry()
		_cord_mesh = CylinderMesh.new()
		_cord_mesh.top_radius = 1.0
		_cord_mesh.bottom_radius = 1.0
		_cord_mesh.height = 1.0
		_cord_mesh.radial_segments = 8
		_cord_mesh.rings = 1
		_cord_mesh.cap_top = false
		_cord_mesh.cap_bottom = false
		_wrap_mesh = TorusMesh.new()
		_wrap_mesh.inner_radius = 0.68
		_wrap_mesh.outer_radius = 1.0
		_wrap_mesh.rings = 16
		_wrap_mesh.ring_segments = 6
	_willow = _vertex_material(0.61)
	_flax = _material(Color("ae9b60"), 0.78)
	_woven = _vertex_material(0.72)
	_binding = _material(Color("75854d"), 0.72)
	_pink = _material(Color("c88379"), 0.74)
	for i in range(SHAFT_PARTS):
		_shaft.append(_instance(_pole_mesh, _willow, true))
	for i in range(2):
		_holders.append(_instance(_holder_mesh, _woven, true))
		_branches.append(_instance(_cord_mesh, _flax))
		var lines: Array = []
		for side in range(2):
			var pieces: Array[MeshInstance3D] = []
			for k in range(3):
				pieces.append(_instance(_cord_mesh, _flax))
			lines.append(pieces)
		_lines.append(lines)
	for i in range(4):
		_wraps.append(_instance(_wrap_mesh, _binding))
	_tab = _instance(_tab_mesh, _pink)
	_built = true
	hide()

static func _valid(frame: Transform3D) -> bool:
	return (frame.origin.is_finite() and frame.basis.x.is_finite() and frame.basis.y.is_finite()
		and frame.basis.z.is_finite() and frame.basis.determinant() > 0.000000001)

static func _scale(frame: Transform3D) -> float:
	return frame.basis.get_scale().abs().length() / sqrt(3.0)

func _cover(point: Vector3, radius: float) -> void:
	var box := AABB(point - Vector3.ONE * radius, Vector3.ONE * radius * 2.0)
	_bounds = box if _bounds.size == Vector3.ZERO else _bounds.merge(box)

func _segment(item: MeshInstance3D, a: Vector3, b: Vector3, radius: float, overlap: float = 0.001) -> void:
	var d := b - a
	var length := d.length()
	item.visible = length > 0.00001
	if not item.visible:
		return
	var basis := Basis(Quaternion(Vector3.UP, d / length)) * Basis.from_scale(Vector3(radius, length + overlap, radius))
	item.global_transform = Transform3D(basis, (a + b) * 0.5)
	_cover(a, radius * 1.5)
	_cover(b, radius * 1.5)

func _wrap(index: int, point: Vector3, direction: Vector3, radius: float) -> void:
	var item := _wraps[index]
	item.visible = true
	var basis := Basis(Quaternion(Vector3.UP, direction.normalized())) * Basis.from_scale(Vector3(radius, radius * 0.55, radius))
	item.global_transform = Transform3D(basis, point)
	_cover(point, radius * 1.2)

static func _shaft_point(a: Vector3, b: Vector3, c: Vector3, d: Vector3, t: float) -> Vector3:
	return a.bezier_interpolate(b, c, d, t)

## Shore is the standing frame from LANE.shore_pose() converted to world space.
## Pots are the actual world-space base frames from ROOT.pot_frame(). Pass one
## or two. Weight swings the empty sling back toward shore after release.
func pose(shore_world: Transform3D, pots_world: Array, weight: float = 1.0) -> void:
	setup()
	if not _valid(shore_world) or not is_finite(weight) or weight <= 0.001 or pots_world.is_empty():
		finish()
		return
	var pots: Array[Transform3D] = []
	for i in range(mini(2, pots_world.size())):
		if not pots_world[i] is Transform3D or not _valid(pots_world[i]):
			finish()
			return
		pots.append(pots_world[i])
	var w := clampf(weight, 0.0, 1.0)
	_grips = [shore_world * GRIP_A, shore_world * GRIP_B]
	var centre := Vector3.ZERO
	for pot: Transform3D in pots:
		centre += pot.origin
	centre /= float(pots.size())
	var radial := (_grips[1] - centre).slide(Vector3.UP).normalized()
	if radial.length_squared() < 0.1:
		radial = (shore_world.basis.z).slide(Vector3.UP).normalized()
	var max_reach := 0.0
	var top := -INF
	for pot: Transform3D in pots:
		var size := _scale(pot)
		max_reach = maxf(max_reach, (pot.origin - centre).dot(radial) + 0.43 * size + 0.08)
		top = maxf(top, pot.origin.y + RIM_Y * size + 0.13)
	var full_tip := centre + radial * max_reach
	full_tip.y = top
	# Preserve the length while swinging the pole upright on its way home.
	var reach := full_tip - _grips[1]
	if reach.length_squared() < 0.000001:
		finish()
		return
	var rest_dir := (shore_world.basis.orthonormalized() * Vector3(0.0, 0.88, -0.48)).normalized()
	var tip := _grips[1] + rest_dir.slerp(reach.normalized(), w) * reach.length()
	var shift := tip - full_tip
	var butt := shore_world * Vector3(0.0, 0.45, -0.14)
	var bend_in := _grips[1] + (_grips[1] - _grips[0]).normalized() * 0.22
	var bend_out := tip - (tip - _grips[1]).normalized() * 0.18 + Vector3.UP * (0.08 + 0.035 * pots.size())
	_bounds = AABB()
	for i in range(SHAFT_PARTS):
		var a: Vector3
		var b: Vector3
		if i < 3:
			a = butt.lerp(_grips[0], float(i) / 3.0)
			b = butt.lerp(_grips[0], float(i + 1) / 3.0)
		elif i < 5:
			a = _grips[0].lerp(_grips[1], float(i - 3) / 2.0)
			b = _grips[0].lerp(_grips[1], float(i - 2) / 2.0)
		else:
			var t0 := float(i - 5) / float(SHAFT_PARTS - 5)
			var t1 := float(i - 4) / float(SHAFT_PARTS - 5)
			a = _shaft_point(_grips[1], bend_in, bend_out, tip, t0)
			b = _shaft_point(_grips[1], bend_in, bend_out, tip, t1)
		var radius := lerpf(0.023, 0.008, float(i) / float(SHAFT_PARTS - 1))
		_segment(_shaft[i], a, b, radius, 0.004)
	_wrap(0, _grips[0].lerp(_grips[1], 0.08), _grips[1] - _grips[0], 0.024)
	_wrap(1, tip, tip - bend_out, 0.012)
	_forks.clear()
	_attachments.clear()
	_visible_loads = pots.size()
	for i in range(2):
		_holders[i].visible = i < pots.size()
		_branches[i].visible = i < pots.size()
		_wraps[i + 2].visible = i < pots.size()
		if i >= pots.size():
			for side: Array in _lines[i]:
				for part: MeshInstance3D in side:
					part.visible = false
			continue
		var pot: Transform3D = pots[i]
		pot.origin += shift
		var size := _scale(pot)
		var up := pot.basis.y.normalized()
		var near := radial.slide(up).normalized()
		var side_axis := up.cross(near).normalized()
		var fork_point := pot.origin + near * (0.43 * size + 0.08) + up * (RIM_Y * size + 0.12)
		_forks.append(fork_point)
		_holders[i].global_transform = pot
		_cover(pot.origin + up * (0.04 * size), 0.27 * size)
		_segment(_branches[i], tip, fork_point, maxf(0.003, 0.006 * sqrt(size)))
		_wrap(i + 2, fork_point, up, maxf(0.006, 0.010 * sqrt(size)))
		var sites: Array[Vector3] = []
		for side in range(2):
			var sign_side := -1.0 if side == 0 else 1.0
			var dir := (near * 0.57 + side_axis * (0.82 * sign_side)).normalized()
			var guide := pot.origin + dir * (GUIDE_RADIUS * size) + up * (RIM_Y * size + 0.012)
			var mid := pot.origin + dir * (MID_RADIUS * size) + up * (MID_Y * size)
			var end := pot.origin + dir * (HOLDER_RADIUS * size) + up * (HOLDER_Y * size)
			sites.append(end)
			var radius := maxf(0.0025, 0.0055 * sqrt(size))
			_segment(_lines[i][side][0], fork_point, guide, radius)
			_segment(_lines[i][side][1], guide, mid, radius)
			_segment(_lines[i][side][2], mid, end, radius)
		_attachments.append(sites)
	_tab.global_transform = Transform3D(shore_world.basis.orthonormalized(), _grips[0] - Vector3.UP * 0.018)
	_tab.visible = true
	_cover(_tab.global_position - Vector3.UP * 0.055, 0.07)
	show()

func grip(index: int) -> Vector3:
	return _grips[index] if index >= 0 and index < _grips.size() else Vector3.INF

func fork(index: int) -> Vector3:
	return _forks[index] if index >= 0 and index < _forks.size() else Vector3.INF

func attachment(load: int, side: int) -> Vector3:
	return _attachments[load][side] if load >= 0 and load < _attachments.size() and side >= 0 and side < 2 else Vector3.INF

## World-space bounds of the visible pole, slings and bindings.
func bounds() -> AABB:
	return _bounds

func finish() -> void:
	hide()
	_visible_loads = 0
	_grips.clear()
	_forks.clear()
	_attachments.clear()
	_bounds = AABB()
