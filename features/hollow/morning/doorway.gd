extends Node3D
## Chibi’s own view up to the corner and on the way back out. A lifted
## roof allows a stable view of the hands and room while she moves.
const WINDOW := preload("res://features/hollow/home/window_view.gd")
var stage: Node
var player: ChibiPlayer
var lens: Camera3D
var _inside := false
var _old_near := 0.05
var _in: Transform3D
var _fov := 54.0
var _initial_yaw := 0.0
var _prior_yaw := 0.0
var _turn := true
var _here := Vector3.ZERO
var _window_orbit := false
var _window_blend := 0.0
var _window_return := -1.0
var _window_from := Transform3D.IDENTITY
var _window_fov := 54.0
var _looking := false
var _look_blend := 0.0
var _look_return := -1.0
var _entry_blend := 0.0
var _exit_blend := -1.0
var _last_feet := Vector3.INF
var _wall_excluded := true

func setup(owner_stage: Node) -> void:
	stage = owner_stage
	player = stage.opening.adaptive_actor.player
	lens = stage.opening.sequence_camera
	_old_near = lens.near

func open() -> void:
	var walk := player.camera
	_in = walk.global_transform
	_fov = walk.fov
	_here = to_local(stage.opening.runner.global_position)
	_initial_yaw = player._camera_yaw
	_prior_yaw = _initial_yaw
	_turn = true

func _shot(eye: Vector3, aim: Vector3, fov: float, blend := 1.0) -> void:
	var view := Transform3D(Basis.IDENTITY.looking_at(aim - eye, Vector3.UP), to_global(eye))
	lens.global_transform = _in.interpolate_with(view, blend) if blend < 1.0 else view
	lens.fov = lerpf(_fov, fov, blend)
	lens.near = 0.04
	if not lens.current:
		lens.make_current()

func _gift(t: float) -> void:
	# Reveal the warm room through the doorway, then move inside far enough
	# to see the bed and the table together. Keep the lens beside Chibi.
	stage.cutaway = smoothstep(3.35, 5.35, t)
	var outside := Vector3(26.08, 3.39, -37.60)
	var threshold := Vector3(27.48, 3.49, -38.71)
	var inside := Vector3(27.84, 3.48, -41.47)
	var door := Vector3(27.0, 3.48, -40.03)
	var room := Vector3(26.78, 3.08, -42.39)
	if t < 1.22:
		var u := smoothstep(0.0, 1.22, t)
		_shot(outside.lerp(threshold, u * 0.42), door.lerp(room, u * 0.26),
			49.0, smoothstep(0.0, 0.72, t))
	elif t < 3.82:
		var u := smoothstep(1.22, 3.82, t)
		_shot(outside.lerp(threshold, 0.42).lerp(threshold, u),
			door.lerp(room, 0.26 + 0.74 * u), 49.0 - 2.0 * u)
	else:
		var u := smoothstep(3.82, 6.5, t)
		_shot(threshold.lerp(inside, u), room.lerp(Vector3(26.54, 3.13, -42.66), u),
			47.0 - 3.0 * u)
	if absf(angle_difference(_prior_yaw, player._camera_yaw)) > 0.01:
		_turn = false
	if _turn:
		var look := Vector3(27, 2.2, -36.8) - _here
		player._camera_yaw = lerp_angle(_initial_yaw,atan2(-look.x,-look.z),smoothstep(0.4,2.5,t))
		_prior_yaw = player._camera_yaw

func _room_view(feet: Vector3) -> Transform3D:
	var centre := Vector3(27,2.82,-41.97)
	var eye := Vector3(27.0,5.44,-36.77)
	var watch := feet + Vector3.UP * 0.73
	return Transform3D(Basis.IDENTITY.looking_at(centre.lerp(watch,0.27) - eye, Vector3.UP), to_global(eye))

func _room(feet: Vector3) -> void:
	lens.global_transform = _room_view(feet)
	lens.fov = 47.5
	lens.near = 0.04
	if not lens.current:
		lens.make_current()

func _window_capture() -> void:
	var current := get_viewport().get_camera_3d()
	if not current:
		current = player.camera
	_window_from = current.global_transform
	_window_fov = current.fov

func _walls(excluded: bool) -> void:
	if _wall_excluded == excluded or not is_instance_valid(stage.house):
		return
	var arm: SpringArm3D = player.camera_arm
	var wall: RID = stage.house.walls.get_rid()
	stage.house.porch_trim.collision_layer = 0 if excluded else stage.route.traversal.LENS_BIT
	if excluded:
		arm.add_excluded_object(wall)
	else:
		arm.remove_excluded_object(wall)
	_wall_excluded = excluded

