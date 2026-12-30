extends Node3D
## The bee and postman's tea. The caller owns the clock, invitations and memory.
## All frames are in the Glen's local space. Mount this node at the route origin.

const SHAPES := preload("res://features/hollow/glen/visitors/shapes.gd")
const BEE_REST := Vector3(-0.37, 0.537, 0.084)
const SNAIL_REST := Vector3(0.17, 0.537, 0.435)
const CARRY := Vector3(-0.34, 0.362, 0.19)
const SNAIL_PERCH := Vector3(0.53, 0.505, -0.05)
const BEE_PERCH := Vector3(-0.73, 0.604, 0.045)
const CUP_HEIGHT := 0.157
const CUP_RADIUS := 0.095
const SNAIL_SIZE := 0.74
const BEE_GRIP_HINGE := Vector3(0.030, 0.050, 0.063)
const HANDLE_GRIP := Vector3(0.137, 0.087, 0.0)

var _forms := SHAPES.new()
var _table := Vector3.ZERO
var _built := false
var _active := false
var _phase := 0.0
var _clock := 0.0
var _eye := Vector3.INF
var _subject := Vector3.INF
var _start: Dictionary = {}
var _end: Dictionary = {}
var _cups: Dictionary = {}
var _steam: Array[Dictionary] = []
var _saucers: Array[Node3D] = []
var _cord: Array[Node3D] = []
var _clasp: MeshInstance3D
var _glass: StandardMaterial3D
var _rim: StandardMaterial3D
var _liquid: StandardMaterial3D
var _curl_mesh: MeshInstance3D
var _curl_tip: MeshInstance3D
var _curl_mat: StandardMaterial3D
var _grip_weight := 0.0
var _bee_grip := Vector3.ZERO
var _snail_grip := Vector3.ZERO
var _curl_base := Vector3.ZERO


func setup(table: Vector3) -> void:
	_table = table
	if _built:
		return
	_built = true
	_glass = StandardMaterial3D.new()
	var glass_tint := Color("a6d1b9")
	glass_tint.a = 0.72
	_glass.albedo_color = glass_tint
	_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	_glass.roughness = 0.25
	_glass.metallic = 0.06
	_rim = _forms.material(Color("e4c276"), 0.32)
	_liquid = StandardMaterial3D.new()
	_liquid.albedo_color = Color("db8f39")
	_liquid.roughness = 0.24
	_liquid.emission_enabled = true
	_liquid.emission = Color("d88332")
	_liquid.emission_energy_multiplier = 0.10
	_make_saucer(_table + BEE_REST, 1.0)
	_make_saucer(_table + SNAIL_REST, SNAIL_SIZE)
	_cups["bee"] = _make_cup("BeeCup", 1.0)
	_cups["snail"] = _make_cup("PostmanCup", SNAIL_SIZE)
	(_cups["bee"] as Node3D).position = _table + BEE_REST
	(_cups["snail"] as Node3D).visible = false
	_make_cord()
	_make_curl()
	_make_steam()


func begin(bee_start: Transform3D, snail_start: Transform3D, bee_end: Transform3D, snail_end: Transform3D) -> void:
	## Supply the existing visitors' current frames and their next work frames.
	## A fresh invitation always starts at phase zero.
	_start = {"bee": bee_start.orthonormalized(), "snail": snail_start.orthonormalized()}
	_end = {"bee": bee_end.orthonormalized(), "snail": snail_end.orthonormalized()}
	_phase = 0.0
	_active = true


func advance(delta: float, phase: float, eye := Vector3.INF, subject := Vector3.INF) -> void:
	## Phase covers the whole visit from 0 to 1. A paused simulation passes 0 dt.
	_clock += maxf(delta, 0.0)
	_phase = clampf(phase, 0.0, 1.0)
	_eye = eye
	_subject = subject


func active() -> bool:
	return _active


