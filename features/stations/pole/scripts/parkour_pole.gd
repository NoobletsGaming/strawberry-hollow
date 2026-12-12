class_name ParkourPole
extends ParkourPerchCapability

## Perchable parkour pole with a collision-confirmed top mount and hop target group.

const PALETTE := preload("res://features/stations/station_palette.gd")
const TOP_HEIGHT_TOLERANCE := 0.08
const CAP_HEIGHT := 0.06

@export var pole_height: float = 1.20
@export var pole_radius: float = 0.16

func _ready() -> void:
	usable_radius = pole_radius * 1.18 + 0.025
	_build_pole()


func get_top_world_position() -> Vector3:
	return global_position + Vector3(0.0, pole_height, 0.0)


func get_perch_attachment_world() -> Vector3:
	return get_top_world_position()


func _build_pole() -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var col := CollisionShape3D.new()
	var cyl_shape := CylinderShape3D.new()
	cyl_shape.radius = pole_radius
	cyl_shape.height = pole_height
	col.shape = cyl_shape
	col.position = Vector3(0.0, pole_height * 0.5, 0.0)
	body.add_child(col)

	var mesh := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = pole_radius
	cyl.bottom_radius = pole_radius * 1.15
	# End the shaft inside the cap ring so its top disc never shares the
	# cap's top plane (they z-fought and flickered between colors).
	var shaft_height := pole_height - CAP_HEIGHT * 0.5
	cyl.height = shaft_height
	mesh.mesh = cyl
	mesh.position = Vector3(0.0, shaft_height * 0.5, 0.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = PALETTE.PORCELAIN
	mat.roughness = 0.72
	mesh.material_override = mat
	body.add_child(mesh)

	# Cap ring for readability
	var cap := MeshInstance3D.new()
	var cap_m := CylinderMesh.new()
	cap_m.top_radius = pole_radius * 1.18
	cap_m.bottom_radius = pole_radius * 1.18
	cap_m.height = CAP_HEIGHT
	cap.mesh = cap_m
	cap.position = Vector3(0.0, pole_height - CAP_HEIGHT * 0.5, 0.0)
	var cap_collision := CollisionShape3D.new()
	var cap_shape := CylinderShape3D.new()
	cap_shape.radius = cap_m.top_radius
	cap_shape.height = cap_m.height
	cap_collision.shape = cap_shape
	cap_collision.position = cap.position
	body.add_child(cap_collision)
	var cap_mat := StandardMaterial3D.new()
	cap_mat.albedo_color = PALETTE.LAVENDER
	cap_mat.roughness = 0.66
	cap.material_override = cap_mat
	body.add_child(cap)
	add_child(body)
	bind_support_body(body)
