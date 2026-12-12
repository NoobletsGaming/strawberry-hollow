class_name ParkourStationSwingEntryPlan
extends RefCounted

var valid := false
var moving := false
var anchor := Vector3.ZERO
var length: float = 2.4
var max_angle: float = deg_to_rad(56.0)
var pump_accel: float = 3.4
var launch_boost_up: float = 2.6
var connector := Vector3.ZERO
var connector_velocity := Vector3.ZERO
var plane_forward := Vector3.FORWARD
var angle: float = 0.0
var target_feet := Vector3.ZERO
var entry_offset := Vector3.ZERO
var angular_velocity: float = 0.0
