extends "res://tests/sandboxed_test.gd"
## Local geometry and motion contract for the two silver moths.

const MOTHS := preload("res://features/hollow/glen/visitors/pond/moonwings.gd")
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + detail)


func _run() -> void:
	var moths := MOTHS.new()
	root.add_child(moths)
	var main := Vector3(0.0, 0.0, 0.0)
	var still := Vector3(-2.0, 0.0, 0.0)
	var lamp := Vector3(2.0, 1.0, 0.0)
	var roost := Vector3(0.0, 1.2, -2.0)
	_check(not moths.point(0).is_finite() and moths.visible_count() == 0, "Unconfigured moths have no position")
	moths.setup(main, still, lamp, roost)
	moths.advance(0.05, 20.0, false, false, true, false)
	_check(moths.visible_count() == 2 and not moths.paired(), "Moths visit at night")
	_check(moths.point(0).distance_to(lamp) < 0.60, "First moth circles the uncovered lamp")
	_check(not moths.point(-1).is_finite() and not moths.point(2).is_finite(), "Unknown moth has no point")
	var pearl := moths.get_node("Pearl") as Node3D
	var silver := moths.get_node("Silver") as Node3D
	_check(pearl != null and silver != null, "Both moths have physical models")
	var wings := pearl.find_children("*", "MeshInstance3D", true, false)
	_check(wings.size() > 10, "Moth includes a body, feelers and marked wings")
	for i in range(60):
		moths.advance(0.05, 20.0, true, false, true, false)
	_check(moths.point(0).distance_to(main) < 0.85, "Shade draws the first moth to the water")
	moths.splash()
	for i in range(12):
		moths.advance(0.05, 20.0, true, false, true, false)
	_check(moths.point(1).distance_to(main) > 0.95, "A splash sends the second moth to refuge")
	_check(not moths.paired(), "A shared pool is not a quiet meeting place")
	for i in range(70):
		moths.advance(0.05, 20.0, true, true, true, false)
	_check(moths.paired(), "Two moths spiral around the separate still pool")
	_check(moths.point(0).distance_to(still) < 0.75 and moths.point(1).distance_to(still) < 0.75, "The meeting follows the second pool")
	var separation: float = moths.point(0).distance_to(moths.point(1))
	_check(separation > 0.60 and separation < 1.05, "The synchronized moths keep clear of each other")
	moths.splash()
	for i in range(14):
		moths.advance(0.05, 20.0, true, true, true, false)
	_check(moths.paired(), "The frog's splash does not disturb the separate pool")
	moths.setup(main, still, lamp, roost)
	moths.advance(0.05, 12.0, true, true, true, true)
	_check(moths.visible_count() == 2 and not moths.paired(), "Moonfern holds both moths in daylight")
	var left: Transform3D = moths.roost_frame(0)
	var right: Transform3D = moths.roost_frame(1)
	var between := (right.origin - left.origin).normalized()
	var span := left.origin.distance_to(right.origin)
	_check(span > 0.36 and span < 0.46, "Separate leaflets hold the resting moths")
	_check(moths.point(0).distance_to(left.origin) < 0.001 and moths.point(1).distance_to(right.origin) < 0.001,
		"Both moths settle on their own leaflet")
	_check((left.basis * Vector3(0.0, 0.0, 1.0)).dot(between) > 0.85 and
		(right.basis * Vector3(0.0, 0.0, 1.0)).dot(-between) > 0.85,
		"The resting faces turn toward one another")
	var agents: Array = moths.get("_agents")
	var hinges: Array = agents[0]["hinges"]
	# The resting gesture now folds back over the abdomen with a small
	# downward roll. Check both mirrored wing axes in the body frame.
	for resident: Dictionary in agents:
		for index in 2:
			var pivot: Node3D = resident.hinges[index]
			var direction := pivot.basis * (Vector3.LEFT if index == 0 else Vector3.RIGHT)
			_check(absf(direction.x) < .40 and direction.z < -.85 and direction.y < -.18 and direction.y > -.33,
				"Folded wing has a narrow lateral span and slopes towards the tail")
	_check(absf((hinges[0] as Node3D).rotation.y) > 1.15, "Sleeping wings sweep over the tail")
	# Transform actual panel samples through each mirrored hinge and body.
	# The outer wing can be longer than the body-to-body separation.
	var panels: Array[Array] = [[], []]
	for resident_index in 2:
		var resident: Dictionary = agents[resident_index]
		var body: Node3D = resident["root"]
		for hinge_index in 2:
			var pivot: Node3D = resident["hinges"][hinge_index]
			var side := -1.0 if hinge_index == 0 else 1.0
			for part in 2:
				for u: float in [0.0, 0.25, 0.5, 0.75, 1.0]:
					for v: float in [0.0, 0.25, 0.5, 0.75, 1.0]:
						var p: Vector3 = moths._wing_point(part, u, v)
						panels[resident_index].append(body.transform * pivot.transform * Vector3(side * p.x, p.y, p.z))
	var clearance := INF
	for a: Vector3 in panels[0]:
		for b: Vector3 in panels[1]:
			clearance = minf(clearance, a.distance_to(b))
	_check(clearance > 0.20, "Folded wing tips clear the other moth's panels")
	var head: Node3D = agents[0]["head"]
	var feelers: Array = agents[0]["antennae"]
	_check(head.rotation.x > 0.20 and (feelers[0] as Node3D).rotation.x < -2.30, "The head and antennae tuck at rest")
	var panel: StandardMaterial3D = agents[0]["panel_mat"]
	_check(panel.vertex_color_is_srgb and panel.albedo_color.r < 1.0, "Folded panels retain a warm shaded edge")
	moths.advance(0.05, 12.0, true, true, true, false)
	_check(moths.visible_count() == 0 and not moths.point(0).is_finite(), "Without a roost, moths leave in daylight")
	moths.free()
	if failures == 0:
		print("PASS: Glen moonwings geometry and motion")
	quit(1 if failures else 0)
