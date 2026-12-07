@tool
class_name ChibiExpressionMeshBuilder
extends RefCounted

## Shared, state-free construction for expression endpoints and transitions.
## Runtime expression arbitration stays in ChibiExpressionFace; authoring tools
## pass the same mesh, geometry, and material inputs to these functions.

const CPU_SURFACE_DATA_META := &"_chibi_expression_cpu_surface_data"
const TRANSITION_BLEND_SHAPE: StringName = &"__ExpressionFaceTransition"
const OPEN_MOUTH_POSE_INDICES: Array[int] = [2, 3, 11, 12, 13, 14]
const CLOSED_MOUTH_MIDPOINT_SCALE := 0.12
const EYE_SURFACES: Array[String] = [
	"M_Chibi_EyeDark", "M_Chibi_EyeIris", "M_Chibi_EyeIrisLight", "M_Chibi_EyeHighlight",
]
const ENSEMBLE_EYE_WARP := {
	"e01": Vector4(1.02, 1.02, 0.002, 0.0),
	"e02": Vector4(1.02, 0.94, -0.008, 0.0),
	"e03": Vector4(1.02, 0.81, 0.008, 0.0),
	"e04": Vector4(1.02, 1.12, 0.009, 0.0),
	"e05": Vector4(1.02, 1.0, 0.0, 0.0),
	"e06": Vector4(1.02, 1.13, 0.012, 0.0),
	"e07": Vector4(1.02, 0.89, 0.012, 0.0),
	"e08": Vector4(1.02, 0.82, 0.025, 0.0),
	"e09": Vector4(1.02, 0.9, -0.008, 0.0),
	"e10": Vector4(1.02, 1.06, 0.011, 0.0),
	"e11": Vector4(1.02, 1.1, -0.002, 0.0),
	"e12": Vector4(1.02, 1.03, -0.012, 0.0),
	"e13": Vector4(1.02, 1.2, -0.016, 0.0),
	"e14": Vector4(1.02, 0.86, 0.004, 0.0),
	"e15": Vector4(1.02, 1.2, -0.005, 0.0),
}
const MOOD_EYE_WARP := {
	"sleepy": Vector4(1.025, 0.28, -0.008, -0.014),
	"scared": Vector4(1.045, 1.15, -0.007, 0.003),
	"angry": Vector4(1.05, 0.75, 0.031, 0.0),
	"sad": Vector4(1.06, 1.03, -0.028, -0.009),
	"crying": Vector4(1.0, 1.0, 0.0, 0.0),
}


static func create_overlay_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


