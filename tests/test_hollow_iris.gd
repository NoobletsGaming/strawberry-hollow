extends "res://tests/sandboxed_test.gd"
## Inspect the authored iris and protect the distinct eye surfaces and morphs.

const VISUAL := preload("res://features/character/chibi_visual.tscn")
const NATIVE := preload("res://assets/characters/chibi_personality.scn")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var actor := VISUAL.instantiate() as Node3D
	var native := NATIVE.instantiate() as Node3D
	root.add_child(actor)
	root.add_child(native)
	var eyes := actor.find_child("ExpressionEyes", true, false) as MeshInstance3D
	var original := native.find_child("ExpressionEyes", true, false) as MeshInstance3D
	var valid:bool = eyes != null and eyes.mesh != null and eyes.mesh.get_blend_shape_count() > 0
	valid = valid and original != null and eyes.mesh.has_meta("iris_colour")
	if valid:
		var source := original.mesh as ArrayMesh
		var result := eyes.mesh as ArrayMesh
		valid = source.get_blend_shape_count() == result.get_blend_shape_count() and eyes.skin == original.skin \
			and eyes.skeleton == original.skeleton
		for shape in source.get_blend_shape_count():
			valid = valid and source.get_blend_shape_name(shape) == result.get_blend_shape_name(shape)
		for surface in source.get_surface_count():
			var before := source.surface_get_arrays(surface)
			var after := result.surface_get_arrays(surface)
			valid = valid and before[Mesh.ARRAY_VERTEX] == after[Mesh.ARRAY_VERTEX] \
				and before[Mesh.ARRAY_BONES] == after[Mesh.ARRAY_BONES] \
				and before[Mesh.ARRAY_WEIGHTS] == after[Mesh.ARRAY_WEIGHTS] \
				and before[Mesh.ARRAY_COLOR] != after[Mesh.ARRAY_COLOR]
	if valid:
		for surface in eyes.mesh.get_surface_count():
			var arrays := eyes.mesh.surface_get_arrays(surface)
			var mat := eyes.get_active_material(surface)
			var standard := mat as StandardMaterial3D
			var colors := PackedColorArray()
			if arrays[Mesh.ARRAY_COLOR] is PackedColorArray: colors = arrays[Mesh.ARRAY_COLOR]
			var vertices := PackedVector3Array()
			if arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array: vertices = arrays[Mesh.ARRAY_VERTEX]
			var lo := Color(1, 1, 1)
			var hi := Color(0, 0, 0)
			var bands: Array[Dictionary] = []
			for i in 8: bands.append({"count": 0, "rgb": Vector3.ZERO})
			for c: Color in colors:
				lo = Color(minf(lo.r, c.r), minf(lo.g, c.g), minf(lo.b, c.b))
				hi = Color(maxf(hi.r, c.r), maxf(hi.g, c.g), maxf(hi.b, c.b))
			for i in mini(vertices.size(), colors.size()):
				var c := colors[i]
				if c.b < c.r * 1.18 or c.g < c.r * 1.06: continue
				var band := clampi(floori((vertices[i].y - .65) / .20 * 8.), 0, 7)
				bands[band].count += 1
				bands[band].rgb = (bands[band].rgb as Vector3) + Vector3(c.r, c.g, c.b)
			for band in bands:
				if int(band.count) > 0: band.rgb = (band.rgb as Vector3) / float(band.count)
			print("IRIS SURFACE | ", surface, " material=", mat.resource_name if mat else "none",
				" colors=", colors.size(), " min=", lo, " max=", hi,
				" texture=", standard.albedo_texture if standard else null,
				" tint=", standard.albedo_color if standard else Color.WHITE,
				" unshaded=", standard.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED if standard else false,
				" vertex_color=", standard.vertex_color_use_as_albedo if standard else false,
				" srgb=", standard.vertex_color_is_srgb if standard else false, " bands=", bands)
	print("HOLLOW IRIS INSPECTION ", "PASS" if valid else "FAIL")
	actor.free()
	native.free()
	await process_frame
	await process_frame
	quit(0 if valid else 1)
