extends Node3D
## Small things to notice while walking alone. Coordinates inside the bank
## are centimetres. Nothing here owns input, a route, a save or a story clock.

signal drop_fell(world_position: Vector3)

const CM := 0.01
const GRASS_SITES := [Vector2(23.5, 8.5), Vector2(26.8, 11.8), Vector2(29.2, 7.2)]
const SHELTER := Vector3(86.0, 0.0, -39.0)
const LIP := Vector3(-0.32, 4.03, -0.02)
const IMPACT := Vector3(-0.32, 1.087, -0.02)
const FALL_TIME := 0.43
const RING_TIME := 1.12
const LEAF := preload("res://features/hollow/solitary/leaf.gdshader")
const DEW := preload("res://levels/act_i/layout/first_clover/dew.gdshader")

enum DropPhase { READY, GATHER, FALL, RING, REST }

class Tuft:
	var pivot: Node3D
	var site: Vector2
	var bend := Vector2.ZERO
	var velocity := Vector2.ZERO

var _tufts: Array[Tuft] = []
var _drop: Node3D
var _drop_rotation := Vector3.ZERO
var _bead_bend := 0.0
var _bead_velocity := 0.0
var _glint: MeshInstance3D
var _shelter: Node3D
var _hanging: MeshInstance3D
var _falling: MeshInstance3D
var _rings: Array[MeshInstance3D] = []
var _ring_materials: Array[StandardMaterial3D] = []
var _water: ShaderMaterial
var _leaf: ShaderMaterial
var _phase := DropPhase.READY
var _time := 0.0
var _near_time := 0.0
var _last := Vector2.ZERO
var _have_last := false
var _built := false
var _vertex_cursor := 0


func _init() -> void:
	name = "BankWonders"


## Call once after adding this node to the bank. The existing clover owns the
## drop's shape and scale. Only its tiny, damped tilt is animated here.
func setup(drop: Node3D) -> void:
	_drop = drop
	if is_instance_valid(_drop):
		_drop_rotation = _drop.rotation
	if _built:
		return
	_built = true
	_leaf = ShaderMaterial.new()
	_leaf.shader = LEAF
	_water = ShaderMaterial.new()
	_water.shader = DEW
	for i in GRASS_SITES.size():
		_make_tuft(GRASS_SITES[i], i)
	_make_shelter()
	_glint = _ball(self, "CloverReflection", _sphere(0.00020), _water)
	var gleam := StandardMaterial3D.new()
	gleam.albedo_color = Color("fff2c8")
	gleam.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glint.material_override = gleam
	_glint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	reset()


## Reset only the local physical effects. Revisiting never changes progress.
func reset() -> void:
	_phase = DropPhase.READY
	_time = 0.0
	_near_time = 0.0
	_have_last = false
	_bead_bend = 0.0
	_bead_velocity = 0.0
	for tuft in _tufts:
		tuft.bend = Vector2.ZERO
		tuft.velocity = Vector2.ZERO
		tuft.pivot.rotation = Vector3.ZERO
	if is_instance_valid(_drop):
		_drop.rotation = _drop_rotation
	if _glint:
		_glint.hide()
	if _hanging:
		_hanging.show()
		_hanging.scale = Vector3.ONE
	if _falling:
		_falling.hide()
	for ring in _rings:
		ring.hide()


## p is the same (east, north, height) centimetre coordinate used by the
## miniature walk. No distance check stops or redirects the walker.
func advance(delta: float, p: Vector3) -> void:
	if not _built or delta <= 0.0:
		return
	var at := Vector2(p.x, p.y)
	var motion := at - _last if _have_last else Vector2.ZERO
	_last = at
	_have_last = true
	# Cap the spring integration for callers stepping several seconds at once.
	var steps := maxi(1, ceili(delta / 0.025))
	var dt := delta / steps
	for i in steps:
		_flex_grass(dt, at)
		_flex_clover(dt, at, motion / delta)
		_advance_drop(dt, at)
	_update_glint()


