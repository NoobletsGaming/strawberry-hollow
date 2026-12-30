extends Node3D
## Cress is a route-local performer. The caller owns placement, encounter
## timing, terrain sampling and permanent bridge construction.

const RIG = preload("res://features/hollow/glen/visitors/cress/rig.gd")
const FORMS = preload("res://features/hollow/glen/visitors/shapes.gd")

var _forms := FORMS.new()
var _rig: RIG
var _tool: Node3D
var _vine: Node3D
var _glow := StandardMaterial3D.new()
var _leaf := StandardMaterial3D.new()
var _ready_ok := false
var _aim := Vector3.INF
var _mode := "idle"
var _progress := 0.0
var _clock := 0.0
var _moving := false
var _move_start := Transform3D.IDENTITY
var _move_end := Transform3D.IDENTITY
var _move_time := 0.0
var _move_duration := 1.0
var _external: Dictionary = {}
var _tool_shown := true
var _growth := 0.0

func setup() -> bool:
	if _ready_ok:
		return true
	_rig = RIG.new()
	add_child(_rig)
	if not _rig.dress():
		_rig.queue_free()
		_rig = null
		return false
	_glow.albedo_color = Color("c1dd92")
	_glow.roughness = 0.48
	_glow.emission_enabled = true
	_glow.emission = Color("9ac775")
	_glow.emission_energy_multiplier = 0.72
	_glow.cull_mode = BaseMaterial3D.CULL_DISABLED
	_leaf.albedo_color = Color("8bb775")
	_leaf.roughness = 0.76
	_leaf.emission_enabled = true
	_leaf.emission = Color("72ad68")
	_leaf.emission_energy_multiplier = 0.24
	_leaf.cull_mode = BaseMaterial3D.CULL_DISABLED
	_make_tool()
	_make_vine()
	_ready_ok = true
	advance(0.0, 12.0)
	return true

func ground(at: Vector3, look_at: Vector3 = Vector3.INF) -> void:
	_moving = false
	position = at
	_aim = look_at
	if look_at.is_finite():
		rotation = Vector3(0.0, _yaw(look_at - at, rotation.y), 0.0)

func aim_at(point: Vector3) -> void:
	_aim = point

func stroll_to(at: Vector3, seconds := 1.3) -> bool:
	var d := at - position
	if d.length_squared() < 0.0001:
		return false
	_move_start = transform
	_move_end = transform
	_move_end.origin = at
	_move_end.basis = Basis(Vector3.UP, _yaw(d, rotation.y))
	_move_time = 0.0
	_move_duration = maxf(seconds, 0.25)
	_moving = true
	return true

func gesture(mode: String, progress: float) -> void:
	## idle, gather, greet, cast, offer, unwind. Progress is controlled by the caller.
	_mode = mode if mode in ["idle", "gather", "greet", "cast", "offer", "unwind"] else "idle"
	_progress = clampf(progress, 0.0, 1.0)

func hands_at(left: Vector3, right: Vector3, weight := 1.0) -> void:
	## Optional route-local targets for joint work. INF leaves that hand free.
	_external = {"l": left, "r": right, "weight": clampf(weight, 0.0, 1.0)}

func clear_hands() -> void:
	_external.clear()

func show_tool(value: bool) -> void:
	_tool_shown = value
	if _ready_ok:
		_tool.visible = value
		_vine.visible = value and _growth > 0.015 and _vine.scale.z > 0.015

func busy() -> bool:
	return _moving or (_mode != "idle" and _progress < 1.0)

