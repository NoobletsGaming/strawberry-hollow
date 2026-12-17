class_name ParkourStationLineEntryPlan
extends RefCounted

var valid := false
var is_zip := false
var progress: float = 0.0
var length: float = 0.0
var speed_limits := Vector2(3.8, 7.4)
var direction := Vector3.FORWARD
var target_feet := Vector3.ZERO
