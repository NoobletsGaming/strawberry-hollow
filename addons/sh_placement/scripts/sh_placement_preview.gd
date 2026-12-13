class_name ShPlacementPreview
extends Node3D

## Disposable, non-interactive view for a candidate placement. The caller owns
## the scene lookup, transform and lifetime of this preview node.

var _preview_instance: Node3D
var _valid := true
var _overlay: StandardMaterial3D


func show_scene(scene: PackedScene, preview_transform: Transform3D,
		valid: bool = true) -> bool:
	if scene == null or not preview_transform.is_finite():
		return false
	var instance := scene.instantiate() as Node3D
	if instance == null:
		return false
	clear()
	_preview_instance = instance
	add_child(instance)
	instance.transform = preview_transform
	_overlay = StandardMaterial3D.new()
	_overlay.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_overlay.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_overlay.cull_mode = BaseMaterial3D.CULL_DISABLED
	_overlay.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY
	_apply_preview_state(instance)
	set_valid(valid)
	return true


func set_preview_transform(preview_transform: Transform3D) -> void:
	if is_instance_valid(_preview_instance) and preview_transform.is_finite():
		_preview_instance.transform = preview_transform


func set_valid(valid: bool) -> void:
	_valid = valid
	if _overlay == null:
		return
	_overlay.albedo_color = Color("#8cae53c4") if valid else Color("#d45562c7")


func clear() -> void:
	if is_instance_valid(_preview_instance):
		remove_child(_preview_instance)
		_preview_instance.queue_free()
	_preview_instance = null
	_overlay = null


func _apply_preview_state(node: Node) -> void:
	node.process_mode = Node.PROCESS_MODE_DISABLED
	if node is CollisionObject3D:
		var collision := node as CollisionObject3D
		collision.collision_layer = 0
		collision.collision_mask = 0
	if node is CollisionShape3D:
		(node as CollisionShape3D).disabled = true
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).material_overlay = _overlay
	for child: Node in node.get_children():
		_apply_preview_state(child)
