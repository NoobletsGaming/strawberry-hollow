extends Node3D
## Chibi’s own view up to the corner and on the way back out. A lifted
## roof allows a stable view of the hands and room while she moves.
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
	# Start with nothing but a small glow around the leaves. When the
	# light comes on, see the whole room before looking at the door.
	var ease := smoothstep(0.18, 3.09, t)
	var hero := _here + Vector3.UP * 0.92
	var door := Vector3(27,3.72,-40.04)
	var face := hero + Vector3(1.33,0.08,-1.11)
	if t < 3.0:
		var eye := Vector3(25.93,3.36,-30.69).lerp(Vector3(27.12,3.88,-32.32), ease)
		var look := Vector3(27.0,3.55,-38.18).lerp(Vector3(27,4.10,-40.93), ease)
		_shot(eye,look,49.0 - 8.0 * ease,smoothstep(0.0,1.04,t))
	elif t < 4.56:
		var closer := smoothstep(3.02,4.56,t)
		_shot(face + Vector3(0,0.05,0.16 * closer),hero,34.0)
	else:
		var finish := smoothstep(4.55,6.5,t)
		var eye := Vector3(26.28,3.28,-36.69).lerp(Vector3(26.81,3.58,-35.14),finish)
		_shot(eye,door + Vector3(0, -0.18 + 0.22 * finish,0),40.0 + 4.0 * finish)
	if absf(angle_difference(_prior_yaw,player._camera_yaw)) > 0.01:
		_turn = false
	if _turn:
		var look := Vector3(27,2.2,-36.8) - _here
		player._camera_yaw = lerp_angle(_initial_yaw,atan2(-look.x,-look.z),smoothstep(0.4,2.5,t))
		_prior_yaw = player._camera_yaw

func _room(feet: Vector3) -> void:
	var centre := Vector3(27,2.82,-41.97)
	var eye := Vector3(27.0,5.44,-36.77)
	var watch := feet + Vector3.UP * 0.73
	_shot(eye,centre.lerp(watch,0.27),47.5)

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

func frame(_delta: float, feet: Vector3) -> void:
	var beat: StringName = stage.beat
	if beat == &"reveal":
		_gift(stage.elapsed)
		return
	if beat in [&"down", &"dream", &"up"]:
		stage.cutaway = 1.0
		_bed(beat, stage.elapsed)
		return
	if beat not in [&"home", &"morning"]:
		return
	var local: Vector3 = feet - stage.DOOR
	var near := 1.0 - smoothstep(0.78,1.76,absf(local.x))
	if local.z < -0.13 and local.z > -4.05 and absf(local.x) < 2.35:
		near = 1.0
	stage.cutaway = (1.0 - smoothstep(0.74,2.57,local.z)) * near
	if local.z < -4.05:
		stage.cutaway = 0.0
	if stage.cutaway > (0.06 if _inside else 0.15):
		if not _inside:
			_inside = true
			player.orient_camera_to(Transform3D(Basis.IDENTITY, player.chibi.global_position))
		player._camera_yaw = 0.0
		_room(feet)
	elif _inside:
		release()

func release() -> void:
	_inside = false
	lens.near = _old_near
	player.refresh_camera_target()
	player.camera.make_current()

func reset() -> void:
	lens.near = _old_near
