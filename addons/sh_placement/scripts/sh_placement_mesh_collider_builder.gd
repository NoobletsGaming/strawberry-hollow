@tool
class_name ShPlacementMeshColliderBuilder
extends RefCounted

## Builds per-instance concave collision from static visual geometry. The host
## decides which assets may use it and supplies the collision layer. Scale is
## baked into triangle positions so the resulting body and shape stay unscaled.

const MAX_COLLISION_TRIANGLES := 65_536
const MAX_MULTIMESH_INSTANCES := 512
const TRANSFORM_TOLERANCE := 0.0005


class BuildResult extends RefCounted:
	var succeeded := false
	var code: StringName = &"invalid"
	var detail := ""
	var shape: ConcavePolygonShape3D
	var faces := PackedVector3Array()
	var body_transform := Transform3D.IDENTITY
	var triangle_count := 0

	static func success(
		value_shape: ConcavePolygonShape3D,
		value_faces: PackedVector3Array,
		value_body_transform: Transform3D
	) -> BuildResult:
		var result := BuildResult.new()
		result.succeeded = true
		result.code = &"ok"
		result.shape = value_shape
		result.faces = value_faces
		result.body_transform = value_body_transform
		result.triangle_count = value_faces.size() / 3
		return result

	static func failure(value_code: StringName, message: String) -> BuildResult:
		var result := BuildResult.new()
		result.code = value_code
		result.detail = message
		return result


## Generates a shape in `collision_parent` space. Attached nodes must share a
## World3D; detached staged nodes must share an ancestor and pass its prepared
## final transform. A callable may exclude asset-specific visual-only meshes.
static func build(
	source_root: Node3D,
	collision_parent: Node3D,
	mesh_filter: Callable = Callable(),
	prepared_ancestor_world_transform: Transform3D = Transform3D.IDENTITY
) -> BuildResult:
	if not is_instance_valid(source_root) or not is_instance_valid(collision_parent):
		return BuildResult.failure(&"invalid_input", "A mesh instance and world collision parent are required.")
	if source_root == collision_parent or source_root.is_ancestor_of(collision_parent):
		return BuildResult.failure(&"scaled_parent", "Generated collision must be a sibling of the scaled visual instance, not its child.")
	if source_root.is_inside_tree() != collision_parent.is_inside_tree():
		return BuildResult.failure(&"different_world", "The visual instance and collision parent must both be attached or both be staged.")
	if source_root.is_inside_tree() and source_root.get_world_3d() != collision_parent.get_world_3d():
		return BuildResult.failure(&"different_world", "The visual instance and collision parent must share a World3D.")
	var common_ancestor := _common_ancestor(source_root, collision_parent)
	if common_ancestor == null:
		return BuildResult.failure(&"different_world", "The visual instance and collision parent need a common scene ancestor.")
	if source_root is CollisionObject3D or not source_root.find_children("*", "CollisionObject3D", true, false).is_empty():
		return BuildResult.failure(&"authored_physics", "Mesh generation does not replace authored physics or trigger collision objects.")
	if source_root is Skeleton3D or not source_root.find_children("*", "Skeleton3D", true, false).is_empty():
		return BuildResult.failure(&"animated_mesh", "Mesh-generated collision supports static geometry without skeletons.")
	if not source_root.find_children("*", "AnimationMixer", true, false).is_empty():
		return BuildResult.failure(&"animated_mesh", "Mesh-generated collision supports static geometry without animation players.")
	var source_world_transform: Transform3D
	var collision_parent_world_transform: Transform3D
	if source_root.is_inside_tree():
		source_world_transform = source_root.global_transform
		collision_parent_world_transform = collision_parent.global_transform
	else:
		if not _is_rigid_basis(prepared_ancestor_world_transform.basis) \
				or not prepared_ancestor_world_transform.origin.is_finite():
			return BuildResult.failure(&"unsupported_transform", "The prepared common ancestor needs a finite, unit-scale world transform.")
		source_world_transform = prepared_ancestor_world_transform * _transform_from_ancestor(common_ancestor, source_root)
		collision_parent_world_transform = prepared_ancestor_world_transform * _transform_from_ancestor(common_ancestor, collision_parent)
	if not _is_supported_static_basis(source_world_transform.basis):
		return BuildResult.failure(&"unsupported_transform", "The visual instance needs positive nonzero scale without shear or reflection.")
	if not _is_rigid_basis(collision_parent_world_transform.basis):
		return BuildResult.failure(&"scaled_parent", "The collision parent must have unit scale and no shear.")
	if not source_world_transform.origin.is_finite() or not collision_parent_world_transform.origin.is_finite():
		return BuildResult.failure(&"unsupported_transform", "The visual and collision transforms must be finite.")

	var physics_global := Transform3D(source_world_transform.basis.orthonormalized(), source_world_transform.origin)
	var parent_inverse := collision_parent_world_transform.affine_inverse()
	var body_transform := parent_inverse * physics_global
	if not _is_rigid_basis(body_transform.basis) or not body_transform.origin.is_finite():
		return BuildResult.failure(&"unsupported_transform", "The generated physics body must remain unscaled and finite.")

	var faces := PackedVector3Array()
	var mesh_count := 0
	var mesh_nodes: Array[MeshInstance3D] = []
	var multimesh_nodes: Array[MultiMeshInstance3D] = []
	if source_root is MeshInstance3D:
		mesh_nodes.append(source_root)
	for candidate in source_root.find_children("*", "MeshInstance3D", true, false):
		if candidate is MeshInstance3D:
			mesh_nodes.append(candidate)
	for candidate in source_root.find_children("*", "MultiMeshInstance3D", true, false):
		if candidate is MultiMeshInstance3D:
			multimesh_nodes.append(candidate)

	var physics_inverse := physics_global.affine_inverse()
	for mesh_instance in mesh_nodes:
		if not _is_visible_from_ancestor(mesh_instance, common_ancestor) \
				or not _include_mesh(mesh_filter, mesh_instance):
			continue
		if mesh_instance.mesh == null:
			continue
		var mesh_world_transform: Transform3D = mesh_instance.global_transform \
			if source_root.is_inside_tree() else prepared_ancestor_world_transform * _transform_from_ancestor(common_ancestor, mesh_instance)
		var mesh_to_body := physics_inverse * mesh_world_transform
		var append_result := _append_mesh_faces(mesh_instance.mesh, mesh_to_body, faces)
		if not append_result.succeeded:
			return append_result
		mesh_count += 1

	for multimesh_instance in multimesh_nodes:
		if not _is_visible_from_ancestor(multimesh_instance, common_ancestor) \
				or not _include_mesh(mesh_filter, multimesh_instance):
			continue
		var multimesh := multimesh_instance.multimesh
		if multimesh == null or multimesh.mesh == null:
			continue
		var instance_count: int = multimesh.instance_count
		if instance_count > MAX_MULTIMESH_INSTANCES:
			return BuildResult.failure(&"too_complex", "The selected static model exceeds the %d-instance collider limit." % MAX_MULTIMESH_INSTANCES)
		for instance_index in instance_count:
			var multimesh_world_transform: Transform3D = multimesh_instance.global_transform \
				if source_root.is_inside_tree() else prepared_ancestor_world_transform * _transform_from_ancestor(common_ancestor, multimesh_instance)
			var instance_transform := multimesh_world_transform * multimesh.get_instance_transform(instance_index)
			var mesh_to_body := physics_inverse * instance_transform
			var append_result := _append_mesh_faces(multimesh.mesh, mesh_to_body, faces)
			if not append_result.succeeded:
				return append_result
			mesh_count += 1

	if mesh_count == 0 or faces.is_empty():
		return BuildResult.failure(&"no_triangles", "The selected static model has no visible triangle mesh to collide with.")
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(faces)
	return BuildResult.success(shape, faces, body_transform)