static func load_geometry(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("Chibi face geometry file is missing: %s" % path)
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("Chibi face geometry file could not be opened: %s" % path)
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary:
		push_error("Chibi face geometry file is not a JSON object: %s" % path)
		return {}
	return parsed


static func cache_surface_data_from_render_server(mesh: ArrayMesh) -> void:
	if mesh == null or mesh.has_meta(CPU_SURFACE_DATA_META):
		return
	var surfaces: Array = []
	surfaces.resize(mesh.get_surface_count())
	for surface_index in range(mesh.get_surface_count()):
		surfaces[surface_index] = {
			"arrays": _read_surface_arrays(mesh, surface_index).duplicate(true),
			"blend_shapes": _read_surface_blend_shape_arrays(mesh, surface_index).duplicate(true),
		}
	mesh.set_meta(CPU_SURFACE_DATA_META, surfaces)


static func store_mesh_surface_data(
	mesh: ArrayMesh,
	surface_index: int,
	arrays: Array,
	blend_shapes: Array
) -> void:
	if mesh == null:
		return
	var surfaces: Array = mesh.get_meta(CPU_SURFACE_DATA_META, [])
	if surfaces.size() < mesh.get_surface_count():
		surfaces.resize(mesh.get_surface_count())
	surfaces[surface_index] = {
		"arrays": arrays.duplicate(true),
		"blend_shapes": blend_shapes.duplicate(true),
	}
	mesh.set_meta(CPU_SURFACE_DATA_META, surfaces)


static func mesh_surface_data(mesh: ArrayMesh, surface_index: int) -> Dictionary:
	if mesh != null and not mesh.has_meta(CPU_SURFACE_DATA_META):
		cache_surface_data_from_render_server(mesh)
	if mesh == null or not mesh.has_meta(CPU_SURFACE_DATA_META):
		push_error("Expression mesh builder needs CPU surface data before building a transition.")
		return {}
	var surfaces: Array = mesh.get_meta(CPU_SURFACE_DATA_META)
	if surface_index < 0 or surface_index >= surfaces.size() or not surfaces[surface_index] is Dictionary:
		push_error("Expression mesh builder CPU surface data is missing a requested surface.")
		return {}
	return surfaces[surface_index]


static func mesh_surface_arrays(mesh: ArrayMesh, surface_index: int) -> Array:
	var surface_data := mesh_surface_data(mesh, surface_index)
	if surface_data.is_empty():
		return []
	# Packed arrays use copy-on-write; this protects the cached slot cheaply.
	return (surface_data["arrays"] as Array).duplicate()


static func mesh_surface_blend_shape_arrays(mesh: ArrayMesh, surface_index: int) -> Array:
	var surface_data := mesh_surface_data(mesh, surface_index)
	if surface_data.is_empty():
		return []
	return (surface_data["blend_shapes"] as Array).duplicate(true)


static func all_surface_arrays(mesh: ArrayMesh) -> Array[Array]:
	var surfaces: Array[Array] = []
	if mesh == null:
		return surfaces
	for surface_index in range(mesh.get_surface_count()):
		surfaces.append(mesh_surface_arrays(mesh, surface_index))
	return surfaces


static func effective_surface_arrays(
	mesh: ArrayMesh,
	surface_index: int,
	transition_weight: float
) -> Array:
	if mesh == null or surface_index < 0 or surface_index >= mesh.get_surface_count():
		return []
	var arrays := mesh_surface_arrays(mesh, surface_index)
	if arrays.is_empty():
		return []
	var transition_shape_index := find_mesh_blend_shape(mesh, TRANSITION_BLEND_SHAPE)
	if transition_shape_index < 0 or transition_weight <= 0.0:
		return arrays
	var blend_shape_arrays := mesh_surface_blend_shape_arrays(mesh, surface_index)
	if transition_shape_index >= blend_shape_arrays.size():
		return arrays
	var transition_shape: Array = blend_shape_arrays[transition_shape_index]
	var relative := mesh.blend_shape_mode == Mesh.BLEND_SHAPE_MODE_RELATIVE
	for attribute in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL]:
		var base_value: Variant = arrays[attribute]
		var shape_value: Variant = transition_shape[attribute]
		if not base_value is PackedVector3Array or not shape_value is PackedVector3Array:
			continue
		var base_values: PackedVector3Array = base_value
		var shape_values: PackedVector3Array = shape_value
		if base_values.is_empty() or shape_values.size() != base_values.size():
			continue
		arrays[attribute] = _apply_vector_shape(base_values, shape_values, transition_weight, relative)
	var base_tangent_value: Variant = arrays[Mesh.ARRAY_TANGENT]
	var shape_tangent_value: Variant = transition_shape[Mesh.ARRAY_TANGENT]
	if base_tangent_value is PackedFloat32Array and shape_tangent_value is PackedFloat32Array:
		var base_tangents: PackedFloat32Array = base_tangent_value
		var shape_tangents: PackedFloat32Array = shape_tangent_value
		if not base_tangents.is_empty() and shape_tangents.size() == base_tangents.size():
			arrays[Mesh.ARRAY_TANGENT] = _apply_float_shape(
				base_tangents, shape_tangents, transition_weight, relative
			)
	return arrays


