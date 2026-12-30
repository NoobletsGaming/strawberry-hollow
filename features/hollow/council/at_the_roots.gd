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
var _pair_beat: StringName = &""
var _pair_offset := Vector3(-1.55, 0.93, -1.25)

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
	_camera.near = 0.05
	if not _camera.current:
		_camera.make_current()
	if is_instance_valid(_glass):
		_glass.visible = blend > 0.001
		_glass.global_transform = _camera.global_transform.translated_local(Vector3.FORWARD * 0.20)
		_focus.set_shader_parameter(&"sharp_to", at.distance_to(target) + 0.56)
		_focus.set_shader_parameter(&"amount", 0.88 * blend)

func _clear_side(pair: Vector3, people: Array) -> Vector3:
	# Pick a side with an open sight line past the other residents. Hold that
	# side for the whole line so the view cannot jump while somebody turns.
	var best := Vector3(-1.55, 0.93, -1.25)
	var best_score := -INF
	var options: Array[Vector3] = [best, Vector3(1.55,0.93,-1.25), Vector3(-1.91,0.99,-0.73),
		Vector3(1.91,0.99,-0.73), Vector3(0.0,1.13,-1.98)]
	var target := Vector2(pair.x, pair.z)
	for offset: Vector3 in options:
		var eye := Vector2(pair.x+offset.x, pair.z+offset.z)
		var clearance := INF
		for person: Vector3 in people:
			var point := Vector2(person.x,person.z)
			var closest := Geometry2D.get_closest_point_to_segment(point, target, eye)
			clearance = minf(clearance, point.distance_to(closest))
		var score := clearance - 0.025 * absf(offset.x + 1.55)
		if score > best_score:
			best_score = score
			best = offset
	return best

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
			# Keep the lens clear of both heads as Pip moves beside Chibi.
			var pair := chibi.lerp(pip, 0.50)
			var turn := smoothstep(0.05, 1.80, t) if beat == &"stand" else 1.0
			var lean := smoothstep(0.0, 3.1, t) if beat == &"appeal" else 1.0 if beat == &"wish" else 0.0
			if _pair_beat != beat:
				_pair_beat = beat
				_pair_offset = _clear_side(pair, [elder, wonder, builder])
			var eye := pair + _pair_offset.rotated(Vector3.UP, -0.065 * turn)
			var aim := pair + Vector3(0.02 * lean, 0.67, 0.0)
			_shot(eye, aim, 39.0 - 2.0 * lean)
			# A nearby shoulder or hair bun can otherwise fill the frame.
			_camera.near = 1.12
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
		&"return_gather":
			var close := smoothstep(0.10, 1.27, t) * (1.0 - smoothstep(2.93, 3.94, t))
			var centre := (wonder + elder + builder) / 3.0 + Vector3.UP * 0.54
			_shot(Vector3(0.12, 3.81, -31.88 - 0.45 * close), centre, 44.0 - 6.0 * close,
				smoothstep(0.0, 0.73, t))
		&"verdict":
			# Leave Pip in the frame behind the Elder as the promise lands.
			var u := smoothstep(0.0, 2.7, t)
			var aim := (elder + Vector3.UP * 0.57).lerp(pip + Vector3.UP * 0.52, 0.22 * u)
			_shot(Vector3(0.10 + 0.15 * u, 3.06, -32.15 - 0.10 * u), aim, 36.0)
		&"host":
			var host: Vector3 = to_local(council.company.host.global_position)
			var aim := (host + Vector3.UP * 0.53).lerp(elder + Vector3.UP * 0.55, 0.29)
			_shot(Vector3(1.19, 3.01, -31.66), aim, 44.0)

func reset() -> void:
	_pair_beat = &""
	if is_instance_valid(_camera):
		_camera.near = 0.05
	if is_instance_valid(_glass):
		_glass.hide()