## Creates a runtime StaticBody3D that can be attached beside the visual scene.
## The returned body does not own the visual instance or alter shared resources.
static func make_body(result: BuildResult, collision_layer: int) -> StaticBody3D:
	if result == null or not result.succeeded or result.shape == null:
		return null
	var body := StaticBody3D.new()
	body.name = "GeneratedMeshCollision"
	# The host owns world-layer policy; this helper only constructs geometry.
	body.collision_layer = collision_layer
	body.collision_mask = 0
	body.transform = result.body_transform
	var collision := CollisionShape3D.new()
	collision.name = "CollisionShape3D"
	collision.shape = result.shape
	body.add_child(collision)
	return body


## Builds a transient, unowned surface overlay for the generated triangles.
## Add it as an internal child and free it when the edit preview ends.
static func make_preview(result: BuildResult, collision_parent: Node3D) -> MeshInstance3D:
	if result == null or not result.succeeded or collision_parent == null:
		return null
	var preview_mesh := ArrayMesh.new()
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = result.faces
	var normals := PackedVector3Array()
	normals.resize(result.faces.size())
	for triangle_start in range(0, result.faces.size(), 3):
		var a: Vector3 = result.faces[triangle_start]
		var b: Vector3 = result.faces[triangle_start + 1]
		var c: Vector3 = result.faces[triangle_start + 2]
		var cross := (b - a).cross(c - a)
		var normal := cross.normalized() if cross.length_squared() > 0.000001 else Vector3.UP
		normals[triangle_start] = normal
		normals[triangle_start + 1] = normal
		normals[triangle_start + 2] = normal
	arrays[Mesh.ARRAY_NORMAL] = normals
	preview_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = Color(0.20, 0.96, 0.78, 0.30)
	preview_mesh.surface_set_material(0, material)
	var preview := MeshInstance3D.new()
	preview.name = "GeneratedMeshCollisionPreview"
	preview.mesh = preview_mesh
	preview.transform = result.body_transform
	preview.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	collision_parent.add_child(preview, false, Node.INTERNAL_MODE_BACK)
	return preview


