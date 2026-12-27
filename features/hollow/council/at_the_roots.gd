extends Node3D
## The village is seen from a child's eye level. Keep a stable screen side
## for the elders until Pip changes sides. Let us see her cross the gap.

const LENS := preload("res://features/hollow/clearing_light.gdshader")
var council: Node
var route: Node
var _camera: Camera3D
var _player: Camera3D
var _walk := Transform3D.IDENTITY
var _fov := 54.0
var _focus: ShaderMaterial
var _glass: MeshInstance3D
var _day := 0.0

func setup(stage: Node) -> void:
	council = stage
	route = stage.route
	_camera = stage.opening.sequence_camera
	_player = stage.opening.gameplay_camera
	if DisplayServer.get_name() == "headless":
		return
	_pool(Vector3(-1.25, 4.81, -31.35), Color("fff3da"), 0.80, 4.8)
	_pool(Vector3(2.30, 3.54, -32.0), Color("ffdbab"), 0.58, 3.28)
	_pool(Vector3(-1.25, 4.4, -34.73), Color("c4e8ff"), 0.77, 3.5)
	_focus = ShaderMaterial.new()
	_focus.shader = LENS
	_focus.render_priority = -125
	var glass := QuadMesh.new()
	glass.size = Vector2(2.0, 2.0)
	_glass = MeshInstance3D.new()
	_glass.mesh = glass
	_glass.material_override = _focus
	_glass.extra_cull_margin = 12.0
	_glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_glass)
	_glass.hide()

