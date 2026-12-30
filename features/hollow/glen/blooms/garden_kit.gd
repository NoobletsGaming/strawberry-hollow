extends Node3D
## Portable garden tools. The caller owns their placement and every effect on
## flowers. All coordinates and the optional camera position are bed-local.

const CRAFT := preload("res://features/hollow/glen/blooms/case_craft.gd")
const SHADE_FOOT := Vector3(-0.50, 0.035, -0.40)
const CROWN := Vector3(0.16, 1.195, 0.12)
const LEAF_DIR := Vector3(0.8660254, 0.0, 0.5)
const REED_FOOT := Vector3(0.52, 0.035, -0.26)
const RIBBON_KNOT := Vector3(0.057, 0.46, 0.019)

static var _assets: Dictionary = {}
var _ready_view := false
var _index := 0
var _shade: Node3D
var _reed: Node3D
var _ribbon: Node3D
var _mark: Node3D
var _leaf_material: StandardMaterial3D
var _target := Vector3.ZERO
var _amount := Vector3.ZERO
var _camera := Vector3.INF
var _opacity := 1.0
var _time := 0.0

func setup(index: int) -> void:
	if _ready_view:
		return
	_ready_view = true
	_index = index
	if _assets.is_empty():
		_assets = _build_assets()
	_shade = Node3D.new()
	_shade.name = "LeafParasol"
	_shade.position = SHADE_FOOT
	add_child(_shade)
	_piece(_shade, "CarvedPetiole", _assets.stalk)
	_leaf_material = StandardMaterial3D.new()
	_leaf_material.vertex_color_use_as_albedo = true
	_leaf_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_leaf_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
	_leaf_material.roughness = 0.61
	_leaf_material.metallic_specular = 0.24
	var leaf := _piece(_shade, "FoldedLeaf", _assets.leaf)
	leaf.material_override = _leaf_material
	_reed = Node3D.new()
	_reed.name = "HummingReed"
	_reed.position = REED_FOOT
	add_child(_reed)
	_piece(_reed, "HollowStem", _assets.reed)
	_ribbon = Node3D.new()
	_ribbon.name = "SilkAtTheKnot"
	_ribbon.position = RIBBON_KNOT
	_reed.add_child(_ribbon)
	_piece(_ribbon, "RuffledEnds", _assets.ribbon)
	_mark = Node3D.new()
	_mark.name = "MovingTwine"
	_mark.rotation.y = float(posmod(_index, 7)) * 0.071
	add_child(_mark)
	_piece(_mark, "LooseLoopAndKnot", _assets.twine)
	_apply()

func present(shade: bool, reed: bool, marked: bool) -> void:
	_target = Vector3(1.0 if shade else 0.0, 1.0 if reed else 0.0, 1.0 if marked else 0.0)

func view_from(camera_local: Vector3) -> void:
	# Pass Vector3.INF to restore the full, opaque leaf. This never changes
	# the stalk, reed or twine and is independent of the simulated shade.
	_camera = camera_local

func shade_opacity() -> float:
	return _opacity

func advance(delta: float, _hour: float) -> void:
	if not _ready_view or delta < 0.0:
		return
	_time = fmod(_time + delta, 3600.0)
	_amount = _amount.move_toward(_target, delta * 2.4)
	var target_alpha := 1.0
	if _camera.is_finite():
		var centre := SHADE_FOOT + CROWN + LEAF_DIR * 0.45
		var eye := _camera - centre
		var distance := eye.length()
		var direction := eye.normalized() if distance > 0.0001 else Vector3.ZERO
		var near := 1.0 - smoothstep(0.70, 2.15, distance)
		var behind := smoothstep(0.12, 0.78, -direction.dot(LEAF_DIR))
		var below := 1.0 - smoothstep(-0.15, 0.30, direction.y)
		target_alpha = 1.0 - maxf(near * 0.78, maxf(behind, below) * 0.63)
	_opacity = move_toward(_opacity, target_alpha, delta * 3.0)
	_apply()

