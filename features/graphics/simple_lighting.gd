class_name SimpleLighting
extends Node

## Cheaper lighting for Low graphics: light is worked out at each mesh corner
## instead of at every pixel, which is most of a slow phone's frame.
##
## GameSettings owns the one instance and switches it with the quality. It
## changes the materials and shaders in place, so code that compares shaders or
## keeps a material still works, and puts them back when the quality goes up.
## Unshaded materials and see-through shaders, such as water, are left alone.
##
## Nodes are covered when they enter the tree. Code that later gives a node a
## brand new material passes it to `cover_material()`.

## Marks a changed material. Copies carry the mark, so they are restored too.
const MARK := &"simple_lighting"
const KEEP_SHADERS_WITH := ["unshaded", "vertex_lighting", "blend_mix", "shadow_to_opacity", "void light("]

static var _on := false
## Stays true after the first use: until then new nodes need no look at all.
static var _used := false
## Instance ids of changed materials, so a freed one is not kept alive.
static var _materials: Dictionary[int, bool] = {}
## Changed shader to its authored code.
static var _shader_code: Dictionary[Shader, String] = {}

var _new_nodes: Array[GeometryInstance3D] = []


func _ready() -> void:
	get_tree().node_added.connect(_on_node_added)
	get_tree().scene_changed.connect(_forget_freed)


## Without this the list would grow with every level visited.
static func _forget_freed() -> void:
	for id: int in _materials.keys():
		if not is_instance_id_valid(id):
			_materials.erase(id)


static func is_on() -> bool:
	return _on


func set_on(on: bool) -> void:
	if _on == on:
		return
	_on = on
	_used = true
	if not on:
		for shader in _shader_code:
			shader.code = _shader_code[shader]
		_shader_code.clear()
		for id in _materials:
			if is_instance_id_valid(id):
				cover_material(instance_from_id(id) as Material)
		_materials.clear()
	for node in get_tree().root.find_children("*", "GeometryInstance3D", true, false):
		_cover_node(node as GeometryInstance3D)


## Gives a material the lighting of the current quality.
static func cover_material(material: Material) -> void:
	if material == null or not _used:
		return
	if material is BaseMaterial3D:
		var base := material as BaseMaterial3D
		if _on and base.shading_mode == BaseMaterial3D.SHADING_MODE_PER_PIXEL:
			base.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
			base.set_meta(MARK, true)
			_materials[base.get_instance_id()] = true
		elif not _on and base.has_meta(MARK):
			base.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
			base.remove_meta(MARK)
	elif material is ShaderMaterial and _on:
		_cover_shader((material as ShaderMaterial).shader)
	cover_material(material.next_pass)


static func _cover_shader(shader: Shader) -> void:
	if shader == null or _shader_code.has(shader) or shader.get_mode() != Shader.MODE_SPATIAL:
		return
	var code := shader.code
	for word: String in KEEP_SHADERS_WITH:
		if code.contains(word):
			return
	if not code.contains("render_mode "):
		return
	_shader_code[shader] = code
	shader.code = code.replace("render_mode ", "render_mode vertex_lighting, ")


func _cover_node(node: GeometryInstance3D) -> void:
	cover_material(node.material_override)
	cover_material(node.material_overlay)
	var mesh: Mesh = null
	if node is MeshInstance3D:
		mesh = (node as MeshInstance3D).mesh
		for surface in (node as MeshInstance3D).get_surface_override_material_count():
			cover_material((node as MeshInstance3D).get_surface_override_material(surface))
	elif node is MultiMeshInstance3D and (node as MultiMeshInstance3D).multimesh != null:
		mesh = (node as MultiMeshInstance3D).multimesh.mesh
	if mesh != null:
		for surface in mesh.get_surface_count():
			cover_material(mesh.surface_get_material(surface))


func _on_node_added(node: Node) -> void:
	if not _used or not node is GeometryInstance3D:
		return
	if _new_nodes.is_empty():
		_cover_new_nodes.call_deferred()
	_new_nodes.append(node as GeometryInstance3D)


## Runs after the new nodes' own `_ready`, which often makes their materials.
func _cover_new_nodes() -> void:
	var nodes := _new_nodes
	_new_nodes = []
	for node: Variant in nodes:
		if is_instance_valid(node):
			_cover_node(node as GeometryInstance3D)