static func build_pose_mesh(original_mesh: ArrayMesh, pose_name: String, mood_pose: bool) -> ArrayMesh:
	if original_mesh == null:
		return null
	var body := ArrayMesh.new()
	body.blend_shape_mode = original_mesh.blend_shape_mode
	for blend_shape_index in range(original_mesh.get_blend_shape_count()):
		body.add_blend_shape(original_mesh.get_blend_shape_name(blend_shape_index))
	var stretch: Vector4 = MOOD_EYE_WARP.get(pose_name, Vector4(1.0, 1.0, 0.0, 0.0)) if mood_pose \
		else ENSEMBLE_EYE_WARP.get(pose_name, Vector4(1.0, 1.0, 0.0, 0.0))
	for surface_index in range(original_mesh.get_surface_count()):
		var arrays := mesh_surface_arrays(original_mesh, surface_index)
		if arrays.is_empty():
			return null
		var surface_material := original_mesh.surface_get_material(surface_index)
		var blend_shapes := mesh_surface_blend_shape_arrays(original_mesh, surface_index)
		if surface_material != null:
			var material_name: String = surface_material.resource_name
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX].duplicate()
			if material_name in EYE_SURFACES:
				for vertex_index in range(vertices.size()):
					var point := vertices[vertex_index]
					var side := signf(point.x)
					var local_x := absf(point.x) - 0.105
					var iris_scale := 1.0
					if material_name != "M_Chibi_EyeDark":
						if pose_name == "gasp" or pose_name == "squeal":
							iris_scale = 0.946
						if pose_name == "scared":
							iris_scale = 0.73 if mood_pose else 0.83
					var abs_x := local_x * stretch.x * iris_scale + 0.105
					var pos_y := (point.y - 0.754) * stretch.y * iris_scale + 0.754 \
						+ stretch.z * local_x / 0.065 + stretch.w
					if pose_name == "e14" and side < 0.0:
						pos_y = 0.749 + (pos_y - 0.754) * 0.43
					if pose_name == "sleepy" and side < 0.0:
						pos_y = 0.74 + (pos_y - 0.74) * 0.20
					if pose_name == "scared" and side < 0.0:
						pos_y = 0.75 + (pos_y - 0.75) * 0.87
					var pos_z := point.z + (pos_y - point.y) * 0.26 - (abs_x - absf(point.x)) * 0.29 + 0.002
					vertices[vertex_index] = Vector3(abs_x * side, pos_y, pos_z)
				arrays[Mesh.ARRAY_VERTEX] = vertices
				if pose_name == "e06":
					arrays[Mesh.ARRAY_INDEX] = _filter_triangles(
						arrays[Mesh.ARRAY_INDEX], vertices,
						func(point_in_triangle: Vector3) -> bool: return point_in_triangle.x > 0.0
					)
			elif material_name == "M_Chibi_Blush" and pose_name == "angry":
				for vertex_index in range(vertices.size()):
					var point := vertices[vertex_index]
					var pivot := Vector3(signf(point.x) * 0.168, 0.675, point.z)
					vertices[vertex_index] = pivot + (point - pivot) * Vector3(1.10, 1.13, 1.0)
				arrays[Mesh.ARRAY_VERTEX] = vertices
			elif material_name == "M_Chibi_Hair":
				arrays[Mesh.ARRAY_INDEX] = _filter_triangles(
					arrays[Mesh.ARRAY_INDEX], vertices, _is_original_brow
				)
		var flags := original_mesh.surface_get_format(surface_index) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		body.add_surface_from_arrays(
			original_mesh.surface_get_primitive_type(surface_index), arrays, blend_shapes, {}, flags
		)
		body.surface_set_material(surface_index, surface_material)
		store_mesh_surface_data(body, surface_index, arrays, blend_shapes)
	return body


static func build_overlay_mesh(
	geometry: Dictionary,
	shape_name: String,
	overlay_material: Material
) -> ArrayMesh:
	var layers: Variant = geometry.get(shape_name, null)
	if not layers is Array:
		return null
	var mesh := ArrayMesh.new()
	for layer_value in layers:
		if not layer_value is Dictionary:
			continue
		var layer: Dictionary = layer_value
		var vertices: Array = layer.get("vertices", [])
		var triangles: Array = layer.get("triangles", [])
		var packed_vertices := PackedVector3Array()
		var packed_colors := PackedColorArray()
		for row_value in vertices:
			var row: Array = row_value
			if row.size() < 6:
				continue
			packed_colors.append(Color(float(row[3]), float(row[4]), float(row[5])))
			packed_vertices.append(Vector3(float(row[0]), float(row[1]), float(row[2])))
		var packed_indices := PackedInt32Array()
		for triangle_index in triangles:
			packed_indices.append(int(triangle_index))
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = packed_vertices
		arrays[Mesh.ARRAY_COLOR] = packed_colors
		arrays[Mesh.ARRAY_INDEX] = packed_indices
		var surface_index := mesh.get_surface_count()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(surface_index, overlay_material)
		store_mesh_surface_data(mesh, surface_index, arrays, [])
	return mesh if mesh.get_surface_count() > 0 else null


static func build_pose_assets(
	original_mesh: ArrayMesh,
	geometry: Dictionary,
	overlay_material: Material,
	pose_name: String,
	mood_pose: bool,
	mouth_only: bool
) -> Dictionary:
	var assets := {"face": null, "mouth": null, "brow": null}
	if not mouth_only:
		assets["face"] = build_pose_mesh(original_mesh, pose_name, mood_pose)
	assets["mouth"] = build_overlay_mesh(geometry, pose_name, overlay_material)
	if not mouth_only:
		assets["brow"] = build_overlay_mesh(geometry, "brow-" + pose_name, overlay_material)
	return assets


