@tool
class_name BalanceRopePost
extends StaticBody3D

const ATTACH_HEIGHT := 0.86
const GRIP_HEIGHT := 0.53
const GRIP_RADIUS := 0.132

@export var body_material: Material:
	set(value):
		body_material = value
		if is_node_ready():
			_apply_body_material()

@export var match_collar_to_grip := false:
	set(value):
		match_collar_to_grip = value
		if is_node_ready():
			_apply_collar_material()


func _ready() -> void:
	_apply_body_material()
	_apply_collar_material()


func _apply_body_material() -> void:
	$Post.material_override = body_material
	$Foot.material_override = body_material


func _apply_collar_material() -> void:
	var grip := $Grip as MeshInstance3D
	$RopeCollar.material_override = grip.get_active_material(0) if match_collar_to_grip else null


func attachment() -> Vector3:
	return to_global(Vector3.UP * ATTACH_HEIGHT)


func grip_height() -> float:
	return to_global(Vector3.UP * (ATTACH_HEIGHT + GRIP_HEIGHT)).y - attachment().y
