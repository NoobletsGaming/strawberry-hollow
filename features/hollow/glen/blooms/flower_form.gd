extends RefCounted
## One rooted mesh, six poses. The index buffer, UVs and joints stay the same
## throughout the shoot, leaf, stem, bud, opening and bloom poses.

const HEIGHT := [0.15, 0.32, 0.63, 0.79, 0.87, 0.91]
const REACH := [0.040, 0.075, 0.120, 0.151, 0.174, 0.182]
const LEAF := [0.055, 0.139, 0.211, 0.246, 0.265, 0.277]
const OPEN := [0.0, 0.0, 0.0, 0.0, 0.59, 1.0]
const STEM_STEPS := 10
const SPECIES := ["bell", "star", "cup", "lantern", "plume", "moon"]
const COUNTS := [5, 12, 6, 5, 7, 6]
const HEIGHT_SCALE := [1.09, 0.98, 0.94, 1.06, 1.12, 1.02]

var species := 0
var form := 0
var _pose := 0
var _points := PackedVector3Array()
var _indices := PackedInt32Array()
var _uv := PackedVector2Array()
var _info := PackedVector2Array()
var _tip := Vector3.ZERO
var _face := Vector3.UP
var _right := Vector3.RIGHT
var _low := Vector3.BACK
var _leaf_top := 0
var _leaf_under := 0
var _main_petals_end := 0
var _pollen_vertex := 0
var _front_vertex := 0
var _front_z := -INF

static func flower_face(kind: int) -> Vector3:
	# The opening of the corolla, in the mesh's unbent coordinate system.
	var faces := [Vector3(0.0, -0.36, 0.93), Vector3(0.0, 0.73, 0.68),
		Vector3(0.0, 0.88, 0.47), Vector3(0.0, 0.77, 0.64),
		Vector3(0.0, 0.85, 0.53), Vector3(0.0, -0.62, 0.78)]
	return (faces[clampi(kind, 0, faces.size() - 1)] as Vector3).normalized()


func build(kind: int, shape: int) -> ArrayMesh:
	species = clampi(kind, 0, SPECIES.size() - 1)
	form = clampi(shape, 0, 2)
	_front_vertex = 0
	_front_z = -INF
	var mesh := ArrayMesh.new()
	mesh.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	for label in ["Leaves", "Stem", "Bud", "Colour", "Bloom"]:
		mesh.add_blend_shape(label)
	var base: Array = []
	var morphs: Array[Array] = []
	for key in 6:
		_pose = key
		_points = PackedVector3Array()
		_tip = spine(species, key, 1.0)
		# The bell nods, the lantern looks across the path, the others
		# open toward the canopy. The front stays visible from Chibi's height.
		_face = flower_face(species)
		_right = Vector3.RIGHT.slide(_face).normalized()
		_low = _right.cross(_face).normalized()
		_stem()
		for i in 4:
			_leaf(i)
		for i in 5:
			_sepal(i)
		var count: int = COUNTS[species]
		var tiers := 1
		for tier in tiers:
			for i in count:
				_petal(i, count, tier, tiers)
		if key == 0:
			_main_petals_end = _points.size()
		if species == 0:
			_bell_branch()
		if form == 2:
			for i in 5:
				_petal(i, 5, 0, 1, true)
		_heart()
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = _points
		arrays[Mesh.ARRAY_NORMAL] = _normals()
		if key == 0:
			arrays[Mesh.ARRAY_INDEX] = _indices
			arrays[Mesh.ARRAY_TEX_UV] = _uv
			arrays[Mesh.ARRAY_TEX_UV2] = _info
			base = arrays
		else:
			assert(_points.size() == _uv.size())
			morphs.append(arrays)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, base, morphs)
	# Keep three actual surface vertices in the same six poses as the mesh.
	# The view can then place a fingertip on the animated surface.
	var ids := [_front_vertex, _leaf_top, _leaf_under]
	var sites := []
	var weights := PackedFloat32Array()
	var tips := PackedFloat32Array()
	var sides := PackedFloat32Array()
	for pose in 6:
		var vertices: PackedVector3Array = base[Mesh.ARRAY_VERTEX] if pose == 0 else morphs[pose - 1][Mesh.ARRAY_VERTEX]
		sites.append(PackedVector3Array([vertices[ids[0]], vertices[ids[1]], vertices[ids[2]]]))
	for id in ids:
		weights.append(_info[id].y)
		tips.append(_uv[id].y)
		sides.append(_uv[id].x)
	mesh.set_meta(&"glen_tickle_sites", {"poses": sites, "flex": weights, "tips": tips,
		"sides": sides, "indices": PackedInt32Array(ids)})
	# A vertex on an actual anther, rather than a point in the empty cup.
	var pollen := PackedVector3Array()
	for pose in 6:
		var vertices: PackedVector3Array = base[Mesh.ARRAY_VERTEX] if pose == 0 else morphs[pose - 1][Mesh.ARRAY_VERTEX]
		pollen.append(vertices[_pollen_vertex])
	mesh.set_meta(&"glen_pollen", {"poses": pollen, "vertex": _pollen_vertex, "face": flower_face(species)})
	mesh.custom_aabb = AABB(Vector3(-1.0, -0.08, -1.0), Vector3(2.0, 1.65, 2.0))
	return mesh


