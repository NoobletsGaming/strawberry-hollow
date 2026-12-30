extends RefCounted
## Regrade the native painted iris, keeping the sclera, glints, geometry and
## facial shapes. The upper sapphire and lower turquoise follow the eye mesh.

static var _meshes: Dictionary = {}

static func apply(visual: Node3D) -> void:
	var eyes := visual.find_child("ExpressionEyes", true, false) as MeshInstance3D
	if eyes == null or not eyes.mesh is ArrayMesh: return
	var source := eyes.mesh as ArrayMesh
	if source.has_meta("iris_colour"): return
	var mesh: ArrayMesh = _meshes.get(source.get_instance_id())
	if mesh == null:
		mesh = _regrade(source, eyes)
		if mesh == null: return
		_meshes[source.get_instance_id()] = mesh
	var skin := eyes.skin
	var skeleton := eyes.skeleton
	var overrides: Array[Material] = []
	var weights := PackedFloat32Array()
	for surface in source.get_surface_count(): overrides.append(eyes.get_surface_override_material(surface))
	for shape in source.get_blend_shape_count(): weights.append(eyes.get_blend_shape_value(shape))
	eyes.mesh = mesh
	eyes.skin = skin
	eyes.skeleton = skeleton
	for surface in overrides.size():
		if overrides[surface] != null: eyes.set_surface_override_material(surface, overrides[surface])
	for shape in weights.size(): eyes.set_blend_shape_value(shape, weights[shape])

static func _regrade(source: ArrayMesh, eyes: MeshInstance3D) -> ArrayMesh:
	if source.get_blend_shape_count() == 0: return null
	var result := ArrayMesh.new()
	result.resource_name = source.resource_name
	result.custom_aabb = source.custom_aabb
	result.blend_shape_mode = source.blend_shape_mode
	for shape in source.get_blend_shape_count(): result.add_blend_shape(source.get_blend_shape_name(shape))
	var painted := false
	for surface in source.get_surface_count():
		var arrays := source.surface_get_arrays(surface)
		var mat := source.surface_get_material(surface)
		if mat == null: mat = eyes.get_active_material(surface)
		if mat == null: return null
		if arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array and arrays[Mesh.ARRAY_COLOR] is PackedColorArray:
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
			if vertices.size() != colours.size(): return null
			var bottom := [INF, INF]
			var top := [-INF, -INF]
			var left := [INF, INF]
			var right := [-INF, -INF]
			for i in vertices.size():
				var c := colours[i]
				if c.b - c.r < .07 or c.g - c.r < .035: continue
				var side := 0 if vertices[i].x < 0. else 1
				bottom[side] = minf(float(bottom[side]), vertices[i].y)
				top[side] = maxf(float(top[side]), vertices[i].y)
				left[side] = minf(float(left[side]), vertices[i].x)
				right[side] = maxf(float(right[side]), vertices[i].x)
			for i in vertices.size():
				var c := colours[i]
				var side := 0 if vertices[i].x < 0. else 1
				var span := float(top[side]) - float(bottom[side])
				var width := float(right[side]) - float(left[side])
				if not is_finite(span) or span < .015 or width < .01: continue
				var height := clampf((vertices[i].y - float(bottom[side])) / span, 0., 1.)
				var across := clampf((vertices[i].x - float(left[side])) / width, 0., 1.)
				var blue := smoothstep(.025, .13, c.b - c.r) * smoothstep(.012, .07, c.g - c.r)
				var upper := smoothstep(.42, .89, height)
				var arc := .21 + .14 * pow(2. * across - 1., 2.)
				var lower := exp(-pow((height - arc) / .16, 2.))
				var sapphire := Color(c.r * (1. - .10 * upper), c.g * (1. - .24 * upper) + .022 * lower,
					c.b * (1. - .10 * upper) + .012 * lower, c.a)
				colours[i] = c.lerp(sapphire, blue)
				# A small secondary reflection in the lower iris stays attached to
				# the native eye and follows its blink and gaze blend shapes.
				var glint_dist := Vector2((across - .73) / .055, (height - .32) / .055).length()
				var glint := (1. - smoothstep(.65, 1.15, glint_dist)) * blue * .66
				colours[i] = colours[i].lerp(Color(.90, .97, 1.), glint)
				if c.r > .80 and c.g > .78 and c.b > .70:
					colours[i] = colours[i].lerp(Color.WHITE, .18)
			arrays[Mesh.ARRAY_COLOR] = colours
			painted = true
		var shapes := source.surface_get_blend_shape_arrays(surface)
		if shapes.size() != source.get_blend_shape_count(): return null
		var flags := source.surface_get_format(surface) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		result.add_surface_from_arrays(source.surface_get_primitive_type(surface), arrays, shapes, {}, flags)
		result.surface_set_material(surface, mat)
		result.surface_set_name(surface, source.surface_get_name(surface))
	if not painted: return null
	result.set_meta("iris_colour", true)
	return result