func finish() -> void:
	_active = false
	_phase = 0.0
	_start.clear()
	_end.clear()
	for segment: Node3D in _cord:
		segment.visible = false
	_grip_weight = 0.0
	if _curl_mesh:
		_curl_mesh.visible = false
		_curl_tip.visible = false

func grip_weight() -> float:
	return _grip_weight

func grip_point(actor: String) -> Vector3:
	return _bee_grip if actor == "bee" else _snail_grip


func greeting() -> float:
	return _pulse(0.27, 0.35, 0.43) if _active else 0.0


func sip(actor: String) -> float:
	if not _active or actor not in ["bee", "snail"]:
		return 0.0
	var delay := 0.012 if actor == "snail" else 0.0
	return maxf(_pulse(0.45 + delay, 0.51 + delay, 0.57 + delay),
		_pulse(0.61 + delay, 0.67 + delay, 0.73 + delay))


func travel(actor: String) -> float:
	if not _active or actor not in ["bee", "snail"]:
		return 0.0
	var approach := sin(PI * smoothstep(0.0, 0.28, _phase))
	var leave := sin(PI * smoothstep(0.76, 1.0, _phase))
	return maxf(approach, leave)


func actor_frame(actor: String) -> Transform3D:
	if not _active or not _start.has(actor):
		return Transform3D.IDENTITY
	var start: Transform3D = _start[actor]
	var end: Transform3D = _end[actor]
	if actor == "bee":
		var perch := Transform3D(Basis(Vector3.UP, 0.86), _table + BEE_PERCH)
		if _phase < 0.28:
			return _fly(start, perch, smoothstep(0.0, 0.28, _phase))
		if _phase > 0.76:
			return _fly(perch, end, smoothstep(0.76, 1.0, _phase))
		return perch
	# The snail walks around the stump and pitches up its side before turning.
	var ground := Transform3D(Basis(Vector3.UP, -PI), _table + Vector3(0.94, 0.0, 0.13))
	var perch := Transform3D(Basis(Vector3.UP, -0.99), _table + SNAIL_PERCH)
	if _phase < 0.13:
		return _walk(start, ground, smoothstep(0.0, 0.13, _phase))
	if _phase < 0.28:
		return _climb(ground, perch, smoothstep(0.13, 0.28, _phase))
	if _phase < 0.76:
		return perch
	if _phase < 0.87:
		return _climb(ground, perch, 1.0 - smoothstep(0.76, 0.87, _phase))
	return _walk(ground, end, smoothstep(0.87, 1.0, _phase))


