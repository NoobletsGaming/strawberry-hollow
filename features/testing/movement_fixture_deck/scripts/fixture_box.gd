@tool
class_name MovementFixtureBox
extends StaticBody3D

## A measured gym fixture box whose visible volume and collision share dimensions.

@export var fixture_size := Vector3(1.0, 0.2, 1.0):
	set(value):
		fixture_size = value
		_update_geometry()

@export var fixture_collision_enabled := true:
	set(value):
		fixture_collision_enabled = value
		_update_collision()

@export var fixture_material: Material:
	set(value):
		fixture_material = value
		_update_materials()

@export var cap_material: Material:
	set(value):
		cap_material = value
		_update_materials()

@export_range(0.0, 0.15, 0.005) var cap_thickness := 0.0:
	set(value):
		cap_thickness = value
		_update_geometry()

@export_range(0, 2, 1) var cap_axis := Vector3.AXIS_Y:
	set(value):
		cap_axis = value
		_update_geometry()

@export var cap_positive := true:
	set(value):
		cap_positive = value
		_update_geometry()

var _collision: CollisionShape3D
var _body_mesh: MeshInstance3D
var _cap_mesh: MeshInstance3D


func _enter_tree() -> void:
	collision_layer = 1 if fixture_collision_enabled else 0
	collision_mask = 1 if fixture_collision_enabled else 0


func _ready() -> void:
	_update_geometry()
	_update_materials()
	_update_collision()


func _update_geometry() -> void:
	if not is_inside_tree():
		return
	_collision = get_node_or_null("CollisionShape3D") as CollisionShape3D
	if _collision == null:
		_collision = CollisionShape3D.new()
		_collision.name = "CollisionShape3D"
		add_child(_collision)
	var shape := BoxShape3D.new()
	shape.size = fixture_size
	_collision.shape = shape

	_body_mesh = get_node_or_null("Body") as MeshInstance3D
	if _body_mesh == null:
		_body_mesh = MeshInstance3D.new()
		_body_mesh.name = "Body"
		add_child(_body_mesh)
	var body_size := fixture_size
	var body_offset := Vector3.ZERO
	if cap_thickness > 0.0:
		var direction := 1.0 if cap_positive else -1.0
		body_size[cap_axis] = maxf(0.01, fixture_size[cap_axis] - cap_thickness)
		body_offset[cap_axis] = -direction * cap_thickness * 0.5
	_body_mesh.position = body_offset
	var body_box := BoxMesh.new()
	body_box.size = body_size
	_body_mesh.mesh = body_box

	_cap_mesh = get_node_or_null("RouteCap") as MeshInstance3D
	if cap_thickness <= 0.0 or cap_material == null:
		if _cap_mesh != null:
			_cap_mesh.queue_free()
			_cap_mesh = null
		return
	if _cap_mesh == null:
		_cap_mesh = MeshInstance3D.new()
		_cap_mesh.name = "RouteCap"
		add_child(_cap_mesh)
	var cap_size := fixture_size
	cap_size[cap_axis] = cap_thickness
	var cap_offset := Vector3.ZERO
	var direction := 1.0 if cap_positive else -1.0
	cap_offset[cap_axis] = direction * (fixture_size[cap_axis] - cap_thickness) * 0.5
	_cap_mesh.position = cap_offset
	var cap_box := BoxMesh.new()
	cap_box.size = cap_size
	_cap_mesh.mesh = cap_box


func _update_materials() -> void:
	if not is_inside_tree():
		return
	if _body_mesh == null:
		_body_mesh = get_node_or_null("Body") as MeshInstance3D
	if _body_mesh != null:
		_body_mesh.material_override = fixture_material
	if _cap_mesh == null:
		_cap_mesh = get_node_or_null("RouteCap") as MeshInstance3D
	if _cap_mesh != null:
		_cap_mesh.material_override = cap_material


func _update_collision() -> void:
	if not is_inside_tree():
		return
	if _collision == null:
		_collision = get_node_or_null("CollisionShape3D") as CollisionShape3D
	if _collision != null:
		_collision.disabled = not fixture_collision_enabled
	collision_layer = 1 if fixture_collision_enabled else 0
	collision_mask = 1 if fixture_collision_enabled else 0
