extends RefCounted
## Dust is painted in the rest space of the existing skinned surfaces. The
## original meshes, material resources and per-instance overrides remain intact.

var _entries: Array[Dictionary] = []
var _dusty := false

func setup(rig: Skeleton3D) -> void:
	set_dusty(false)
	_entries.clear()
	if not is_instance_valid(rig): return
	var materials: Dictionary = {}
	for child in rig.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		if part == null or not part.mesh is ArrayMesh or part.material_override != null: continue
		if part.skin == null and part.get_node_or_null(part.skeleton) != rig: continue
		var source := part.mesh as ArrayMesh
		var overrides: Array[Material] = []
		var worn_overrides: Array[Material] = []
		var kinds: Array[int] = []
		for surface in source.get_surface_count():
			var active := part.get_active_material(surface) as StandardMaterial3D
			var kind := _kind(active.resource_name.to_lower()) if active != null else 0
			kinds.append(kind)
			overrides.append(part.get_surface_override_material(surface))
			if kind == 0:
				worn_overrides.append(overrides.back())
			else:
				var key := active.get_instance_id()
				if not materials.has(key):
					var dust := active.duplicate() as StandardMaterial3D
					dust.resource_name = active.resource_name
					dust.vertex_color_use_as_albedo = true
					dust.vertex_color_is_srgb = false
					materials[key] = dust
				worn_overrides.append(materials[key])
		if not kinds.has(1) and not kinds.has(2) and not kinds.has(3): continue
		var to_rig := rig.global_transform.affine_inverse() * part.global_transform
		var worn := _paint(source, part, to_rig, kinds)
		if worn == null: continue
		_entries.append({"part":part, "clean":source, "worn":worn,
			"overrides":overrides, "worn_overrides":worn_overrides})

func set_dusty(value: bool) -> void:
	if _dusty == value: return
	_dusty = value
	for entry in _entries:
		var part: MeshInstance3D = entry.part
		if not is_instance_valid(part): continue
		# Changing a mesh can reset its surface overrides and blend shape values.
		var skin := part.skin
		var skeleton := part.skeleton
		var shapes: Array[float] = []
		for i in part.get_blend_shape_count(): shapes.append(part.get_blend_shape_value(i))
		part.mesh = entry.worn if value else entry.clean
		part.skin = skin
		part.skeleton = skeleton
		var overrides: Array = entry.worn_overrides if value else entry.overrides
		for surface in overrides.size(): part.set_surface_override_material(surface, overrides[surface])
		for i in mini(shapes.size(), part.get_blend_shape_count()): part.set_blend_shape_value(i, shapes[i])

static func _kind(label: String) -> int:
	if "shorts |" in label: return 1
	if "chibi skin" in label or "hero skin" in label: return 2
	if "everyday sneakers | apricot" in label or "everyday soles" in label: return 3
	return 0

static func _paint(source: ArrayMesh, part: MeshInstance3D, to_rig: Transform3D, kinds: Array[int]) -> ArrayMesh:
	var result := ArrayMesh.new()
	result.resource_name = source.resource_name
	result.custom_aabb = source.custom_aabb
	result.blend_shape_mode = source.blend_shape_mode
	for i in source.get_blend_shape_count(): result.add_blend_shape(source.get_blend_shape_name(i))
	var changed := false
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		if not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array: return null
		var kind := kinds[surface]
		if kind != 0:
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var old := PackedColorArray()
			var material := part.get_active_material(surface) as StandardMaterial3D
			if material != null and material.vertex_color_use_as_albedo and arrays[Mesh.ARRAY_COLOR] is PackedColorArray:
				old = arrays[Mesh.ARRAY_COLOR]
			var colors := PackedColorArray()
			var touched := false
			for i in vertices.size():
				var p := to_rig * vertices[i]
				var amount := _mask(p, kind)
				touched = touched or amount > .001
				var base := old[i] if i < old.size() else Color.WHITE
				if material != null and material.vertex_color_is_srgb: base = base.srgb_to_linear()
				colors.append(Color(base.r * lerpf(1., .50, amount), base.g * lerpf(1., .33, amount),
					base.b * lerpf(1., .19, amount), base.a))
			if touched:
				arrays[Mesh.ARRAY_COLOR] = colors
				changed = true
		var format := source.surface_get_format(surface)
		var flags := Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if format & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS else 0
		result.add_surface_from_arrays(source.surface_get_primitive_type(surface), arrays,
			source.surface_get_blend_shape_arrays(surface), {}, flags)
		result.surface_set_material(surface, source.surface_get_material(surface))
		result.surface_set_name(surface, source.surface_get_name(surface))
	return result if changed else null

static func _spot(p: Vector3, center: Vector3, radius: Vector3) -> float:
	var d := ((p - center) / radius).length()
	return 1. - smoothstep(.28, 1., d)

static func _mask(p: Vector3, kind: int) -> float:
	var wear := 0.
	match kind:
		1:
			wear = maxf(.50 * _spot(p, Vector3(.110, .275, .048), Vector3(.072, .066, .058)),
				.24 * _spot(p, Vector3(-.110, .292, -.065), Vector3(.064, .060, .050)))
		2:
			wear = maxf(.38 * _spot(p, Vector3(.092, .225, .042), Vector3(.072, .065, .060)),
				.20 * _spot(p, Vector3(-.092, .230, .036), Vector3(.065, .056, .053)))
		3:
			var side := .092 if p.x >= 0. else -.092
			var rim := (1. - smoothstep(.025, .090, p.y))
			var side_wear := _spot(p, Vector3(side + .055, .048, .064), Vector3(.090, .067, .125))
			var toe_wear := _spot(p, Vector3(side - .025, .040, .139), Vector3(.110, .070, .080))
			wear = .54 * rim * maxf(.35, maxf(side_wear, toe_wear))
	# Broad, soft variations break up the ellipses without hard edges.
	var grain := .78 + .12 * sin(93. * p.x + 41. * p.z) * sin(81. * p.y - 33. * p.z) \
		+ .10 * sin(163. * p.z + 67. * p.x + 44. * p.y)
	return clampf(wear * grain, 0., 1.)