static func spine(kind: int, pose: int, t: float) -> Vector3:
	var h: float = HEIGHT[pose] * HEIGHT_SCALE[kind]
	var curve := float(REACH[pose])
	var sign_x := -1.0 if kind == 0 or kind == 3 or kind == 5 else 1.0
	var bow := 0.42 if kind == 0 else 0.34 if kind == 3 else 0.48 if kind == 5 else 0.0
	return Vector3(
		sign_x * curve * (0.15 * t + 0.85 * t * t) + 0.045 * h * sin(TAU * t) * sin(PI * t),
		-0.015 + h * (t + bow * sin(PI * t) * t * t) - 0.025 * curve * pow(t, 4.0),
		-0.085 * h * sin(PI * t) + 0.025 * h * t
	)


func _point(p: Vector3, u: float, t: float, part: float, flex: float) -> void:
	_points.append(p)
	if _pose == 0:
		_uv.append(Vector2(u, t))
		_info.append(Vector2(part, flex))


func _row(row: int, sides: int, closed := true) -> void:
	if _pose != 0 or row == 0:
		return
	var start := _points.size() - sides * 2
	for j in range(sides if closed else sides - 1):
		var a := start + j
		var b := start + (j + 1) % sides
		_indices.append_array(PackedInt32Array([a, b, a + sides, a + sides, b, b + sides]))


func _front_candidate(t: float) -> bool:
	return _pose == 5 and _points.size() < _main_petals_end and t >= 0.67 and t <= 0.90


func _remember_front(reference: Vector3) -> void:
	# Choose the same vertex as the previous surface, then use its new position.
	# This keeps the fingertip from jumping to the next petal when a lip rolls.
	if reference.z > _front_z:
		_front_z = reference.z
		_front_vertex = _points.size()


func _normals() -> PackedVector3Array:
	var normals := PackedVector3Array()
	normals.resize(_points.size())
	for tri in range(0, _indices.size(), 3):
		var a := _indices[tri]
		var b := _indices[tri + 1]
		var c := _indices[tri + 2]
		var n := (_points[c] - _points[a]).cross(_points[b] - _points[a])
		normals[a] += n
		normals[b] += n
		normals[c] += n
	for i in normals.size():
		normals[i] = normals[i].normalized() if normals[i].length_squared() > 0.000000001 else _face
	return normals


func _stem() -> void:
	var across := Vector3.RIGHT
	for i in STEM_STEPS + 1:
		var t := float(i) / STEM_STEPS
		var p := spine(species, _pose, t)
		var axis := (spine(species, _pose, t + 0.001) - spine(species, _pose, t - 0.001)).normalized()
		var front := across.cross(axis).normalized()
		across = axis.cross(front)
		var radius := lerpf(0.019, 0.008, t) * (1.0 + 0.23 * exp(-t * 26.0))
		for j in 10:
			var a := TAU * j / 10.0
			var flute := 1.0 + 0.055 * cos(5.0 * a + 1.3 * t)
			_point(p + radius * flute * (across * cos(a) + front * sin(a)), j / 10.0, t, 0.0, smoothstep(0.0, 1.0, t))
		_row(i, 10)


