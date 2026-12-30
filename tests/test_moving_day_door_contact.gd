extends "res://tests/sandboxed_test.gd"
## The landing stays visible beside Dad while both hands meet.

const OPEN := preload("res://levels/act_i/opening.tscn")
const EXIT := preload("res://features/act_opening/ride_exit.gd")
const PALM := preload("res://features/character/chibi_pose_preset.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + label)

## Find the lowest posed shoe vertices influenced by each foot. The rig's
## toe marker is a hand-authored ball-contact point, not the sole surface.
func _soles(dad) -> Dictionary:
	var lowest := {"l": Vector3(INF, INF, INF), "r": Vector3(INF, INF, INF)}
	var rig: Skeleton3D = dad.skeleton
	for node in dad.actor.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		if part == null or part.mesh == null or part.skin == null:
			continue
		var skin := part.skin
		var binds: Array[Transform3D] = []
		var sides: Array[String] = []
		for bind in skin.get_bind_count():
			var bone := rig.find_bone(String(skin.get_bind_name(bind)))
			if bone < 0:
				bone = skin.get_bind_bone(bind)
			binds.append(rig.get_bone_global_pose(bone) * skin.get_bind_pose(bind)
				if bone >= 0 and bone < rig.get_bone_count() else Transform3D.IDENTITY)
			var name := String(rig.get_bone_name(bone)).to_lower().replace("_", "").replace(".", "") if bone >= 0 and bone < rig.get_bone_count() else ""
			sides.append("l" if name == "footl" else ("r" if name == "footr" else ""))
		for surface in part.mesh.get_surface_count():
			var arrays := part.mesh.surface_get_arrays(surface)
			if not (arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array
					and arrays[Mesh.ARRAY_BONES] is PackedInt32Array
					and arrays[Mesh.ARRAY_WEIGHTS] is PackedFloat32Array):
				continue
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			if vertices.is_empty():
				continue
			var stride := roundi(float(bones.size()) / vertices.size())
			if stride != 4 and stride != 8:
				continue
			for vertex in vertices.size():
				var point := Vector3.ZERO
				var total := 0.0
				var foot_weight := 0.0
				var side := ""
				for slot in range(vertex * stride, (vertex + 1) * stride):
					var bind := bones[slot]
					var weight := weights[slot]
					if weight <= 0.0 or bind < 0 or bind >= binds.size():
						continue
					point += (binds[bind] * vertices[vertex]) * weight
					total += weight
					if not sides[bind].is_empty() and weight > foot_weight:
						foot_weight = weight
						side = sides[bind]
				if total <= 0.0 or foot_weight < 0.6 or side.is_empty():
					continue
				var world := rig.global_transform * (point / total)
				var previous: Vector3 = lowest[side]
				if world.y < previous.y:
					lowest[side] = world
	return lowest

func _run() -> void:
	var opening = OPEN.instantiate()
	opening.automatic = false
	root.add_child(opening)
	opening._on_ride_finished()
	var stage = opening.stage
	var exit = stage.ride_exit
	var car: Node3D = stage.car
	var last := 0.0
	for t: float in [1.20, 1.66, 1.84, 2.02, 2.20, 2.35, 2.45, 2.80, 3.08]:
		opening.advance(t - last)
		last = t
		var child: Dictionary = exit.sample(car, t)
		var rig: Skeleton3D = opening.player_skeleton()
		var dad = stage.father_rig
		if t >= 1.66 and t <= 2.20:
			var hand := rig.find_bone("hand_l")
			var palm := rig.global_transform * rig.get_bone_global_pose(hand) * PALM.station_palm_offset(rig, &"hand_l").origin
			var child_error := palm.distance_to(child.grip)
			var dad_error: float = dad.socket("r").origin.distance_to(child.grip)
			print("DOOR HANDS t=", t, " child=", child_error, " dad=", dad_error)
			_check(child_error < 0.075 and dad_error < 0.075, "The helping hands meet at %.2fs" % t)
		if t == 2.20 or t == 2.35 or t == 2.45:
			var cam := opening.get_node("SequenceCamera") as Camera3D
			var head := rig.find_bone("head")
			var face: Vector3 = rig.global_transform * rig.get_bone_global_pose(head) * Vector3(0, 0.18, 0.12)
			var chest: Vector3 = dad.skeleton.to_global(dad._pose("chest").origin)
			var closest := Geometry3D.get_closest_point_to_segment(chest, cam.global_position, face)
			var clearance := chest.distance_to(closest)
			var old_eye := car.to_global(Vector3(2.85, 1.48, 2.45).lerp(Vector3(2.45, 1.58, 2.50), smoothstep(0.0, 2.8, t)))
			var old_closest := Geometry3D.get_closest_point_to_segment(chest, old_eye, face)
			print("DOOR VIEW t=", t, " face=", face, " chest=", chest,
				" new_ray=", clearance, " old_ray=", chest.distance_to(old_closest))
			_check(clearance > 0.20, "Dad's chest leaves the landing visible at %.2fs" % t)
		if t == 2.35:
			var floor_y := car.to_global(Vector3(0, EXIT.OUT.y, 0)).y
			_check(absf(opening.runner.global_position.y - floor_y) < 0.035, "Chibi lands on the driveway")
			var soles := _soles(dad)
			for side: String in ["l", "r"]:
				var toe: Vector3 = dad.toe(side)
				var sole: Vector3 = soles[side]
				print("DOOR SOLE side=", side, " sole=", sole, " floor=", floor_y,
					" clearance=", sole.y - floor_y, " toe_marker=", toe)
				_check(sole.is_finite() and absf(sole.y - floor_y) < 0.075,
					"Dad's %s shoe stays on the driveway" % side)
		if t == 3.08:
			_check(is_zero_approx(exit.door.hinge.rotation.y), "The door closes on its original clock")
	opening.queue_free()
	await opening.tree_exited
	await process_frame
	print("MOVING_DAY_DOOR_CONTACT ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(1 if failures else 0)
