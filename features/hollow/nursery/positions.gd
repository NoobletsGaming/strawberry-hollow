extends RefCounted
## Keep the logical slot, actor, animation and material. Only the addresses
## change. All nodes are local to the same, unrotated glade.
const PLOT := preload("res://features/hollow/meadow/sites.gd")
const POCKETS := preload("res://features/hollow/nursery/pockets.gd")
var carried_id := 0
var _saved := {}


func _place(node: Node3D, foot: Vector3) -> void:
	if node.position == foot:
		return
	node.position = foot
	if node.is_inside_tree():
		node.reset_physics_interpolation()


func sync(glade: Node, held: int) -> Dictionary:
	carried_id = 0
	var terrain: PLOT = glade.terrain
	if not is_instance_valid(terrain) or glade._condition.is_empty():
		return {}
	# A rejected write leaves the new arrangement in memory for flush().
	# Until that succeeds, return the actor to the last visible bed.
	if not glade.sim._dirty:
		_saved = glade.sim.nursery.state()
	if not _saved.is_empty():
		var bank: Vector3 = glade.sim.nursery.reed_position(_saved.reed)
		if terrain.reed_bank.position != bank:
			# Keep the existing excluded collider and the bee's bundle anchor.
			_place(terrain.reed_bank,bank)
			if terrain.stump.is_inside_tree():
				terrain.stump.force_update_transform()
	for i in terrain.pots.size():
		var pot := terrain.pots[i]
		if not _saved.is_empty():
			# AfterRain is a child of this same mound.
			_place(pot,POCKETS.bed_position(_saved.beds[i]))
		var bloom := glade.flowers.get(i) as Node3D
		if not is_instance_valid(bloom):
			continue
		if held > 0 and not _saved.is_empty() and glade._plants[i].get("id") == held:
			carried_id = held
		else:
			_place(bloom,pot.position + Vector3.UP * PLOT.DIRT)
	var bee := int(_saved.get("resident_id",0))
	glade._condition.resident = bee > 0 and glade._condition.resident_id == bee and is_instance_valid(glade.guest)
	if is_instance_valid(glade.guest):
		glade.guest.visible = glade._condition.resident
	return _saved