func _leaf(index: int) -> void:
	var joint := [0.07, 0.31, 0.46, 0.64][index] as float
	var base := spine(species, _pose, joint)
	var a := index * 2.39996 + species * 0.48 + 0.22 + 0.12 * sin(index * 2.3 + species)
	var dir := Vector3(cos(a), 0.0, sin(a))
	var side := Vector3.UP.cross(dir).normalized()
	var length: float = LEAF[_pose] * [1.12, 1.04, 0.93, 0.80][index]
	var breadth := [0.39, 0.33, 0.48, 0.43, 0.46, 0.40][species] as float
	for i in 13:
		var t := i / 12.0
		var blade := clampf((t - 0.16) / 0.84, 0.0, 1.0)
		var arc := maxf(0.0, sin(PI * pow(blade, 1.22)))
		var lift := lerpf(0.90, 0.43, float(_pose) / 5.0) * t - 0.23 * t * t
		var tooth := 1.0 - 0.065 * pow(0.5 + 0.5 * sin(blade * TAU * 5.0 + index), 4.0)
		var width := length * (0.014 + breadth * pow(arc, 0.56) * tooth)
		for j in 10:
			var ang := TAU * j / 10.0
			var s := sin(ang)
			var notch := 0.035 * pow(t, 7.0) * (1.0 - smoothstep(0.0, 0.62, absf(s)))
			var p := base + dir * length * (t - notch) + side * width * s
			p += side * length * (0.055 + 0.035 * sin(a)) * t * t
			p += Vector3.UP * length * (lift + 0.19 * arc * (1.0 - s * s)
				+ 0.058 * arc * cos(ang) + 0.10 * s * arc * sin(a + t))
			if _pose == 0 and index == 1 and i == 8:
				if j == 0:
					_leaf_top = _points.size()
				elif j == 5:
					_leaf_under = _points.size()
			# Separate each blade's UV interval for localized touch motion.
			_point(p, s + 4.0 * index, t, 1.15 if cos(ang) < -0.01 else 1.0,
				smoothstep(0.0, 1.0, joint) + 0.09 * t)
		_row(i, 10)


func _sepal(index: int) -> void:
	var a := TAU * (index + 0.5) / 5.0
	var dir := _low * cos(a) + _right * sin(a)
	var side := _face.cross(dir).normalized()
	var length := [0.024, 0.027, 0.032, 0.087, 0.092, 0.093][_pose] as float
	for i in 6:
		var t := i / 5.0
		var arch := maxf(0.0, sin(PI * t))
		for j in 5:
			var s := (j - 2.0) / 2.0
			var p := _tip + dir * length * (0.09 + t)
			p += side * length * s * (0.012 + 0.30 * arch)
			p += _face * length * (0.17 * arch - 0.16 * t - 0.06 * s * s * arch)
			_point(p, s, t, 2.0, 1.0)
		_row(i, 5, false)


