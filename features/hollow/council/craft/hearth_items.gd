extends RefCounted
## Everyday things kept beside the seed hearth. All coordinates are local
## to the hearth, so the handles, hooks and split ends stay together.

const FORM := preload("res://features/hollow/art/forms.gd")

func build(hearth: Node3D) -> void:
	_kettle(hearth)
	_kindling(hearth)

func _kettle(hearth: Node3D) -> void:
	var iron := FORM.new()
	var dark := Color("4a4038")
	var edge := Color("98704a")
	var at := Vector3(0.115, 0.49, 0.405)
	iron.oval(at, Vector3(0.139, 0.104, 0.101), dark, Basis.IDENTITY, 20, 12, 0.18)
	iron.oval(at + Vector3.UP * 0.093, Vector3(0.099, 0.016, 0.082), edge, Basis.IDENTITY, 20, 8)
	iron.oval(at + Vector3.UP * 0.105, Vector3(0.087, 0.018, 0.072), dark, Basis.IDENTITY, 20, 8)
	iron.oval(at + Vector3.UP * 0.131, Vector3(0.024, 0.023, 0.023), edge, Basis.IDENTITY, 12, 8)
	# A curved spout with a warm rim, and the bail rising to the hook.
	var mouth := at + Vector3(-0.231, 0.104, 0.005)
	iron.path(at + Vector3(-0.100, -0.002, 0), at + Vector3(-0.179, 0.005, 0),
		mouth, 0.039, 0.018, dark, 11, 9)
	iron.oval(mouth, Vector3(0.023, 0.012, 0.020), edge, Basis(Vector3.BACK, -0.28), 12, 7)
	var bail := PackedVector3Array()
	var width := PackedFloat32Array()
	for i in 19:
		var a := PI * float(i) / 18.0
		bail.append(at + Vector3(0.116 * cos(a), 0.037 + 0.218 * sin(a), -0.012))
		width.append(0.0105 - 0.002 * sin(a))
	iron.twig(bail, width, edge, 8)
	# Short alternating links hang from the stone arch.
	for i in 4:
		var link := at + Vector3(0.0, 0.265 + i * 0.047, -0.012)
		var ring := PackedVector3Array()
		var r := PackedFloat32Array()
		for j in 13:
			var a := TAU * float(j) / 12.0
			ring.append(link + Vector3(0.019 * cos(a) if i % 2 == 0 else 0.0,
				0.032 * sin(a), 0.0 if i % 2 == 0 else 0.019 * cos(a)))
			r.append(0.0055)
		iron.twig(ring, r, edge, 6)
	var metal := StandardMaterial3D.new()
	metal.vertex_color_use_as_albedo = true
	metal.cull_mode = BaseMaterial3D.CULL_DISABLED
	metal.metallic = 0.38
	metal.roughness = 0.62
	iron.finish(hearth, "KettleAndHanger", metal)

func _kindling(hearth: Node3D) -> void:
	# Split twigs rest on a small rack against the trunk, clear of the fire.
	var wood := FORM.new()
	var origin := Vector3(-0.94, 0.04, 0.20)
	for z: float in [-0.10, 0.10]:
		wood.path(origin + Vector3(-0.22, 0, z), origin + Vector3(0, 0.012, z),
			origin + Vector3(0.22, 0, z), 0.018, 0.018, Color("69452f"), 5, 7)
	for i in 7:
		var row := 0 if i < 4 else 1
		var col := i if row == 0 else i - 4
		var p := origin + Vector3(-0.148 + 0.096 * col + 0.048 * row,
			0.049 + 0.077 * row, 0.005 * sin(i * 2.1))
		_split_log(wood, p, i)
	var matte := StandardMaterial3D.new()
	matte.vertex_color_use_as_albedo = true
	matte.cull_mode = BaseMaterial3D.CULL_DISABLED
	matte.roughness = 0.94
	wood.finish(hearth, "DryKindling", matte)

func _split_log(wood, at: Vector3, index: int) -> void:
	# Each twig has a round bark edge and two pale split faces. The ends are
	# wedges, with a few curved growth lines in the exposed wood.
	var shape := [Vector2(-0.034, -0.017), Vector2(0.004, 0.030),
		Vector2(0.035, -0.009), Vector2(0.018, -0.031), Vector2(-0.022, -0.033)]
	var turn := Basis(Vector3.BACK, 0.22 * sin(index * 2.3))
	var front := PackedVector3Array()
	var back := PackedVector3Array()
	for p: Vector2 in shape:
		front.append(at + turn * Vector3(p.x, p.y, 0.115))
		back.append(at + turn * Vector3(p.x * 0.96, p.y * 1.03, -0.16)
			+ Vector3(0.010 * sin(index), 0.006 * cos(index), 0.0))
	for i in shape.size():
		var j := (i + 1) % shape.size()
		var normal := (back[j] - front[i]).cross(back[i] - front[i]).normalized()
		var shade := Color("ab7948") if i < 2 else Color("68412a")
		shade = shade.darkened(0.04 * float(index % 3))
		var start: int = wood.vertices.size()
		for p: Vector3 in [front[i], back[i], back[j], front[j]]:
			wood.put(p, normal, shade.srgb_to_linear())
		for v: int in [start, start + 1, start + 2, start, start + 2, start + 3]:
			wood.triangles.append(v)
		if i < 2:
			for strand in 2:
				var u := 0.28 + 0.42 * strand
				var a := front[i].lerp(front[j], u) + normal * 0.0007
				var b := back[i].lerp(back[j], u + 0.025 * sin(index)) + normal * 0.0007
				wood.path(a, a.lerp(b, 0.5) + normal * 0.0005, b, 0.0011, 0.0005,
					Color("805331") if strand else Color("c09055"), 5, 5)
	var centre := at + turn * Vector3(0.0, -0.008, 0.115)
	for i in shape.size():
		var j := (i + 1) % shape.size()
		var start: int = wood.vertices.size()
		for p: Vector3 in [centre, front[i], front[j]]:
			wood.put(p, Vector3.BACK, Color("c89960").srgb_to_linear())
		for v: int in [start, start + 1, start + 2]:
			wood.triangles.append(v)
	for ring in 2:
		var line := PackedVector3Array()
		var radius := 0.012 + ring * 0.008
		for i in 9:
			var a := lerpf(0.23, 2.83, float(i) / 8.0)
			line.append(centre + turn * Vector3(radius * cos(a), radius * sin(a) * 0.63, 0.001))
		wood.twig(line, PackedFloat32Array([0.0009, 0.0009, 0.0009, 0.0009, 0.0009,
			0.0009, 0.0009, 0.0009, 0.0009]), Color("94663d"), 5)