func _flex_grass(dt: float, at: Vector2) -> void:
	for tuft in _tufts:
		var away := tuft.site - at
		var distance := away.length()
		var weight := 1.0 - smoothstep(0.55, 2.85, distance)
		var direction := away.normalized() if distance > 0.02 else Vector2.RIGHT
		var target := direction * weight * 0.52
		var acceleration := (target - tuft.bend) * 66.0 - tuft.velocity * 9.0
		tuft.velocity += acceleration * dt
		tuft.bend += tuft.velocity * dt
		tuft.pivot.rotation = Vector3(-tuft.bend.y, 0.0, -tuft.bend.x)


func _flex_clover(dt: float, at: Vector2, motion: Vector2) -> void:
	if not is_instance_valid(_drop):
		return
	var distance := at.distance_to(Vector2(48.0, 20.0))
	var near := 1.0 - smoothstep(1.2, 5.8, distance)
	var impulse := clampf(motion.x * 0.42 + motion.y * 0.22, -6.0, 6.0) * near
	_bead_velocity += (impulse - _bead_bend * 58.0 - _bead_velocity * 5.5) * dt
	_bead_bend += _bead_velocity * dt
	_drop.rotation = _drop_rotation + Vector3(_bead_bend * 0.18, 0.0, _bead_bend)


func _update_glint() -> void:
	if not _glint or not is_instance_valid(_drop) or not is_inside_tree():
		if _glint: _glint.hide()
		return
	var camera := get_viewport().get_camera_3d()
	if not camera or camera.global_position.distance_to(_drop.global_position) > 7.0:
		_glint.hide()
		return
	# The reflection travels over the curved surface as the eye moves. This is
	# a small surface glint, with no screen-facing sprite or particle burst.
	var inverse := _drop.global_basis.orthonormalized().inverse()
	var eye := (inverse * (camera.global_position - _drop.global_position)).normalized()
	var sun := (inverse * Vector3(-0.42, 0.78, 0.37)).normalized()
	var normal := (eye + sun).normalized()
	if normal.length_squared() < 0.1:
		_glint.hide()
		return
	var radial := sqrt(maxf(0.0, 1.0 - normal.y * normal.y))
	var angle := atan2(normal.z, normal.x)
	var v := asin(clampf(normal.y, -1.0, 1.0)) / PI + 0.5
	var r := 0.48 * radial * (1.0 - 0.17 * normal.y)
	var spot := Vector3(cos(angle) * r, 0.43 * normal.y + 0.13 * pow(v, 9.0), sin(angle) * r)
	_glint.position = to_local(_drop.to_global(spot))
	_glint.show()


func _advance_drop(dt: float, at: Vector2) -> void:
	var distance := at.distance_to(Vector2(SHELTER.x, -SHELTER.z))
	_near_time = _near_time + dt if distance < 12.0 else 0.0
	_time += dt
	match _phase:
		DropPhase.READY:
			if _near_time >= 0.38:
				_set_drop_phase(DropPhase.GATHER)
		DropPhase.GATHER:
			# The last weight gathers at the lip before gravity wins.
			_hanging.scale = Vector3(1.0, 1.0 + 0.36 * smoothstep(0.0, 0.72, _time), 1.0)
			if _time >= 0.72:
				_hanging.hide()
				_falling.position = LIP * CM
				_falling.scale = Vector3.ONE
				_falling.show()
				_set_drop_phase(DropPhase.FALL)
		DropPhase.FALL:
			var t := clampf(_time / FALL_TIME, 0.0, 1.0)
			_falling.position = LIP.lerp(IMPACT, t * t) * CM
			_falling.scale = Vector3(1.0 - 0.15 * t, 1.0 + 0.32 * t, 1.0 - 0.15 * t)
			if _time >= FALL_TIME:
				_falling.hide()
				_set_drop_phase(DropPhase.RING)
				drop_fell.emit(_shelter.to_global(IMPACT * CM))
		DropPhase.RING:
			for i in _rings.size():
				var t := clampf((_time - i * 0.21) / (RING_TIME - i * 0.21), 0.0, 1.0)
				var spread := lerpf(0.08, 1.0, 1.0 - pow(1.0 - t, 1.6))
				_rings[i].visible = t > 0.0 and t < 1.0
				_rings[i].scale = Vector3(spread, lerpf(spread, spread * spread, 0.7), spread)
				var tint := _ring_materials[i].albedo_color
				tint.a = (1.0 - t) * 0.62
				_ring_materials[i].albedo_color = tint
			if _time >= RING_TIME:
				for ring in _rings: ring.hide()
				_set_drop_phase(DropPhase.REST)
		DropPhase.REST:
			# Dew gathers again slowly. A visit never produces a stream of drips.
			var amount := smoothstep(0.0, 7.0, _time)
			_hanging.visible = amount > 0.03
			_hanging.scale = Vector3.ONE * maxf(amount, 0.001)
			if _time >= 7.0 and distance > 17.0:
				_hanging.show()
				_hanging.scale = Vector3.ONE
				_set_drop_phase(DropPhase.READY)