func _pool(where: Vector3, tint: Color, strength: float, reach: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = where
	lamp.light_color = tint
	lamp.light_energy = strength
	lamp.light_specular = 0.15
	lamp.omni_range = reach
	lamp.omni_attenuation = 1.27
	add_child(lamp)

func begin() -> void:
	_walk = _player.global_transform
	_fov = _player.fov
	_camera.global_transform = _walk
	_camera.fov = _fov
	_camera.make_current()

func _shot(at: Vector3, target: Vector3, fov: float, blend := 1.0, outgoing := false) -> void:
	var pose := Transform3D(Basis.IDENTITY.looking_at(target - at, Vector3.UP), to_global(at))
	var origin := _player.global_transform if outgoing else _walk
	var view := origin.interpolate_with(pose, blend)
	# Move round the player if they came in looking back at the creek.
	# A chord between these two lenses can pass inside the protagonist.
	if blend > 0.0 and blend < 1.0:
		var pivot: Vector3 = council.opening.runner.global_position
		var incoming := origin.origin - pivot
		var destination := pose.origin - pivot
		var start_angle := atan2(incoming.x, incoming.z)
		var end_angle := atan2(destination.x, destination.z)
		var angle := lerp_angle(start_angle, end_angle, blend)
		var radius := lerpf(Vector2(incoming.x, incoming.z).length(), Vector2(destination.x, destination.z).length(), blend)
		view.origin.x = pivot.x + sin(angle) * radius
		view.origin.z = pivot.z + cos(angle) * radius
	_camera.global_transform = view
	_camera.fov = lerpf(_fov, fov, blend)
	if not _camera.current:
		_camera.make_current()
	if is_instance_valid(_glass):
		_glass.visible = blend > 0.001
		_glass.global_transform = _camera.global_transform.translated_local(Vector3.FORWARD * 0.20)
		_focus.set_shader_parameter(&"sharp_to", at.distance_to(target) + 0.56)
		_focus.set_shader_parameter(&"amount", 0.88 * blend)

func advance(delta: float, beat: StringName, t: float) -> void:
	_day += delta
	if beat in [&"watch", &"wait", &"follow"]:
		reset()
		return
	var chibi: Vector3 = to_local(council.opening.runner.global_position)
	var pip: Vector3 = to_local(route.meeting._pip.global_position)
	var elder: Vector3 = to_local(council.company.elder.global_position)
	var wonder: Vector3 = to_local(council.company.wonder.global_position)
	var builder: Vector3 = to_local(council.company.builder.global_position)
	var ink := 0.024 * sin(_day * 0.89)
	var group := Vector3(0.04 + chibi.x * 0.15, 2.83, -33.38)
	match beat:
		&"arrival":
			_shot(Vector3(1.12 + chibi.x * 0.44, 3.57, -29.21), group, 42.0, smoothstep(0, 2.35, t))
		&"measure":
			# Stand to the far side of the berry basket. Pip is in the
			# foreground at the middle of the porch, level with our lens.
			var gaze := wonder + Vector3(0.038, 0.55 + ink, 0.02)
			_shot(Vector3(-1.68 + 0.10 * smoothstep(0.1, 3.7, t), 2.92, -32.19), gaze, 39.5)
		&"loss":
			var detail := builder + Vector3(-0.04, 0.51, 0.04)
			_shot(Vector3(0.87 + 0.1 * smoothstep(0.0, 4.0, t), 2.88, -32.29), detail, 35.5)
		&"rule", &"ask":
			var close := smoothstep(0.0, 3.6, t) if beat == &"rule" else 1.0
			var subject := elder + Vector3(-0.056, 0.576 + ink, 0.06)
			_shot(Vector3(-0.28, 3.17 - 0.13 * close, -32.09 - 0.11 * close), subject, 32.0)
		&"know":
			_shot(pip + Vector3(1.38, 0.82, -0.91), pip + Vector3(0, 0.56, 0), 35.0)
		&"stand", &"appeal", &"wish":
			# Cross the line with Pip. The camera fits in the gap between
			# the waiting residents and Chibi, wherever she stopped.
			var settle := smoothstep(0.08, 2.06, t) if beat == &"stand" else 1.0
			var leaning := smoothstep(0.0, 3.1, t) if beat == &"appeal" else 1.0 if beat == &"wish" else 0.0
			var eye := chibi + Vector3(-0.44 - 0.24 * settle + 0.31 * leaning, 0.89, -2.36 + 0.29 * settle)
			var aim := chibi + Vector3(-0.25, 0.68, -0.08)
			var original := eye.distance_to(aim)
			if beat == &"stand":
				var side := 1.0 if chibi.x >= -0.78 else -1.0
				eye.x += (0.44 + 0.47 * side) * (1.0 - settle)
				aim = aim.lerp(pip + Vector3(0, 0.61, 0), 0.13 * (1.0 - settle))
			eye.z = maxf(-33.01, eye.z)
			var distance := eye.distance_to(aim)
			# Retain the scale of both faces as the lens clears the elders.
			var height := tan(deg_to_rad(21.0 - 2.0 * leaning)) * original
			if beat == &"wish":
				height *= 1.0 - 0.048 * smoothstep(0.0, 2.75, t)
			_shot(eye, aim, rad_to_deg(2.0 * atan2(height, distance)))
		&"huddle":
			var centre := (wonder + elder + builder) / 3.0
			var inwards := smoothstep(0, 1.3, t) * (1.0 - smoothstep(2.84, 4.0, t))
			var above := Vector3(0.02 + 0.37 * smoothstep(0, 4, t), 3.86, -32.00 - 0.62 * inwards)
			_shot(above, centre + Vector3.UP * 0.45, 44.0 - 8.0 * inwards)
		&"try":
			var voice := elder + Vector3(0.03, 0.563, 0.03)
			_shot(Vector3(0.11, 2.87 + ink, -32.48), voice, 32.0)
		&"errand":
			var target := builder + Vector3(-0.024, 0.49, 0.03)
			_shot(Vector3(0.65, 2.93, -32.02), target, 39.0)
		&"offer":
			# Cut on her outstretched hand. A dolly backwards from the cord
			# would cut through the child when she came in from the right.
			if t < 0.32:
				council.opening.adaptive_actor.player.refresh_camera_target()
			_shot(Vector3.ZERO, Vector3.FORWARD, _fov, 0.0, true)

func reset() -> void:
	if is_instance_valid(_glass):
		_glass.hide()