static func build_transition_bundle(
	source_assets: Dictionary,
	target_assets: Dictionary,
	neutral_assets: Dictionary,
	target_index: int,
	overlay_material: Material,
	mouth_only: bool
) -> Dictionary:
	var source_mouth := source_assets.get("mouth") as ArrayMesh
	var target_mouth := target_assets.get("mouth") as ArrayMesh
	var neutral_mouth := neutral_assets.get("mouth") as ArrayMesh
	if source_mouth == null or target_mouth == null:
		return {}
	var source_mouth_surfaces := all_surface_arrays(source_mouth)
	var mouth_two_phase := not overlay_topology_matches(source_mouth, target_mouth) \
		and should_close_mouth_in_two_phases(source_mouth_surfaces, neutral_mouth, target_index)
	var mouth_transition: ArrayMesh
	var mouth_open_transition: ArrayMesh
	if mouth_two_phase:
		mouth_transition = build_mouth_close_transition(
			source_mouth, source_mouth_surfaces, neutral_mouth, overlay_material
		)
		mouth_open_transition = build_mouth_open_transition(
			target_mouth, neutral_mouth, overlay_material
		)
	else:
		mouth_transition = build_transition_overlay_mesh(
			source_mouth, target_mouth, source_mouth_surfaces, overlay_material
		)
	if mouth_transition == null or (mouth_two_phase and mouth_open_transition == null):
		return {}
	var bundle := {
		"mouth": mouth_transition,
		"mouth_open": mouth_open_transition,
		"mouth_two_phase": mouth_two_phase,
	}
	if mouth_only:
		return bundle

	var source_face := source_assets.get("face") as ArrayMesh
	var target_face := target_assets.get("face") as ArrayMesh
	var source_brow := source_assets.get("brow") as ArrayMesh
	var target_brow := target_assets.get("brow") as ArrayMesh
	if source_face == null or target_face == null or source_brow == null or target_brow == null:
		return {}
	bundle["face"] = build_transition_face_mesh(
		source_face, target_face, all_surface_arrays(source_face)
	)
	bundle["brow"] = build_transition_overlay_mesh(
		source_brow, target_brow, all_surface_arrays(source_brow), overlay_material
	)
	return bundle if bundle["face"] != null and bundle["brow"] != null else {}


static func build_transition_face_mesh(
	source_mesh: ArrayMesh,
	target_mesh: ArrayMesh,
	source_surfaces: Array[Array]
) -> ArrayMesh:
	if source_mesh == null or target_mesh == null \
		or source_surfaces.size() != source_mesh.get_surface_count() \
		or target_mesh.get_surface_count() > source_surfaces.size() \
		or find_mesh_blend_shape(target_mesh, TRANSITION_BLEND_SHAPE) >= 0:
		return null
	var transition_mesh := ArrayMesh.new()
	transition_mesh.blend_shape_mode = target_mesh.blend_shape_mode
	for blend_shape_index in range(target_mesh.get_blend_shape_count()):
		transition_mesh.add_blend_shape(target_mesh.get_blend_shape_name(blend_shape_index))
	transition_mesh.add_blend_shape(TRANSITION_BLEND_SHAPE)
	for surface_index in range(target_mesh.get_surface_count()):
		var target_arrays := mesh_surface_arrays(target_mesh, surface_index)
		var source_arrays: Array = source_surfaces[surface_index]
		if source_arrays.is_empty() or target_arrays.is_empty():
			return null
		var source_vertices: PackedVector3Array = source_arrays[Mesh.ARRAY_VERTEX]
		var target_vertices: PackedVector3Array = target_arrays[Mesh.ARRAY_VERTEX]
		if source_vertices.size() != target_vertices.size():
			push_error("Chibi face blend endpoints have different skin vertex counts.")
			return null
		var base_arrays: Array = target_arrays.duplicate()
		base_arrays[Mesh.ARRAY_VERTEX] = source_vertices
		var source_normals: Variant = source_arrays[Mesh.ARRAY_NORMAL]
		var target_normals: Variant = target_arrays[Mesh.ARRAY_NORMAL]
		if source_normals is PackedVector3Array and target_normals is PackedVector3Array \
			and source_normals.size() == target_normals.size():
			base_arrays[Mesh.ARRAY_NORMAL] = source_normals
		var source_tangents: Variant = source_arrays[Mesh.ARRAY_TANGENT]
		var target_tangents: Variant = target_arrays[Mesh.ARRAY_TANGENT]
		if source_tangents is PackedFloat32Array and target_tangents is PackedFloat32Array \
			and source_tangents.size() == target_tangents.size():
			base_arrays[Mesh.ARRAY_TANGENT] = source_tangents
		var source_index_value: Variant = source_arrays[Mesh.ARRAY_INDEX]
		if source_index_value is PackedInt32Array and not source_index_value.is_empty():
			base_arrays[Mesh.ARRAY_INDEX] = source_index_value
		var transition_shape := _make_transition_shape_arrays(
			base_arrays, target_arrays, target_mesh.blend_shape_mode
		)
		var blend_shapes := mesh_surface_blend_shape_arrays(target_mesh, surface_index)
		blend_shapes.append(transition_shape)
		transition_mesh.add_surface_from_arrays(
			target_mesh.surface_get_primitive_type(surface_index), base_arrays, blend_shapes, {},
			target_mesh.surface_get_format(surface_index) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		)
		transition_mesh.surface_set_material(surface_index, target_mesh.surface_get_material(surface_index))
		store_mesh_surface_data(transition_mesh, surface_index, base_arrays, blend_shapes)
	return transition_mesh


