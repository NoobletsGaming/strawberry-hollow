extends RefCounted
## Leaf stitching lies against the curve of each resident's woven bodice.
const FORM := preload("res://features/hollow/art/forms.gd")

func attach(chest: Node3D, role: StringName) -> void:
	var tones := {
		&"elder": [Color("527d70"), Color("759b80"), Color("b9ae78")],
		&"wonder": [Color("688440"), Color("8ba348"), Color("bfba61")],
		&"builder": [Color("a45d35"), Color("c77b40"), Color("daa85e")],
		&"host": [Color("44766d"), Color("639584"), Color("b5a86c")],
	}
	var dye: Array = tones[role]
	var form := FORM.new()
	# Alternating rows overlap like the small leaves on the dress in the
	# Pip study. Each has a folded middle and a thin vein of sewn thread.
	for row in 3:
		var count := 4 if row % 2 == 0 else 3
		for col in count:
			var x := (float(col) - (count-1)*0.5) * 0.041
			var y := 0.545 - row * 0.039
			var drift := (0.009 if x >= 0.0 else -0.009) * (1.0 if row % 2 else -1.0)
			_leaf(form, Vector2(x, y), Vector2(x+drift, y-0.049), 0.021,
				Color(dye[(row+col)%2]), Color(dye[2]))
	# A narrow row of warm stitches follows the edge of the waistband.
	for i in 13:
		var x := -0.078 + i * 0.013
		var a := _surface(x, 0.418) + Vector3.BACK * 0.0015
		var b := _surface(x+0.005, 0.421) + Vector3.BACK * 0.0015
		form.path(a, a.lerp(b, 0.5) + Vector3.BACK * 0.001, b, 0.0013, 0.0010, Color(dye[2]), 3, 5)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.89
	mat.metallic_specular = 0.12
	form.finish(chest, "LeafStitching", mat, false)

func _surface(x: float, y: float) -> Vector3:
	var z := 0.080 * sqrt(maxf(0.12, 1.0 - pow(x / 0.116, 2.0))) + 0.009
	return Vector3(x, y, z)

func _leaf(form, root: Vector2, tip: Vector2, width: float, tint: Color, thread: Color) -> void:
	var along := (tip-root).normalized()
	var across := Vector2(-along.y, along.x)
	var start: int = form.vertices.size()
	var mid := PackedVector3Array()
	var radii := PackedFloat32Array()
	for i in 11:
		var t := float(i) / 10.0
		var swell := maxf(0.0, sin(PI*t))
		for j in 5:
			var q := float(j) * 0.5 - 1.0
			var xy := root.lerp(tip, t) + across * width * pow(swell, 0.70) * q
			var p := _surface(xy.x, xy.y) + Vector3.BACK * (0.0038 * swell * (1.0-q*q))
			var normal := Vector3(xy.x*4.0 + q*0.18, 0.0, 1.0).normalized()
			var color := tint.lerp(thread, 0.12 * (1.0-absf(q)))
			form.put(p, normal, color.srgb_to_linear())
			if i and j:
				var k := start + i * 5 + j
				for v: int in [k-6,k-5,k-1,k-1,k-5,k]:
					form.triangles.append(v)
		var xy := root.lerp(tip, t)
		mid.append(_surface(xy.x, xy.y) + Vector3.BACK * (0.0038*swell+0.0007))
		radii.append(0.0009 * (0.25 + 0.75*swell))
	form.twig(mid, radii, thread, 5)