func _apply() -> void:
	if not _ready_view:
		return
	for i in 3:
		var node: Node3D = [_shade, _reed, _mark][i]
		node.visible = _amount[i] > 0.001
		node.scale = Vector3.ONE * maxf(0.001, smoothstep(0.0, 1.0, _amount[i]))
	_leaf_material.albedo_color = Color(1.0, 1.0, 1.0, _opacity)
	# The shaft has a tiny spring response and the ribbon a larger delayed
	# flutter. Neither changes the caller's actual opening or shade state.
	_reed.rotation.z = sin(_time * 12.7) * 0.012 * _amount.y
	_ribbon.rotation.z = (sin(_time * 8.1 - 0.65) * 0.15 + sin(_time * 13.0) * 0.035) * _amount.y
	_ribbon.rotation.y = sin(_time * 6.4) * 0.10 * _amount.y

func _piece(parent: Node3D, title: String, mesh: Mesh) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = title
	node.mesh = mesh
	parent.add_child(node)
	return node

static func _build_assets() -> Dictionary:
	return {"stalk": _stalk_mesh(), "leaf": _leaf_mesh(), "reed": _reed_mesh(),
		"ribbon": _ribbon_mesh(), "twine": _twine_mesh()}

static func _stalk_mesh() -> ArrayMesh:
	var c := CRAFT.new()
	var path: Array[Vector3] = []
	var radii: Array[float] = []
	for i in 19:
		var t := i / 18.0
		var p := CROWN * t
		p += Vector3(-0.13, 0.16, -0.075) * sin(PI * t)
		path.append(p)
		radii.append(lerpf(0.029, 0.012, t))
	c.tube(path, radii, Color("688039"), CRAFT.WOOD, 10)
	for t: float in [0.12, 0.42, 0.70]:
		var p := CROWN * t + Vector3(-0.13, 0.16, -0.075) * sin(PI * t)
		c.loop(p, Vector3.RIGHT * 0.027, Vector3.BACK * 0.027, 0.0035, Color("a4a14e"), CRAFT.WOOD)
	return c.finish()

static func _leaf_point(t: float, s: float, face: float) -> Vector3:
	var arc := maxf(0.0, sin(PI * pow(t, 0.86)))
	var width := 0.39 * pow(arc, 0.62)
	var scallop := 1.0 - 0.055 * pow(0.5 + 0.5 * sin(t * TAU * 5.0 + s), 3.0)
	var side := Vector3.UP.cross(LEAF_DIR).normalized()
	var p := CROWN + LEAF_DIR * (0.96 * t)
	p += side * (width * s * scallop + 0.035 * arc)
	p.y += 0.105 * arc * (1.0 - s * s) - 0.205 * t * t
	p.y += 0.014 * arc * absf(s) * sin(t * TAU * 4.0 + s * 2.0)
	p.y += face * (0.001 + 0.009 * arc) * (1.0 - 0.28 * absf(s))
	return p

