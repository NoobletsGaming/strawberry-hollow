extends Node3D
## Sit at a handmade seat to listen. Chibi may answer at any point or leave
## without waiting for the conversation to finish.
const TABLE := preload("res://features/hollow/council/craft/commons.gd")
const CARD := preload("res://features/hollow/moss/choices.gd")
const ENTER := preload("res://assets/characters/animations/clips/Sitting_Enter.res")
const REST := preload("res://assets/characters/animations/clips/Sitting_Idle.res")
const TALK := preload("res://assets/characters/animations/clips/Sitting_Talking.res")
const EXIT := preload("res://assets/characters/animations/clips/Sitting_Exit.res")
const IK := preload("res://addons/sh_character/pose/sh_two_bone_ik.gd")
const SEATED := preload("res://features/act_opening/seated_chibi.gd")
var council: Node
var card: CARD
var phase: StringName = &""
var seat := -1
var _time := 0.0
var _line := -1
var _pivot: Node3D
var _before: Transform3D
var _sitting: Transform3D
var _camera: Camera3D
var _seated := SEATED.new()
var _focus := Vector3.ZERO
var _performance := 0.0
var _talk_time := 0.0
var _lens_eye := Vector3.ZERO
var _lens_aim := Vector3.ZERO

func setup(owner_stage: Node) -> void:
	council = owner_stage
	card = CARD.new()
	add_child(card)
	card.setup(council.opening, council.route.story._mode)
	card.chose.connect(_choose)

func _nearest(feet: Vector3) -> int:
	var found := -1
	var distance := 1.05
	for i in TABLE.SEATS.size():
		var gap: Vector3 = feet - TABLE.SEATS[i]
		var flat := Vector2(gap.x, gap.z).length()
		if absf(gap.y) < 0.23 and flat < distance:
			distance = flat
			found = i
	return found

