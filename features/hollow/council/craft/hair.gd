extends RefCounted
## Curved locks overlap a shaped cap. Their small grooves follow the curl,
## from the crown to the hairline, and move with the head attachment.
const FORM := preload("res://features/hollow/art/forms.gd")
const RADII := Vector3(0.121, 0.108, 0.123)

func attach(head: Node3D, height: float, role: StringName) -> void:
	var palette := {
		&"elder": [Color("514d50"), Color("847975"), Color("8c8179")],
		&"wonder": [Color("692c46"), Color("96465f"), Color("af6073")],
		&"builder": [Color("43283a"), Color("694053"), Color("895466")],
		&"host": [Color("4c332a"), Color("754d38"), Color("986d50")],
	}
	var ink: Array = palette[role]
	var centre := Vector3(0, height + 0.045, -0.017)
	var form := FORM.new()
	# The front leaves the brow open. Sides and nape fall lower.
	for row in 17:
		for j in 49:
			var angle := TAU * float(j) / 48.0
			var theta := _edge(angle) * float(row) / 16.0
			var p := _point(centre, theta, angle)
			var n := ((p - centre) / (RADII * RADII)).normalized()
			form.put(p, n, Color(ink[0]).lerp(ink[1], 0.39 + 0.10*cos(angle*9.0)).srgb_to_linear())
			if row > 0 and j > 0:
				var k := row * 49 + j
				for v: int in [k-50,k-49,k-1,k-1,k-49,k]:
					form.triangles.append(v)
	# Two staggered rows avoid a single flat line across the fringe.
	for row in 2:
		var count := 11 if row == 0 else 13
		for i in count:
			var angle := TAU * (float(i) + 0.46 * row) / count
			if role == &"elder":
				angle += 0.095 * sin(float(i)*2.31 + row*0.7)
			var from := 0.07 if row == 0 else 0.83
			var until := _edge(angle) + (0.06 if row == 1 else -0.08) + 0.06*sin(i*2.3)
			_sweep(form, centre, angle, from, until, 0.030 if row == 0 else 0.026,
				ink, i + row * 3)
	if role == &"elder":
		# A few shorter, loose locks soften the tightly tied hair at her ears.
		for angle: float in [-1.56, -1.19, 1.27, 1.62]:
			_sweep(form, centre, angle, 0.67, _edge(angle) + 0.20, 0.016,
				ink, int(angle * 7.0))
		_bun(form, Vector3(0,height+0.131,-0.054), ink)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.84
	mat.metallic_specular = 0.14
	form.finish(head, "WovenHair", mat, false)

func _bun(form, centre: Vector3, ink: Array) -> void:
	# Fine curved strands wrap the tied bun behind the crown.
	var radii := Vector3(0.083, 0.071, 0.070)
	for strand in 14:
		var line := PackedVector3Array()
		var thickness := PackedFloat32Array()
		for i in 19:
			var t := float(i) / 18.0
			var theta := 0.13 + 2.84*t
			var angle := TAU * strand/14.0 + 1.1*t
			var unit := Vector3(sin(theta)*sin(angle), cos(theta), sin(theta)*cos(angle))
			line.append(centre + radii*unit*1.012)
			thickness.append(0.00045 + 0.00065*sin(PI*t))
		form.twig(line, thickness, Color(ink[1]).lerp(ink[2], 0.24), 5)

func _edge(angle: float) -> float:
	var forehead := smoothstep(-0.55, 0.83, cos(angle))
	return lerpf(2.29, 1.45, forehead) + 0.045*sin(angle*7.0 + 0.6)

func _point(centre: Vector3, theta: float, angle: float) -> Vector3:
	return centre + RADII * Vector3(sin(theta)*sin(angle), cos(theta), sin(theta)*cos(angle))

func _sweep(form, centre: Vector3, angle: float, from: float, until: float,
		width: float, ink: Array, variation: int) -> void:
	var tracks := [PackedVector3Array(), PackedVector3Array()]
	var radii := PackedFloat32Array()
	for i in 17:
		var t := float(i) / 16.0
		var theta := lerpf(from, until, t)
		var turn := angle - 0.68 * pow(1.0-t, 2.0) + 0.22*sin(PI*t) + 0.16*smoothstep(0.75, 1.0, t)
		var p := _point(centre, theta, turn)
		var normal := ((p-centre) / (RADII*RADII)).normalized()
		var ahead := _point(centre, theta + 0.001, turn + 0.001)
		var tangent := (ahead-p).normalized()
		var across := tangent.cross(normal).normalized()
		var fullness := maxf(0.025, pow(maxf(0.0, sin(PI*t)), 0.52))
		var w := width * fullness
		var h := 0.015 * fullness
		var start: int = form.vertices.size()
		for j in 9:
			var a := TAU * j / 8.0
			var n := (across * (cos(a)/w) + normal * (sin(a)/h)).normalized()
			var color: Color = Color(ink[0]).lerp(ink[1], 0.44 + 0.11*sin(variation*1.73) + 0.20*maxf(0.0,sin(a)))
			form.put(p + across*w*cos(a) + normal*h*sin(a), n, color.srgb_to_linear())
		if i > 0:
			form.connect_strip(start - 9, 8, true)
		for j in 2:
			var q := -0.38 if j == 0 else 0.38
			var track: PackedVector3Array = tracks[j]
			track.append(p + across*w*q + normal*(h*sqrt(1.0-q*q)+0.0005))
			tracks[j] = track
		radii.append(0.00018 + 0.00067 * fullness)
	for track: PackedVector3Array in tracks:
		form.twig(track, radii, Color(ink[2]), 5)
