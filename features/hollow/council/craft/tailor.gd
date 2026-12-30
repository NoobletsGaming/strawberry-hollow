extends RefCounted
## Sew each garment as one vertex-coloured surface. Coordinates follow
## the Grove rest pose in millimetres. One mesh per pivot, built once.

const DYES := {
	&"elder": ["39625c", "5b9180", "c2ac76", "664a39", "d5c298"],
	&"wonder": ["435a31", "7a9a40", "c98953", "794237", "b6c764"],
	&"builder": ["893e2f", "b65a32", "d99a51", "563327", "2a7770"],
	&"host": ["325d65", "548d8a", "e4ae56", "694638", "a9c99a"],
}
var _bolt := SurfaceTool.new()
var _fabric := StandardMaterial3D.new()
var _ribs := 0
var _row := 0
var _folds := 0

func _init() -> void:
	_fabric.vertex_color_use_as_albedo = true
	_fabric.vertex_color_is_srgb = true
	_fabric.roughness = 0.94
	_fabric.metallic_specular = 0.13

func _begin(ribs: int, folds: int) -> void:
	_bolt.clear()
	_bolt.begin(Mesh.PRIMITIVE_TRIANGLES)
	_bolt.set_material(_fabric)
	_ribs = ribs
	_folds = folds
	_row = 0

func _band(y: float, width: float, depth: float, dye: String, dip := 0.0, z := 0.0) -> void:
	var colour := Color(dye)
	for i in _ribs:
		var theta := TAU * i / _ribs
		var curve := cos(_folds * theta)
		var petal := 0.5 + 0.5 * curve
		var flare := 1.0 + 0.004 * dip * curve
		_bolt.set_color(colour.darkened(0.014 * dip * (1.0 - petal)))
		_bolt.add_vertex(Vector3(width * sin(theta) * flare, y - dip * petal,
				depth * cos(theta) * flare + z) * 0.001)
	if _row > 0:
		var start := _row * _ribs
		for i in _ribs:
			var a := start + i
			var b := start + (i + 1) % _ribs
			for v: int in [a - _ribs, b - _ribs, b, a - _ribs, b, a]:
				_bolt.add_index(v)
	_row += 1

func _finish() -> ArrayMesh:
	_bolt.generate_normals()
	return _bolt.commit()

func _attach(parent: Node3D, mesh: Mesh) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(piece)
	return piece

func _leaf_stitches(dye: Array) -> void:
	# Small leaf-shaped stitches follow the gathered upper tier. They are sewn
	# onto the curved cloth, so the motif stays in place as the waist turns.
	var first := _row * _ribs
	for leaf in 8:
		var centre := TAU * (leaf + 0.5) / 8.0
		for i in 7:
			var t := float(i)/6.0
			var width := 0.105 * (0.03 + 0.97*sin(PI*t))
			var turn := centre + 0.064*sin(PI*t)
			for j in 5:
				var across := (j-2.0)/2.0
				var angle := turn + across*width
				var col := Color(dye[2]).lerp(Color(dye[4]), 0.55 if j == 2 else 0.20)
				_bolt.set_color(col)
				_bolt.add_vertex(Vector3((121+19*t)*sin(angle), 345-33*t,
					(103+15*t)*cos(angle))*0.001)
				if i and j:
					var k := first + i*5 + j
					for index: int in [k-6,k-5,k,k-6,k,k-1]:
						_bolt.add_index(index)
		first += 35

func hem(role: StringName, waist: Node3D) -> void:
	var dye: Array = DYES[role]
	var rise := 0.0 if role == &"elder" else (28.0 if role == &"wonder" else 22.0)
	_begin(48, 8 if role != &"builder" else 6)
	# Wrapped sash, short gathered top tier, then alternating leaf tips.
	_band(400, 89, 76, dye[0])
	_band(391, 106, 89, dye[3])
	_band(370, 113, 94, dye[3])
	_band(365, 114, 95, dye[2])
	_band(360, 114, 96, dye[1])
	_band(303, 140, 116, dye[1], 9)
	_band(289, 142, 117, dye[4], 14)
	_band(285, 140, 116, dye[2], 14)
	_band(289, 128, 103, dye[0], 12)
	_band(240 + rise, 141, 115, dye[1], 8)
	_band(201 + rise, 153, 125, dye[1], 17)
	_band(182 + rise, 153, 122, dye[2], 18)
	_band(178 + rise, 148, 119, dye[4], 18)
	_band(186 + rise, 130, 105, dye[0], 13)
	_band(217 + rise, 83, 70, dye[0])
	_leaf_stitches(dye)
	_attach(waist, _finish())

func limbs(role: StringName, arms: Array[Node3D], legs: Array[Node3D]) -> void:
	var dye: Array = DYES[role]
	var unit := 0.92 if role == &"elder" else (0.88 if role == &"wonder" else 0.90)
	# Pleated caps overlap the skin at the shoulder and hug the arm below.
	_begin(24, 6)
	_band(23, 0.1, 0.1, dye[1])
	_band(16, 34, 34, dye[1])
	_band(-9, 48, 48, dye[1], 3)
	_band(-45, 51, 49, dye[1], 8)
	_band(-73, 41, 40, dye[0], 9)
	_band(-82, 36, 36, dye[4], 3)
	_band(-94, 35, 35, dye[4])
	_band(-95, 25, 25, dye[2])
	var sleeve := _finish()
	# Moss boots with a rolled cuff, a round toe and a darker sole.
	_begin(20, 5)
	_band(151, 36, 36, dye[0])
	_band(153, 49, 47, dye[2], 5)
	_band(143, 53, 50, dye[4], 4)
	_band(128, 50, 48, dye[4], 7)
	_band(124, 45, 45, dye[3], 5)
	_band(75, 46, 46, dye[3])
	_band(61, 48, 57, dye[3], 0, 10)
	_band(49, 52, 72, dye[3], 0, 24)
	_band(29, 54, 76, dye[3], 0, 27)
	_band(14, 53, 74, dye[3], 0, 27)
	_band(11, 53, 74, dye[0], 0, 27)
	_band(2, 49, 70, dye[0], 0, 27)
	_band(2, 1, 1, dye[0], 0, 27)
	var boot := _finish()
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var cap := _attach(arms[i], sleeve)
		cap.position = Vector3(side * 0.11, 0.56, 0) * unit
		cap.rotation = Vector3(-0.096, 0, side * 0.28)
		var shoe := _attach(legs[i], boot)
		shoe.position.x = side * (0.059 if role != &"builder" else 0.054)