func _petal(index: int, count: int, tier: int, tiers: int, inner := false) -> void:
	if species == 0 and not inner:
		_bell_lobe(index, count, 1.0)
		return
	if species == 5 and not inner:
		_bell_lobe(index, count, 1.22)
		return
	var a := TAU * (float(index) + 0.055 * sin(2.71 * index + species)) / count
	a += (0.35 if inner or tier % 2 == 1 else 0.0)
	var dir := _low * cos(a) + _right * sin(a)
	var side := _face.cross(dir).normalized()
	var opening: float = OPEN[_pose]
	var length := [0.018, 0.026, 0.042, 0.156, 0.235, 0.294][_pose] as float
	length *= (0.94 + 0.06 * sin(index * 2.8 + 0.7))
	if inner:
		length *= 0.63
	if tiers > 1:
		length *= 0.76 - 0.10 * tier
	var origin := _tip + _face * (0.068 * tier + (0.030 if inner else 0.0)) * opening
	var rows := 11 if species == 1 and not inner else 15
	var sides := 8 if species == 1 and not inner else 10
	for i in rows:
		# Concentrate rings where the thick lip turns back on itself.
		var t := 1.0 - pow(1.0 - float(i) / float(rows - 1), 1.65)
		var arch := maxf(0.0, sin(PI * t))
		var width_factor := [0.41, 0.19, 0.53, 0.45, 0.53, 0.39][species] as float
		var rounded := maxf(0.0, sin(PI * pow(t, 1.75)))
		var taper := pow(rounded, 0.62) if species == 1 else pow(rounded, 0.39)
		var profile := _petal_profile(t, opening)
		var slope := _petal_profile(minf(1.0, t + 0.001), opening) - _petal_profile(maxf(0.0, t - 0.001), opening)
		# Thickness follows the local surface normal, even on the upright cup
		# and lantern. Offsetting in the face direction alone flattens them.
		var surface_up := (_face * slope.x - dir * slope.y).normalized()
		var pulp := pow(arch, 0.56)
		var lip := exp(-pow((t - 0.86) / 0.13, 2.0)) * pulp
		# A fuller return just before the tip gives the spoon a soft edge.
		var turn := smoothstep(0.88, 0.96, t) * (1.0 - smoothstep(0.97, 1.0, t))
		var fleshy := 0.083 if species == 2 or species == 3 else 0.069
		var thickness := 0.0015 + (0.055 if species == 1 else fleshy) * pulp + 0.018 * lip + 0.013 * turn
		var rolled_tip := 1.0 + (0.07 * smoothstep(0.72, 0.95, t) if species == 2 or species == 3 else 0.0)
		for j in sides:
			var cross_a := TAU * j / float(sides)
			var s := sin(cross_a)
			var thick := cos(cross_a)
			var width := (0.0015 + taper * lerpf(0.18, width_factor, opening)) * rolled_tip * s
			# The margin rolls over gently into the underside of the spoon.
			var cup := (0.14 * s * s + 0.048 * pow(s, 4.0) - 0.055 * pow(absf(s), 12.0)) * pulp * (0.35 + 0.65 * opening)
			if form == 1:
				cup += 0.035 * sin(s * 7.0 + index) * pow(t, 4.0) * opening * pulp
			var p := origin + length * (dir * profile.x + side * width + _face * profile.y
				+ surface_up * (cup + thickness * thick))
			if species == 1:
				p += side * length * 0.045 * t * t * opening
			if _pose == 5 and _front_candidate(t):
				var old_width := (0.0015 + taper * lerpf(0.18, width_factor, opening)) * s
				var old_cup := (0.14 * s * s + 0.048 * pow(s, 4.0)) * pulp * (0.35 + 0.65 * opening)
				if form == 1:
					old_cup += 0.035 * sin(s * 7.0 + index) * pow(t, 4.0) * opening * pulp
				var old_thickness := 0.0015 + (0.055 if species == 1 else 0.069) * pulp + 0.018 * lip
				var reference := origin + length * (dir * profile.x + side * old_width + _face * profile.y
					+ surface_up * (old_cup + old_thickness * thick))
				if species == 1:
					reference += side * length * 0.045 * t * t * opening
				_remember_front(reference)
			var part := (4.0 if inner else 3.0) + (0.15 if thick < -0.01 else 0.0)
			_point(p, s, t, part, 1.0)
		_row(i, sides)

func _petal_profile(t: float, opening: float) -> Vector2:
	var closed_run := 0.06 + 0.40 * sin(PI * t)
	var reach := 0.07 + 0.94 * t
	var cup := 0.26 * t * t
	if species == 3:
		reach = 0.07 + 0.72 * t - 0.20 * pow(t, 4.0)
		cup = 0.96 * t - 0.18 * pow(t, 4.0)
	elif species == 1:
		cup = -0.06 * t * t
	elif species == 2:
		cup = 0.31 * t * t
	elif species == 4:
		# The bowl rises steeply, then turns outward at its mouth.
		reach = 0.06 + 0.78 * sin(PI * t * 0.49)
		cup = 1.11 * sin(PI * t * 0.5) - 0.30 * pow(t, 6.0)
	# A small return at the tip rounds the end instead of leaving a point.
	if species != 3 and species != 4:
		cup -= (0.035 if species == 1 else 0.075) * smoothstep(0.80, 1.0, t)
	return Vector2(lerpf(closed_run, reach, opening), lerpf(0.81 * t, cup, opening))