func advance(dt: float) -> void:
	if dt <= 0.0 or not council.returned or council.return_phase != &"done":
		return
	var opening: Node = council.opening
	if opening._is_paused():
		return
	var feet: Vector3 = council.route.traversal.local_feet
	var mode: StringName = council.route.story._mode
	if phase == &"":
		seat = _nearest(feet) if council.route.traversal.grounded else -1
		card.ask(dt, &"root_seat", "Sit at the table" if seat >= 0 else "", "", "")
		return
	_time += dt
	var clip: Animation = REST
	var sample := fposmod(_time, REST.length)
	var transfer := 1.0
	match phase:
		&"enter":
			clip = ENTER
			sample = ENTER.length * smoothstep(0.0, 0.91, _time)
			transfer = smoothstep(0.0, 0.71, _time)
			if _time >= 0.95:
				phase = &"listen"
				_time = 0.0
				_line = -1
		&"speak":
			clip = TALK
			sample = fposmod(_time, TALK.length)
			if _time >= 2.8:
				phase = &"listen"
				_time = 0.0
		&"exit":
			clip = EXIT
			sample = EXIT.length * smoothstep(0.0, 0.82, _time)
			transfer = 1.0 - smoothstep(0.18, 0.85, _time)
			if _time >= 0.86:
				_release()
				return
	_pivot.global_transform = _before.interpolate_with(_sitting, transfer)
	opening.adaptive_actor.stage_walk(0.0, dt)
	opening.bank._blend_clip(clip, 1.0 if phase != &"enter" else smoothstep(0.0, 0.22, _time), sample, true)
	# The game chair has an actual seat. Keep the knees in front of it rather
	# than folding the feet underneath the seat as in the floor-sit clip.
	var legs := 1.0
	if phase == &"enter":
		legs = smoothstep(0.18, 0.88, _time)
	elif phase == &"exit":
		legs = 1.0 - smoothstep(0.04, 0.61, _time)
	_sit_legs(opening.player_skeleton(), legs)
	# Let Chibi listen to the person speaking. The neck shares the turn with
	# the head, and the gaze settles before the next speaker takes over.
	var host: Node3D = council.company.host
	var speaker: Node3D = host if host.visible and host.position.distance_to(Vector3(-1.70, 2.20, -34.11)) < 2.1 else council.company.elder
	var centre: Vector3 = council.to_global(Vector3(-3.16, 2.77, -34.83))
	var person := speaker.global_position + Vector3.UP * 0.64
	var look_direction := (person - _pivot.global_position).normalized()
	# The Elder approaches from behind the chair. Chibi watches the table
	# until the Elder walks into her field of view.
	var in_view := smoothstep(-0.15, 0.35, _sitting.basis.z.dot(look_direction))
	var target := centre.lerp(person, in_view)
	_focus = _focus.lerp(target, 1.0 - exp(-5.0 * dt))
	_seated.look_at(opening.player_skeleton(), _focus, legs)
	# Follow the approaching speaker gently while keeping the seated face
	# on the near side of the frame.
	var seat_head: Vector3 = council.to_global(TABLE.SEATS[seat]) + Vector3.UP * 0.66
	var aim := seat_head.lerp(person, 0.31)
	_lens_aim = _lens_aim.lerp(aim, 1.0 - exp(-3.0 * dt))
	_camera.global_transform = Transform3D(Basis.IDENTITY.looking_at(_lens_aim - _lens_eye, Vector3.UP), _lens_eye)
	_performance += dt
	var face: Node = opening.meeting._face
	if is_instance_valid(face):
		var blink := 1.0 - smoothstep(0.0, 0.095, absf(fposmod(_performance + 0.6, 5.7) - 2.1))
		face.set_control("Blink", blink)
		face.set_control("Happy", legs * (0.38 if phase == &"speak" else 0.19))
		face.advance_face(dt)
	if phase == &"listen":
		var ready: bool = speaker == host or council.company.at_table()
		if ready:
			_talk_time += dt
		var next := floori(maxf(0.0, _talk_time - 0.01) / 7.2)
		if ready and next != _line:
			_line = next
			var work: Node = council.route.moss
			var shared := "Briar finished the roof while you watched."
			if work.helped:
				shared = "Your hands helped tie the little roof."
			var web := "Pip held the dipper while the web drank."
			if council.route.story.returned_with > 0:
				web = "The web has fresh drops from your visit."
			var lines := ["Briar says the little mouse is sleeping soundly.", shared,
				"That stool has had its leg mended twice.", web,
				"The little kettle’s still warm."]
			var speaker_name := "Nell" if speaker == host else "Elder"
			# Keep the choices below the conversation visible while Chibi sits.
			council.route.story.talk.say(speaker_name, lines[next % lines.size()], 3.25, true)
		card.ask(dt, &"root_listen", "Join in", "Stand up", "")
	elif phase == &"speak":
		card.clear()
	else:
		card.clear()
	if mode == &"mouse" and DisplayServer.get_name() != "headless" and Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _sit_legs(rig: Skeleton3D, amount: float) -> void:
	if not is_instance_valid(rig) or amount <= 0.0:
		return
	# Chibi faces +Z in skeleton space, as in the shared seated pose. Blend
	# the solved leg rotations into the entry and exit clips.
	for side in ["_l", "_r"]:
		var hip := rig.find_bone("thigh" + side)
		var knee := rig.find_bone("calf" + side)
		var foot := rig.find_bone("foot" + side)
		if mini(hip, mini(knee, foot)) < 0:
			continue
		var a := rig.get_bone_global_pose(hip)
		var b := rig.get_bone_global_pose(knee)
		var c := rig.get_bone_global_pose(foot)
		var length := a.origin.distance_to(b.origin) + b.origin.distance_to(c.origin)
		var sign_x := 1.0 if side == "_l" else -1.0
		var ankle := a.origin + Vector3(sign_x * 0.045, -0.56, 0.55) * length
		var solved := IK.solve_chain(a, b, c, ankle, Vector3(sign_x * 0.07, 0, 1))
		var bones := [hip, knee, foot]
		var old := [rig.get_bone_pose_rotation(hip), rig.get_bone_pose_rotation(knee), rig.get_bone_pose_rotation(foot)]
		var sole := rig.get_bone_global_rest(foot).basis.orthonormalized()
		IK.apply_chain_to_skeleton(rig, hip, knee, foot, solved, sole, true)
		if amount < 1.0:
			for i in 3:
				rig.set_bone_pose_rotation(bones[i], old[i].slerp(rig.get_bone_pose_rotation(bones[i]), amount))