func settle(bee_mouth: Transform3D, snail_mouth: Transform3D, snail_frame: Transform3D,
		snail_visible: bool, manual_tea := false, bee_shoulder := Vector3.INF) -> void:
	## Call after posing the actual visitors. Mouth frames and the snail frame
	## must be in route-local space. Manual tea temporarily uses the existing cups.
	if not _built:
		return
	var bee_cup: Node3D = _cups["bee"]
	var snail_cup: Node3D = _cups["snail"]
	var bee_rest := Transform3D(Basis.IDENTITY, _table + BEE_REST)
	var snail_rest := Transform3D(Basis.IDENTITY, _table + SNAIL_REST)
	var carry := _carry_frame(snail_frame)
	bee_cup.visible = not manual_tea
	snail_cup.visible = snail_visible and not manual_tea
	bee_cup.transform = bee_rest
	snail_cup.transform = carry
	var lift := 0.0
	var transfer := 0.0
	_grip_weight = 0.0
	if _active:
		lift = smoothstep(0.39, 0.46, _phase) * (1.0 - smoothstep(0.73, 0.76, _phase))
		transfer = smoothstep(0.28, 0.39, _phase) * (1.0 - smoothstep(0.76, 0.87, _phase))
		bee_cup.transform = bee_rest.interpolate_with(_drink_frame(bee_mouth, sip("bee"), 1.0), lift)
		if transfer < 1.0:
			var sliding := carry.interpolate_with(snail_rest, transfer)
			sliding.origin += (snail_frame.basis.z.normalized() * 0.12 + Vector3.UP * 0.06) * sin(PI * transfer)
			snail_cup.transform = sliding
		else:
			snail_cup.transform = snail_rest.interpolate_with(_drink_frame(snail_mouth, sip("snail"), SNAIL_SIZE), lift)
	# The vessel is circular. Turn only its handle toward the supporting paw or
	# foot, keeping the cup centre and lip exactly where the sip placed them.
	_grip_weight = smoothstep(0.0, 0.18, lift) if not manual_tea else 0.0
	_turn_handle(bee_cup, bee_shoulder, _grip_weight)
	_bare_grips(bee_cup, snail_cup, snail_frame, snail_visible and not manual_tea)
	_pose_cord(snail_frame, snail_cup, snail_visible and not manual_tea and transfer < 0.999)
	for wisp: Dictionary in _steam:
		var actor: String = wisp["actor"]
		var cup: Node3D = _cups[actor]
		var node: Node3D = wisp["node"]
		var mat: StandardMaterial3D = wisp["mat"]
		var life := fposmod(_clock * 0.36 + float(wisp["offset"]), 1.0)
		var strength := sin(PI * life)
		var size := SNAIL_SIZE if actor == "snail" else 1.0
		var source := cup.transform * Vector3(0.0, CUP_HEIGHT * size, 0.0)
		node.visible = cup.visible and (actor == "bee" or _active)
		node.position = source + Vector3(sin(_clock * 0.8 + life * 4.0) * 0.027 * life,
			0.015 + life * 0.28 * size, cos(_clock * 0.7 + life * 3.0) * 0.019 * life)
		node.rotation.y = _clock * 0.34 + float(wisp["offset"]) * TAU
		node.scale = Vector3.ONE * (0.66 + 0.48 * life) * size
		var tint := Color("f5dfb4")
		tint.a = 0.19 * strength
		mat.albedo_color = tint

func _turn_handle(cup: Node3D, support: Vector3, weight: float) -> void:
	var handle := cup.get_node("CupBody/HandleTurn") as Node3D
	if weight <= 0.0 or not support.is_finite():
		handle.rotation.y = 0.0
		return
	var local_support := cup.transform.affine_inverse() * support
	handle.rotation.y = atan2(-local_support.z, local_support.x) * weight

func _handle_grip(cup: Node3D, size: float) -> Vector3:
	var handle := cup.get_node("CupBody/HandleTurn") as Node3D
	return cup.transform * (handle.transform * (HANDLE_GRIP * size))

func _bare_grips(bee: Node3D, snail: Node3D, frame: Transform3D, show_snail: bool) -> void:
	_curl_base = frame * Vector3(0.40, 0.15, 0.18)
	_turn_handle(snail, _curl_base, _grip_weight)
	_bee_grip = _handle_grip(bee, 1.0)
	_snail_grip = _handle_grip(snail, SNAIL_SIZE)
	var show := show_snail and _grip_weight > 0.002
	_curl_mesh.visible = show
	_curl_tip.visible = show
	if show:
		_pose_curl(_curl_base, _snail_grip, frame.basis.z.normalized(), _grip_weight)


func _pulse(a: float, mid: float, b: float) -> float:
	if _phase <= a or _phase >= b:
		return 0.0
	return smoothstep(a, mid, _phase) if _phase < mid else 1.0 - smoothstep(mid, b, _phase)


func _fly(a: Transform3D, b: Transform3D, t: float) -> Transform3D:
	var frame := a.interpolate_with(b, t)
	frame.origin += Vector3.UP * sin(PI * t) * clampf(a.origin.distance_to(b.origin) * 0.17, 0.18, 0.85)
	# Let a passing bee arc over the sightline without moving a drinking pose.
	if _eye.is_finite() and _subject.is_finite() and _eye.distance_squared_to(_subject) > 0.1:
		var near := Geometry3D.get_closest_point_to_segment(frame.origin, _eye, _subject)
		var weight := (1.0 - smoothstep(0.30, 0.90, frame.origin.distance_to(near))) * sin(PI * t)
		frame.origin.y += 0.95 * weight
	return frame


