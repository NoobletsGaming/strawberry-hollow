class_name OverlayFootprintSurface
extends FootprintSurface
## Dirty footprints on any body, drawn over its meshes with a material
## overlay in the meshes' own space, so prints ride along when the body moves.
## Add it as a child of the `CollisionObject3D` that is walked on. The prints
## go on the meshes in `meshes`, or, when that is empty, on the body's
## `RouteCap` and `Body` meshes, else every visible mesh under it.
##
##     ramp.add_child(OverlayFootprintSurface.new())

## Meshes that show the prints, relative to this node. Empty: found as above.
@export var meshes: Array[NodePath] = []
## Steeper contacts than this (the dot of the normal with up) take no print.
@export var min_up := 0.25

var _body: CollisionObject3D
var _receivers: Array[FootprintOverlayReceiver] = []


func _ready() -> void:
	_body = get_parent() as CollisionObject3D
	if _body == null:
		push_warning("%s must be a child of a CollisionObject3D" % get_path())


func takes(support_rid: RID) -> bool:
	return is_instance_valid(_body) and support_rid == _body.get_rid()


func step(_maker: FootprintMaker, side: StringName, position: Vector3, normal: Vector3, forward: Vector3) -> void:
	var contact_normal := normal.normalized()
	if contact_normal.is_zero_approx() or contact_normal.dot(Vector3.UP) < min_up:
		return
	if _receivers.is_empty():
		_bind_receivers()
	for receiver in _receivers:
		if is_instance_valid(receiver):
			receiver.stamp(position, contact_normal, forward, side)


func clear() -> void:
	for receiver in _receivers:
		if is_instance_valid(receiver):
			receiver.clear()


func _bind_receivers() -> void:
	for mesh in _find_meshes():
		var receiver := FootprintOverlayReceiver.new()
		receiver.name = "FootprintOverlayReceiver"
		mesh.add_child(receiver)
		receiver.setup(mesh)
		_receivers.append(receiver)


func _find_meshes() -> Array[MeshInstance3D]:
	var found: Array[MeshInstance3D] = []
	for path in meshes:
		var mesh := get_node_or_null(path) as MeshInstance3D
		if mesh != null and mesh.mesh != null:
			found.append(mesh)
	if not found.is_empty() or not is_instance_valid(_body):
		return found
	for child in _body.get_children():
		if child is MeshInstance3D and (child.name == "Body" or child.name == "RouteCap") and _usable(child):
			found.append(child)
	if found.is_empty():
		for child in _body.get_children():
			if child is MeshInstance3D and _usable(child):
				found.append(child)
	if found.is_empty():
		for descendant in _body.find_children("*", "MeshInstance3D", true, false):
			if _usable(descendant):
				found.append(descendant)
	return found


static func _usable(mesh: MeshInstance3D) -> bool:
	return mesh.visible and mesh.mesh != null
