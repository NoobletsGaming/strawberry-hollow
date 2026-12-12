class_name FootprintService
extends WorldService
## Footprints for one loaded level: the system that joins `FootprintMaker`s
## (things that walk) to `FootprintSurface`s (things that take prints).
##
## When the session starts it finds every maker and surface in the level, and
## any added later (a streamed chunk, a spawned critter), and lets go of each
## as it leaves. A maker's step goes to the surface that takes the body under
## the foot; with no such surface nothing happens. Prints are presentation:
## they fade within seconds and nothing is saved.
##
## `LivingWorld.open()` adds it to every level session. Levels only place
## surfaces; walkers only carry makers.

var _level: Node
var _makers: Array[FootprintMaker] = []
var _surfaces: Array[FootprintSurface] = []


static func of(world_session: WorldSession) -> FootprintService:
	return world_session.get_service(FootprintService) as FootprintService if world_session != null else null


func makers() -> Array[FootprintMaker]:
	return _makers.duplicate()


func surfaces() -> Array[FootprintSurface]:
	return _surfaces.duplicate()


## The surface that takes a step on the body with `support_rid`, or null.
func surface_for(support_rid: RID) -> FootprintSurface:
	if not support_rid.is_valid():
		return null
	for surface in _surfaces:
		if is_instance_valid(surface) and surface.takes(support_rid):
			return surface
	return null


func plant(maker: FootprintMaker, side: StringName, position: Vector3, normal: Vector3, forward: Vector3,
		support_rid: RID) -> void:
	var surface := surface_for(support_rid)
	if surface != null:
		surface.step(maker, side, position, normal, forward)


func hold(maker: FootprintMaker, side: StringName, position: Vector3, forward: Vector3, support_rid: RID) -> bool:
	var surface := surface_for(support_rid)
	if surface == null or not surface.hold(maker, side, position, forward):
		return false
	maker.set_held(side, position)
	return true


func release(maker: FootprintMaker, side: StringName) -> void:
	for surface in _surfaces:
		if is_instance_valid(surface):
			surface.release(maker, side)


## Remove every print in the level.
func clear() -> void:
	for maker in _makers:
		if is_instance_valid(maker):
			for side in FootprintMaker.SIDES:
				maker.set_held(side, Vector3.INF)
	for surface in _surfaces:
		if is_instance_valid(surface):
			surface.clear()


func _start() -> void:
	_level = session.get_parent()
	if _level == null:
		return
	_visit(_level)
	session.get_tree().node_added.connect(_on_node_added)


func _close() -> void:
	var tree := session.get_tree() if session != null and session.is_inside_tree() else null
	if tree != null and tree.node_added.is_connected(_on_node_added):
		tree.node_added.disconnect(_on_node_added)
	for maker in _makers:
		if is_instance_valid(maker) and maker.service == self:
			maker.service = null
	_makers.clear()
	_surfaces.clear()
	_level = null


func _visit(node: Node) -> void:
	_add(node)
	for child in node.get_children():
		_visit(child)


func _on_node_added(node: Node) -> void:
	if (node is FootprintMaker or node is FootprintSurface) and is_instance_valid(_level) \
			and _level.is_ancestor_of(node):
		_add(node)


func _add(node: Node) -> void:
	if node is FootprintMaker and not _makers.has(node):
		var maker := node as FootprintMaker
		_makers.append(maker)
		maker.service = self
		maker.tree_exiting.connect(_forget_maker.bind(maker), CONNECT_ONE_SHOT)
	elif node is FootprintSurface and not _surfaces.has(node):
		_surfaces.append(node as FootprintSurface)
		node.tree_exiting.connect(_forget_surface.bind(node), CONNECT_ONE_SHOT)


func _forget_maker(maker: FootprintMaker) -> void:
	_makers.erase(maker)
	if maker.service == self:
		for side in FootprintMaker.SIDES:
			release(maker, side)
		maker.service = null


func _forget_surface(surface: FootprintSurface) -> void:
	_surfaces.erase(surface)