func _walk(a: Transform3D, b: Transform3D, t: float) -> Transform3D:
	var frame := a.interpolate_with(b, t)
	# Pass the near side of the table rather than cutting through its base.
	frame.origin.z += sin(PI * t) * minf(a.origin.distance_to(b.origin) * 0.23, 0.48)
	return frame


func _climb(ground: Transform3D, perch: Transform3D, t: float) -> Transform3D:
	var frame := ground.interpolate_with(perch, smoothstep(0.0, 1.0, t))
	frame.basis = frame.basis * Basis(Vector3.BACK, 0.78 * sin(PI * t))
	return frame


func _carry_frame(snail: Transform3D) -> Transform3D:
	var forward := snail.basis.z
	var yaw := atan2(forward.x, forward.z)
	return Transform3D(Basis(Vector3.UP, yaw), snail * CARRY)


func _drink_frame(mouth: Transform3D, amount: float, size: float, side := 0.0) -> Transform3D:
	var forward := mouth.basis.z.normalized()
	var yaw := atan2(forward.x, forward.z)
	var basis := Basis(Vector3.UP, yaw + side) * Basis(Vector3.RIGHT, -0.40 * amount)
	var rim_point := Vector3(0.0, CUP_HEIGHT, -CUP_RADIUS) * size
	var origin := mouth.origin + Vector3(forward.x, 0.0, forward.z).normalized() * (0.065 * (1.0 - amount))
	return Transform3D(basis, origin - basis * rim_point)


func screen(amount: float) -> void:
	# The tabletop can fade behind the player. The postman cup stays
	# attached to his satchel, even while the table itself is out of view.
	for saucer in _saucers:
		saucer.visible = amount > .44
	if amount <= .44 and not active():
		(_cups["bee"] as Node3D).hide()
		for wisp: Dictionary in _steam:
			if wisp.actor == "bee":
				wisp.node.hide()


func _make_saucer(at: Vector3, size: float) -> void:
	var base := _forms.pivot(self, at)
	_saucers.append(base)
	base.scale = Vector3.ONE * size
	var ceramic := _forms.material(Color("d6bd77"), 0.46)
	var profile: Array[Vector2] = [Vector2(0.001, -0.025), Vector2(0.065, -0.025),
		Vector2(0.119, -0.016), Vector2(0.153, -0.004), Vector2(0.157, 0.003),
		Vector2(0.148, 0.008), Vector2(0.102, 0.001), Vector2(0.059, -0.002), Vector2(0.001, -0.002)]
	base.add_child(_lathe(profile, ceramic))
	_ring(base, Vector3(0.0, 0.004, 0.0), 0.148, 0.004, _rim)


func _make_cup(label: String, size: float) -> Node3D:
	var frame := Node3D.new()
	frame.name = label
	add_child(frame)
	var body := _forms.pivot(frame, Vector3.ZERO)
	body.name = "CupBody"
	body.scale = Vector3.ONE * size
	var profile: Array[Vector2] = [Vector2(0.001, 0.002), Vector2(0.037, 0.002),
		Vector2(0.047, 0.013), Vector2(0.044, 0.026), Vector2(0.064, 0.041),
		Vector2(0.082, 0.079), Vector2(0.096, 0.137), Vector2(0.095, 0.157),
		Vector2(0.086, 0.155), Vector2(0.077, 0.090), Vector2(0.058, 0.052),
		Vector2(0.035, 0.042), Vector2(0.001, 0.042)]
	body.add_child(_lathe(profile, _glass))
	_ring(body, Vector3(0.0, CUP_HEIGHT, 0.0), CUP_RADIUS, 0.006, _rim)
	_ring(body, Vector3(0.0, 0.016, 0.0), 0.043, 0.005, _rim)
	var liquid := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.082
	disc.bottom_radius = 0.082
	disc.height = 0.003
	disc.radial_segments = 32
	liquid.mesh = disc
	liquid.material_override = _liquid
	liquid.position.y = 0.132
	body.add_child(liquid)
	# A curved handle and three fine leaf veins catch the light at close range.
	var handle: Array[Vector3] = []
	for i in 25:
		var a := TAU * float(i) / 24.0
		handle.append(Vector3(0.100 + 0.041 * cos(a), 0.087 + 0.046 * sin(a), 0.0))
	var handle_turn := _forms.pivot(body, Vector3.ZERO)
	handle_turn.name = "HandleTurn"
	_forms.tube(handle_turn, handle, 0.009, Color("d5bd77"))
	var veins: Array = []
	for j in 3:
		var a := TAU * (float(j) + 0.18) / 3.0
		var line: Array[Vector3] = []
		for k in 8:
			var t := float(k) / 7.0
			var r := lerpf(0.067, 0.094, t)
			var angle := a + 0.28 * sin(PI * t)
			line.append(Vector3(r * cos(angle), lerpf(0.045, 0.140, t), r * sin(angle)))
		veins.append(line)
	_forms.threads(body, veins, 0.0022, Color("c4aa65"))
	return frame


