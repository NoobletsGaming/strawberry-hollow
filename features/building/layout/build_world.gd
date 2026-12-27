class_name BuildWorld
extends Node3D

## Shows a BuildLayout in the world. Each item is a holder placed exactly where
## the data says, with a `Visual` child that may lift or bounce for feel.

var _layout: BuildLayout
static var _paints: Dictionary[Color, StandardMaterial3D] = {}

## Items being held, which keep showing wherever they are carried.
var in_hand: Array[int] = []

var _nodes: Dictionary[int, Node3D] = {}


func setup(layout: BuildLayout) -> void:
	_layout = layout
	layout.changed.connect(sync)
	sync()


func node_of(id: int) -> Node3D:
	return _nodes.get(id)


## Show a finish on an item's art: paint it, or switch to its version.
static func paint(art: Node, def: BuildItemDef, finish: BuildFinishDef) -> void:
	if finish == null:
		return
	for each in def.finishes:
		var version := art.find_child("Finish_" + String(each.id), true, false) as Node3D
		if version != null:
			version.visible = each.id == finish.id
	for mesh in art.find_children("*", "MeshInstance3D", true, false):
		var instance := mesh as MeshInstance3D
		for index in instance.mesh.get_surface_count():
			var material := instance.mesh.surface_get_material(index)
			var wanted := finish.recolour and material != null \
					and (finish.material_name.is_empty() or material.resource_name == finish.material_name)
			instance.set_surface_override_material(index, _paint_of(finish.swatch) if wanted else null)


## One shared material for each colour, so repainting does not churn materials.
static func _paint_of(colour: Color) -> StandardMaterial3D:
	if not _paints.has(colour):
		var painted := StandardMaterial3D.new()
		painted.albedo_color = colour
		painted.roughness = 0.9
		SimpleLighting.cover_material(painted)
		_paints[colour] = painted
	return _paints[colour]


## A holder for an item, not yet part of the arrangement.
func make_node(def: BuildItemDef, preview := false) -> Node3D:
	var holder := Node3D.new()
	holder.name = String(def.id).to_pascal_case()
	var visual := def.scene.instantiate() as Node3D
	visual.name = "Visual"
	holder.add_child(visual)
	if def.solid_on_foot and not preview:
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


## Show what the layout says is in sight, and the lids set aside to look inside.
## Items in hand are left to whoever is holding them.
func show_hidden() -> void:
	for id: int in _nodes:
		if _layout.item(id).is_empty():
			continue
		if not id in in_hand:
			_nodes[id].visible = not _layout.is_hidden(id)
		var def := _layout.def(_layout.item(id).def)
		if def.surfaces.any(func(each: BuildSurfaceDef) -> bool: return each.clearance > 0.0):
			var lid := _nodes[id].get_node("Visual").get_node_or_null("Top") as Node3D
			if lid != null:
				lid.visible = not _layout.inside


func _process(_delta: float) -> void:
	if _layout != null:
		show_hidden()


## Put every node back where the data has it.
func sync() -> void:
	for id in _layout.ids():
		if not _nodes.has(id):
			_nodes[id] = make_node(_layout.def(_layout.item(id).def))
		_nodes[id].global_transform = _layout.world_of(id)
		paint(_nodes[id].get_node("Visual"), _layout.def(_layout.item(id).def), _layout.finish_of(_layout.item(id)))
	for id: int in _nodes.keys():
		if _layout.item(id).is_empty():
			_nodes[id].queue_free()
			_nodes.erase(id)