func _bell_lobe(index: int, count: int, scale: float) -> void:
	# The five lobes share a tube. Only the softly rolled mouth separates.
	var a := TAU * index / count
	var radial := _low * cos(a) + _right * sin(a)
	var side := _face.cross(radial).normalized()
	var opening: float = OPEN[_pose]
	var length: float = [0.018, 0.026, 0.042, 0.156, 0.235, 0.294][_pose] as float
	length *= scale
	for i in 15:
		var t := 1.0 - pow(1.0 - i / 14.0, 1.45)
		var arch := maxf(0.0, sin(PI * t))
		var profile := _bell_profile(t, opening)
		var slope := _bell_profile(minf(1.0, t + 0.001), opening) - _bell_profile(maxf(0.0, t - 0.001), opening)
		var thickening := (0.011 + 0.015 * pow(arch, 0.65)
			+ 0.048 * exp(-pow((t - 0.91) / 0.10, 2.0)))
		# Close the rolled mouth with a narrow, rounded edge.
		thickening *= sqrt(maxf(0.0004, 1.0 - smoothstep(0.958, 1.0, t)))
		var record := _front_candidate(t)
		var old_profile := Vector2.ZERO
		var old_slope := Vector2.ZERO
		var old_thickness := 0.0
		if record:
			old_profile = _bell_profile(t, opening, false)
			old_slope = (_bell_profile(minf(1.0, t + 0.001), opening, false)
				- _bell_profile(maxf(0.0, t - 0.001), opening, false))
			old_thickness = (0.011 + 0.015 * pow(arch, 0.65) + 0.036 * exp(-pow((t - 0.91) / 0.10, 2.0)))
			old_thickness *= sqrt(maxf(0.0004, 1.0 - smoothstep(0.958, 1.0, t)))
		for j in 10:
			var cross_a := TAU * j / 10.0
			var s := sin(cross_a)
			var thick := cos(cross_a)
			var half := PI / count * (1.022 - 0.020 * smoothstep(0.73, 1.0, t))
			var angle := s * half
			var ray := radial * cos(angle) + side * sin(angle)
			var surface_out := (ray * slope.y - _face * slope.x).normalized()
			var radius := profile.x + 0.028 * (1.0 - s * s) * arch * opening
			# Smooth the valleys between adjacent lobes. A cosine gives both
			# sides of the join the same tangent at the rolled mouth.
			var rise := profile.y - 0.082 * (0.5 - 0.5 * cos(PI * s)) * pow(t, 5.0) * opening
			if form == 1:
				rise += 0.022 * sin(3.0 * (a + angle) + 0.4) * pow(t, 5.0) * opening
			var p := _tip + length * (ray * radius + _face * rise + surface_out * thickening * thick)
			if record:
				var old_angle := s * PI / count * (1.022 - 0.065 * smoothstep(0.73, 1.0, t))
				var old_ray := radial * cos(old_angle) + side * sin(old_angle)
				var old_out := (old_ray * old_slope.y - _face * old_slope.x).normalized()
				var old_radius := old_profile.x + 0.028 * (1.0 - s * s) * arch * opening
				var old_rise := old_profile.y - 0.11 * s * s * pow(t, 5.0) * opening
				if form == 1:
					old_rise += 0.037 * sin(8.0 * s + index) * pow(t, 5.0) * opening
				_remember_front(_tip + length * (old_ray * old_radius + _face * old_rise + old_out * old_thickness * thick))
			_point(p, s, t, 3.0 + (0.15 if thick < -0.01 else 0.0), 1.0)
		_row(i, 10)