func _choose(primary: bool) -> void:
	var opening: Node = council.opening
	if phase == &"" and primary and seat >= 0 and council.route.traversal.grounded:
		_pivot = opening.runner.get_node("AnimationPresenter").visual_pivot
		_before = _pivot.global_transform
		var at: Vector3 = TABLE.SEATS[seat]
		var towards := Vector3(-3.16, 2.2, -34.83) - at
		towards.y = 0.0
		_sitting = Transform3D(Basis(Vector3.UP, atan2(towards.x, towards.z)), council.to_global(at))
		# The sitting clip lowers the pelvis. Place it just above the woven
		# surface so the torso stays clear of the seat.
		_sitting.origin.y += 0.24
		opening._disable_runner()
		council.route.story.talk.hush()
		_camera = opening.sequence_camera
		var centre: Vector3 = council.to_global(Vector3(-3.16, 2.83, -34.83))
		# Look from across the table towards the seated child. Pick the side
		# that leaves room for the Elder to walk into the scene.
		var out: Vector3 = council.to_global(at) - centre
		out.y = 0.0
		out = out.normalized()
		var side := Vector3(-out.z, 0.0, out.x)
		# Stay close to the table. The flowers at the edge of the clearing
		# can otherwise fill the frame between this lens and the Elder.
		var first := centre - out * 0.85 + side * 1.20 + Vector3.UP * 0.53
		var second := centre - out * 0.85 - side * 1.20 + Vector3.UP * 0.53
		var elder_now: Vector3 = council.company.elder.global_position + Vector3.UP * 0.64
		var elder_end: Vector3 = council.company.table_spot() + Vector3.UP * 0.64
		var a := minf(first.distance_to(elder_now), first.distance_to(elder_end))
		var b := minf(second.distance_to(elder_now), second.distance_to(elder_end))
		_lens_eye = first if a >= b else second
		_lens_aim = (council.to_global(at) + Vector3.UP * 0.66).lerp(elder_now, 0.31)
		_camera.global_transform = Transform3D(Basis.IDENTITY.looking_at(_lens_aim - _lens_eye, Vector3.UP), _lens_eye)
		_camera.fov = 48.0
		_camera.near = 0.04
		_camera.make_current()
		phase = &"enter"
		_time = 0.0
		_performance = 0.0
		_focus = council.to_global(Vector3(-3.16, 2.77, -34.83))
		_talk_time = 0.0
		council.company.table_guest(true)
	elif phase == &"listen":
		phase = &"speak" if primary else &"exit"
		_time = 0.0
		if primary:
			var line := "We made the little mouse a bed." if council.route.moss.helped else "Briar made a bed for the little mouse."
			council.route.story.talk.say("Chibi", line, 2.70)

func _release() -> void:
	var opening: Node = council.opening
	if is_instance_valid(council.company):
		council.company.table_guest(false)
	if is_instance_valid(_pivot):
		_pivot.global_transform = _before
	if is_instance_valid(opening) and opening.is_inside_tree():
		var face: Node = opening.meeting._face
		if is_instance_valid(face):
			face.clear_control("Blink")
			face.clear_control("Happy")
		opening._enable_runner()
		opening.adaptive_actor.player.refresh_camera_target()
		opening.gameplay_camera.make_current()
	phase = &""
	_time = 0.0
	seat = -1
	card.clear()

func reset() -> void:
	if phase != &"":
		_release()
	if is_instance_valid(card):
		card.clear()
