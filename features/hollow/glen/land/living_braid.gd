extends RefCounted
## Shared, route-local geometry for the growing and permanent living crossing.
## The stem shader uses the same centreline and cross-section as this builder.

const SCULPT := preload("res://features/hollow/glen/land/sculpt.gd")
const MAP := preload("res://features/hollow/glen/land/reach_map.gd")
const STEM_SHADER := preload("res://features/hollow/glen/land/braid_stem.gdshader")
const BINDING_SHADER := preload("res://features/hollow/glen/land/braid_binding.gdshader")
const STEM_DARK := Color("68783a")
const STEM_LIGHT := Color("a8ad53")
const LEAF_DARK := Color("66863b")
const LEAF_LIGHT := Color("a8b94d")
const SIDES := 15
const DEPTH := 0.136
const ARCH := 0.132


static func _shade(c: Color, amount: float) -> Color:
	return Color(c.r * amount, c.g * amount, c.b * amount, 1.0)


static func stem_centre(t: float, strand: int, ends: PackedVector3Array, half: float) -> Vector3:
	var a := t * TAU * 2.0 + float(strand) * TAU / 3.0
	var p := ends[0].lerp(ends[1], t)
	p.y += -0.045 * sin(PI * t) - DEPTH + sin(a) * 0.075
	p.z += cos(a) * half * 0.63
	return p


static func stem_radius(t: float, angle: float) -> float:
	var ridge := 0.95 + 0.045 * cos(3.0 * angle + 5.0 * t) + 0.020 * cos(5.0 * angle - 3.0 * t)
	return (0.058 + 0.019 * sin(PI * t)) * ridge


## The alpha channel carries the strand and growing bank for the shader.
static func append_stems(s: SCULPT, ends: PackedVector3Array, half: float) -> void:
	var low := STEM_DARK.srgb_to_linear()
	var high := STEM_LIGHT.srgb_to_linear()
	for strand in 3:
		for bank in 2:
			var last := -1
			for ring in 49:
				var t := float(bank) * 0.5 + float(ring) / 96.0
				var centre := stem_centre(t, strand, ends, half)
				var tangent := (stem_centre(minf(1.0, t + 0.001), strand, ends, half) -
					stem_centre(maxf(0.0, t - 0.001), strand, ends, half)).normalized()
				var side := tangent.cross(Vector3.UP).normalized()
				var up := tangent.cross(side).normalized()
				var start: int = s.herbs.count
				for j in SIDES + 1:
					var u := float(j) / SIDES
					var a := TAU * u
					var r := stem_radius(t, a)
					var p := centre + side * cos(a) * r + up * sin(a) * r * 0.82
					var light := clampf(0.43 + 0.23 * sin(a) + 0.12 * cos(3.0 * a + 5.0 * t) +
						0.06 * sin(19.0 * t + float(strand)), 0.0, 1.0)
					var tint := low.lerp(high, light)
					tint.a = float(strand * 2 + bank) / 5.0
					s.herbs.vertex(p, Vector2(u, t), tint)
				if last >= 0:
					for j in SIDES:
						s.herbs.quad(last + j, start + j, start + j + 1, last + j + 1)
				last = start


