extends Control
class_name LevelMapRenderer

## A hidden HUD-owned viewport warms one generated map for the lifetime of its level.

var _viewport: SubViewport
var _camera: Camera3D
var _mesh_instance: MeshInstance3D
var _warm_surface: TextureRect
var _geometry: LevelMapGeometry


func get_texture() -> ViewportTexture:
	return _viewport.get_texture() if _viewport != null else null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	modulate.a = 0.0
	position = Vector2(-2.0, -2.0)
	size = Vector2.ONE
	_viewport = SubViewport.new()
	_viewport.name = "LevelMapRenderViewport"
	_viewport.transparent_bg = true
	_viewport.own_world_3d = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_viewport)
	_camera = Camera3D.new()
	_camera.name = "MapCamera"
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	_camera.current = true
	_viewport.add_child(_camera)
	_mesh_instance = MeshInstance3D.new()
	_mesh_instance.name = "MapGeometry"
	_viewport.add_child(_mesh_instance)
	_warm_surface = TextureRect.new()
	_warm_surface.name = "WarmSurface"
	_warm_surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_warm_surface.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_warm_surface.texture = _viewport.get_texture()
	add_child(_warm_surface)
	_warm_surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func prepare(geometry: LevelMapGeometry) -> ViewportTexture:
	if geometry == null or geometry.mesh == null or not geometry.bounds_xz.has_area():
		return null
	if _geometry == geometry:
		return _viewport.get_texture()
	_geometry = geometry
	var bounds := geometry.bounds_xz
	var aspect := bounds.size.x / bounds.size.y
	var render_size: Vector2i
	if aspect >= 1.0:
		render_size = Vector2i(1024, maxi(1, roundi(1024.0 / aspect)))
	else:
		render_size = Vector2i(maxi(1, roundi(1024.0 * aspect)), 1024)
	_viewport.size = render_size
	var center := Vector3(bounds.position.x + bounds.size.x * 0.5, 0.0, bounds.position.y + bounds.size.y * 0.5)
	var mesh_bounds := geometry.mesh.get_aabb()
	center.y = mesh_bounds.position.y + mesh_bounds.size.y * 0.5
	_camera.position = center + Vector3(0.0, maxf(bounds.size.x, bounds.size.y) * 0.8 + mesh_bounds.size.y + 10.0, 0.0)
	_camera.size = maxf(bounds.size.y, bounds.size.x * float(render_size.y) / float(render_size.x))
	_mesh_instance.mesh = geometry.mesh
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mesh_instance.material_override = material
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	return _viewport.get_texture()
