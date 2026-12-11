@tool
extends Node3D

## Add static triangle collision that follows each stock woodland mesh exactly.

@export_flags_3d_physics var collision_layer_override := 1

var _generated_root: Node3D


func _ready() -> void:
	_build_collision()


func _build_collision() -> void:
	if is_instance_valid(_generated_root):
		_generated_root.free()
	_generated_root = Node3D.new()
	_generated_root.name = "GeneratedStockMeshCollision"
	add_child(_generated_root)
	for mesh_node in find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := mesh_node as MeshInstance3D
		if mesh_instance == null:
			continue
		if mesh_instance.mesh == null:
			continue
		var shape: Shape3D = mesh_instance.mesh.create_trimesh_shape()
		if shape == null:
			continue
		var body := StaticBody3D.new()
		body.name = "%sCollision" % mesh_instance.name
		body.collision_layer = collision_layer_override
		body.collision_mask = 1
		_generated_root.add_child(body)
		body.global_transform = mesh_instance.global_transform
		var collision := CollisionShape3D.new()
		collision.name = "CollisionShape3D"
		collision.shape = shape
		body.add_child(collision)
