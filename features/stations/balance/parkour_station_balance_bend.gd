class_name ParkourStationBalanceBend
extends RefCounted

var identity: int = -1
var start: float = 0.0
var end: float = 0.0
var center: Vector3 = Vector3.ZERO
var turn: float = 0.0
var grip_height: float = 0.0


func _init(
	identity_value: int = -1,
	start_value: float = 0.0,
	end_value: float = 0.0,
	center_value: Vector3 = Vector3.ZERO,
	turn_value: float = 0.0,
	grip_height_value: float = 0.0
) -> void:
	identity = identity_value
	start = start_value
	end = end_value
	center = center_value
	turn = turn_value
	grip_height = grip_height_value