func _window_end() -> void:
	if _window_orbit:
		_walls(true)
	_window_orbit = false
	_window_blend = 0.0
	_window_return = -1.0

func window_shot() -> bool:
	return _looking

func _look_frame(delta: float, local: Vector3, feet: Vector3) -> bool:
	if stage.window_view.active:
		if not _looking:
			_window_capture()
			_looking = true
			_look_blend = 0.0
			_look_return = -1.0
		_look_blend += delta
		var blend := smoothstep(0.0, 0.78, _look_blend)
		var drift := smoothstep(0.78, 2.60, _look_blend)
		# Stand in the clear doorway, looking past Chibi to the pane and the
		# little bedside table. The window stays in frame during the move.
		var eye: Vector3 = stage.house.to_global(Vector3(-0.10 + 0.025 * drift, 1.38, -0.85 - 0.08 * drift))
		var aim: Vector3 = stage.house.to_global(Vector3(-0.12, 1.04, -3.55))
		var shot := Transform3D(Basis.IDENTITY.looking_at(aim - eye, Vector3.UP), eye)
		lens.global_transform = _window_from.interpolate_with(shot, blend)
		lens.fov = lerpf(_window_fov, 42.0, blend)
		lens.near = 0.04
		stage.cutaway = 1.0
		if not lens.current:
			lens.make_current()
		return true
	if _looking:
		_window_capture()
		_looking = false
		_look_return = 0.0
	if _look_return >= 0.0:
		var distance := Vector2(local.x - WINDOW.STAND.x, local.z - WINDOW.STAND.z).length()
		var walk := _window_orbit and absf(local.y) < 0.34 and distance < 1.18
		if not walk and _window_orbit:
			_window_end()
			_inside = true
			_entry_blend = 0.72
		_look_return = minf(0.55, _look_return + delta)
		var blend := smoothstep(0.0, 0.55, _look_return)
		var target := player.camera.global_transform if walk else _room_view(feet)
		lens.global_transform = _window_from.interpolate_with(target, blend)
		lens.fov = lerpf(_window_fov, player.camera.fov if walk else 47.5, blend)
		lens.near = 0.04
		if blend < 1.0:
			if not lens.current:
				lens.make_current()
			return true
		_look_return = -1.0
		if walk:
			lens.near = _old_near
			player.camera.make_current()
	return false

func _window_frame(delta: float, local: Vector3, feet: Vector3) -> bool:
	# Begin the transition before the prompt appears. The ordinary spring arm
	# sweeps against the walls while the player is looking from inside.
	var distance := Vector2(local.x - WINDOW.STAND.x, local.z - WINDOW.STAND.z).length()
	var approach := absf(local.y) < 0.34 and distance < (1.18 if _window_orbit else 0.94)
	if approach and not _window_orbit:
		_window_capture()
		_window_orbit = true
		_window_blend = 0.0
		_window_return = -1.0
		_inside = false
		_exit_blend = -1.0
		_walls(false)
	if _window_orbit and not approach:
		_window_capture()
		_window_end()
		_window_return = 0.0
		_inside = true
		_entry_blend = 0.72
	if _window_orbit:
		stage.cutaway = 1.0
		_window_blend = minf(0.68, _window_blend + delta)
		var weight := smoothstep(0.0, 0.68, _window_blend)
		if weight < 1.0:
			lens.global_transform = _window_from.interpolate_with(player.camera.global_transform, weight)
			lens.fov = lerpf(_window_fov, player.camera.fov, weight)
			lens.near = 0.04
			if not lens.current:
				lens.make_current()
		elif not player.camera.current:
			lens.near = _old_near
			player.camera.make_current()
		return true
	if _window_return >= 0.0:
		_window_return = minf(0.60, _window_return + delta)
		var weight := smoothstep(0.0, 0.60, _window_return)
		if weight < 1.0:
			lens.global_transform = _window_from.interpolate_with(_room_view(feet), weight)
			lens.fov = lerpf(_window_fov, 47.5, weight)
			lens.near = 0.04
			if not lens.current:
				lens.make_current()
			return true
		_window_return = -1.0
	return false

func _bed(beat: StringName, t: float) -> void:
	var pillow: Vector3 = to_local(stage.house.pillow.global_position)
	var side: Vector3 = to_local(stage.house.bedside.global_position)
	var lamp := pillow + Vector3(1.93,1.11,1.38)
	var first := side + Vector3(0.47,1.54,2.24)
	var child := pillow + Vector3(0.0,0.24,0.34)
	match beat:
		&"down":
			var rest := smoothstep(0.04, 3.76,t)
			var arc := sin(PI * rest) * 0.23
			_shot(first.lerp(lamp, rest) + Vector3.UP * arc,
				(side + Vector3(-0.33,0.78,-0.18)).lerp(child,rest),44.0 - 11.0 * rest)
		&"dream":
			var rise := smoothstep(0.0, 3.0,t)
			_shot(lamp.lerp(lamp + Vector3(-0.96, 0.49,0.12), rise), child, 33.0 + rise * 4.0)
		&"up":
			var out := smoothstep(0.09, 2.68, t)
			_shot((lamp + Vector3(-0.96,0.49,0.12)).lerp(first,out),
				child.lerp(side + Vector3(-0.20,0.74,-0.14), out),37.0 + out * 7.0)

