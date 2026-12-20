class_name ChibiRunnerReadView
extends RefCounted
## A live, value-only view of the runner state needed by external readers.

var _runner_ref: WeakRef


func _init(runner: ParkourController) -> void:
	_runner_ref = weakref(runner) if is_instance_valid(runner) else null


func is_available() -> bool:
	return _live_runner() != null


func get_world_position() -> Vector3:
	var runner := _live_runner()
	return runner.global_position if runner != null else Vector3.ZERO


## Render-time transform for effects following the interpolated actor.
func get_interpolated_world_transform() -> Transform3D:
	var runner := _live_runner()
	return runner.get_global_transform_interpolated() if runner != null else Transform3D.IDENTITY


func get_capsule_center_world() -> Vector3:
	var runner := _live_runner()
	return runner.get_capsule_center() if runner != null else Vector3.ZERO


func is_grounded() -> bool:
	var runner := _live_runner()
	return runner.is_on_floor() if runner != null else false


func get_planar_speed() -> float:
	var runner := _live_runner()
	return runner.resolved_planar_speed if runner != null else 0.0


func get_movement_mode() -> String:
	var runner := _live_runner()
	return runner.current_state if runner != null else ""


func has_active_water() -> bool:
	var runner := _live_runner()
	return runner.get_active_water() != null if runner != null else false


func _live_runner() -> ParkourController:
	if _runner_ref == null:
		return null
	var candidate: Object = _runner_ref.get_ref()
	if not is_instance_valid(candidate) or not candidate is ParkourController:
		return null
	var runner := candidate as ParkourController
	return runner if runner.is_inside_tree() else null
