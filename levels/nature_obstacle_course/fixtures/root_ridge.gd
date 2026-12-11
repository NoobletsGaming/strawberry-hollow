@tool
extends StaticBody3D

## Low rounded root ridge. The fitted cylinder is reused for display and contact.

@export_range(0.05, 0.8, 0.01) var radius := 0.18:
	set(value):
		radius = value
		_apply_geometry()

@export_range(0.4, 5.0, 0.05) var length := 2.5:
	set(value):
		length = value
		_apply_geometry()

@export var bark_material: Material:
	set(value):
		bark_material = value
		_apply_material()

var _collision: CollisionShape3D
var _visual: MeshInstance3D


func _enter_tree() -> void:
	collision_layer = 1
	collision_mask = 1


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
		var shape := CylinderShape3D.new()
		shape.radius = radius
		shape.height = length
		_collision.shape = shape
		_collision.rotation.z = PI * 0.5
	if _visual != null:
		var mesh := CylinderMesh.new()
		mesh.top_radius = radius * 0.93
		mesh.bottom_radius = radius * 1.12
		mesh.height = length
		mesh.radial_segments = 16
		_visual.mesh = mesh
		_visual.rotation.z = PI * 0.5


func _apply_material() -> void:
	if not is_inside_tree():
		return
	if _visual == null:
		_visual = get_node_or_null("Visual") as MeshInstance3D
	if _visual != null:
		_visual.material_override = bark_material
