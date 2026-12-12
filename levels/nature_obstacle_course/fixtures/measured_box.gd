@tool
extends StaticBody3D

## A course-owned box whose visible bounds and collision use the same metres.

@export var fixture_size := Vector3(1.0, 0.2, 1.0):
	set(value):
		fixture_size = value
		_apply_geometry()

@export var fixture_collision_enabled := true:
	set(value):
		fixture_collision_enabled = value
		_apply_geometry()

@export var fixture_material: Material:
	set(value):
		fixture_material = value
		_apply_material()

var _collision: CollisionShape3D
var _visual: MeshInstance3D


func _enter_tree() -> void:
	collision_layer = 1 if fixture_collision_enabled else 0
	collision_mask = 1 if fixture_collision_enabled else 0


func _ready() -> void:
	_collision = get_node_or_null("CollisionShape3D") as CollisionShape3D
	_visual = get_node_or_null("Visual") as MeshInstance3D
	_apply_geometry()
	_apply_material()


func _apply_geometry() -> void:
	if not is_inside_tree():
		return
	if _collision == null:
		_collision = get_node_or_null("CollisionShape3D") as CollisionShape3D
	if _visual == null:
		_visual = get_node_or_null("Visual") as MeshInstance3D
	if _collision != null:
		var shape := BoxShape3D.new()
		shape.size = fixture_size
		_collision.shape = shape
		_collision.disabled = not fixture_collision_enabled
	if _visual != null:
		var mesh := BoxMesh.new()
		mesh.size = fixture_size
		_visual.mesh = mesh


func _apply_material() -> void:
	if not is_inside_tree():
		return
	if _visual == null:
		_visual = get_node_or_null("Visual") as MeshInstance3D
	if _visual != null:
		_visual.material_override = fixture_material