static func build_transition_overlay_mesh(
	source_mesh: ArrayMesh,
	target_mesh: ArrayMesh,
	source_surfaces: Array[Array],
	overlay_material: Material
) -> ArrayMesh:
	if source_mesh == null or target_mesh == null \
		or source_surfaces.size() != source_mesh.get_surface_count():
		return null
	var target_surface_count := target_mesh.get_surface_count()
	var source_surface_count := source_surfaces.size()
	var source_center := _overlay_mesh_center(source_surfaces)
	var target_center := _overlay_mesh_center_from_mesh(target_mesh)
	var transition_mesh := ArrayMesh.new()
	transition_mesh.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	transition_mesh.add_blend_shape(TRANSITION_BLEND_SHAPE)
	var total_surfaces := maxi(source_surface_count, target_surface_count)
	for surface_index in range(total_surfaces):
		var base_arrays: Array
		var target_vertices: PackedVector3Array
		var primitive := Mesh.PRIMITIVE_TRIANGLES
		if surface_index < target_surface_count:
			var target_arrays := mesh_surface_arrays(target_mesh, surface_index)
			if target_arrays.is_empty():
				return null
			var destination_vertices: PackedVector3Array = target_arrays[Mesh.ARRAY_VERTEX]
			base_arrays = target_arrays.duplicate()
			primitive = target_mesh.surface_get_primitive_type(surface_index)
			if surface_index < source_surface_count:
				var source_arrays: Array = source_surfaces[surface_index]
				var source_vertices: PackedVector3Array = source_arrays[Mesh.ARRAY_VERTEX]
				var map := _map_overlay_vertices(source_vertices, destination_vertices, source_arrays, target_arrays)
				base_arrays[Mesh.ARRAY_VERTEX] = _mapped_positions(source_vertices, map)
				var source_colors: PackedColorArray = source_arrays[Mesh.ARRAY_COLOR]
				if not source_colors.is_empty():
					base_arrays[Mesh.ARRAY_COLOR] = _mapped_colors(source_colors, map)
			else:
				base_arrays[Mesh.ARRAY_VERTEX] = _repeat_point(source_center, destination_vertices.size())
			target_vertices = destination_vertices
		else:
			var source_arrays: Array = source_surfaces[surface_index]
			var source_vertices: PackedVector3Array = source_arrays[Mesh.ARRAY_VERTEX]
			base_arrays = source_arrays.duplicate(true)
			target_vertices = _repeat_point(target_center, source_vertices.size())
		var transition_shape := _overlay_transition_shape(base_arrays, target_vertices)
		var blend_shapes: Array = [transition_shape]
		transition_mesh.add_surface_from_arrays(primitive, base_arrays, blend_shapes)
		transition_mesh.surface_set_material(surface_index, overlay_material)
		store_mesh_surface_data(transition_mesh, surface_index, base_arrays, blend_shapes)
	return transition_mesh


static func overlay_topology_matches(source_mesh: ArrayMesh, target_mesh: ArrayMesh) -> bool:
	if source_mesh == null or target_mesh == null \
		or source_mesh.get_surface_count() != target_mesh.get_surface_count():
		return false
	for surface_index in range(source_mesh.get_surface_count()):
		var source_arrays := mesh_surface_arrays(source_mesh, surface_index)
		var target_arrays := mesh_surface_arrays(target_mesh, surface_index)
		if source_arrays.is_empty() or target_arrays.is_empty():
			return false
		var source_vertices: PackedVector3Array = source_arrays[Mesh.ARRAY_VERTEX]
		var target_vertices: PackedVector3Array = target_arrays[Mesh.ARRAY_VERTEX]
		if source_vertices.size() != target_vertices.size():
			return false
		if source_arrays[Mesh.ARRAY_INDEX] != target_arrays[Mesh.ARRAY_INDEX]:
			return false
	return true