func _set_drop_phase(next: DropPhase) -> void:
	_phase = next
	_time = 0.0


func _make_tuft(site: Vector2, index: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7103 + index * 71
	var tuft := Tuft.new()
	tuft.site = site
	tuft.pivot = Node3D.new()
	tuft.pivot.name = "WetGrass%d" % index
	tuft.pivot.position = Vector3(site.x, 0.08, -site.y) * CM
	add_child(tuft.pivot)
	_tufts.append(tuft)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	for blade in 8:
		var angle := TAU * blade / 8.0 + rng.randf_range(-0.2, 0.2)
		var direction := Vector3(cos(angle), 0.0, sin(angle))
		var side := Vector3(-sin(angle), 0.0, cos(angle))
		var length := rng.randf_range(1.18, 2.55) * (1.0 - 0.09 * index)
		var width := rng.randf_range(0.085, 0.145)
		var root := direction * rng.randf_range(0.05, 0.20)
		var reach := rng.randf_range(0.47, 0.87)
		var color: Color = [Color("829d47"), Color("708f42"), Color("a4af50"), Color("527d41")][blade % 4]
		for row in 9:
			var t := row / 8.0
			var centre := root + direction * length * reach * t * t + Vector3.UP * length * (1.12 * t - 0.20 * t * t * t)
			var half := width * (0.008 + pow(maxf(0.0, sin(PI * (0.13 + 0.87 * t))), 0.72))
			for col in 5:
				var s := (col - 2) * 0.5
				var point := centre + side * half * s - Vector3.UP * half * 0.28 * s * s
				var tint := Color("354e2b").lerp(color, 0.16 + 0.84 * t)
				if col == 2: tint = tint.lightened(0.08)
				st.set_color(tint.srgb_to_linear())
				st.add_vertex(point * CM)
			if row:
				var start := blade * 45 + (row - 1) * 5
				for col in 4:
					var a := start + col
					for v in [a, a + 5, a + 1, a + 1, a + 5, a + 6]: st.add_index(v)
		if blade == 1 or blade == 6 or (index == 1 and blade == 4):
			var tip := root + direction * length * reach + Vector3.UP * length * 0.92
			var bead := _ball(tuft.pivot, "GrassDew%d" % blade, _sphere(1.0), _water)
			bead.position = tip * CM
			var radius := rng.randf_range(0.026, 0.066) * CM
			bead.scale = Vector3(radius, radius * rng.randf_range(1.08, 1.42), radius)
	st.generate_normals()
	var leaves := MeshInstance3D.new()
	leaves.name = "Blades"
	leaves.mesh = st.commit()
	leaves.material_override = _leaf
	tuft.pivot.add_child(leaves)


func _make_shelter() -> void:
	_shelter = Node3D.new()
	_shelter.name = "FoldedLeaf"
	_shelter.position = SHELTER * CM
	add_child(_shelter)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	_vertex_cursor = 0
	# Curved stem and two petioles support the cupped blades.
	_tube(st, _curve([Vector3(2.1, 0.05, -1.3), Vector3(2.0, 1.28, -1.12),
		Vector3(1.22, 2.8, -0.85), Vector3(0.80, 4.40, -0.77)]), 0.105, "718b3c")
	_tube(st, _curve([Vector3(1.95, 0.45, -1.18), Vector3(1.70, 0.68, -0.92),
		Vector3(1.3, 0.75, -0.6)]), 0.065, "748c42")
	_leaf_blade(st, Vector3(1.3, 0.75, -0.6), Vector3(-1.35, 1.12, 0.34), 0.72)
	_leaf_blade(st, Vector3(0.80, 4.40, -0.77), LIP, 0.76)
	_tube(st, _curve([Vector3(2.1, 0.05, -1.3), Vector3(2.42, 0.36, -1.47),
		Vector3(2.63, 0.57, -1.63)]), 0.045, "6c853a")
	_leaf_blade(st, Vector3(2.63, 0.57, -1.63), Vector3(3.43, 1.28, -2.51), 0.36)
	st.generate_normals()
	var leaves := MeshInstance3D.new()
	leaves.name = "CuppedBlades"
	leaves.mesh = st.commit()
	leaves.material_override = _leaf
	_shelter.add_child(leaves)
	_hanging = _ball(_shelter, "HangingDew", _sphere(0.00125), _water)
	_hanging.position = (LIP - Vector3.UP * 0.10) * CM
	_falling = _ball(_shelter, "FallingDew", _sphere(0.00125), _water)
	_falling.hide()
	var ring_mesh := _make_ring_mesh()
	for i in 2:
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(0.77, 0.88, 0.58, 0.0)
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.roughness = 0.16
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		var ring := MeshInstance3D.new()
		ring.name = "DewRipple%d" % i
		ring.mesh = ring_mesh
		ring.material_override = material
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring.position = (IMPACT + Vector3.UP * 0.012) * CM
		_shelter.add_child(ring)
		ring.hide()
		_rings.append(ring)
		_ring_materials.append(material)


## A rounded, folded blade with a fine centre rib and softly scalloped edges.
func _leaf_blade(st: SurfaceTool, start: Vector3, tip: Vector3, width: float) -> void:
	var forward := Vector3(tip.x - start.x, 0.0, tip.z - start.z).normalized()
	var side := Vector3(-forward.z, 0.0, forward.x)
	var base_index := _vertex_cursor
	var rib: Array = []
	var edges: Array = [[], []]
	const ROWS := 25
	const COLS := 9
	for row in ROWS:
		var t := row / float(ROWS - 1)
		var mid := start.lerp(tip, t) + Vector3.UP * 0.12 * sin(PI * t)
		rib.append(mid + Vector3.UP * 0.009)
		var span := width * pow(maxf(0.0, sin(PI * t)), 0.62) * (0.84 + 0.16 * t)
		for col in COLS:
			var s := (col - 4) / 4.0
			var scallop := 1.0 + (0.055 * sin(t * 11.0 * PI + 0.7 * s)
				+ 0.024 * sin(t * 19.0 * PI - s)) * pow(absf(s), 4.0)
			var p := mid + side * span * s * scallop + Vector3.UP * span * 0.44 * s * s
			var tint := Color("456e32").lerp(Color("9aad43"), 0.23 + 0.47 * t + 0.19 * absf(s))
			if col == 4: tint = tint.lightened(0.075)
			st.set_color(tint.srgb_to_linear())
			st.add_vertex(p * CM)
			_vertex_cursor += 1
			if col == 0: edges[0].append(p)
			if col == COLS - 1: edges[1].append(p)
		if row:
			for col in COLS - 1:
				var a := base_index + (row - 1) * COLS + col
				for v in [a, a + COLS, a + 1, a + 1, a + COLS, a + COLS + 1]: st.add_index(v)
	_tube(st, rib, 0.018, "809842")
	for edge: Array in edges:
		_tube(st, edge, 0.009, "78963e")
	# Short alternating lateral veins follow the cup rather than crossing it.
	for j in 6:
		var t := 0.17 + j * 0.116
		var m := start.lerp(tip, t) + Vector3.UP * (0.12 * sin(PI * t) + 0.018)
		for sign_side in [-1.0, 1.0]:
			var te := minf(0.96, t + 0.13)
			var span := width * pow(sin(PI * te), 0.62) * (0.84 + 0.16 * te)
			var end: Vector3 = start.lerp(tip, te) + side * span * 0.81 * sign_side
			end.y += 0.12 * sin(PI * te) + span * 0.44 * 0.66 + 0.012
			_tube(st, _curve([m, m.lerp(end, 0.55) + Vector3.UP * 0.025, end], 3), 0.007, "7d9440")


func _curve(points: Array, subdivisions := 6) -> Array:
	var result: Array = []
	for i in points.size() - 1:
		var b: Vector3 = points[i]
		var c: Vector3 = points[i + 1]
		var a: Vector3 = points[i - 1] if i else 2.0 * b - c
		var d: Vector3 = points[i + 2] if i + 2 < points.size() else 2.0 * c - b
		for j in subdivisions:
			var t := j / float(subdivisions)
			result.append(0.5 * ((2.0 * b) + (-a + c) * t
				+ (2.0 * a - 5.0 * b + 4.0 * c - d) * t * t
				+ (-a + 3.0 * b - 3.0 * c + d) * t * t * t))
	result.append(points.back())
	return result


func _tube(st: SurfaceTool, points: Array, radius: float, tint := "809648") -> void:
	var first := _vertex_cursor
	var previous := Vector3.RIGHT
	for i in points.size():
		var tangent: Vector3 = (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized()
		var u := previous.slide(tangent).normalized()
		if u.length_squared() < 0.1:
			u = tangent.cross(Vector3.RIGHT if absf(tangent.x) < 0.85 else Vector3.UP).normalized()
		var v := tangent.cross(u).normalized()
		previous = u
		var r := radius * lerpf(1.0, 0.38, float(i) / maxi(1, points.size() - 1))
		for j in 6:
			var a := j * TAU / 6.0
			var color := Color(tint).darkened(0.16 * (1.0 - float(i) / maxi(1, points.size() - 1))
				+ 0.05 * (0.5 + 0.5 * sin(a * 3.0 + i * 0.15)))
			st.set_color(color.srgb_to_linear())
			st.add_vertex((Vector3(points[i]) + (u * cos(a) + v * sin(a)) * r) * CM)
			_vertex_cursor += 1
		if i:
			for j in 6:
				var a := first + (i - 1) * 6 + j
				var b := first + (i - 1) * 6 + (j + 1) % 6
				for ix in [a, a + 6, b, b, a + 6, b + 6]: st.add_index(ix)


## Fit the ripple to the surface of the lower blade at its widest spread.
func _make_ring_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 65:
		var angle := TAU * (i % 64) / 64.0
		for radius in [0.36, 0.395]:
			var q := IMPACT + Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
			q.y = _lower_surface(q) + 0.016
			st.add_vertex((q - IMPACT) * CM)
		if i:
			var a := (i - 1) * 2
			for ix in [a, a + 2, a + 1, a + 1, a + 2, a + 3]: st.add_index(ix)
	st.generate_normals()
	return st.commit()


func _lower_surface(p: Vector3) -> float:
	var start := Vector3(1.3, 0.75, -0.6)
	var tip := Vector3(-1.35, 1.12, 0.34)
	var line := Vector2(tip.x - start.x, tip.z - start.z)
	var relative := Vector2(p.x - start.x, p.z - start.z)
	var t := clampf(relative.dot(line) / line.length_squared(), 0.001, 0.999)
	var side := Vector2(-line.y, line.x).normalized()
	var span := 0.72 * pow(sin(PI * t), 0.62) * (0.84 + 0.16 * t)
	var s := relative.dot(side) / maxf(0.001, span)
	return lerpf(start.y, tip.y, t) + 0.12 * sin(PI * t) + span * 0.44 * s * s


func _sphere(radius: float) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = 2.0 * radius
	mesh.radial_segments = 12
	mesh.rings = 7
	return mesh


func _ball(parent: Node3D, label: String, mesh: Mesh, material: Material) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.name = label
	item.mesh = mesh
	item.material_override = material
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(item)
	return item
