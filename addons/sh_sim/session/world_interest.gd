class_name WorldInterest
extends RefCounted

## Where the people in this world are, for anything that does more work near
## them: chunk streaming, nearest-first simulation, view culling. A source is
## either a tracked node, read live, or a position someone keeps setting, such
## as a LAN peer's last reported pose. Keys are the caller's choice (`&"runner"`,
## `&"peer_2"`). A tracked node that is freed drops out on the next read.

var _nodes: Dictionary[StringName, WeakRef] = {}
var _points: Dictionary[StringName, Vector3] = {}


## Follow a node's global position under `key`. Replaces any earlier source.
func track(key: StringName, node: Node3D) -> void:
	_points.erase(key)
	if node == null:
		_nodes.erase(key)
		return
	_nodes[key] = weakref(node)


## Report a position under `key`. Replaces any earlier source. Non-finite
## positions are ignored.
func set_position(key: StringName, position: Vector3) -> void:
	if not position.is_finite():
		return
	_nodes.erase(key)
	_points[key] = position


func remove(key: StringName) -> void:
	_nodes.erase(key)
	_points.erase(key)


func has(key: StringName) -> bool:
	return _points.has(key) or _live_node(key) != null


## The source's current position, or `fallback` if there is none.
func position_of(key: StringName, fallback := Vector3.ZERO) -> Vector3:
	if _points.has(key):
		return _points[key]
	var node := _live_node(key)
	return node.global_position if node != null else fallback


## The key a live tracked node is followed under, or empty if it is not.
func key_of(node: Node) -> StringName:
	if node == null:
		return &""
	for key in keys():
		if _live_node(key) == node:
			return key
	return &""


## Every source's current position, sorted by key so the order is stable.
func positions() -> Array[Vector3]:
	var found: Array[Vector3] = []
	for key in keys():
		found.append(position_of(key))
	return found


## Every live source, sorted.
func keys() -> Array[StringName]:
	var found: Array[StringName] = []
	for key: StringName in _nodes.keys():
		if _live_node(key) != null:
			found.append(key)
	for key: StringName in _points.keys():
		found.append(key)
	found.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return found


func clear() -> void:
	_nodes.clear()
	_points.clear()


## The tracked node if it still exists and is in a tree; forgets it otherwise.
func _live_node(key: StringName) -> Node3D:
	var ref: WeakRef = _nodes.get(key)
	if ref == null:
		return null
	var node := ref.get_ref() as Node3D
	if node == null:
		_nodes.erase(key)
		return null
	return node if node.is_inside_tree() else null
