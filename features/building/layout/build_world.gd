class_name BuildWorld
extends Node3D

## Shows a BuildLayout in the world. Each item is a holder placed exactly where
## the data says, with a `Visual` child that may lift or bounce for feel.

var _layout: BuildLayout
var _nodes: Dictionary[int, Node3D] = {}


func setup(layout: BuildLayout) -> void:
	_layout = layout
	layout.changed.connect(sync)
	sync()


func node_of(id: int) -> Node3D:
	return _nodes.get(id)


## A holder for an item, not yet part of the arrangement.
func make_node(def: BuildItemDef) -> Node3D:
	var holder := Node3D.new()
	holder.name = String(def.id).to_pascal_case()
	var visual := def.scene.instantiate() as Node3D
	visual.name = "Visual"
	holder.add_child(visual)
	if def.solid_on_foot:
		var body := StaticBody3D.new()
		body.name = "Body"
		body.collision_mask = 0
		var shape := BoxShape3D.new()
		shape.size = def.size
		var collision := CollisionShape3D.new()
		collision.shape = shape
		collision.position.y = def.size.y * 0.5
		body.add_child(collision)
		holder.add_child(body)
	add_child(holder, true)
	return holder


## Put every node back where the data has it.
func sync() -> void:
	for id in _layout.ids():
		if not _nodes.has(id):
			_nodes[id] = make_node(_layout.def(_layout.item(id).def))
		_nodes[id].global_transform = _layout.world_of(id)
	for id: int in _nodes.keys():
		if _layout.item(id).is_empty():
			_nodes[id].queue_free()
			_nodes.erase(id)
