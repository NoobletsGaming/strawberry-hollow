extends Node3D
## Two temporary helpers. Mount at the Glen origin and pass route-local
## stances and work points. The caller owns every permanent construction edit.

const ACTOR := preload("res://features/hollow/glen/visitors/joiner_actor.gd")
const SHAPES := preload("res://features/hollow/glen/visitors/shapes.gd")

var _forms := SHAPES.new()
var _actors: Array[ACTOR] = []
var _frames: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY]
var _from: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D.IDENTITY]
var _anchors: Dictionary = {}
var _targets: Array[Dictionary] = [{}, {}]
var _stage := 0
var _method := ""
var _built := false
var _active := false
var _leaving := false
var _entry := 0.0
var _transition := 1.0
var _exit := 0.0
var _clock := 0.0
var _joy := 0.0
var _reed: Node3D
var _tool: Node3D
var _tool_relative := Transform3D.IDENTITY
var _grip_y := 0.135


func setup() -> void:
	if _built:
		return
	_built = true
	for i in 2:
		var actor := ACTOR.new()
		actor.name = "ReedKeeper" if i == 0 else "Joiner"
		add_child(actor)
		if not actor.dress_joiner(i):
			push_error("Could not load a Grove joiner")
		actor.visible = false
		_actors.append(actor)
	_make_reed()
	_make_tool()
	_reed.visible = false
	_tool.visible = false


func present(anchors: Dictionary, stage: int, method: String) -> void:
	## a and b are foot frames, work_a and work_b are reed ends, tool is the
	## tool's contact point. All are in route space. Optional show_reed hides
	## the temporary reed when the caller already draws the material.
	if not _built:
		setup()
	if not anchors.get("a") is Transform3D or not anchors.get("b") is Transform3D:
		return
	for key: String in ["work_a", "work_b", "tool"]:
		if not anchors.get(key) is Vector3:
			return
	if method in ["solo", "none"]:
		finish(true)
		return
	var next_stage := clampi(stage, 0, 3)
	if not _active:
		_active = true
		_leaving = false
		_entry = 0.0
		_transition = 1.0
		_clock = 0.0
		_joy = 0.0
		for i in 2:
			var stance: Transform3D = anchors["a" if i == 0 else "b"]
			var start := stance
			start.origin += -stance.basis.z * (0.50 + 0.09 * i) + Vector3.UP * 0.16
			_from[i] = start
			_frames[i] = start
			_actors[i].visible = true
	elif next_stage != _stage or method != _method:
		_transition = 0.0
		_from = _frames.duplicate()
		_clock = 0.0
	_stage = next_stage
	_method = method
	_anchors = anchors.duplicate()
	_leaving = false


func advance(delta: float, _hour: float, eye: Vector3, subject: Vector3) -> void:
	if not _built or not _active:
		return
	var dt := maxf(delta, 0.0)
	_clock += dt
	_joy = maxf(0.0, _joy - dt)
	if _leaving:
		_exit = minf(1.0, _exit + dt * 1.15)
	else:
		_entry = minf(1.0, _entry + dt * 1.65)
		_transition = minf(1.0, _transition + dt * 1.9)
	for i in 2:
		var stance: Transform3D = _anchors["a" if i == 0 else "b"]
		if _leaving:
			var start := _from[i]
			var end := start
			end.origin += -start.basis.z * (0.55 + 0.08 * i) + Vector3.UP * 0.18
			end.basis = Basis(Vector3.UP, (1.0 if i == 0 else -1.0) * 1.9) * start.basis
			_frames[i] = _flight_frame(start, end, smoothstep(0.0, 1.0, _exit), eye, subject)
		else:
			var weight := smoothstep(0.0, 1.0, minf(_entry, _transition))
			_frames[i] = _flight_frame(_from[i], stance, weight, eye, subject)
		(_actors[i] as Node3D).transform = _frames[i]
	if _leaving and _exit >= 1.0:
		_hide_all()
		return
	_pose_work(dt)


