extends "res://tests/sandboxed_test.gd"
## Pot transfer frames and authored relief stay independent of ferry motion.

const ART := preload("res://features/hollow/glen/blooms/raft_craft.gd")
const RAFT := preload("res://features/hollow/glen/blooms/mobile_raft.gd")
const NURSERY := preload("res://features/hollow/glen/blooms/nursery_craft.gd")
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
	_check(raft.pot_node(0) == null, "An unbuilt ferry has no pot node")
	root.add_child(raft)
	for count: int in [1, 2, 1]:
		raft.setup(count)
		for i in count:
			var pot: MeshInstance3D = raft.pot_node(i)
			var plant: Transform3D = raft.plant_mount(i)
			var hull: Node3D = raft.get_node("RockingHull")
			_check(pot != null and pot.visible and pot.mesh != null,
				"Pot %d on the %d-pot ferry is a separate piece" % [i, count])
			var soil: Vector3 = hull.transform * (pot.position + Vector3.UP * 0.165)
			_check(soil.distance_to(plant.origin) < 0.0001, "The plant sits on its original soil frame")
		_check(raft.pot_node(count) == null, "Out-of-range pots cannot be transferred")
		var first: MeshInstance3D = raft.pot_node(0)
		first.hide()
		_check(not first.visible, "A pot can be hidden during a transfer")
		first.show()
		if count == 2:
			_check(first.mesh == raft.pot_node(1).mesh, "The two pots share geometry")
	var valid := true
	for i in 9:
		for j in 12:
			var p := ART._earth(float(i) / 8.0, TAU * float(j) / 12.0)
			valid = valid and p.is_finite() and p.y >= 0.157 and p.y <= 0.170
	_check(valid, "The irregular soil remains below the rolled lip")
	for i in 3:
		var centre: Vector3 = NURSERY.centre(i)
		_check(centre.is_finite() and is_equal_approx(centre.y, 0.149),
			"Nursery thumbprint %d retains its plant mount" % i)
	raft.free()
	quit(1 if failures else 0)
