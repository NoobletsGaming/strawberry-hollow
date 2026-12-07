@tool
class_name GroveBlockoutController
extends Node3D

## Controls neutral-review presentation for the First Steps Grove blockout
## without altering terrain, geometry, or collision.

@export var neutral_mode: bool = false:
	set(value):
		neutral_mode = value
		if is_inside_tree():
			_apply_presentation()


func _ready() -> void:
	_apply_presentation()


func _apply_presentation() -> void:
	var gauges := get_node_or_null("ScaleGauges") as Node3D
	if gauges != null:
		gauges.visible = not neutral_mode
	var story_beats := get_node_or_null("StoryBeats") as Node3D
	if story_beats != null:
		story_beats.visible = not neutral_mode
	if not neutral_mode:
		_override_meshes(self, null)
		return
	var neutral_mat := StandardMaterial3D.new()
	neutral_mat.albedo_color = Color(0.64, 0.64, 0.62, 1.0)
	neutral_mat.roughness = 0.92
	_override_meshes(self, neutral_mat)


func _override_meshes(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_override = mat
	for child in node.get_children():
		_override_meshes(child, mat)