func celebrate() -> void:
	## A brief shared glance and lifted free hand after a completed piece.
	if _active and not _leaving:
		_joy = 1.8


func finish(immediate := false) -> void:
	if not _active:
		return
	if immediate:
		_hide_all()
		return
	if not _leaving:
		_leaving = true
		_exit = 0.0
		_from = _frames.duplicate()
		_tool_relative = _from[1].affine_inverse() * _tool.transform


func work_frame(index: int) -> Transform3D:
	return _frames[index] if index >= 0 and index < 2 else Transform3D.IDENTITY


func hand_point(index: int, side: String) -> Vector3:
	if not _built or index < 0 or index >= 2 or side not in ["l", "r"]:
		return Vector3.INF
	return to_local(_actors[index].palm_world(side))


func target_point(index: int, side: String) -> Vector3:
	if index < 0 or index >= 2 or not _targets[index].has(side):
		return Vector3.INF
	return _targets[index][side]


func _hide_all() -> void:
	_active = false
	_leaving = false
	_reed.visible = false
	_tool.visible = false
	for actor: Node3D in _actors:
		actor.visible = false


func _flight_frame(a: Transform3D, b: Transform3D, t: float, eye: Vector3, subject: Vector3) -> Transform3D:
	var result := a.interpolate_with(b, t)
	var arc := sin(PI * t)
	result.origin += Vector3.UP * 0.10 * arc
	if eye.is_finite() and subject.is_finite() and eye.distance_squared_to(subject) > 0.1:
		var near := Geometry3D.get_closest_point_to_segment(result.origin + Vector3.UP * 0.42, eye, subject)
		var gap := (result.origin + Vector3.UP * 0.42).distance_to(near)
		result.origin += Vector3.UP * (1.0 - smoothstep(0.35, 0.92, gap)) * 0.48 * arc
	return result


func _pose_work(delta: float) -> void:
	var cycle := fposmod(_clock / (3.8 if _stage < 2 else 4.3), 1.0)
	var a: Vector3 = _anchors["work_a"]
	var b: Vector3 = _anchors["work_b"]
	var axis := (b - a).normalized()
	var lift := sin(PI * smoothstep(0.04, 0.62, cycle)) * (1.0 - smoothstep(0.70, 1.0, cycle))
	var shift := Vector3.UP * 0.042 * lift + axis * (0.032 * lift)
	a += shift
	b += shift
	_place_reed(a, b)
	_reed.visible = bool(_anchors.get("show_reed", true)) and _entry > 0.86 and not _leaving
	var tap := 0.0
	if cycle > 0.62 and cycle < 0.91:
		var p := (cycle - 0.62) / 0.29
		tap = pow(maxf(0.0, sin(PI * p * 3.0)), 6.0)
	var tip: Vector3 = _anchors["tool"] + Vector3.UP * (0.052 * (1.0 - tap))
	var reach := smoothstep(0.53, 0.99, _entry) * smoothstep(0.25, 1.0, _transition)
	# The native seated clip lowers the shoulder while keeping both soles down.
	var seated := _stage < 2 and _method not in ["roof", "bridge"]
	var shoulder_local := Vector3(0.099, 0.343, 0.015) if seated else Vector3(0.099, 0.504, 0.0)
	var shoulder := _frames[1] * shoulder_local
	var up := (shoulder - tip).normalized()
	if up.length_squared() < 0.1:
		up = Vector3.UP
	var work_tool := Transform3D(Basis(Quaternion(Vector3.UP, up)), tip)
	var carry_tool := _frames[1] * Transform3D(Basis(Vector3.BACK, -0.18), Vector3(0.14, 0.18, 0.035))
	_tool.transform = carry_tool.interpolate_with(work_tool, reach)
	_tool.visible = true
	if _leaving:
		_tool.transform = (_frames[1] * _tool_relative).interpolate_with(carry_tool, smoothstep(0.0, 0.65, _exit))
	else:
		_grip_y = lerpf(0.135, clampf(shoulder.distance_to(tip) - 0.197, 0.045, 0.17), reach)
	var grip: Vector3 = _tool.transform * Vector3(0, _grip_y, 0)
	if _leaving:
		reach *= 1.0 - smoothstep(0.0, 0.32, _exit)
	var joy := sin(PI * (1.0 - _joy / 1.8)) if _joy > 0.0 else 0.0
	_targets = [{"r": a}, {"l": b, "r": grip}]
	# The free hand rises beside the face as the work hand releases.
	_targets[0]["l"] = _frames[0] * Vector3(-0.14, 0.49 if seated else 0.65, 0.10)
	for i in 2:
		var partner := _frames[1 - i].origin + Vector3.UP * 0.65
		var work := (a + b) * 0.5 + Vector3.UP * 0.08
		var glance := maxf(joy, 0.75 * (1.0 - smoothstep(0.08, 0.25, cycle)) if cycle < 0.25 else 0.0)
		var gaze := work.lerp(partner, glance)
		var clip := &"Sit" if _stage < 2 and _method not in ["roof", "bridge"] else &"Idle"
		var world_targets := {}
		for side: String in _targets[i]:
			world_targets[side] = to_global(_targets[i][side])
		var flight := clampf(1.0 - smoothstep(0.0, 1.0, minf(_entry, 1.0 - _exit)) + (0.30 if _stage >= 2 else 0.0), 0.0, 1.0)
		var hand_weight := reach if i == 0 or not _leaving else maxf(reach, 0.82 * (1.0 - smoothstep(0.7, 1.0, _exit)))
		_actors[i].pose_joiner(delta, clip, to_global(gaze), 0.38 + 0.62 * joy,
			flight, world_targets, hand_weight, joy)