static func _include_mesh(mesh_filter: Callable, mesh_instance: Node3D) -> bool:
	if not mesh_filter.is_valid():
		return true
	var decision: Variant = mesh_filter.call(mesh_instance)
	return typeof(decision) == TYPE_BOOL and decision


static func _common_ancestor(first: Node, second: Node) -> Node:
	var second_ancestors: Dictionary = {}
	var candidate: Node = second
	while candidate != null:
		second_ancestors[candidate.get_instance_id()] = candidate
		candidate = candidate.get_parent()
	candidate = first
	while candidate != null:
		if second_ancestors.has(candidate.get_instance_id()):
			return candidate
		candidate = candidate.get_parent()
	return null


static func _transform_from_ancestor(ancestor: Node, descendant: Node3D) -> Transform3D:
	var transform := Transform3D.IDENTITY
	var candidate: Node = descendant
	while candidate != ancestor:
		if candidate is Node3D:
			transform = (candidate as Node3D).transform * transform
		candidate = candidate.get_parent()
		if candidate == null:
			return Transform3D.IDENTITY
	return transform


static func _is_visible_from_ancestor(node: Node3D, ancestor: Node) -> bool:
	var candidate: Node = node
	while candidate != ancestor:
		if candidate is Node3D and not (candidate as Node3D).visible:
			return false
		candidate = candidate.get_parent()
		if candidate == null:
			return false
	return true


static func _append_mesh_faces(
	mesh: Mesh,
	mesh_to_body: Transform3D,
	into_faces: PackedVector3Array
) -> BuildResult:
	if mesh == null:
		return BuildResult.success(null, PackedVector3Array(), Transform3D.IDENTITY)
	var mesh_shape := mesh.create_trimesh_shape()
	if mesh_shape == null:
		return BuildResult.failure(&"invalid_mesh", "Godot could not create triangle collision from one of the selected meshes.")
	var source_faces := mesh_shape.get_faces()
	if source_faces.is_empty():
		return BuildResult.success(null, PackedVector3Array(), Transform3D.IDENTITY)
	if source_faces.size() % 3 != 0:
		return BuildResult.failure(&"invalid_mesh", "A mesh returned an incomplete triangle list.")
	if (into_faces.size() + source_faces.size()) / 3 > MAX_COLLISION_TRIANGLES:
		return BuildResult.failure(&"too_complex", "The selected static model exceeds the %d-triangle collider limit." % MAX_COLLISION_TRIANGLES)
	for vertex in source_faces:
		var transformed: Vector3 = mesh_to_body * vertex
		if not transformed.is_finite():
			return BuildResult.failure(&"invalid_mesh", "The selected mesh contains non-finite transformed vertices.")
		into_faces.append(transformed)
	return BuildResult.success(null, PackedVector3Array(), Transform3D.IDENTITY)


static func _is_supported_static_basis(basis: Basis) -> bool:
	if basis.determinant() <= 0.0:
		return false
	var x_length := basis.x.length()
	var y_length := basis.y.length()
	var z_length := basis.z.length()
	if not is_finite(x_length) or not is_finite(y_length) or not is_finite(z_length) \
			or minf(x_length, minf(y_length, z_length)) <= 0.000001:
		return false
	var x_axis := basis.x / x_length
	var y_axis := basis.y / y_length
	var z_axis := basis.z / z_length
	return absf(x_axis.dot(y_axis)) <= TRANSFORM_TOLERANCE \
		and absf(x_axis.dot(z_axis)) <= TRANSFORM_TOLERANCE \
		and absf(y_axis.dot(z_axis)) <= TRANSFORM_TOLERANCE


static func _is_rigid_basis(basis: Basis) -> bool:
	if basis.determinant() <= 0.0:
		return false
	return absf(basis.x.length() - 1.0) <= TRANSFORM_TOLERANCE \
		and absf(basis.y.length() - 1.0) <= TRANSFORM_TOLERANCE \
		and absf(basis.z.length() - 1.0) <= TRANSFORM_TOLERANCE \
		and absf(basis.x.dot(basis.y)) <= TRANSFORM_TOLERANCE \
		and absf(basis.x.dot(basis.z)) <= TRANSFORM_TOLERANCE \
		and absf(basis.y.dot(basis.z)) <= TRANSFORM_TOLERANCE
