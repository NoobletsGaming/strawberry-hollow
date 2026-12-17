extends RefCounted
## Samples the actual skinned mesh in skeleton space for diagnostic clearances.
## Samples exclude unskinned accessories and use the imported bind transforms.

const MAX_SAMPLES_PER_REGION := 160
var _skeleton: Skeleton3D
var _regions: Dictionary = {}
var _bones: Array[int] = []
var rest_error_max_m := 0.0


func bind(skeleton: Skeleton3D) -> void:
	_skeleton = skeleton
	_regions.clear()
	_bones.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 243
	var seen: Dictionary = {}
	for child in skeleton.get_children():
		var instance := child as MeshInstance3D
		if instance == null or instance.mesh == null or instance.skin == null or not instance.is_visible_in_tree():
			continue
		var skin := instance.skin
		var binds: Array[Dictionary] = []
		for i in skin.get_bind_count():
			var bone := skeleton.find_bone(String(skin.get_bind_name(i)))
			if bone < 0:
				bone = skin.get_bind_bone(i)
			if bone >= 0 and not _bones.has(bone):
				_bones.append(bone)
			binds.append({"bone": bone, "pose": skin.get_bind_pose(i)})
		for surface in instance.mesh.get_surface_count():
			var arrays := instance.mesh.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var indices: Variant = arrays[Mesh.ARRAY_BONES]
			var weights: Variant = arrays[Mesh.ARRAY_WEIGHTS]
			if indices == null or weights == null or vertices.is_empty():
				continue
			var stride := int(indices.size() / vertices.size())
			if stride != 4 and stride != 8:
				continue
			for vertex_index in vertices.size():
				var best := -1
				var best_weight := 0.0
				for k in stride:
					var at := vertex_index * stride + k
					if weights[at] > best_weight:
						best_weight = weights[at]
						best = int(indices[at])
				if best < 0 or best >= binds.size():
					continue
				var bone_index: int = binds[best].bone
				if bone_index < 0:
					continue
				var region := _region(String(skeleton.get_bone_name(bone_index)), vertices[vertex_index])
				if region.is_empty():
					continue
				var influences: Array[Dictionary] = []
				for k in stride:
					var at := vertex_index * stride + k
					var bind_index := int(indices[at])
					var weight := float(weights[at])
					if weight <= 0.0001 or bind_index >= binds.size():
						continue
					var entry := binds[bind_index]
					var bone: int = entry.bone
					if bone >= 0:
						influences.append({"bone": bone, "point": (entry.pose as Transform3D) * vertices[vertex_index],
							"weight": weight})
				if influences.is_empty():
					continue
				var count := int(seen.get(region, 0)) + 1
				seen[region] = count
				if count <= 16:
					var rest_point := Vector3.ZERO
					var rest_weight := 0.0
					for influence: Dictionary in influences:
						var w: float = influence.weight
						rest_point += (skeleton.get_bone_global_rest(influence.bone) * (influence.point as Vector3)) * w
						rest_weight += w
					if rest_weight > 0.0:
						rest_error_max_m = maxf(rest_error_max_m, (rest_point / rest_weight).distance_to(vertices[vertex_index]))
				if not _regions.has(region):
					_regions[region] = []
				var samples: Array = _regions[region]
				if samples.size() < MAX_SAMPLES_PER_REGION:
					samples.append(influences)
				else:
					var replacement := rng.randi_range(0, count - 1)
					if replacement < MAX_SAMPLES_PER_REGION:
						samples[replacement] = influences


func measure(floor_a: PhysicsBody3D, floor_b: PhysicsBody3D = null) -> Dictionary:
	if _skeleton == null:
		return {}
	var poses: Dictionary = {}
	for bone in _bones:
		poses[bone] = _skeleton.global_transform * _skeleton.get_bone_global_pose(bone)
	var result := {}
	for region in _regions:
		var samples: Array = _regions[region]
		var lowest := INF
		for influences: Array in samples:
			var point := Vector3.ZERO
			var total := 0.0
			for influence: Dictionary in influences:
				var weight: float = influence.weight
				point += (poses[influence.bone] as Transform3D) * (influence.point as Vector3) * weight
				total += weight
			if total <= 0.0:
				continue
			point /= total
			var floor_body := floor_b if floor_b != null and point.z < 0.0 else floor_a
			# The top of each fixture box is local y = 0.5.
			var distance := (point - floor_body.global_transform * Vector3(0, 0.5, 0)).dot(
				floor_body.global_basis.y.normalized())
			lowest = minf(lowest, distance)
		if is_finite(lowest):
			result[region] = {"clearance_m": lowest, "samples": samples.size()}
	return result


static func _region(bone: String, point: Vector3) -> String:
	if bone == "head" or bone == "neck_01" or bone.begins_with("cheek_jiggle"):
		return "head"
	if bone.begins_with("clavicle") or bone.begins_with("upperarm"):
		return "shoulder"
	if bone.begins_with("lowerarm"):
		return "forearm"
	if bone.begins_with("hand_"):
		return "hand"
	if bone.begins_with("thigh"):
		return "thigh"
	if bone.begins_with("calf"):
		return "calf"
	if bone.begins_with("foot") or bone.begins_with("ball"):
		return "shoe"
	if bone in ["pelvis", "spine_01", "spine_02", "belly", "tummy_jiggle"]:
		# In this imported rig, skeleton-local +Z points toward the face.
		return "belly" if point.z >= 0.0 else "back"
	return ""