static func should_close_mouth_in_two_phases(
	source_surfaces: Array[Array],
	neutral_mesh: ArrayMesh,
	target_index: int
) -> bool:
	if target_index in OPEN_MOUTH_POSE_INDICES or source_surfaces.is_empty() \
		or neutral_mesh == null or neutral_mesh.get_surface_count() == 0:
		return false
	var source_arrays: Array = source_surfaces[0]
	if source_arrays.is_empty():
		return false
	var neutral_arrays := mesh_surface_arrays(neutral_mesh, 0)
	if neutral_arrays.is_empty():
		return false
	var source_height := _overlay_vertical_span(source_arrays[Mesh.ARRAY_VERTEX])
	var neutral_height := _overlay_vertical_span(neutral_arrays[Mesh.ARRAY_VERTEX])
	return source_height > maxf(neutral_height * 1.45, neutral_height + 0.008)


static func build_mouth_close_transition(
	source_mesh: ArrayMesh,
	source_surfaces: Array[Array],
	neutral_mesh: ArrayMesh,
	overlay_material: Material
) -> ArrayMesh:
	if source_mesh == null or neutral_mesh == null \
		or source_surfaces.size() != source_mesh.get_surface_count():
		return null
	var neutral_center := _overlay_mesh_center_from_mesh(neutral_mesh)
	var transition_mesh := ArrayMesh.new()
	transition_mesh.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	transition_mesh.add_blend_shape(TRANSITION_BLEND_SHAPE)
	for surface_index in range(source_surfaces.size()):
		var source_arrays: Array = source_surfaces[surface_index]
		if source_arrays.is_empty():
			return null
		var source_vertices: PackedVector3Array = source_arrays[Mesh.ARRAY_VERTEX]
		var closed_vertices: PackedVector3Array
		if surface_index < neutral_mesh.get_surface_count():
			var neutral_arrays := mesh_surface_arrays(neutral_mesh, surface_index)
			if neutral_arrays.is_empty():
				return null
			var neutral_vertices: PackedVector3Array = neutral_arrays[Mesh.ARRAY_VERTEX]
			var map := _map_overlay_vertices(neutral_vertices, source_vertices, neutral_arrays, source_arrays)
			closed_vertices = _mapped_positions(neutral_vertices, map)
			closed_vertices = _scale_vertices_around(neutral_center, closed_vertices, CLOSED_MOUTH_MIDPOINT_SCALE)
		else:
			closed_vertices = _repeat_point(neutral_center, source_vertices.size())
		var base_arrays: Array = source_arrays.duplicate()
		var transition_shape := _overlay_transition_shape(base_arrays, closed_vertices)
		var blend_shapes: Array = [transition_shape]
		transition_mesh.add_surface_from_arrays(
			source_mesh.surface_get_primitive_type(surface_index), base_arrays, blend_shapes
		)
		var material := source_mesh.surface_get_material(surface_index)
		transition_mesh.surface_set_material(surface_index, overlay_material if material == null else material)
		store_mesh_surface_data(transition_mesh, surface_index, base_arrays, blend_shapes)
	return transition_mesh


static func build_mouth_open_transition(
	target_mesh: ArrayMesh,
	neutral_mesh: ArrayMesh,
	overlay_material: Material
) -> ArrayMesh:
	if target_mesh == null or neutral_mesh == null:
		return null
	var neutral_center := _overlay_mesh_center_from_mesh(neutral_mesh)
	var transition_mesh := ArrayMesh.new()
	transition_mesh.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	transition_mesh.add_blend_shape(TRANSITION_BLEND_SHAPE)
	for surface_index in range(target_mesh.get_surface_count()):
		var target_arrays := mesh_surface_arrays(target_mesh, surface_index)
		if target_arrays.is_empty():
			return null
		var target_vertices: PackedVector3Array = target_arrays[Mesh.ARRAY_VERTEX]
		var closed_vertices: PackedVector3Array
		if surface_index < neutral_mesh.get_surface_count():
			var neutral_arrays := mesh_surface_arrays(neutral_mesh, surface_index)
			if neutral_arrays.is_empty():
				return null
			var neutral_vertices: PackedVector3Array = neutral_arrays[Mesh.ARRAY_VERTEX]
			var map := _map_overlay_vertices(neutral_vertices, target_vertices, neutral_arrays, target_arrays)
			closed_vertices = _mapped_positions(neutral_vertices, map)
			closed_vertices = _scale_vertices_around(neutral_center, closed_vertices, CLOSED_MOUTH_MIDPOINT_SCALE)
		else:
			closed_vertices = _repeat_point(neutral_center, target_vertices.size())
		var base_arrays: Array = target_arrays.duplicate()
		base_arrays[Mesh.ARRAY_VERTEX] = closed_vertices
		var transition_shape := _overlay_transition_shape(base_arrays, target_vertices)
		var blend_shapes: Array = [transition_shape]
		transition_mesh.add_surface_from_arrays(
			target_mesh.surface_get_primitive_type(surface_index), base_arrays, blend_shapes
		)
		transition_mesh.surface_set_material(surface_index, target_mesh.surface_get_material(surface_index))
		store_mesh_surface_data(transition_mesh, surface_index, base_arrays, blend_shapes)
	return transition_mesh


