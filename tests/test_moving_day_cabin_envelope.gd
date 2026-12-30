extends "res://tests/sandboxed_test.gd"
## Check posed, visible head surfaces against the hatchback's curved roof.
## The travelling passenger and the playable runner are separate instances.

const RIDE := preload("res://features/act_opening/ride.gd")
const ROUTE := preload("res://levels/act_i/ride_route.gd")
const OPEN := preload("res://levels/act_i/opening.tscn")
const CAR := preload("res://levels/act_i/sunlit_hollow/motorcar.gd")
const OUTFIT := preload("res://features/act_opening/chibi_outfit.gd")
const CELL := 0.10
const ROOF_MIN_Y := 1.60
const SKIN_CELL := 0.08
const TOLERANCE := 0.004

var failures := 0
var roof := {}

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + label)

## Index the actual outer roof triangles in the chassis X/Z plane. Side glass,
## the open door and low body panels are not horizontal roof surfaces.
func _index_roof(mesh: Mesh) -> void:
	roof.clear()
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for i in range(0, indices.size(), 3):
		var a := vertices[indices[i]]
		var b := vertices[indices[i + 1]]
		var c := vertices[indices[i + 2]]
		if minf(a.y, minf(b.y, c.y)) < ROOF_MIN_Y:
			continue
		var normal := (b - a).cross(c - a)
		if normal.length_squared() < 0.00000001 or absf(normal.normalized().y) < 0.72:
			continue
		var lo_x := floori(minf(a.x, minf(b.x, c.x)) / CELL)
		var hi_x := floori(maxf(a.x, maxf(b.x, c.x)) / CELL)
		var lo_z := floori(minf(a.z, minf(b.z, c.z)) / CELL)
		var hi_z := floori(maxf(a.z, maxf(b.z, c.z)) / CELL)
		for x in range(lo_x, hi_x + 1):
			for z in range(lo_z, hi_z + 1):
				var cell := Vector2i(x, z)
				if not roof.has(cell):
					roof[cell] = []
				roof[cell].append([a, b, c])
	_check(not roof.is_empty(), "The actual roof has sampled triangles")

func _roof_height(point: Vector3) -> float:
	var cell := Vector2i(floori(point.x / CELL), floori(point.z / CELL))
	if not roof.has(cell):
		return INF
	var result := INF
	var p := Vector2(point.x, point.z)
	for triangle: Array in roof[cell]:
		var a: Vector3 = triangle[0]
		var b: Vector3 = triangle[1]
		var c: Vector3 = triangle[2]
		var origin := Vector2(a.x, a.z)
		var u := Vector2(b.x, b.z) - origin
		var v := Vector2(c.x, c.z) - origin
		var q := p - origin
		var denom := u.cross(v)
		if absf(denom) < 0.00000001:
			continue
		var s := q.cross(v) / denom
		var t := u.cross(q) / denom
		if s >= -0.0001 and t >= -0.0001 and s + t <= 1.0001:
			result = minf(result, a.y + s * (b.y - a.y) + t * (c.y - a.y))
	return result

func _head_bone(rig: Skeleton3D, bone: int) -> bool:
	while bone >= 0 and bone < rig.get_bone_count():
		var label := String(rig.get_bone_name(bone)).to_lower().replace("_", "").replace(".", "")
		if label == "head" or label.begins_with("neck") or label.begins_with("ahoge"):
			return true
		bone = rig.get_bone_parent(bone)
	return false

## Group vertices into small boxes in mesh space. Each bind gets its own box
## containing every vertex it influences. A posed vertex is a weighted average
## of points in those transformed boxes, so their maximum Y is a safe bound.
func _skin_groups(vertices: PackedVector3Array, bones: PackedInt32Array,
		weights: PackedFloat32Array, stride: int, selected: PackedInt32Array) -> Array:
	var groups := {}
	for vertex: int in selected:
		var p := vertices[vertex]
		var key := Vector3i(floori(p.x / SKIN_CELL), floori(p.y / SKIN_CELL), floori(p.z / SKIN_CELL))
		if not groups.has(key):
			groups[key] = {"vertices": [], "boxes": {}}
		var group: Dictionary = groups[key]
		var members: Array = group.vertices
		var boxes: Dictionary = group.boxes
		members.append(vertex)
		for slot in range(vertex * stride, (vertex + 1) * stride):
			var bind := bones[slot]
			if bind < 0 or weights[slot] <= 0.0:
				continue
			if boxes.has(bind):
				var box: AABB = boxes[bind]
				boxes[bind] = box.expand(p)
			else:
				boxes[bind] = AABB(p, Vector3.ZERO)
	return groups.values()