## At full growth this material is also used by the permanent crossing.
static func stem_material(ends: PackedVector3Array, half: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = STEM_SHADER
	material.set_shader_parameter("start_point", ends[0])
	material.set_shader_parameter("end_point", ends[1])
	material.set_shader_parameter("half_width", half)
	material.set_shader_parameter("growth", Vector2.ONE)
	return material


## The cord follows the rounded envelope of the three real stems at the
## crossing. Each turn alternates a rounded corner and a tangent stretch.
static func binding_center(t: float, ends: PackedVector3Array, half: float) -> Vector3:
	var x := lerpf(-0.16, 0.16, t)
	var span := ends[1].x - ends[0].x
	var st := clampf(0.5 + x / span, 0.0, 1.0)
	var centres: Array[Vector2] = []
	for strand in 3:
		var a := st * TAU * 2.0 + float(strand) * TAU / 3.0
		var c := Vector2((st - 0.5) * (ends[1].y - ends[0].y) +
			0.045 * (1.0 - sin(PI * st)) + sin(a) * 0.075, cos(a) * half * 0.63)
		centres.append(c)
	var segment := fposmod(t * 2.5, 1.0) * 6.0
	var corner := mini(2, floori(segment * 0.5))
	var u := segment - float(corner * 2)
	var next := (corner + 1) % 3
	var prev := (corner + 2) % 3
	var before := centres[corner] - centres[prev]
	var after := centres[next] - centres[corner]
	var n0 := Vector2(-before.y, before.x).normalized()
	var n1 := Vector2(-after.y, after.x).normalized()
	var normal := n1
	var centre := centres[corner]
	if u < 1.0:
		normal = n0.rotated(n0.angle_to(n1) * u)
	else:
		centre = centre.lerp(centres[next], u - 1.0)
	var radius := (0.058 + 0.019 * sin(PI * st)) * 0.97
	var radii := Vector2(radius * 0.82 + 0.010, radius * 1.18 + 0.010)
	var offset := radii * radii * normal / (radii * normal).length()
	return Vector3(x, centre.x + offset.x, centre.y + offset.y)


static func binding_material(ends: PackedVector3Array, half: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = BINDING_SHADER
	material.set_shader_parameter("half_width", half)
	material.set_shader_parameter("span", ends[1].x - ends[0].x)
	material.set_shader_parameter("rise", ends[1].y - ends[0].y)
	return material


static func append_binding(s: SCULPT, ends: PackedVector3Array, half: float) -> void:
	var tint := Color("c09a61").srgb_to_linear()
	var last := -1
	# A finer path keeps the cord against the curved stems through each turn.
	for ring in 121:
		var t := float(ring) / 120.0
		var centre := binding_center(t, ends, half)
		var tangent := (binding_center(minf(1.0, t + 0.0005), ends, half) -
			binding_center(maxf(0.0, t - 0.0005), ends, half)).normalized()
		var side := tangent.cross(Vector3.UP).normalized()
		var up := tangent.cross(side).normalized()
		var start: int = s.herbs.count
		for k in 6:
			var u := float(k) / 5.0
			var a := TAU * u
			s.herbs.vertex(centre + (side * cos(a) + up * sin(a)) * 0.012, Vector2(u, t), tint)
		if last >= 0:
			for k in 5:
				s.herbs.quad(last + k, start + k, start + k + 1, last + k + 1)
		last = start


static func leaf_direction(side: float, half: float) -> Vector3:
	return Vector3(0.44, 0.0, side * half * 0.62)


static func leaf_frame(ends: PackedVector3Array, half: float, side: float, j: int) -> Transform3D:
	var x := lerpf(ends[0].x, ends[1].x, (float(j) + 0.5) / 10.0)
	var y := MAP.bridge_y(Vector2(x, ends[0].z), 1) - 0.065
	var turn := side * 0.11 * sin(float(j) * 2.4 + 0.5)
	var size := 0.96 + 0.04 * cos(float(j) * 1.7 + side * 0.5)
	var old_root := Vector3(x - 0.19, y, ends[0].z + side * half * 0.36)
	var old_turn := Basis(Vector3.UP, turn)
	var direction := leaf_direction(side, half)
	var tip := old_root + old_turn * direction * size
	# Pick a point inside the closest actual strand. The former common root
	# sometimes lay in the gap between two strands.
	var length := ends[1].x - ends[0].x
	var along := clampf((old_root.x - ends[0].x) / length, 0.0, 1.0)
	var anchor := Vector3.ZERO
	var best := INF
	for strand in 3:
		var p := stem_centre(along, strand, ends, half)
		var distance := p.distance_squared_to(old_root)
		if distance < best:
			best = distance
			anchor = p
	# A lower strand needs a longer rise before the blade unfurls.
	# Scale that lift separately so the leaves do not cut through the
	# braid or tilt into Chibi's boots. Both meshes use the same frame.
	var height := MAP.bridge_y(Vector2(anchor.x, anchor.z), 1)
	tip.y = MAP.bridge_y(Vector2(tip.x, tip.z), 1) + 0.004
	var aim := tip - anchor
	var crosswise := Vector3.UP.cross(aim).normalized() * size
	crosswise.y = MAP.bridge_y(Vector2(x+crosswise.x, tip.z),1) - MAP.bridge_y(Vector2(x,tip.z),1)
	var rise := (height - anchor.y + 0.034) / ARCH
	var source := Basis(direction.normalized(), Vector3.UP, Vector3.UP.cross(direction).normalized())
	var target := Basis(aim / direction.length(), Vector3.UP * rise, crosswise)
	return Transform3D(target * source.transposed(), anchor)


static func leaf_tint(j: int, side: float) -> Color:
	var light := 0.40 + 0.13 * sin(float(j) * 1.7 + side)
	return LEAF_DARK.srgb_to_linear().lerp(LEAF_LIGHT.srgb_to_linear(), light)


static func _leaf_center(root: Vector3, direction: Vector3, side: Vector3, t: float, size: float) -> Vector3:
	return root + direction * t + Vector3.UP * size * (ARCH * (1.0 - t - pow(1.0 - t, 9.0))) + \
		side * size * 0.006 * sin(t * 5.0)


## A round petiole carries a rolled, cupped blade. UV follows the midrib, so
## the existing leaf shader can draw the fine branching veins on both faces.
## Supply WHITE in a prototype and tint the instance, or a tint for a batch.
static func append_leaf(s: SCULPT, root: Vector3, direction: Vector3, width: float, tint: Color,
		frame := Transform3D.IDENTITY) -> void:
	var side := Vector3.UP.cross(direction).normalized()
	var size := width / 0.18
	var last := -1
	for ring in 3:
		var t := float(ring) / 2.0 * 0.25
		var centre := _leaf_center(root, direction, side, t, size)
		var start: int = s.foliage.count
		var r := (0.014 - 0.006 * t / 0.25) * size
		for k in 6:
			var a := TAU * float(k) / 6.0
			var p := centre + side * cos(a) * r + Vector3.UP * sin(a) * r
			s.foliage.vertex(frame * p, Vector2(0.68, t), _shade(tint, 0.72 + 0.16 * t))
		if last >= 0:
			for k in 6:
				var n := (k + 1) % 6
				s.foliage.quad(last + k, start + k, start + n, last + n)
		last = start
	last = -1
	var stations := [0.19, 0.265, 0.35, 0.45, 0.55, 0.65, 0.745, 0.83, 0.907, 0.973, 1.0]
	var widths := [0.055, 0.315, 0.59, 0.79, 0.926, 1.0, 0.986, 0.908, 0.735, 0.414, 0.043]
	var across := [-1.0, -0.71, 0.0, 0.71, 1.0, 0.74, 0.0, -0.74]
	var rise := [-0.013, 0.052, 0.085, 0.052, -0.013, -0.052, -0.068, -0.052]
	var value := [0.94, 0.96, 1.0, 0.97, 0.95, 0.79, 0.77, 0.79]
	for ring in stations.size():
		var t: float = stations[ring]
		var w: float = width * widths[ring]
		var start: int = s.foliage.count
		for k in 8:
			var x: float = across[k]
			var u := t - 0.004 * absf(x) * smoothstep(0.85, 1.0, t)
			var centre := _leaf_center(root, direction, side, u, size)
			var scallop := 1.0 + 0.022 * sin(t * 17.0 + x * 2.0)
			var p := centre + side * x * w * scallop + Vector3.UP * float(rise[k]) * w
			s.foliage.vertex(frame * p, Vector2(x, t), _shade(tint, float(value[k])))
		if last >= 0:
			for k in 8:
				var n := (k + 1) % 8
				s.foliage.quad(last + k, last + n, start + n, start + k)
		# The rounded nose is almost end-on in the bell close-up. Carry
		# colour and veins over each end, leaving no open edges.
		if ring == 0 or ring == stations.size() - 1:
			for k in range(1, 7):
				if ring == 0:
					s.foliage.tri(start, start + k + 1, start + k)
				else:
					s.foliage.tri(start, start + k, start + k + 1)
		last = start
