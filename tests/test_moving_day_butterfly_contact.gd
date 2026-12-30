extends "res://tests/sandboxed_test.gd"
## Measure the actual skinned trainer soles against the playable terrain.
## The face and shoulder acting are tested separately in the pose tests.

const OPEN := preload("res://levels/act_i/opening.tscn")
const GESTURE := preload("res://features/character/finishes/butterfly_pose.gd")
const OUTFIT := preload("res://features/act_opening/chibi_outfit.gd")
const POSE := preload("res://features/character/chibi_pose_preset.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	if ok:
		print("PASS: ", label)
	else:
		failures += 1
		push_error("FAIL: " + label)

## Skin binds transform mesh vertices into each influencing bone's space.
## Work on the actual sole surface so changes to the imported shoe are caught.
func _soles(actor: Node3D, rig: Skeleton3D) -> Dictionary:
	var lowest := {"_l": Vector3(INF, INF, INF), "_r": Vector3(INF, INF, INF)}
	for node in actor.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		if part == null or part.mesh == null or part.skin == null or not part.visible:
			continue
		if not "everyday soles" in String(part.name).to_lower():
			continue
		var skin := part.skin
		var binds: Array[Transform3D] = []
		for bind in skin.get_bind_count():
			var bone := rig.find_bone(String(skin.get_bind_name(bind)))
			if bone < 0: bone = skin.get_bind_bone(bind)
			binds.append(rig.get_bone_global_pose(bone) * skin.get_bind_pose(bind)
				if bone >= 0 and bone < rig.get_bone_count() else Transform3D.IDENTITY)
		for surface in part.mesh.get_surface_count():
			var arrays := part.mesh.surface_get_arrays(surface)
			if not (arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array
					and arrays[Mesh.ARRAY_BONES] is PackedInt32Array
					and arrays[Mesh.ARRAY_WEIGHTS] is PackedFloat32Array): continue
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			if vertices.is_empty(): continue
			var stride := roundi(float(bones.size()) / vertices.size())
			if stride != 4 and stride != 8: continue
			for vertex in vertices.size():
				var point := Vector3.ZERO
				var total := 0.
				for slot in range(vertex * stride, (vertex + 1) * stride):
					var bind := bones[slot]
					var weight := weights[slot]
					if weight <= 0. or bind < 0 or bind >= binds.size(): continue
					point += (binds[bind] * vertices[vertex]) * weight
					total += weight
				if total <= 0.: continue
				point /= total
				var side := "_l" if point.x >= 0. else "_r"
				var world := rig.global_transform * point
				var previous: Vector3 = lowest[side]
				if world.y < previous.y: lowest[side] = world
	return lowest

func _floor(scene: Node3D, actor: Node3D, point: Vector3) -> float:
	var query := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 2., point - Vector3.UP * 2., 1)
	if actor is CollisionObject3D:
		var excluded: Array[RID] = [actor.get_rid()]
		query.exclude = excluded
	var hit := scene.get_world_3d().direct_space_state.intersect_ray(query)
	return (hit.position as Vector3).y if not hit.is_empty() else NAN

func _run() -> void:
	var scene = OPEN.instantiate()
	scene.automatic = false
	root.add_child(scene)
	scene._on_ride_finished()
	scene._change_phase(&"departed")
	scene._enable_runner()
	var ground = scene.get_node("Terrain")
	var start := Vector3(61.8, 0., 5.)
	var height: float = ground.data.get_height(start)
	if not is_finite(height): height = 0.
	start.y = height
	scene.set_player_position(start)
	scene.runner.rotation.y = PI
	OUTFIT.set_parts_visible(OUTFIT.parts_for(scene.runner, OUTFIT.TRAINERS), true)
	await physics_frame
	await physics_frame
	var rig: Skeleton3D = scene.player_skeleton()
	if rig == null:
		_check(false, "The live runner has a skeleton")
	else:
		for time: float in [1.30, 2.65]:
			rig.reset_bone_poses()
			GESTURE.apply(rig, time, rig.global_transform * Vector3(0., .9, .55), 0.)
			if time < 2.:
				var head := rig.get_bone_global_pose(rig.find_bone("head")).origin
				var palms: Array[Vector3] = []
				for side: String in ["_l", "_r"]:
					var hand := rig.find_bone("hand" + side)
					var offset := POSE.station_palm_offset(rig, StringName("hand" + side))
					palms.append((rig.get_bone_global_pose(hand) * offset).origin)
				_check(palms[0].y > palms[1].y + .035 and palms[0].y < head.y + .015,
					"The staggered hands leave her face and the visitor visible")
			var soles := _soles(scene.runner, rig)
			for side: String in ["_l", "_r"]:
				var sole: Vector3 = soles[side]
				if not sole.is_finite():
					_check(false, "The skinned trainer sole exists for " + side)
					continue
				var floor := _floor(scene, scene.runner, sole)
				var clearance := sole.y - floor
				print("BUTTERFLY SOLE time=", time, " side=", side, " point=", sole,
					" terrain=", floor, " clearance=", clearance)
				_check(is_finite(clearance) and absf(clearance) < .075,
					"The " + side + " sole remains close to the terrain at " + str(time))
			if time > 2.:
				var front := rig.find_bone("foot_l")
				var front_rest := rig.get_bone_global_rest(front)
				var front_pose := rig.get_bone_global_pose(front) * front_rest.affine_inverse()
				var front_heel := front_pose * Vector3(front_rest.origin.x, 0., POSE.SOLE_HEEL_Z)
				var front_toe := front_pose * Vector3(front_rest.origin.x, 0., POSE.SOLE_TOE_Z)
				_check(absf(front_heel.y - front_toe.y) < .015, "The supporting sole lies flat")
				var foot := rig.find_bone("foot_r")
				var rest := rig.get_bone_global_rest(foot)
				var pose := rig.get_bone_global_pose(foot) * rest.affine_inverse()
				var heel := pose * Vector3(rest.origin.x, 0., POSE.SOLE_HEEL_Z)
				var toe := pose * Vector3(rest.origin.x, 0., POSE.SOLE_TOE_Z)
				_check(heel.y > toe.y + .075, "The rear heel rises while the toe bears weight")
	scene.queue_free()
	await scene.tree_exited
	await process_frame
	print("MOVING DAY BUTTERFLY CONTACT ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
