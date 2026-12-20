extends "res://tests/sandboxed_test.gd"
## Check the live Chibi camera and water adapter through the tower tunnel.

const GYM_SCENE := "res://levels/rooftop_gym/rooftop_parkour_gym.tscn"
const POOL_START := Vector3(25.35, 0.0, -34.90)
const TUNNEL_MIDDLE := Vector3(31.3, -0.05, -35.95)
const CROWN_PROBE := Vector3(31.3, 1.50, -35.95)
const POOL_SEAM := Vector3(27.2, -0.05, -34.90)
const DROP_SEAM := Vector3(35.3, -0.05, -37.50)

var _gym: RooftopGymController
var _player: ChibiPlayer
var _water: ChibiWaterAdapter
var _pool: WaterBody3D
var _tunnel: WaterBody3D
var _drop: WaterBody3D
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var packed := load(GYM_SCENE) as PackedScene
	if packed == null:
		_check(false, "Gym scene loads")
		quit(1)
		return
	_gym = packed.instantiate() as RooftopGymController
	root.add_child(_gym)
	_player = _gym.get_node("Player") as ChibiPlayer
	_water = _gym.get_node("AdaptiveSession").get("water_adapter") as ChibiWaterAdapter
	var pool := _gym.get_node("Zone5_SlopedSwimPool") as ChibiPool
	_pool = pool.water_body
	_tunnel = _gym.get_node("TowerDropCourse/TunnelWater") as WaterBody3D
	_drop = _gym.get_node("TowerDropCourse/DropWater") as WaterBody3D
	if _water == null or _pool == null or _tunnel == null or _drop == null:
		_check(false, "Gym water and player bindings exist")
		await _finish()
		return
	_check(_pool != _drop and _tunnel != _pool and _tunnel != _drop, "Water volumes are distinct")
	_check(absf(_tunnel.get_surface_height() - 1.45) < 0.03
		and absf(_tunnel.get_volume_ceiling_height() - 1.05) < 0.05, "Tunnel retains its waterline and roof")
	_check(WaterBody3D.find_at(_player.chibi, TUNNEL_MIDDLE) == _tunnel
		and WaterBody3D.find_at(_player.chibi, POOL_SEAM) == _tunnel
		and WaterBody3D.find_at(_player.chibi, DROP_SEAM) == _drop
		and WaterBody3D.find_at(_player.chibi, CROWN_PROBE) == null, "Tunnel and pool seams resolve correctly")
	_player.camera_arm.spring_length = 3.7
	var spawn := POOL_START
	spawn.y = _pool.get_surface_height() - 1.03
	_player.travel_to(Transform3D(Basis(Vector3.UP, -PI * 0.5), spawn))
	await _ticks(20)
	_check(_water.get_active_water() == _pool, "Chibi starts swimming in the basin")
	_player.set_touch_actions(false, true)
	var reached := await _swim_to(Vector3(29.0, 0.0, -34.90), 300)
	_check(reached and _water.get_active_water() == _tunnel, "Forward swim enters the tunnel")
	await _ticks(48)
	_check_camera("in the tunnel")
	reached = await _swim_to(Vector3(34.2, 0.0, -37.10), 300)
	_check(reached and _water.get_active_water() == _tunnel, "Forward swim crosses the tunnel")
	_check_camera("under the far roof")
	reached = await _swim_to(Vector3(35.4, 0.0, -37.50), 160)
	_check(reached and _water.get_active_water() == _drop, "Forward swim reaches the drop pool")
	reached = await _swim_to(Vector3(31.3, 0.0, -35.95), 350)
	_check(reached and _water.get_active_water() == _tunnel, "Reverse swim reenters the tunnel")
	_check_camera("on the return")
	reached = await _swim_to(POOL_START, 350)
	_check(reached and _water.get_active_water() == _pool, "Reverse swim returns to the basin")
	_player.set_touch_actions(true, false)
	reached = await _swim_to(Vector3(24.0, 0.0, -16.0), 760)
	_player.set_touch_actions(false, false)
	await _ticks(90)
	_check(reached and _water.get_active_water() == null, "Rise returns Chibi to the dry shore")
	_check(absf(_player.camera_arm.spring_length - 3.7) < 0.03, "Camera restores its requested zoom outside the tunnel")
	await _finish()


func _swim_to(target: Vector3, ticks: int) -> bool:
	for _i in ticks:
		var delta := Vector2(target.x - _player.chibi.global_position.x, target.z - _player.chibi.global_position.z)
		if delta.length() < 0.20:
			_player.set_touch_move(Vector2.ZERO)
			return true
		var yaw := atan2(-delta.x, -delta.y)
		_player.orient_camera_to(Transform3D(Basis(Vector3.UP, yaw), Vector3.ZERO))
		_player.set_touch_move(Vector2.UP)
		await _ticks(1)
	_player.set_touch_move(Vector2.ZERO)
	return false


func _check_camera(phase: String) -> void:
	_check(_water.get("_camera_water") == _tunnel, "Camera sees tunnel water " + phase)
	_check(_player.camera_arm.spring_length <= 1.70, "Camera arm shortens " + phase)
	_check(_player.camera.global_position.y <= _tunnel.get_volume_ceiling_height() + 0.12,
		"Camera stays below the roof " + phase)
	var env := _player.camera.environment
	_check(env != null and env.fog_enabled and env.fog_density > 0.20 and env.fog_depth_end < 25.0,
		"Camera uses underwater haze " + phase)


func _ticks(count: int) -> void:
	for _i in count:
		await physics_frame
		await process_frame


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		printerr("FAIL ", message)


func _finish() -> void:
	_gym.queue_free()
	await process_frame
	await process_frame
	print("Tower tunnel camera: %d failures" % _failures)
	quit(1 if _failures else 0)