func _lathe(profile: Array[Vector2], material: Material) -> MeshInstance3D:
	const SIDES := 32
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in profile.size():
		var d := profile[mini(i + 1, profile.size() - 1)] - profile[maxi(i - 1, 0)]
		for j in SIDES:
			var a := TAU * float(j) / SIDES
			var normal := Vector3(cos(a) * d.y, -d.x, sin(a) * d.y).normalized()
			surface.set_normal(normal)
			surface.add_vertex(Vector3(profile[i].x * cos(a), profile[i].y, profile[i].x * sin(a)))
			if i > 0:
				var p := (i - 1) * SIDES + j
				var q := (i - 1) * SIDES + (j + 1) % SIDES
				for index: int in [p, p + SIDES, q, q, p + SIDES, q + SIDES]:
					surface.add_index(index)
	var mesh := MeshInstance3D.new()
	mesh.mesh = surface.commit()
	mesh.material_override = material
	return mesh


func _ring(parent: Node3D, at: Vector3, radius: float, width: float, material: Material) -> void:
	var torus := TorusMesh.new()
	torus.inner_radius = radius - width
	torus.outer_radius = radius + width
	torus.rings = 32
	torus.ring_segments = 8
	var mesh := MeshInstance3D.new()
	mesh.mesh = torus
	mesh.material_override = material
	parent.add_child(mesh)
	mesh.position = at


func _make_cord() -> void:
	var tube := CylinderMesh.new()
	tube.top_radius = 0.004
	tube.bottom_radius = 0.004
	tube.height = 1.0
	tube.radial_segments = 6
	for i in 3:
		var part := MeshInstance3D.new()
		part.mesh = tube
		part.material_override = _forms.material(Color("899948"), 0.74)
		add_child(part)
		part.visible = false
		_cord.append(part)
	_clasp = _forms.oval(self, Vector3.ZERO, Vector3.ONE * 0.013, Color("e4bb61"), 0.4)
	_clasp.visible = false

func _make_curl() -> void:
	_curl_mat = StandardMaterial3D.new()
	_curl_mat.albedo_color = Color("dca36a")
	_curl_mat.albedo_color.a = 0.94
	_curl_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_curl_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_curl_mat.roughness = 0.48
	_curl_mat.rim_enabled = true
	_curl_mat.rim = 0.13
	_curl_mat.emission_enabled = true
	_curl_mat.emission = Color("b8763d")
	_curl_mat.emission_energy_multiplier = 0.045
	_curl_mesh = MeshInstance3D.new()
	_curl_mesh.name = "CurledSole"
	_curl_mesh.material_override = _curl_mat
	_curl_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_curl_mesh)
	_curl_mesh.visible = false
	var bead := SphereMesh.new()
	bead.radius = 1.0
	bead.height = 2.0
	bead.radial_segments = 16
	bead.rings = 8
	_curl_tip = MeshInstance3D.new()
	_curl_tip.mesh = bead
	_curl_tip.material_override = _curl_mat
	_curl_tip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_curl_tip)
	_curl_tip.visible = false