func _make_reed() -> void:
	_reed = Node3D.new()
	_reed.name = "HeldReed"
	add_child(_reed)
	var shaft: Array[Vector3] = []
	for i in 13:
		var t := float(i) / 12.0
		shaft.append(Vector3(0.007 * sin(PI * t), 0.004 * sin(PI * t), t))
	_forms.tube(_reed, shaft, 0.018, Color("a87e48"), 9)
	for z: float in [0.04, 0.065, 0.935, 0.96]:
		var wrap: Array[Vector3] = []
		for j in 17:
			var angle := TAU * float(j) / 16.0
			wrap.append(Vector3(0.020 * cos(angle), 0.020 * sin(angle), z))
		_forms.tube(_reed, wrap, 0.0035, Color("dcc080"), 6)


func _place_reed(a: Vector3, b: Vector3) -> void:
	var z := (b - a).normalized()
	if z.length_squared() < 0.1:
		_reed.visible = false
		return
	var x := Vector3.UP.cross(z).normalized()
	if x.length_squared() < 0.1:
		x = Vector3.RIGHT
	var y := z.cross(x).normalized()
	_reed.transform = Transform3D(Basis(x, y, z), a)
	_reed.scale.z = a.distance_to(b)


func _make_tool() -> void:
	_tool = Node3D.new()
	_tool.name = "HandTool"
	add_child(_tool)
	var stem: Array[Vector3] = [Vector3(0, 0.015, 0), Vector3(0.006, 0.070, 0),
		Vector3(0.002, 0.135, 0), Vector3(-0.007, 0.188, 0)]
	_forms.tube(_tool, stem, 0.010, Color("845437"), 9)
	_forms.oval(_tool, Vector3(0, 0.020, 0), Vector3(0.041, 0.020, 0.024), Color("b48b55"))
	_forms.oval(_tool, Vector3(-0.007, 0.187, 0), Vector3(0.014, 0.012, 0.014), Color("d9b568"))
	for y: float in [0.052, 0.061, 0.070]:
		_forms.oval(_tool, Vector3(0.005, y, 0), Vector3(0.013, 0.004, 0.013), Color("d2ad69"))