func advance(delta: float, _hour: float, eye: Vector3 = Vector3.INF, subject: Vector3 = Vector3.INF) -> void:
	if not _ready_ok:
		return
	var dt := maxf(delta, 0.0)
	_clock += dt
	if _moving:
		_move_time = minf(_move_duration, _move_time + dt)
		var t := _move_time / _move_duration
		transform = _move_start.interpolate_with(_move_end, smoothstep(0.0, 1.0, t))
		_moving = t < 1.0
	var look := _aim if _aim.is_finite() else eye
	if _mode in ["gather", "cast", "offer", "unwind"] and subject.is_finite():
		look = subject
	elif _mode == "greet" and eye.is_finite():
		look = eye
	if not look.is_finite():
		look = transform * Vector3(0.0, 0.60, 2.0)
	var p := _progress
	var cast := 0.0
	var smile := 0.25
	var tilt := 0.0
	var targets: Dictionary = {}
	var reach := 0.0
	var clip: StringName = &"Walk" if _moving else &"Idle"
	if _mode == "greet":
		var lift := sin(PI * p)
		smile = 0.25 + 0.65 * lift
		tilt = -0.13 * lift
		targets["r"] = to_global(Vector3(0.094 + 0.013 * sin(TAU * 2.0 * p), 0.602, 0.090))
		reach = lift
	elif _mode == "gather":
		var bend := sin(PI * p)
		clip = &"Sit" if bend > 0.24 and not _moving else clip
		var leaf := Vector3(0.099, 0.218, 0.133 + 0.014 * sin(TAU * p * 2.0))
		if subject.is_finite():
			var local_leaf: Vector3 = transform.affine_inverse() * subject
			var distance := local_leaf.distance_to(Vector3(0.099, 0.343, 0.015))
			if distance >= 0.14 and distance <= 0.205:
				leaf = local_leaf
		targets["r"] = to_global(leaf)
		reach = smoothstep(0.18, 0.58, bend)
		tilt = 0.05 * bend
	elif _mode in ["cast", "offer", "unwind"]:
		var hold := 1.0
		if _mode == "cast":
			hold = smoothstep(0.0, 0.25, p)
			cast = smoothstep(0.20, 0.94, p)
		elif _mode == "offer":
			cast = 1.0
		else:
			hold = 1.0 - smoothstep(0.1, 1.0, p)
			cast = 1.0 - smoothstep(0.0, 0.85, p)
		var offering := 0.0 if _mode == "cast" else smoothstep(0.0, 1.0, p) if _mode == "offer" else 1.0 - smoothstep(0.0, 1.0, p)
		targets["l"] = to_global(Vector3(-0.050, 0.48 + 0.065 * offering, 0.165 + 0.017 * offering))
		targets["r"] = to_global(Vector3(0.045, 0.48 + 0.040 * offering, 0.170 + 0.010 * offering))
		reach = hold
		smile = 0.38 + 0.18 * offering
		tilt = -0.035
	if not _external.is_empty() and float(_external.weight) > 0.0:
		targets.clear()
		for side: String in ["l", "r"]:
			var point: Vector3 = _external[side]
			if point.is_finite():
				targets[side] = _world(point)
		reach = float(_external.weight)
	_rig.pose_cress(dt, clip, _world(look),
		smile, tilt, 0.38 if _moving else 0.0, targets, reach)
	_place_tool(subject, cast)

func _yaw(direction: Vector3, fallback: float) -> float:
	return atan2(direction.x, direction.z) if Vector2(direction.x, direction.z).length_squared() > 0.0001 else fallback

func _route_point(world: Vector3) -> Vector3:
	var parent := get_parent() as Node3D
	return parent.to_local(world) if parent != null else world

func _world(point: Vector3) -> Vector3:
	var parent := get_parent() as Node3D
	return parent.to_global(point) if parent != null else point

func face_point() -> Vector3:
	return _route_point(_rig.face_world()) if _ready_ok else Vector3.INF

func hand_point(side: String) -> Vector3:
	return _route_point(_rig.palm_world(side)) if _ready_ok and side in ["l", "r"] else Vector3.INF

func can_reach(side: String, point: Vector3) -> bool:
	if not _ready_ok or side not in ["l", "r"] or not point.is_finite():
		return false
	var distance := _rig.shoulder_world(side).distance_to(_world(point))
	return distance >= 0.14 and distance <= 0.205

func tool_tip() -> Vector3:
	return transform * _tool.transform * Vector3(0.0, 0.008, 0.190) if _ready_ok else Vector3.INF

func cast_tip() -> Vector3:
	return transform * _vine.transform * Vector3(0.0, 0.0, 0.65) if _ready_ok else Vector3.INF

func work_frame(side: String) -> Transform3D:
	var point := hand_point(side)
	if not point.is_finite():
		return Transform3D.IDENTITY
	return Transform3D(Basis(Vector3.UP, rotation.y), point)