static func _leaf_mesh() -> ArrayMesh:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colours := PackedColorArray()
	var indices := PackedInt32Array()
	const ROWS := 40
	const COLS := 16
	var stride := COLS + 1
	var sheet := (ROWS + 1) * stride
	for face in [1.0, -1.0]:
		for i in ROWS + 1:
			var t := float(i) / ROWS
			for j in COLS + 1:
				var s := float(j) * 2.0 / COLS - 1.0
				points.append(_leaf_point(t, s, face))
				var tangent := _leaf_point(minf(1.0, t + 0.001), s, face) - _leaf_point(maxf(0.0, t - 0.001), s, face)
				var span := _leaf_point(t, minf(1.0, s + 0.001), face) - _leaf_point(t, maxf(-1.0, s - 0.001), face)
				var n := tangent.cross(span).normalized()
				if n.length_squared() < 0.5:
					n = Vector3.UP
				normals.append(n * float(face))
				var dye := Color("52792f").lerp(Color("9fb94c"), 0.30 + 0.55 * t)
				var vein := 1.0 - smoothstep(0.025, 0.16, absf(fposmod(t * 6.0 - absf(s) * 1.25, 1.0) - 0.5))
				var midrib := 1.0 - smoothstep(0.015, 0.17, absf(s))
				dye = dye.lerp(Color("c0cd72"), 0.35 * midrib + 0.15 * vein)
				if face < 0.0:
					dye = dye.lerp(Color("b0ad66"), 0.40)
				colours.append(dye.srgb_to_linear())
	for layer in 2:
		for i in ROWS:
			for j in COLS:
				var a := layer * sheet + i * stride + j
				if layer == 0:
					indices.append_array(PackedInt32Array([a, a + 1, a + stride, a + stride, a + 1, a + stride + 1]))
				else:
					indices.append_array(PackedInt32Array([a, a + stride, a + 1, a + stride, a + stride + 1, a + 1]))
	# Close the scalloped margins with the softer underside colour.
	for i in ROWS:
		for j in [0, COLS]:
			var a: int = i * stride + j
			indices.append_array(PackedInt32Array([a, a + stride, a + sheet, a + sheet, a + stride, a + sheet + stride]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

static func _reed_mesh() -> ArrayMesh:
	var c := CRAFT.new()
	var path: Array[Vector3] = []
	for i in 13:
		var t := i / 12.0
		path.append(Vector3(0.11 * t * t, 0.64 * t, 0.025 * sin(PI * t)))
	c.tube(path, [0.032, 0.030, 0.026], Color("9b9844"), CRAFT.WOOD, 10)
	for t: float in [0.18, 0.49, 0.72, 1.0]:
		var p := Vector3(0.11 * t * t, 0.64 * t, 0.025 * sin(PI * t))
		c.loop(p, Vector3.RIGHT * 0.030, Vector3.BACK * 0.030, 0.0045, Color("c4ad60"), CRAFT.WOOD)
	c.oval(path[12] - Vector3.UP * 0.005, Vector3(0.019, 0.003, 0.019), Color("35331c"), CRAFT.BARK)
	c.oval(RIBBON_KNOT, Vector3(0.034, 0.028, 0.033), Color("bc7350"), CRAFT.PAPER)
	return c.finish()

static func _ribbon_mesh() -> ArrayMesh:
	var c := CRAFT.new()
	for tail in [-1.0, 1.0]:
		var last_l := Vector3.ZERO
		var last_r := Vector3.ZERO
		for i in 15:
			var t := i / 14.0
			var centre := Vector3(float(tail) * (0.015 + 0.13 * t), -0.17 * t, 0.043 * sin(PI * t * 1.4))
			var half := Vector3(0.025 * (0.68 + 0.32 * sin(PI * t)), 0.0, 0.008 * sin(t * TAU * 2.0))
			var l := centre - half
			var r := centre + half
			if i == 14:
				l.y += 0.012
			var dye := Color("aa5038").lerp(Color("e29b62"), 0.42 + 0.30 * sin(t * TAU * 2.0))
			if i > 0:
				c.face(last_l, l, last_r, dye, CRAFT.PAPER)
				c.face(l, r, last_r, dye, CRAFT.PAPER)
			last_l = l
			last_r = r
	return c.finish()

static func _twine_mesh() -> ArrayMesh:
	var c := CRAFT.new()
	var ring: Array[Vector3] = []
	for i in 97:
		var a := TAU * i / 96.0
		var r := 0.565 + 0.018 * sin(3.0 * a + 0.4)
		ring.append(Vector3(r * cos(a), 0.076 + 0.009 * sin(5.0 * a), r * sin(a)))
	c.tube(ring, [0.012], Color("ab824d"), CRAFT.PAPER, 7)
	for strand in 2:
		var path: Array[Vector3] = []
		for i in 193:
			var t := i / 192.0
			var a := TAU * t
			var twist := TAU * 20.0 * t + strand * PI
			var r := 0.565 + 0.018 * sin(3.0 * a + 0.4) + 0.009 * cos(twist)
			path.append(Vector3(r * cos(a), 0.076 + 0.009 * sin(5.0 * a) + 0.009 * sin(twist), r * sin(a)))
		c.tube(path, [0.0036], Color("d0a974") if strand == 0 else Color("80603c"), CRAFT.PAPER, 5)
	var knot := Vector3(0.20, 0.092, 0.53)
	c.oval(knot, Vector3(0.030, 0.020, 0.025), Color("9d7142"), CRAFT.PAPER)
	for sign_value in [-1.0, 1.0]:
		var tail: Array[Vector3] = []
		for i in 10:
			var t := i / 9.0
			tail.append(knot + Vector3(sign_value * 0.15 * t, -0.015 * t + 0.008 * sin(PI * t), 0.075 * t + 0.023 * sin(PI * t)))
		c.tube(tail, [0.011, 0.010, 0.008, 0.006], Color("bd925b"), CRAFT.PAPER, 7)
	return c.finish()
