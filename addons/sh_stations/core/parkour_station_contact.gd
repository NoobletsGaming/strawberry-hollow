class_name ParkourStationContact
extends RefCounted

## A read-only snapshot of the contact or approach that produced an offer.

enum Opportunity {
	LANDING,
	APPROACH,
	AIRBORNE_GRAB,
	ENDPOINT,
	HOP_TARGET,
}

var opportunity: Opportunity = Opportunity.APPROACH
var position: Vector3 = Vector3.ZERO
var normal: Vector3 = Vector3.UP
var incoming_velocity: Vector3 = Vector3.ZERO
var approach_direction: Vector3 = Vector3.ZERO
var impact_velocity: float = 0.0
var was_on_floor: bool = false
var target: Vector3 = Vector3.ZERO
var actor_position: Vector3 = Vector3.ZERO
var capsule_center: Vector3 = Vector3.ZERO
var actor_velocity: Vector3 = Vector3.ZERO
var actor_forward: Vector3 = Vector3.FORWARD
var capsule_radius: float = 0.32
var movement_mode: StringName = &"Locomotion"
var physics_frame: int = 0
var support_shape_index: int = -1
var support_body: PhysicsBody3D


func _init(
	opportunity_value: Opportunity = Opportunity.APPROACH,
	position_value: Vector3 = Vector3.ZERO,
	normal_value: Vector3 = Vector3.UP,
	incoming_velocity_value: Vector3 = Vector3.ZERO,
	approach_direction_value: Vector3 = Vector3.ZERO,
	impact_velocity_value: float = 0.0,
	was_on_floor_value: bool = false,
	target_value: Vector3 = Vector3.ZERO
) -> void:
	opportunity = opportunity_value
	position = position_value
	normal = normal_value
	incoming_velocity = incoming_velocity_value
	approach_direction = approach_direction_value
	impact_velocity = impact_velocity_value
	was_on_floor = was_on_floor_value
	target = target_value
