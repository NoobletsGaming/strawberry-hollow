class_name ModelFit
extends RefCounted

## Sizes a stand-in model to catalogue dimensions with its base centred on the
## origin, so replacement art can arrive at any scale or pivot.


static func fitted(scene: PackedScene, size: Vector3, yaw := 0.0, tilt := 0.0) -> Node3D:
	var holder := Node3D.new()
	var model := scene.instantiate() as Node3D
	var turned := Node3D.new()
	turned.rotation = Vector3(tilt, yaw, 0.0)
	turned.add_child(model)
	var scaled := Node3D.new()
	scaled.add_child(turned)
	holder.add_child(scaled)
	var box := bounds(scaled)
	if box.size.x > 0.0 and box.size.y > 0.0 and box.size.z > 0.0:
		scaled.scale = size / box.size
		var centre := box.get_center()
		scaled.position = -Vector3(centre.x, box.position.y, centre.z) * scaled.scale
	return holder


## Mesh bounds in the space of `root`'s parent. Works before entering the tree.
static func bounds(root: Node3D) -> AABB:
	var boxes: Array[AABB] = []
	_collect(root, Transform3D.IDENTITY, boxes)
	if boxes.is_empty():
		return AABB()
	var merged := boxes[0]
	for box in boxes:
		merged = merged.merge(box)
	return merged


static func _collect(node: Node, parent: Transform3D, boxes: Array[AABB]) -> void:
	var here := parent
	if node is Node3D:
		here = parent * (node as Node3D).transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		boxes.append(here * (node as MeshInstance3D).mesh.get_aabb())
	for child in node.get_children():
		_collect(child, here, boxes)
