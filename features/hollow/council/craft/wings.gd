extends RefCounted
## The Bough's four leaves have a folded surface and raised branching veins.
## They are built in the resident rig's rest space and follow its wing bones.
const FORM := preload("res://features/hollow/art/forms.gd")

func attach(parent: Node3D, side: float, role: StringName) -> void:
	var form := FORM.new()
	var root := Vector3(side * 0.0368, 0.4968, -0.0552)
	var colours := {
		&"elder": [Color("73954c"), Color("b0bd69")],
		&"builder": [Color("719338"), Color("b1be51")],
		&"wonder": [Color("788e42"), Color("bbc85e")],
		&"host": [Color("629057"), Color("a4bd66")],
	}
	var tones: Array = colours[role]
	for leaf in 2:
		var direction := Vector3(side * (0.87 if leaf == 0 else 0.79),
			0.28 if leaf == 0 else -0.34, -0.30 if leaf == 0 else -0.35).normalized()
		var across := Vector3(-direction.y, direction.x, 0).normalized()
		var normal := direction.cross(across).normalized()
		var length := 0.43 if leaf == 0 else 0.31
		var width := 0.093 if leaf == 0 else 0.068
		for face in 2:
			var start: int = form.vertices.size()
			for i in 21:
				var t := float(i) / 20.0
				for j in 9:
					var q := float(j) / 4.0 - 1.0
					var at := _point(root, direction, across, normal, length, width, t, q)
					at += normal * (0.0018 if face == 0 else -0.0018)
					var n := (normal + across * q * 0.30).normalized() * (1.0 if face == 0 else -1.0)
					var tint: Color = tones[0].lerp(tones[1], 0.28 + 0.43 * t - 0.18 * absf(q))
					if face == 1:
						tint = tint.darkened(0.10)
					form.put(at, n, tint.srgb_to_linear(), Vector2(q * 0.5 + 0.5, t))
					if i > 0 and j > 0:
						var k := start + i * 9 + j
						var order: Array = [k-10, k-9, k-1, k-1, k-9, k] if face == 0 else [k-10, k-1, k-9, k-1, k, k-9]
						for v: int in order:
							form.triangles.append(v)
		# Each midrib and its branching veins rises gently from the leaf face.
		var mid := PackedVector3Array()
		var radii := PackedFloat32Array()
		for i in 13:
			var t := 0.96 * float(i) / 12.0
			mid.append(_point(root, direction, across, normal, length, width, t, 0.0) + normal * 0.003)
			radii.append(0.0028 * (1.0 - 0.82 * t))
		form.twig(mid, radii, Color("d1cd79"), 6)
		for pair in 5:
			var t := 0.17 + pair * 0.135
			for s: float in [-1.0, 1.0]:
				var a := _point(root, direction, across, normal, length, width, t, 0.0) + normal * 0.003
				var b := _point(root, direction, across, normal, length, width, t+0.073, s*0.45) + normal * 0.003
				var c := _point(root, direction, across, normal, length, width, t+0.14, s*0.83) + normal * 0.003
				form.path(a, b, c, 0.0014, 0.00045, Color("b9c466"), 4, 5)
	var paint := StandardMaterial3D.new()
	paint.vertex_color_use_as_albedo = true
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.roughness = 0.76
	paint.metallic_specular = 0.12
	form.finish(parent, "VeinedLeaves", paint, false)

func _point(root: Vector3, direction: Vector3, across: Vector3, normal: Vector3,
		length: float, width: float, t: float, q: float) -> Vector3:
	var bend := sin(PI * clampf(t, 0.0, 1.0))
	var span := width * pow(maxf(0.00001, sin(PI * pow(clampf(t, 0.0, 1.0), 0.86))), 0.51)
	return root + direction * length * t + across * span * q + normal * bend * (0.020 * (1.0-q*q) - 0.013 * t)