static func find_mesh_blend_shape(mesh: ArrayMesh, shape_name: StringName) -> int:
	if mesh == null:
		return -1
	for blend_shape_index in range(mesh.get_blend_shape_count()):
		if mesh.get_blend_shape_name(blend_shape_index) == shape_name:
			return blend_shape_index
	return -1


static func _read_surface_arrays(mesh: ArrayMesh, surface_index: int) -> Array:
	return mesh.surface_get_arrays(surface_index)


static func _read_surface_blend_shape_arrays(mesh: ArrayMesh, surface_index: int) -> Array:
	return mesh.surface_get_blend_shape_arrays(surface_index)


static func _make_transition_shape_arrays(base_arrays: Array, target_arrays: Array, mode: int) -> Array:
	var result: Array = []
	result.resize(Mesh.ARRAY_MAX)
	var relative := mode == Mesh.BLEND_SHAPE_MODE_RELATIVE
	for attribute in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL]:
		var base_value: Variant = base_arrays[attribute]
		var target_value: Variant = target_arrays[attribute]
		if not target_value is PackedVector3Array:
			continue
		var target_values: PackedVector3Array = target_value
		var base_values: PackedVector3Array = base_value if base_value is PackedVector3Array else PackedVector3Array()
		if target_values.is_empty():
			continue
		if relative and base_values.size() == target_values.size():
			var difference := PackedVector3Array()
			difference.resize(target_values.size())
			for vertex_index in range(target_values.size()):
				difference[vertex_index] = target_values[vertex_index] - base_values[vertex_index]
			result[attribute] = difference
		else:
			result[attribute] = target_values
	var base_tangent_value: Variant = base_arrays[Mesh.ARRAY_TANGENT]
	var target_tangent_value: Variant = target_arrays[Mesh.ARRAY_TANGENT]
	if target_tangent_value is PackedFloat32Array:
		var target_tangents: PackedFloat32Array = target_tangent_value
		var base_tangents: PackedFloat32Array = base_tangent_value if base_tangent_value is PackedFloat32Array else PackedFloat32Array()
		if relative and base_tangents.size() == target_tangents.size():
			var difference := PackedFloat32Array()
			difference.resize(target_tangents.size())
			for value_index in range(target_tangents.size()):
				difference[value_index] = target_tangents[value_index] - base_tangents[value_index]
			result[Mesh.ARRAY_TANGENT] = difference
		else:
			result[Mesh.ARRAY_TANGENT] = target_tangents
	return result


static func _overlay_transition_shape(_base_arrays: Array, target_vertices: PackedVector3Array) -> Array:
	var result: Array = []
	result.resize(Mesh.ARRAY_MAX)
	result[Mesh.ARRAY_VERTEX] = target_vertices
	return result


static func _map_overlay_vertices(
	source_vertices: PackedVector3Array,
	target_vertices: PackedVector3Array,
	source_arrays: Array,
	target_arrays: Array
) -> PackedInt32Array:
	if source_vertices.size() == target_vertices.size():
		var source_indices: PackedInt32Array = source_arrays[Mesh.ARRAY_INDEX]
		var target_indices: PackedInt32Array = target_arrays[Mesh.ARRAY_INDEX]
		if source_indices == target_indices:
			var identity := PackedInt32Array()
			identity.resize(target_vertices.size())
			for vertex_index in range(identity.size()):
				identity[vertex_index] = vertex_index
			return identity
	var map := PackedInt32Array()
	map.resize(target_vertices.size())
	for target_index in range(target_vertices.size()):
		var nearest_index := 0
		var nearest_distance := INF
		for source_index in range(source_vertices.size()):
			var distance := target_vertices[target_index].distance_squared_to(source_vertices[source_index])
			if distance < nearest_distance:
				nearest_distance = distance
				nearest_index = source_index
		map[target_index] = nearest_index
	return map


