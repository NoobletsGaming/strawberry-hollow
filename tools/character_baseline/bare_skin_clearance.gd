extends RefCounted
## Sampled skinned vertex separation. Unsigned distances cannot prove penetration.

const MAX_POINTS := 240
var _regions: Dictionary = {}
var _bones: Array[int] = []
var _skeleton: Skeleton3D

func bind(skeleton: Skeleton3D) -> void:
	_skeleton = skeleton
	var rng := RandomNumberGenerator.new()
	rng.seed = 229
	var seen := {}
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
			binds.append({"bone": bone, "pose": skin.get_bind_pose(i)})
		for surface in instance.mesh.get_surface_count():
			var arrays := instance.mesh.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var indices: Variant = arrays[Mesh.ARRAY_BONES]
			var weights: Variant = arrays[Mesh.ARRAY_WEIGHTS]
			if indices == null or weights == null or vertices.is_empty():
				continue
			var stride := int(indices.size() / vertices.size())
			if stride not in [4, 8]:
				continue
			for v in vertices.size():
				var best := -1
				var best_weight := 0.0
				for k in stride:
					var at := v * stride + k
					if weights[at] > best_weight:
						best_weight = weights[at]
						best = int(indices[at])
				if best < 0 or best >= binds.size() or int(binds[best].bone) < 0:
					continue
				var bone_name := String(skeleton.get_bone_name(binds[best].bone))
				var region := _region(bone_name)
				if region.is_empty():
					continue
				var influences: Array[Dictionary] = []
				for k in stride:
					var at := v * stride + k
					var bi := int(indices[at])
					var w := float(weights[at])
					if w <= 0.0001 or bi >= binds.size() or int(binds[bi].bone) < 0:
						continue
					var bone := int(binds[bi].bone)
					if not _bones.has(bone):
						_bones.append(bone)
					influences.append({"bone": bone, "point": (binds[bi].pose as Transform3D) * vertices[v], "weight": w})
				if influences.is_empty():
					continue
				var n := int(seen.get(region, 0)) + 1
				seen[region] = n
				if not _regions.has(region):
					_regions[region] = []
				var points: Array = _regions[region]
				if points.size() < MAX_POINTS:
					points.append(influences)
				else:
					var replacement := rng.randi_range(0, n - 1)
					if replacement < MAX_POINTS:
						points[replacement] = influences

func measure() -> Dictionary:
	var poses := {}
	for bone in _bones:
		poses[bone] = _skeleton.get_bone_global_pose(bone)
	var clouds := {}
	for region in _regions:
		var points := PackedVector3Array()
		for influences: Array in _regions[region]:
			var point := Vector3.ZERO
			var weight := 0.0
			for influence: Dictionary in influences:
				var w: float = influence.weight
				point += (poses[influence.bone] as Transform3D) * (influence.point as Vector3) * w
				weight += w
			if weight > 0:
				points.append(point / weight)
		clouds[region] = points
	var result := {}
	var torso: PackedVector3Array = clouds.get("torso", PackedVector3Array())
	for side: String in ["l", "r"]:
		var arm: PackedVector3Array = clouds.get(side, PackedVector3Array())
		var best := INF
		for a in arm:
			for b in torso:
				best = minf(best, a.distance_squared_to(b))
		result[side] = sqrt(best) if is_finite(best) else null
	result["torso_samples"] = torso.size()
	return result

static func _region(bone: String) -> String:
	if bone in ["pelvis", "spine_01", "spine_02", "belly", "tummy_jiggle"]:
		return "torso"
	if bone.begins_with("lowerarm_") or bone.begins_with("hand_"):
		if bone.begins_with("lowerarm_l") or bone.begins_with("hand_l"):
			return "l"
		if bone.begins_with("lowerarm_r") or bone.begins_with("hand_r"):
			return "r"
	return ""