func _place_tool(subject: Vector3, growth: float) -> void:
	var palm := hand_point("l")
	if not palm.is_finite():
		return
	var direction := Vector3(-0.35, 0.35, 1.0)
	if subject.is_finite():
		direction = transform.affine_inverse() * subject - transform.affine_inverse() * palm
	if direction.length_squared() < 0.0001:
		direction = Vector3.BACK
	# Keep the short tool clear of the face and torso while looking behind.
	var yaw := clampf(atan2(direction.x, direction.z), -1.12, 1.12)
	var elevation := clampf(atan2(direction.y, Vector2(direction.x, direction.z).length()), -0.48, 0.60)
	direction = Vector3(sin(yaw) * cos(elevation), sin(elevation), cos(yaw) * cos(elevation))
	var z := direction.normalized()
	var x := Vector3.UP.cross(z).normalized()
	if x.length_squared() < 0.1:
		x = Vector3.RIGHT
	var y := z.cross(x).normalized()
	_tool.transform = Transform3D(Basis(x, y, z), transform.affine_inverse() * palm)
	var tip: Vector3 = _tool.transform * Vector3(0.0, 0.008, 0.190)
	var remaining := maxf(0.0, (transform.affine_inverse() * subject - tip).dot(z)) if subject.is_finite() else 0.65
	_growth = clampf(growth, 0.0, 1.0)
	_vine.transform = Transform3D(Basis(z, 0.06 * sin(_clock * 2.0)) * Basis(x, y, z), tip)
	_vine.scale = Vector3(sqrt(maxf(_growth, 0.001)), sqrt(maxf(_growth, 0.001)), maxf(0.001, _growth * clampf(remaining / 0.65, 0.0, 1.0)))
	_tool.visible = _tool_shown
	_vine.visible = _tool_shown and _growth > 0.015 and remaining > 0.01

func _make_tool() -> void:
	_tool = Node3D.new()
	_tool.name = "SeedFork"
	add_child(_tool)
	var stem: Array[Vector3] = [Vector3(0.0, 0.0, -0.095), Vector3(0.002, 0.0, -0.035), Vector3(0.0, 0.0, 0.055), Vector3(0.0, 0.008, 0.117)]
	_forms.tube(_tool, stem, 0.009, Color("86603a"), 9)
	for side: float in [-1.0, 1.0]:
		var fork: Array[Vector3] = [Vector3(0.0, 0.008, 0.105), Vector3(side * 0.023, 0.012, 0.133), Vector3(side * 0.021, 0.008, 0.167), Vector3(side * 0.006, 0.008, 0.183)]
		_forms.tube(_tool, fork, 0.005, Color("af8746"), 7)
	for z: float in [0.041, 0.052, 0.063]:
		var ring: Array[Vector3] = []
		for j in range(13):
			var a := TAU * float(j) / 12.0
			ring.append(Vector3(0.010 * cos(a), 0.010 * sin(a), z))
		_forms.tube(_tool, ring, 0.0025, Color("d4ad63"), 6)
	var seed := _forms.oval(_tool, Vector3(0.0, 0.008, 0.162), Vector3(0.014, 0.019, 0.025), Color("b9d887"), 0.36)
	seed.material_override = _glow

func _make_vine() -> void:
	_vine = Node3D.new()
	_vine.name = "UnfurlingStem"
	add_child(_vine)
	var stem: Array[Vector3] = []
	for i in range(17):
		var t := float(i) / 16.0
		stem.append(Vector3(0.030 * sin(PI * t), 0.072 * sin(PI * t), 0.65 * t))
	var shoot := _forms.tube(_vine, stem, 0.0045, Color("a9d98a"), 7)
	shoot.material_override = _glow
	for i in range(7):
		var t := 0.13 + float(i) * 0.115
		var sign_side := -1.0 if i % 2 == 0 else 1.0
		var base := Vector3(0.030 * sin(PI * t), 0.072 * sin(PI * t), 0.65 * t)
		var end := base + Vector3(sign_side * 0.052, 0.022, 0.055)
		_blade(_vine, base, end, 0.024)
	var bud := _forms.oval(_vine, Vector3(0.0, 0.0, 0.643), Vector3(0.011, 0.015, 0.020), Color("c1dd92"), 0.42)
	bud.material_override = _glow
	_vine.visible = false

func _blade(parent: Node3D, base: Vector3, tip: Vector3, width: float) -> void:
	var surf := SurfaceTool.new()
	surf.begin(Mesh.PRIMITIVE_TRIANGLES)
	surf.set_smooth_group(0)
	surf.set_material(_leaf)
	var across := Vector3.UP.cross(tip - base).normalized()
	for i in range(11):
		var t := float(i) / 10.0
		var full := pow(maxf(0.0, sin(PI * t)), 0.75)
		var mid := base.lerp(tip, t) + Vector3.UP * (0.009 * full)
		for j in range(5):
			var u := float(j) * 0.5 - 1.0
			surf.add_vertex(mid + across * width * full * u - Vector3.UP * (0.005 * full * absf(u)))
		if i:
			for j in range(4):
				var k := (i - 1) * 5 + j
				for index: int in [k, k + 1, k + 5, k + 1, k + 6, k + 5]:
					surf.add_index(index)
	surf.generate_normals()
	var node := MeshInstance3D.new()
	node.mesh = surf.commit()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