func _max_y(transform: Transform3D, box: AABB) -> float:
	var low := box.position
	var high := box.end
	var b := transform.basis
	var corner := Vector3(high.x if b.x.y >= 0.0 else low.x,
		high.y if b.y.y >= 0.0 else low.y, high.z if b.z.y >= 0.0 else low.z)
	return (transform * corner).y

## Retain the actual imported skin weights and bind poses. No visual or physics
## nodes are modified by the measurement.
func _head_surfaces(actor: Node3D, rig: Skeleton3D) -> Array:
	var result := []
	for node in actor.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		if not part or not part.mesh or not part.skin or not part.is_visible_in_tree() or part.layers == 0:
			continue
		var skin := part.skin
		var bone_ids := PackedInt32Array()
		var bind_poses: Array[Transform3D] = []
		var head_binds := PackedByteArray()
		for bind in skin.get_bind_count():
			var bone := rig.find_bone(String(skin.get_bind_name(bind)))
			if bone < 0:
				bone = skin.get_bind_bone(bind)
			bone_ids.append(bone)
			bind_poses.append(skin.get_bind_pose(bind))
			head_binds.append(1 if _head_bone(rig, bone) else 0)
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
			var selected := PackedInt32Array()
			for vertex in vertices.size():
				for slot in range(vertex * stride, (vertex + 1) * stride):
					var bind := bones[slot]
					if bind >= 0 and bind < head_binds.size() and head_binds[bind] and weights[slot] > 0.01:
						selected.append(vertex)
						break
			if not selected.is_empty():
				result.append({"vertices": vertices, "bones": bones, "weights": weights,
					"stride": stride, "groups": _skin_groups(vertices, bones, weights, stride, selected),
					"bone_ids": bone_ids, "bind_poses": bind_poses})
	return result

func _measure(rig: Skeleton3D, surfaces: Array, to_car: Transform3D, report: Dictionary, t: float) -> void:
	var poses: Array[Transform3D] = []
	for bone in rig.get_bone_count():
		poses.append(rig.get_bone_global_pose(bone))
	for surface: Dictionary in surfaces:
		var vertices: PackedVector3Array = surface.vertices
		var bones: PackedInt32Array = surface.bones
		var weights: PackedFloat32Array = surface.weights
		var bone_ids: PackedInt32Array = surface.bone_ids
		var bind_poses: Array[Transform3D] = surface.bind_poses
		var stride: int = surface.stride
		var transforms: Array[Transform3D] = []
		for bind in bone_ids.size():
			var bone := bone_ids[bind]
			transforms.append(to_car * poses[bone] * bind_poses[bind]
				if bone >= 0 and bone < poses.size() else Transform3D.IDENTITY)
		for group: Dictionary in surface.groups:
			var boxes: Dictionary = group.boxes
			var upper := -INF
			for bind: int in boxes:
				if bind < transforms.size():
					upper = maxf(upper, _max_y(transforms[bind], boxes[bind]))
			# All indexed roof triangles are at or above ROOF_MIN_Y. This
			# group cannot improve the measured gap if its upper bound is lower.
			if upper < ROOF_MIN_Y - float(report.gap) - 0.0001:
				continue
			for vertex: int in group.vertices:
				var point := Vector3.ZERO
				var total := 0.0
				for slot in range(vertex * stride, (vertex + 1) * stride):
					var bind := bones[slot]
					var weight := weights[slot]
					if weight <= 0.0 or bind < 0 or bind >= transforms.size():
						continue
					point += (transforms[bind] * vertices[vertex]) * weight
					total += weight
				if total <= 0.0:
					continue
				point /= total
				if point.y < ROOF_MIN_Y - float(report.gap) - 0.0001:
					continue
				var height := _roof_height(point)
				if not is_finite(height):
					continue
				report.samples += 1
				var gap := height - point.y
				if gap < float(report.gap):
					report.gap = gap
					report.t = t
					report.point = point