static func _mapped_positions(source_vertices: PackedVector3Array, map: PackedInt32Array) -> PackedVector3Array:
	var result := PackedVector3Array()
	result.resize(map.size())
	for vertex_index in range(map.size()):
		result[vertex_index] = source_vertices[map[vertex_index]]
	return result


static func _mapped_colors(source_colors: PackedColorArray, map: PackedInt32Array) -> PackedColorArray:
	var result := PackedColorArray()
	result.resize(map.size())
	for vertex_index in range(map.size()):
		result[vertex_index] = source_colors[map[vertex_index]]
	return result


static func _repeat_point(point: Vector3, count: int) -> PackedVector3Array:
	var result := PackedVector3Array()
	result.resize(count)
	for vertex_index in range(count):
		result[vertex_index] = point
	return result


static func _scale_vertices_around(center: Vector3, vertices: PackedVector3Array, scale: float) -> PackedVector3Array:
	var result := PackedVector3Array()
	result.resize(vertices.size())
	for vertex_index in range(vertices.size()):
		result[vertex_index] = center + (vertices[vertex_index] - center) * scale
	return result


static func _overlay_mesh_center(arrays: Array[Array]) -> Vector3:
	if arrays.is_empty():
		return Vector3.ZERO
	var vertices: PackedVector3Array = arrays[0][Mesh.ARRAY_VERTEX]
	return _average_vertex_position(vertices)


static func _overlay_mesh_center_from_mesh(mesh: ArrayMesh) -> Vector3:
	if mesh == null or mesh.get_surface_count() == 0:
		return Vector3.ZERO
	var arrays := mesh_surface_arrays(mesh, 0)
	if arrays.is_empty():
		return Vector3.ZERO
	return _average_vertex_position(arrays[Mesh.ARRAY_VERTEX])


static func _overlay_vertical_span(vertices: PackedVector3Array) -> float:
	if vertices.is_empty():
		return 0.0
	var min_y := INF
	var max_y := -INF
	for vertex in vertices:
		min_y = minf(min_y, vertex.y)
		max_y = maxf(max_y, vertex.y)
	return max_y - min_y


static func _average_vertex_position(vertices: PackedVector3Array) -> Vector3:
	if vertices.is_empty():
		return Vector3.ZERO
	var total := Vector3.ZERO
	for vertex in vertices:
		total += vertex
	return total / float(vertices.size())


static func _apply_vector_shape(
	base_values: PackedVector3Array,
	shape_values: PackedVector3Array,
	weight: float,
	relative: bool
) -> PackedVector3Array:
	var result := PackedVector3Array()
	result.resize(base_values.size())
	for vertex_index in range(base_values.size()):
		result[vertex_index] = base_values[vertex_index] + shape_values[vertex_index] * weight \
			if relative else base_values[vertex_index].lerp(shape_values[vertex_index], weight)
	return result


static func _apply_float_shape(
	base_values: PackedFloat32Array,
	shape_values: PackedFloat32Array,
	weight: float,
	relative: bool
) -> PackedFloat32Array:
	var result := PackedFloat32Array()
	result.resize(base_values.size())
	for value_index in range(base_values.size()):
		result[value_index] = base_values[value_index] + shape_values[value_index] * weight \
			if relative else lerpf(base_values[value_index], shape_values[value_index], weight)
	return result


static func _is_original_brow(point: Vector3) -> bool:
	return point.y >= 0.850 and point.y <= 0.860 and absf(point.x) >= 0.073 \
		and absf(point.x) <= 0.139 and point.z >= 0.228


static func _filter_triangles(
	indices: PackedInt32Array,
	vertices: PackedVector3Array,
	exclude: Callable
) -> PackedInt32Array:
	var visible := PackedInt32Array()
	for triangle_start in range(0, indices.size(), 3):
		var a := indices[triangle_start]
		var b := indices[triangle_start + 1]
		var c := indices[triangle_start + 2]
		if exclude.call(vertices[a]) and exclude.call(vertices[b]) and exclude.call(vertices[c]):
			continue
		visible.append(a)
		visible.append(b)
		visible.append(c)
	# Modular Chibi can put brows alone on a surface. Keep the surface addressable.
	if visible.is_empty() and not indices.is_empty():
		visible = PackedInt32Array([indices[0], indices[0], indices[0]])
	return visible
