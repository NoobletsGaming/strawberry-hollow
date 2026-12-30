extends "res://tests/sandboxed_test.gd"
## The six resting feet fit on the woven landing leaf, clear of the flag.

const RAFT := preload("res://features/hollow/glen/blooms/raft_craft.gd")
const FLAG := preload("res://features/hollow/glen/blooms/river_flag.gd")
const GUIDE := preload("res://features/hollow/glen/visitors/reed/river_guide.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + detail)

func _run() -> void:
	var guide := GUIDE.new()
	root.add_child(guide)
	guide.setup()
	var frame: Transform3D = RAFT.perch()
	var hull: ArrayMesh = RAFT.hull(1)
	var vertices: PackedVector3Array = hull.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for foot: Vector3 in guide.feet():
		for toe: float in [-0.0026, 0.0, 0.0026]:
			var x := foot.x + toe
			var z := foot.z - absf(toe) / 0.0026 * 0.0015
			var t := (z + 0.064) / 0.174
			_check(t > 0.0 and t < 1.0 and absf(x - RAFT._landing_axis(t)) < RAFT._landing_half(t),
				"Every toe is inside the leaf")
			_check(absf(RAFT._landing_height(x, z)) < 0.0001, "Every toe meets the level centre")
		var contact := frame * Vector3(foot.x, 0.0, foot.z)
		var closest := INF
		for vertex: Vector3 in vertices:
			closest = minf(closest, contact.distance_to(vertex))
		_check(closest < 0.008, "The emitted hull contains the leaf under each foot")
	var top: Vector3 = RAFT._landing_point(0.0, 0.5)
	var bottom: Vector3 = RAFT._landing_point(0.0, 0.5, true)
	_check(absf(top.y - bottom.y - 0.0025) < 0.0001, "The leaf has a thick underside")
	var guide_box := frame * AABB(Vector3(-0.225, -0.02, -0.18), Vector3(0.45, 0.15, 0.32))
	var flag_box: AABB = FLAG._flag().get_aabb().merge(FLAG._mast().get_aabb()).grow(0.018)
	for count in [1, 2]:
		var mounted: AABB = FLAG.mount(count) * flag_box
		_check(guide_box.position.x - mounted.end.x > 0.18, "The guide clears the wind-blown flag")
	guide.free()
	if failures == 0:
		print("PASS: Glen reed seat contact and flag clearance")
	quit(1 if failures else 0)