func frame(delta: float, feet: Vector3) -> void:
	var beat: StringName = stage.beat
	if beat not in [&"home", &"morning"] and (_looking or _look_return >= 0.0):
		_looking = false
		_look_return = -1.0
	if beat not in [&"home", &"morning"] and (_window_orbit or _window_return >= 0.0):
		_window_end()
	if beat == &"reveal":
		_gift(stage.elapsed)
		return
	if beat in [&"down", &"dream", &"up"]:
		stage.cutaway = 1.0
		if beat == &"down" and stage.bed.photo_view(stage.elapsed):
			return
		_bed(beat, stage.bed.sleep_time(stage.elapsed) if beat == &"down" else stage.elapsed)
		return
	if beat not in [&"home", &"morning"]:
		return
	var local: Vector3 = feet - stage.DOOR
	# The whole cottage remains visible from the lawn. The cutaway begins
	# only after Chibi has crossed the threshold.
	var inside := local.z < -0.10 and local.z > -4.05 and absf(local.x) < 2.35
	stage.cutaway = (1.0 - smoothstep(-1.18, -0.10, local.z)) if inside else 0.0
	# A reload, retry or an authored move can put the runner across the
	# threshold in one tick. Discard the old view so the camera never sweeps
	# through a wall on its way to an unrelated position.
	var jumped := _last_feet.is_finite() and feet.distance_to(_last_feet) > maxf(1.2, delta * 14.0)
	_last_feet = feet
	if jumped:
		if stage.window_view.active:
			stage.window_view.close()
		_looking = false
		_look_return = -1.0
		_window_end()
		_inside = inside
		_entry_blend = 0.72 if inside else 0.0
		_exit_blend = -1.0
		_walls(inside)
		if inside:
			stage.cutaway = 1.0
			_room(feet)
		else:
			player.refresh_camera_target()
			player.camera.make_current()
		return
	if _look_frame(delta, local, feet):
		return
	if _window_frame(delta, local, feet):
		return
	if inside:
		_walls(true)
		if not _inside:
			_window_capture()
			_inside = true
			_entry_blend = 0.0
			_exit_blend = -1.0
			player.orient_camera_to(Transform3D(Basis.IDENTITY, player.chibi.global_position))
		player._camera_yaw = 0.0
		_entry_blend = minf(0.72, _entry_blend + delta)
		var blend := smoothstep(0.0, 0.72, _entry_blend)
		stage.cutaway = maxf(stage.cutaway, blend)
		if blend < 1.0:
			lens.global_transform = _window_from.interpolate_with(_room_view(feet), blend)
			lens.fov = lerpf(_window_fov, 47.5, blend)
			lens.near = 0.04
			if not lens.current:
				lens.make_current()
		else:
			_room(feet)
		return
	if _inside:
		_window_capture()
		_inside = false
		_exit_blend = 0.0
	# Sweep against the actual cottage outside. The spring arm may look back
	# into the open doorway, but cannot orbit through a side wall or the cap.
	_walls(false)
	if _exit_blend >= 0.0:
		_exit_blend = minf(0.55, _exit_blend + delta)
		var blend := smoothstep(0.0, 0.55, _exit_blend)
		stage.cutaway = 1.0 - blend
		if blend < 1.0:
			lens.global_transform = _window_from.interpolate_with(player.camera.global_transform, blend)
			lens.fov = lerpf(_window_fov, player.camera.fov, blend)
			lens.near = 0.04
			if not lens.current:
				lens.make_current()
		else:
			_exit_blend = -1.0
			stage.cutaway = 0.0
			lens.near = _old_near
			player.camera.make_current()

func release() -> void:
	_inside = false
	_entry_blend = 0.0
	_exit_blend = -1.0
	_last_feet = Vector3.INF
	_looking = false
	_look_return = -1.0
	_window_end()
	lens.near = _old_near
	player.refresh_camera_target()
	player.camera.make_current()

func reset() -> void:
	_inside = false
	_entry_blend = 0.0
	_exit_blend = -1.0
	_last_feet = Vector3.INF
	_looking = false
	_look_return = -1.0
	_window_end()
	lens.near = _old_near
