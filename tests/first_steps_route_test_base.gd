extends SceneTree

## Shared helpers for First Steps route tests: counted checks, physics-tick
## waits and touch-stick steering toward world points. Not a test itself.

var _passed := 0
var _failed := 0
var _capture_dir := ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	push_error("FAIL: route tests must override _run()")
	quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		_passed += 1
		print("PASS: ", message)
	else:
		_failed += 1
		push_error("FAIL: " + message)


func _ticks(count: int) -> void:
	for _tick in count:
		await physics_frame
		await process_frame


func _drive_to_point(player: CharacterBody3D, input: Node, camera: Node,
		target: Vector3, tolerance: float, max_ticks: int) -> bool:
	for _tick in max_ticks:
		var delta := Vector2(target.x - player.global_position.x, target.z - player.global_position.z)
		if delta.length() <= tolerance:
			input.call("set_touch_move", Vector2.ZERO)
			await _ticks(4)
			return true
		_set_toward(player, input, camera, target)
		await _ticks(1)
		if player.global_position.y < -5.0:
			break
	input.call("set_touch_move", Vector2.ZERO)
	return Vector2(player.global_position.x - target.x, player.global_position.z - target.z).length() <= tolerance


func _set_toward(player: CharacterBody3D, input: Node, camera: Node, target: Vector3) -> void:
	var delta := target - player.global_position
	delta.y = 0.0
	_set_world_move(input, camera, delta)


func _set_world_move(input: Node, camera: Node, direction: Vector3) -> void:
	var planar := Vector3(direction.x, 0.0, direction.z)
	if planar.length_squared() < 0.0001:
		input.call("set_touch_move", Vector2.ZERO)
		return
	planar = planar.normalized()
	var basis := Basis(Vector3.UP, float(camera.get("yaw")))
	var forward := -basis.z
	var right := basis.x
	input.call("set_touch_move", Vector2(planar.dot(right), -planar.dot(forward)))
