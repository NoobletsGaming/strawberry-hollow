extends RefCounted
## A second material pass paints the native, skinned surface in bind space.
## The private mesh carries rest positions in CUSTOM0. Nothing is attached
## above the skin, and neither the source mesh nor its materials are edited.

const EARTH := preload("res://features/character/finishes/earth_smudge.gdshader")

var _entries: Array[Dictionary] = []
var _dusty := false
var _slipped := false

func setup(rig: Skeleton3D) -> void:
	set_dusty(false)
	set_slipped(false)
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
					var base := active.duplicate() as StandardMaterial3D
					base.resource_name = active.resource_name
					var earth := ShaderMaterial.new()
					earth.shader = EARTH
					earth.set_shader_parameter("surface_kind", kind)
					base.next_pass = earth
					materials[key] = base
				worn_overrides.append(materials[key])
		if kinds.all(func(kind: int) -> bool: return kind == 0): continue
		var to_rig := rig.global_transform.affine_inverse() * part.global_transform
		var worn := _paint(source, to_rig, kinds)
		if worn == null: continue
		_entries.append({"part":part, "clean":source, "worn":worn,
			"overrides":overrides, "worn_overrides":worn_overrides})

func set_dusty(value: bool) -> void:
	if _dusty == value: return
	_dusty = value
	_refresh()

## The outer left sleeve brushes the bank as Chibi slides.
func set_slipped(value: bool) -> void:
	if _slipped == value: return
	_slipped = value
	_refresh()

func _refresh() -> void:
	var value := _dusty or _slipped
	for entry in _entries:
		var part: MeshInstance3D = entry.part
		if not is_instance_valid(part): continue
		# Mesh changes can reset surface overrides and blend shape values.
		var skin := part.skin
		var skeleton := part.skeleton
		var shapes: Array[float] = []
		for i in part.get_blend_shape_count(): shapes.append(part.get_blend_shape_value(i))
		part.mesh = entry.worn if value else entry.clean
		part.skin = skin
		part.skeleton = skeleton
		var overrides: Array = entry.worn_overrides if value else entry.overrides
		for material: Material in entry.worn_overrides:
			if material == null or not material.next_pass is ShaderMaterial: continue
			var earth := material.next_pass as ShaderMaterial
			if earth.shader != EARTH: continue
			var kind: int = earth.get_shader_parameter("surface_kind")
			earth.set_shader_parameter("enabled", 1.0 if (_slipped if kind == 4 else _dusty) else 0.0)
		for surface in overrides.size(): part.set_surface_override_material(surface, overrides[surface])
		for i in mini(shapes.size(), part.get_blend_shape_count()): part.set_blend_shape_value(i, shapes[i])

static func _kind(label: String) -> int:
	if "shorts |" in label: return 1
	if "chibi skin" in label or "hero skin" in label: return 2
	if "everyday sneakers | apricot" in label or "everyday soles" in label: return 3
	if "hoodie" in label and "embroider" not in label: return 4
	return 0

static func _paint(source: ArrayMesh, to_rig: Transform3D, kinds: Array[int]) -> ArrayMesh:
	# Do not overwrite an imported custom attribute belonging to another finish.
	for surface in source.get_surface_count():
		if source.surface_get_format(surface) & Mesh.ARRAY_FORMAT_CUSTOM0: return null
	var result := ArrayMesh.new()
	result.resource_name = source.resource_name
	result.custom_aabb = source.custom_aabb
	result.blend_shape_mode = source.blend_shape_mode
	for i in source.get_blend_shape_count(): result.add_blend_shape(source.get_blend_shape_name(i))
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		if not arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array: return null
		var format := source.surface_get_format(surface)
		var flags := format & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		for shift in [Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT, Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT, Mesh.ARRAY_FORMAT_CUSTOM3_SHIFT]:
			flags |= format & (Mesh.ARRAY_FORMAT_CUSTOM_MASK << shift)
		if kinds[surface] != 0:
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var rest := PackedFloat32Array()
			for vertex in vertices:
				var p := to_rig * vertex
				rest.append_array(PackedFloat32Array([p.x, p.y, p.z, 0.]))
			arrays[Mesh.ARRAY_CUSTOM0] = rest
			flags = flags | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
		result.add_surface_from_arrays(source.surface_get_primitive_type(surface), arrays,
			source.surface_get_blend_shape_arrays(surface), {}, flags)
		result.surface_set_material(surface, source.surface_get_material(surface))
		result.surface_set_name(surface, source.surface_get_name(surface))
	return result
