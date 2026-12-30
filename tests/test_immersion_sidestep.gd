extends "res://tests/sandboxed_test.gd"
## The hop must keep the real claw surfaces clear of the twig and the leg
## endpoints on their ankles, even while the root moves sideways.

const WREN := preload("res://features/hollow/immersion/wren/wren.gd")
const VISITOR := preload("res://features/hollow/immersion/visitor.gd")
const STEP := preload("res://features/hollow/immersion/verge/sidestep.gd")
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	if ok:
		print("PASS: ", message)
	else:
		failures += 1
		push_error("FAIL: " + message)


func _ordinary(bird: WREN, visitor: VISITOR) -> void:
	# Mirror the host's ordinary placement and pose before each gesture frame.
	bird.position = visitor.feet
	bird.rotation = Vector3(visitor.lean, visitor.yaw, visitor.bank)
	var gaze := visitor.gaze
	bird.pose(visitor.elapsed, gaze.x, gaze.y, visitor.peck, visitor.flight, visitor.flap,
		visitor.song, visitor.blink, visitor.crouch)


func _lowest_toe(bird: WREN, foot_index: int, ground: float, vertices: PackedVector3Array) -> float:
	var foot: Node3D = bird._feet[foot_index]
	var transform := bird.transform * bird._rig.transform * foot.transform
	var lowest := INF
	for vertex in vertices:
		lowest = minf(lowest, (transform * vertex).y - ground)
	return lowest


func _run() -> void:
	var bird := WREN.new()
	root.add_child(bird)
	bird.setup(0)
	var visitor := VISITOR.new()
	visitor.setup(Vector3(1.2, 0.4, -0.3), 0)
	visitor.feet = visitor.seat
	visitor.phase = VISITOR.Phase.REST
	visitor.yaw = -0.67
	visitor.gaze = Vector2(-0.28, 0.12)
	visitor.elapsed = 0.0
	_ordinary(bird, visitor)
	var rest_body: Transform3D = bird._body.transform
	var rest_head: Vector3 = bird._head.rotation
	var rest_soles: PackedVector3Array = bird.soles()
	var toe_vertices: Array[PackedVector3Array] = []
	for foot: Node3D in bird._feet:
		var surface := foot.get_child(0) as MeshInstance3D
		toe_vertices.append(surface.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX])
	var toes: Array[Vector3] = []
	for i in 2:
		toes.append(bird.transform * bird._feet[i].transform * STEP.TOE)
	var lowest := INF
	var contact_ok := true
	var attached := true
	var planted := true
	var gaze_kept := true
	for direction: float in [-1.0, 1.0]:
		var prior := 0.0
		for frame in 301:
			var t := float(frame) / 300.0
			_ordinary(bird, visitor)
			var contact: float = STEP.pose(bird, visitor, t, direction)
			var height := bird.position.y - visitor.feet.y
			var at := t*STEP.SPAN
			var back := at >= STEP.TURN
			var phase := (at - (STEP.TURN if back else 0.0))/(STEP.BACK if back else STEP.OUT)
			var u := clampf((phase-STEP.TAKEOFF)/(STEP.LAND-STEP.TAKEOFF),0.,1.)
			var expected := direction*STEP.TRAVEL*(1.-u if back else u)
			var dx := bird.position.x - visitor.feet.x
			planted = planted and absf(dx-expected) < .0001
			var direction_ok := (prior-dx if back else dx-prior)*direction
			planted = planted and direction_ok >= -.00001
			prior = dx
			contact_ok = contact_ok and contact >= 0.0 and contact <= 1.0
			if phase <= STEP.TAKEOFF or phase >= STEP.LAND:
				contact_ok = contact_ok and is_equal_approx(contact, 1.0) and absf(height) < 0.00001
			if height > 0.026:
				contact_ok = contact_ok and contact < 0.00001
			gaze_kept = gaze_kept and absf(bird._head.rotation.y - rest_head.y) < 0.0001 \
				and absf(bird._head.rotation.x - rest_head.x) < 0.0001
			for i in 2:
				var side := -1.0 if i == 0 else 1.0
				var foot: Node3D = bird._feet[i]
				var leg: Node3D = bird._legs[i]
				var hip: Vector3 = bird._body.transform * Vector3(side * 0.135, -0.32, 0.03)
				attached = attached and leg.position.is_equal_approx(hip) \
					and (leg.transform * Vector3.DOWN).distance_to(foot.position) < 0.0001
				lowest = minf(lowest, _lowest_toe(bird, i, visitor.feet.y, toe_vertices[i]))
				if phase <= STEP.TAKEOFF or phase >= STEP.LAND:
					var toe: Vector3 = bird.transform * foot.transform * STEP.TOE
					planted = planted and toe.distance_to(toes[i]+Vector3.RIGHT*expected) < 0.0001
	_check(lowest > -0.006, "Claws stay above the twig plane throughout both hops")
	_check(attached and planted, "Legs join the hips and ankles, with planted toes during compression")
	_check(contact_ok and gaze_kept, "Contact follows flight height and the existing gaze stays intact")
	_ordinary(bird, visitor)
	var start: Transform3D = bird.transform
	STEP.pose(bird, visitor, 0.0, 1.0)
	STEP.pose(bird, visitor, 1.0, 1.0)
	_check(bird.transform.is_equal_approx(start) and bird._body.transform.is_equal_approx(rest_body)
		and bird.soles() == rest_soles, "Both endpoints retain the ordinary seated pose")
	_ordinary(bird, visitor)
	STEP.pose(bird, visitor, (STEP.TAKEOFF + STEP.LAND)*.5*STEP.OUT/STEP.SPAN, 1.0)
	var right := bird.position - visitor.feet
	_ordinary(bird, visitor)
	STEP.pose(bird, visitor, (STEP.TAKEOFF + STEP.LAND)*.5*STEP.OUT/STEP.SPAN, -1.0)
	var left := bird.position - visitor.feet
	_check(absf(right.x + left.x) < 0.0001 and absf(right.y - left.y) < 0.0001 \
		and right.x > 0.055 and right.y > 0.13, "Both directions share a small mirrored flight arc")
	_ordinary(bird, visitor)
	_check(bird.transform.is_equal_approx(start) and bird.soles() == rest_soles,
		"An interrupted hop returns to the original foothold on the next ordinary pose")
	visitor.peck = 1.0
	_ordinary(bird, visitor)
	var peck_pose: Transform3D = bird._body.transform
	_check(is_equal_approx(STEP.pose(bird, visitor, 0.5, 1.0), 1.0) \
		and bird._body.transform.is_equal_approx(peck_pose), "The helper yields to a peck")
	bird.free()
	await process_frame
	quit(1 if failures else 0)
