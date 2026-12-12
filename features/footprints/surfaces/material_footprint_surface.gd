class_name MaterialFootprintSurface
extends FootprintSurface
## Flat footprints on bodies whose meshes draw them themselves: their
## `ShaderMaterial` includes `footprint_stamps.gdshaderinc`. One trail covers
## every body listed, so a print near a seam between two of them shows on both.
## The listed bodies' meshes using `shader` share one copy of its material.
##
##     var deck := MaterialFootprintSurface.new()
##     deck.shader = preload("res://levels/rooftop_gym/shaders/gym_grid.gdshader")
##     deck.bodies = [^"../MainDeck", ^"../MainDeckEast"]
##     rooftop_deck.add_child(deck)

## The bodies that take prints, relative to this node.
@export var bodies: Array[NodePath] = []
## The shader whose materials draw the prints.
@export var shader: Shader
## Steeper contacts than this (the dot of the normal with up) take no print.
@export var min_up := 0.25

var _rids: Array[RID] = []
var _material: ShaderMaterial
var _trail: FootprintTrail


func _ready() -> void:
	for path in bodies:
		var body := get_node_or_null(path) as CollisionObject3D
		if body == null:
			push_warning("%s: no body at %s" % [get_path(), path])
			continue
		_rids.append(body.get_rid())
		for mesh in body.find_children("*", "MeshInstance3D", true, false):
			var source := (mesh as MeshInstance3D).material_override as ShaderMaterial
			if source == null or source.shader != shader:
				continue
			if _material == null:
				_material = source.duplicate() as ShaderMaterial
			(mesh as MeshInstance3D).material_override = _material
	if _material != null:
		_trail = FootprintTrail.new()
		_trail.name = "FootprintTrail"
		add_child(_trail)
		_trail.setup(_publish)


func takes(support_rid: RID) -> bool:
	return _trail != null and _rids.has(support_rid)


func step(_maker: FootprintMaker, side: StringName, position: Vector3, normal: Vector3, forward: Vector3) -> void:
	if normal.normalized().dot(Vector3.UP) < min_up:
		return
	_trail.stamp(position, forward, side)


func clear() -> void:
	if _trail != null:
		_trail.clear()


func _publish(count: int, poses: PackedVector4Array, styles: PackedVector4Array) -> void:
	_material.set_shader_parameter(&"footprint_count", count)
	if count == 0:
		return
	_material.set_shader_parameter(&"footprint_pose", poses)
	_material.set_shader_parameter(&"footprint_style", styles)
