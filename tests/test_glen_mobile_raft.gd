extends "res://tests/sandboxed_test.gd"
## The nursery stays over its water sample and keeps all attachments on the hull.

const RAFT := preload("res://features/hollow/glen/blooms/mobile_raft.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	if ok:
		print("PASS: ", message)
	else:
		failures += 1
		push_error("FAIL: " + message)


func _run() -> void:
	var raft := RAFT.new()
	# setup before mounting is also supported.
	raft.setup(1)
	var bank := Node3D.new()
	root.add_child(bank)
	bank.position = Vector3(8, 2, -4)
	bank.add_child(raft)
	raft.position = Vector3(1, 0, 2)
	var root_pose := raft.transform
	raft.present(Plane(Vector3.UP, 2.15), Vector3(0.1, 0, 0.2), 3.0,
		Vector3(0.8, 0, 3), Vector3(0.2, 0, 1))
	raft.advance(0.5)
	var hull := raft.get_node("RockingHull") as Node3D
	_check(absf(hull.global_position.y - 2.15) < 0.0001, "The leaf follows the world water plane")
	_check(raft.transform.is_equal_approx(root_pose), "Motion never changes the caller's travel transform")
	_check(raft.pot_count() == 1 and is_equal_approx(raft.plant_mount(0).basis.get_scale().x, 0.5),
		"The leaf carries one half-scale living bed")
	var first := raft.plant_mount(0)
	var perch := raft.rider_perch()
	var finger := raft.finger_point()
	_check(first.origin.is_finite() and perch.origin.is_finite() and finger.is_finite(),
		"The plant, perch and finger anchors are finite")
	_check(perch.origin.distance_to(first.origin) > 0.5, "The rider perch stays clear of the flower")
	_check(raft.respond("touch") and not raft.respond("unknown"), "A touch starts a small surface ring")
	raft.advance(0.1)
	_check((raft.get_node("ContactRipple") as MeshInstance3D).visible, "The contact ring is visible")
	raft.advance(2.0)
	_check(not (raft.get_node("ContactRipple") as MeshInstance3D).visible, "The contact ring fades away")

	raft.setup(2)
	_check(raft.pot_count() == 2 and raft.plant_mount(0).origin.distance_to(raft.plant_mount(1).origin) > 0.70,
		"The split reed raft holds two separate pots in tandem")
	var body := raft.get_node("RockingHull/LeafOrReeds") as MeshInstance3D
	var box := body.mesh.get_aabb()
	_check(box.size.x < 1.20 and box.size.z < 2.10, "The hull fits the narrow Reach channel")
	_check(raft.respond("land"), "A landing produces the stronger ripple")
	raft.advance(0.0)
	_check((raft.get_node("ContactRipple") as MeshInstance3D).visible, "A zero-time pose still displays a new ripple")
	var before := hull.transform
	raft.advance(NAN)
	raft.advance(-1.0)
	_check(hull.transform.is_equal_approx(before), "Invalid time steps leave the hull unchanged")
	var camera := raft.shot()
	_check((camera.eye as Vector3).is_finite() and (camera.aim as Vector3).is_finite(), "The camera frame is finite")
	bank.free()
	quit(1 if failures else 0)
