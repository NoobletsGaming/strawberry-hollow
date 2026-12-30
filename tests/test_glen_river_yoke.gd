extends "res://tests/sandboxed_test.gd"
## Pot clearance, palm contact and modifier lifetime for the portable nursery.

const YOKE := preload("res://features/hollow/glen/river_yoke.gd")
var failures := 0

class TurnStub extends Node:
	func _turn(_rig: Skeleton3D, _bone: String, _axis: Vector3, _angle: float) -> void:
		pass

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + detail)

func _run() -> void:
	var yoke := YOKE.new()
	root.add_child(yoke)
	_check(not yoke.begin(null, null), "A missing carrier cannot bind")
	yoke.setup(1)
	var first: Node3D = yoke.pot_node(0)
	_check(yoke.pot_count() == 1 and first != null and yoke.pot_node(1) == null, "One removable pot is ready")
	var single: Transform3D = yoke.pot_mount(0)
	_check(absf(single.basis.get_scale().x - YOKE.POT_SCALE) < 0.0001, "Pot uses the raft pottery scale")
	_check(yoke.plant_mount(0).origin.distance_to(single * (Vector3.UP * YOKE.SOIL_LEVEL)) < 0.0001,
		"The living cutting begins at the pot's soil")
	yoke.pots(2)
	_check(yoke.pot_count() == 2 and yoke.pot_node(0) == first, "Changing count retains the pot nodes")
	var a := yoke.pot_mount(0) * (first.get_node("CoirLinedPot") as MeshInstance3D).mesh.get_aabb()
	var second := yoke.pot_node(1)
	var b := yoke.pot_mount(1) * (second.get_node("CoirLinedPot") as MeshInstance3D).mesh.get_aabb()
	_check(a.end.x + 0.002 < b.position.x, "The two pots do not overlap")
	var tray := (yoke.get_node("BoundTwigTray") as MeshInstance3D).mesh.get_aabb()
	_check(a.position.x > tray.position.x and b.end.x < tray.end.x and
		a.position.z > tray.position.z and a.end.z < tray.end.z, "Both pots fit inside the tray")
	var palms: Array[Vector3] = yoke.palm_points()
	_check(palms.size() == 2 and palms[0].x < 0.0 and palms[1].x > 0.0, "Right and left palm order is stable")
	for palm: Vector3 in palms:
		_check(absf(absf(palm.x) - YOKE.PALM_X) < 0.0001 and
			absf(palm.y + 0.035) < 0.002 and absf(palm.z - YOKE.PALM_Z) < 0.0001,
			"Each palm meets an underside pad")
	for i in range(2):
		var plant: Transform3D = yoke.plant_mount(i, 4.0)
		_check(absf(plant.basis.get_scale().x - YOKE.MAX_PLANT_SCALE) < 0.0001, "Display size is clamped")
		# The conservative flower envelope stays ahead of the face when held
		# at the same shoulder offset as the shared carried.gd modifier.
		var forward := 0.243 - YOKE.PALM_Z + plant.origin.z - 0.72 * YOKE.MAX_PLANT_SCALE
		_check(forward > 0.13, "The flower envelope clears the carrier's face")
	var rig := Skeleton3D.new()
	root.add_child(rig)
	for bone: String in ["upperarm_l", "lowerarm_l", "hand_l", "upperarm_r", "lowerarm_r", "hand_r"]:
		rig.add_bone(bone)
	var meeting := TurnStub.new()
	_check(yoke.begin(rig, meeting, 2), "A valid rig binds the shared carry modifier")
	var hands = yoke._hands
	_check(yoke.begin(rig, meeting, 2) and yoke._hands == hands, "Repeated begin does not duplicate modifiers")
	_check(yoke.held(0.10) and hands.active and hands.strength > 0.0, "Holding engages the hands")
	yoke.stow()
	_check(not yoke.visible and not hands.active and hands.strength == 0.0, "Stowing releases the pose")
	yoke.end()
	_check(yoke._hands == null and not yoke.held(0.10), "Ending detaches the modifier")
	yoke.free()
	rig.free()
	meeting.free()
	if failures == 0:
		print("PASS: Glen river yoke clearance and hands")
	quit(1 if failures else 0)