func _pose_curl(base: Vector3, grip: Vector3, forward: Vector3, weight: float) -> void:
	var end := base.lerp(grip, weight)
	var b := base + forward * 0.068 + Vector3.DOWN * 0.018
	var c := end - forward * 0.033 + Vector3.DOWN * 0.028
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	const ROWS := 16
	const SIDES := 9
	for i in range(ROWS + 1):
		var t := float(i) / ROWS
		var p := base.bezier_interpolate(b, c, end, t)
		var prev := base.bezier_interpolate(b, c, end, maxf(0.0, t - 0.001))
		var next := base.bezier_interpolate(b, c, end, minf(1.0, t + 0.001))
		var tangent := (next - prev).normalized()
		var across := tangent.cross(Vector3.UP).normalized()
		if across.length_squared() < 0.1:
			across = Vector3.RIGHT
		var up := across.cross(tangent).normalized()
		var radius := lerpf(0.033, 0.011, smoothstep(0.0, 1.0, t)) * minf(1.0, weight * 5.0)
		for j in range(SIDES):
			var a := TAU * float(j) / SIDES
			var normal := (across * cos(a) + up * sin(a)).normalized()
			surface.set_normal(normal)
			surface.add_vertex(p + normal * radius)
		if i:
			for j in range(SIDES):
				var k := (i - 1) * SIDES + j
				var m := (i - 1) * SIDES + (j + 1) % SIDES
				for index: int in [k, m, k + SIDES, m, m + SIDES, k + SIDES]:
					surface.add_index(index)
	_curl_mesh.mesh = surface.commit()
	_curl_tip.position = end
	_curl_tip.scale = Vector3.ONE * 0.011 * minf(1.0, weight * 5.0)


func _pose_cord(snail: Transform3D, cup: Node3D, show: bool) -> void:
	if not _clasp:
		return
	_clasp.visible = show
	var a := snail * Vector3(-0.29, 0.37, 0.22)
	var b := cup.transform * (Vector3(0.075, 0.035, 0.0) * SNAIL_SIZE)
	_clasp.position = b
	for i in _cord.size():
		var part: Node3D = _cord[i]
		part.visible = show
		if not show:
			continue
		var t0 := float(i) / _cord.size()
		var t1 := float(i + 1) / _cord.size()
		var p := a.lerp(b, t0) - Vector3.UP * 0.025 * sin(PI * t0)
		var q := a.lerp(b, t1) - Vector3.UP * 0.025 * sin(PI * t1)
		var direction := q - p
		part.position = (p + q) * 0.5
		part.basis = Basis(Quaternion(Vector3.UP, direction.normalized())) * Basis.from_scale(Vector3(1.0, maxf(direction.length(), 0.001), 1.0))


func _make_steam() -> void:
	var ribbon := SurfaceTool.new()
	ribbon.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 13:
		var t := float(i) / 12.0
		var x := 0.031 * sin(t * PI * 1.35)
		var width := 0.012 * maxf(0.01, sin(PI * t))
		for side: float in [-1.0, 1.0]:
			ribbon.add_vertex(Vector3(x + side * width, t * 0.105, 0.010 * sin(t * PI)))
		if i:
			var k := (i - 1) * 2
			for index: int in [k, k + 1, k + 2, k + 1, k + 3, k + 2]:
				ribbon.add_index(index)
	var mesh := ribbon.commit()
	for actor: String in ["bee", "snail"]:
		for i in 3:
			var mat := StandardMaterial3D.new()
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			var node := MeshInstance3D.new()
			node.mesh = mesh
			node.material_override = mat
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(node)
			node.visible = false
			_steam.append({"actor": actor, "node": node, "mat": mat, "offset": float(i) / 3.0})
