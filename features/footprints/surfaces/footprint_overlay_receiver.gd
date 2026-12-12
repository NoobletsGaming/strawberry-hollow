class_name FootprintOverlayReceiver
extends Node
## Fading prints drawn on one mesh through a material overlay, in the mesh's own
## space, so they stay put when the body moves. Used by `OverlayFootprintSurface`.

const FOOTPRINT_SHADER := preload("res://features/footprints/shaders/footprint_overlay.gdshader")
const MAX_STAMPS := 16
const HOLD_TIME := 0.35
const LIFETIME := 2.0
const CONTACT_BOUNDS_MARGIN := 0.20

var active_stamp_count: int:
	get:
		return _count

var _mesh: MeshInstance3D
var _original_overlay: Material
var _overlay_material: ShaderMaterial
var _poses := PackedVector4Array()
var _forwards := PackedVector4Array()
var _normals := PackedVector4Array()
var _styles := PackedVector4Array()
var _ages := PackedFloat32Array()
var _count := 0


func _ready() -> void:
	_poses.resize(MAX_STAMPS)
	_forwards.resize(MAX_STAMPS)
	_normals.resize(MAX_STAMPS)
	_styles.resize(MAX_STAMPS)
	_ages.resize(MAX_STAMPS)
	set_process(false)


func setup(mesh: MeshInstance3D) -> void:
	_mesh = mesh
	if not is_instance_valid(_mesh) or _mesh.mesh == null:
		return
	_original_overlay = _mesh.material_overlay


func stamp(world_position: Vector3, world_normal: Vector3, world_forward: Vector3, side: StringName) -> bool:
	if not is_instance_valid(_mesh) or _mesh.mesh == null:
		return false
	var normal := world_normal.normalized()
	var mesh_transform := _mesh.get_global_transform_interpolated()
	if normal.is_zero_approx() or is_zero_approx(mesh_transform.basis.determinant()):
		return false
	var local_position := mesh_transform.affine_inverse() * (world_position + normal * 0.004)
	if not _mesh.get_aabb().grow(CONTACT_BOUNDS_MARGIN).has_point(local_position):
		return false
	var local_normal := (mesh_transform.basis.transposed() * normal).normalized()
	var local_forward := mesh_transform.basis.inverse() * world_forward
	local_forward -= local_normal * local_forward.dot(local_normal)
	local_forward = local_forward.normalized()
	if local_forward.is_zero_approx():
		return false
	if _overlay_material == null:
		_overlay_material = ShaderMaterial.new()
		_overlay_material.shader = FOOTPRINT_SHADER
		_overlay_material.next_pass = _original_overlay
	if _count == MAX_STAMPS:
		_remove_first()
	_poses[_count] = Vector4(local_position.x, local_position.y, local_position.z, -1.0 if side == &"foot_l" else 1.0)
	_forwards[_count] = Vector4(local_forward.x, local_forward.y, local_forward.z, 0.0)
	_normals[_count] = Vector4(local_normal.x, local_normal.y, local_normal.z, 0.0)
	_styles[_count] = Vector4(1.0, 0.0, 0.0, 0.0)
	_ages[_count] = 0.0
	_count += 1
	if _mesh.material_overlay != _overlay_material:
		_mesh.material_overlay = _overlay_material
	set_process(true)
	_publish()
	return true


func clear() -> void:
	_count = 0
	set_process(false)
	_publish()
	_restore_overlay()
	_overlay_material = null


func _process(delta: float) -> void:
	for i in _count:
		_ages[i] += delta
		var style := _styles[i]
		style.x = 1.0 - smoothstep(HOLD_TIME, LIFETIME, _ages[i])
		_styles[i] = style
	while _count > 0 and _ages[0] >= LIFETIME:
		_remove_first()
	if _count == 0:
		_restore_overlay()
		_overlay_material = null
	else:
		_publish()
	set_process(_count > 0)


func _remove_first() -> void:
	for i in range(1, _count):
		_poses[i - 1] = _poses[i]
		_forwards[i - 1] = _forwards[i]
		_normals[i - 1] = _normals[i]
		_styles[i - 1] = _styles[i]
		_ages[i - 1] = _ages[i]
	_count -= 1


func _publish() -> void:
	if _overlay_material == null:
		return
	_overlay_material.set_shader_parameter(&"receiver_stamp_count", _count)
	if _count == 0:
		return
	_overlay_material.set_shader_parameter(&"receiver_stamp_pose", _poses)
	_overlay_material.set_shader_parameter(&"receiver_stamp_forward", _forwards)
	_overlay_material.set_shader_parameter(&"receiver_stamp_normal", _normals)
	_overlay_material.set_shader_parameter(&"receiver_stamp_style", _styles)


func _restore_overlay() -> void:
	if is_instance_valid(_mesh) and _mesh.material_overlay == _overlay_material:
		_mesh.material_overlay = _original_overlay


func _exit_tree() -> void:
	_restore_overlay()
	_overlay_material = null
