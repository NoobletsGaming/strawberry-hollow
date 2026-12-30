extends "res://tests/sandboxed_test.gd"
## World-space eyelet, water, stroke and narrow-channel checks for the tow pair.

const BEETLES := preload("res://features/hollow/glen/visitors/rain/rain_beetles.gd")
## A dummy renderer returns identity transforms for all MultiMesh queries.
## Retain the transforms sent to it and compare against the live renderer
## on representative strokes when running the same test with graphics.
class StrokeProbe extends BEETLES:
	var stroke := {}
	var cord := {}
	func _set_multi_world(node: MultiMeshInstance3D, index: int, frame: Transform3D) -> void:
		if node==_oars:
			stroke[index] = _world_to_local * frame
		elif node==_cords:
			cord[index] = _world_to_local * frame
		super(node,index,frame)

	func sent(node: MultiMeshInstance3D, index: int) -> Transform3D:
		return global_transform * (stroke[index] if node==_oars else cord[index])

var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 10:
			printerr("FAIL: " + detail)

func _point_segment(p: Vector3, a: Vector3, b: Vector3) -> float:
	var d := b - a
	var t := clampf((p - a).dot(d) / maxf(0.000000001, d.length_squared()), 0.0, 1.0)
	return p.distance_to(a + d * t)

func _run() -> void:
	var host := Node3D.new()
	host.position = Vector3(7.0, 4.0, -3.0)
	host.rotation.y = 0.71
	root.add_child(host)
	var pair := StrokeProbe.new()
	host.add_child(pair)
	pair.setup()
	var count := pair.get_child_count()
	pair.setup()
	_check(pair.get_child_count() == count and not pair.visible, "Setup is idempotent and hidden")
	_check(BEETLES._shells[0] != BEETLES._shells[1], "The two wing cases have distinct markings")
	var live := DisplayServer.get_name()!="headless"
	if live:
		await process_frame
		await RenderingServer.frame_post_draw
	var boat := Transform3D(Basis(Vector3.UP, -0.48) * Basis(Vector3.RIGHT, 0.035), Vector3(2.0, 4.013, -6.0))
	var water := 4.0
	var eyes: Array[Vector3] = [boat * Vector3(-0.024, 0.010, 0.295), boat * Vector3(0.024, 0.010, 0.295)]
	pair.pose(2.1, boat, eyes, 1.0, 1.0, Vector3.INF, true, 0.0, water)
	_check(pair.visible and pair._cords.visible, "Towing shows the pair and both cords")
	for i in range(2):
		var first: Transform3D = pair.sent(pair._cords, i * BEETLES.ROPE_STEPS)
		var last: Transform3D = pair.sent(pair._cords, (i + 1) * BEETLES.ROPE_STEPS - 1)
		var start := first.origin - first.basis.y * 0.5
		var end := last.origin + last.basis.y * 0.5
		_check(start.distance_to(eyes[i]) < 0.001, "Cord starts at the corresponding bow eyelet")
		_check(end.distance_to(pair.mark(i, "harness")) < 0.001, "Cord ends on the dorsal harness")
		_check(absf(pair.mark(i, "water").y - water) < 0.0001, "Body meets the specified water level")
		_check(pair.mark(i, "eye").is_finite() and pair.mark(i, "nose").is_finite(), "Face marks are available")
		var middle: Transform3D = pair.sent(pair._cords, i * BEETLES.ROPE_STEPS + 4)
		var chord_y := (eyes[i].y + pair.mark(i, "harness").y) * 0.5
		_check(middle.origin.y < chord_y and middle.origin.y >= water, "Cord sags toward the water")
	var sample: Vector3 = pair.mark(0, "harness")
	pair.pose(2.1, boat, eyes, 1.0, 1.0, Vector3.INF, false, 0.0, water)
	_check(not pair._cords.visible and pair.mark(0, "harness").distance_to(sample) < 0.0001,
		"Swimming preserves the pose with the cords hidden")
	var min_clear := INF
	var half_width := 0.0
	var inverse := boat.affine_inverse()
	for splay: float in [0.0, 0.5, 1.0]:
		for speed: float in [0.0, 0.5, 1.0]:
			for tick in range(101):
				pair.pose(float(tick) * 0.097, boat, eyes, speed, 1.0, Vector3.INF, true, splay, water)
				if live and tick in [0,23,68,100]:
					# Allow a full physics tick on both sides of the render
					# interpolation boundary before reading the held pose.
					await physics_frame
					await physics_frame
					await process_frame
					await RenderingServer.frame_post_draw
					for mesh: MultiMeshInstance3D in [pair._oars,pair._cords]:
						for item in mesh.multimesh.instance_count:
							var gpu := pair._multi_frame(mesh,item)
							var cpu := pair.sent(mesh,item)
							var diff := maxf(gpu.origin.distance_to(cpu.origin),maxf(gpu.basis.y.distance_to(cpu.basis.y),gpu.basis.z.distance_to(cpu.basis.z)))
							_check(diff<.0001,"Stroke splay %.1f speed %.1f tick %d mesh %s item %d delta %.7f"%[splay,speed,tick,mesh.name,item,diff])
				for j in range(8):
					var oar: Transform3D = pair.sent(pair._oars, j)
					_check(absf(oar.origin.y - water) < 0.006, "Every paddle meets the surface")
					_check(pair.bounds().has_point(oar * Vector3(0, 0, 0.030)), "Bounds cover each paddle")
					if splay == 0.0:
						var tip := inverse * (oar * Vector3(0, 0, 0.030))
						half_width = maxf(half_width, absf(tip.x))
				for a in range(4):
					var fa: Transform3D = pair.sent(pair._oars, a)
					for b in range(4, 8):
						var fb: Transform3D = pair.sent(pair._oars, b)
						for k in range(7):
							var p := fa * Vector3(0, 0, 0.030 * float(k) / 6.0)
							min_clear = minf(min_clear, _point_segment(p, fb.origin, fb * Vector3(0, 0, 0.030)))
	_check(min_clear > 0.020, "The beetles' inside paddles do not cross")
	_check(half_width < 0.230, "The narrow formation fits the channel")
	pair.finish()
	_check(not pair.visible and not pair.mark(0, "harness").is_finite(), "Finish clears the visual marks")
	host.free()
	print("RAIN TOW ",checks," checks, ",failures," failures, live ",live)
	if failures == 0:
		print("PASS: Glen rain beetles, paddle clearance %.3f m, half-width %.3f m" % [min_clear, half_width])
	quit(1 if failures else 0)