func _bell_profile(t: float, opening: float, rolled := true) -> Vector2:
	var arch := maxf(0.0, sin(PI * t))
	var bud := 0.06 + 0.24 * pow(arch, 0.72)
	var flare := 0.07 + 0.37 * pow(maxf(0.0, sin(PI * t * 0.74)), 0.67) + 0.24 * pow(t, 5.0)
	if species == 5:
		# Milk bells have a longer, narrower tube and a rolled mouth.
		flare = 0.055 + 0.22 * pow(maxf(0.0, sin(PI * t * 0.80)), 0.72) + 0.15 * pow(t, 5.0)
	flare += 0.062 * smoothstep(0.77, 0.95, t) - 0.027 * smoothstep(0.95, 1.0, t)
	if rolled:
		flare += 0.012 * smoothstep(0.90, 0.96, t) * (1.0 - smoothstep(0.97, 1.0, t))
	var rise := 0.81 * t - 0.045 * smoothstep(0.88, 1.0, t) * opening
	return Vector2(lerpf(bud, flare, opening), rise)


func _bell_branch() -> void:
	var saved_tip := _tip
	var saved_face := _face
	var saved_right := _right
	var saved_low := _low
	var size: float = [0.08, 0.30, 0.64, 0.90, 1.0, 1.0][_pose] as float
	var base := spine(species, _pose, 0.68)
	var end := base + Vector3(0.23, 0.047, -0.055) * size
	for i in 9:
		var t := i / 8.0
		var p := base.lerp(end, t) + Vector3.UP * sin(PI * t) * 0.057 * size
		var r := lerpf(0.008, 0.004, t) * maxf(0.35, size)
		for j in 8:
			var a := TAU * j / 8.0
			_point(p + Vector3(0.0, cos(a), sin(a)) * r, j / 8.0, t, 0.0, 0.65 + t * 0.35)
		_row(i, 8)
	_tip = end
	_face = Vector3(0.12, -0.60, 0.79).normalized()
	_right = Vector3.RIGHT.slide(_face).normalized()
	_low = _right.cross(_face).normalized()
	for i in 5:
		_bell_lobe(i, 5, 0.55 * size)
	_tip = saved_tip
	_face = saved_face
	_right = saved_right
	_low = saved_low


func _heart() -> void:
	var size: float = [0.013, 0.019, 0.029, 0.046, 0.065, 0.082][_pose] as float
	if species == 1:
		# A butterfly can rest on the broad, domed disc between the rays.
		_button(_tip + _face * size * 0.22, size * 1.12, size * 0.38)
		for i in 24:
			var radius := sqrt((i + 0.5) / 24.0)
			var a := i * 2.39996
			var radial := _right * cos(a) + _low * sin(a)
			var top := _tip + size * (radial * radius * 1.02
				+ _face * (0.24 + 0.34 * sqrt(1.0 - radius * radius)))
			_button(top, size * 0.125, size * 0.15, i == 0)
		return
	var throat := _tip
	if species == 0 or species == 5:
		var bell_length: float = [0.018, 0.026, 0.042, 0.156, 0.235, 0.294][_pose]
		throat += _face * bell_length * (0.73 if species == 5 else 0.60)
		if species == 5:
			size *= 0.73
	_button(throat + _face * size * 0.10, size * 0.70, size * 0.34)
	for i in 12:
		var a := TAU * i / 12.0
		var radial := _right * cos(a) + _low * sin(a)
		var top := throat + size * (radial * 0.69 + _face * (0.48 + 0.10 * sin(i * 2.1)))
		# Each stalk starts inside the receptacle, including those in bells.
		_filament(throat + size * (radial * 0.22 + _face * 0.08), top, size * 0.035)
		_button(top, size * 0.12, size * 0.19, i == 3)


func _filament(base: Vector3, top: Vector3, radius: float) -> void:
	for i in 5:
		var t := i / 4.0
		var p := base.lerp(top, t) + _face * radius * sin(PI * t)
		for j in 6:
			var a := TAU * j / 6.0
			_point(p + radius * (_right * cos(a) + _low * sin(a)), j / 6.0, t, 5.0, 1.0)
		_row(i, 6)


func _button(p: Vector3, radius: float, height: float, capture := false) -> void:
	if capture and _pose == 0:
		_pollen_vertex = _points.size() + 4 * 7
	for i in 5:
		var t := i / 4.0
		var r := maxf(0.012, sin(PI * t)) * radius
		for j in 7:
			var a := TAU * j / 7.0
			var v := p + r * (_right * cos(a) + _low * sin(a)) - _face * height * cos(PI * t)
			_point(v, j / 7.0, t, 5.0, 1.0)
		_row(i, 7)