func _report(name: String, report: Dictionary) -> void:
	print("CABIN ROOF ", name, " samples=", report.samples, " minimum_gap=", report.gap,
		" at=", report.t, " chassis_point=", report.point)
	_check(int(report.samples) > 0, name + " has visible skinned head vertices under the roof")
	_check(float(report.gap) >= -TOLERANCE, name + " does not protrude through the outer roof")

func _new_report() -> Dictionary:
	return {"samples": 0, "gap": INF, "t": -1.0, "point": Vector3.ZERO}

func _no_goggles(actor: Node3D, label: String) -> void:
	var goggles := OUTFIT.parts_for(actor, OUTFIT.GOGGLES)
	_check(not goggles.is_empty(), label + " has identifiable native goggles")
	for part in goggles:
		var mesh := part as MeshInstance3D
		_check(not mesh.is_visible_in_tree() or mesh.layers == 0, label + " goggles are stowed")

func _run() -> void:
	var source := CAR.new().load_model()
	_check(source != null, "The family car mesh loads")
	if source == null:
		quit(1)
		return
	_index_roof(source)
	var ride := RIDE.new()
	ride.automatic = false
	ride.route_curve = ROUTE.make_curve()
	root.add_child(ride)
	var actors: Array[Node3D] = [ride._chibi, ride.mother.actor, ride.father.actor]
	var rigs: Array[Skeleton3D] = [ride._chibi.get_meta("rig") as Skeleton3D,
		ride.mother.skeleton, ride.father.skeleton]
	var surfaces := []
	var reports := [_new_report(), _new_report(), _new_report()]
	for i in actors.size():
		_check(is_instance_valid(actors[i]) and is_instance_valid(rigs[i]), "Rider %d is mounted" % i)
		if not is_instance_valid(actors[i]) or not is_instance_valid(rigs[i]):
			quit(1)
			return
		surfaces.append(_head_surfaces(actors[i], rigs[i]))
		_check(not surfaces[i].is_empty(), "Rider %d has visible skinned head surfaces" % i)
	_no_goggles(actors[0], "Travelling Chibi")
	for frame in 101:
		if frame > 0:
			ride.advance(0.5)
		# The seat modifier runs after animation in play. Match that ordering.
		rigs[0].reset_bone_poses()
		ride.apply_child_pose(rigs[0])
		for i in actors.size():
			var to_car := ride.car_frame.affine_inverse() * rigs[i].global_transform
			_measure(rigs[i], surfaces[i], to_car, reports[i], frame * 0.5)
	for i in actors.size():
		_report(["ride Chibi", "ride Mum", "ride Dad"][i], reports[i])
	_check(float(reports[0].gap) >= 0.10, "Chibi has space for her tuft even when she looks up")
	ride.queue_free()
	await process_frame
	var opening = OPEN.instantiate()
	opening.automatic = false
	root.add_child(opening)
	opening._on_ride_finished()
	var stage = opening.stage
	var car: Node3D = stage.car
	var body := car.get_node_or_null("FamilyHatchback") as MeshInstance3D
	_check(body != null and body.mesh != null, "The parked car has its actual fixed roof")
	if body == null or body.mesh == null:
		opening.queue_free()
		quit(1)
		return
	_index_roof(body.mesh)
	var runner := opening.runner as Node3D
	var rig := opening.player_skeleton() as Skeleton3D
	_check(rig != null, "The actual playable runner has a rig")
	if rig == null:
		opening.queue_free()
		quit(1)
		return
	var runner_surfaces := _head_surfaces(runner, rig)
	_check(not runner_surfaces.is_empty(), "The playable runner has visible skinned head surfaces")
	var exit_report := _new_report()
	# Exercise the actual opening clock, including the change back to full size.
	var last := 0.0
	for frame in range(63):
		var t := frame * 0.05
		if t > last:
			opening.advance(t - last)
		last = t
		if frame == 0:
			_no_goggles(runner, "Playable Chibi at the seat")
		_measure(rig, runner_surfaces, car.global_transform.affine_inverse() * rig.global_transform,
			exit_report, t)
	_report("playable Chibi during exit", exit_report)
	_check(float(exit_report.gap) >= 0.06, "She stays below the roof through the change back to walking size")
	opening.queue_free()
	await process_frame
	print("MOVING DAY CABIN ENVELOPE ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(1 if failures else 0)
