extends Node3D
## A single pair of gardening hands. Blend the real farming animations
## over a turn and a small step. Only the visual root moves off its mark.
const LOOM := preload("res://features/hollow/moss/loom.gd")
const PALMS := preload("res://features/hollow/meadow/palms.gd")
const CLIPS := {
	&"gather": preload("res://assets/characters/animations/clips/Farm_Harvest.res"),
	&"plant": preload("res://assets/characters/animations/clips/Farm_PlantSeed.res"),
	&"water": preload("res://assets/characters/animations/clips/Farm_Watering.res"),
	&"build": preload("res://assets/characters/animations/clips/Fixing_Kneeling.res")
}
const DURATION := {&"plant": 2.33, &"gather": 1.86, &"water": 2.65, &"build": 3.06}
const CONTACT := {&"plant": 0.54, &"gather": 0.57, &"water": 0.442, &"build": 0.43}
const SPOT := Vector3(0,0.015,0.341)
const DEW := preload("res://assets/audio/grove/SFX_Grove_DewTok.wav")
const SHAKE := preload("res://assets/audio/grove/SFX_Grove_FruitScuff.wav")
const TWINE := preload("res://assets/audio/grove/SFX_Grove_SlingCreak.wav")
const DROP_COUNT := 15

var active := false
var mode := &""
var progress := 0.0
var focus := Vector3.ZERO
var _trip: Node
var _pivot: Node3D
var _prior: Transform3D
var _mark: Transform3D
var _from: Transform3D
var _back: Transform3D
var _side: Vector3
var _face: Node
var _can: Node3D
var _seed: Node3D
var _batten: Node3D
var _arms: PALMS
var _beads: Array[Node3D] = []
var _actors: Array[AudioStreamPlayer] = []
var _cursor := 0
var _elapsed := 0.0
var _told := false
var _player_eye: Camera3D
var _lens: Camera3D
var _near := 0.04
var _fov := 40.0
var _sound := 0

func setup(route: Node) -> void:
	_trip = route
	_face = route.opening.meeting._face
	_pivot = route.opening.runner.get_node("AnimationPresenter").visual_pivot
	_player_eye = route.opening.gameplay_camera
	_lens = route.opening.sequence_camera
	_can = Node3D.new()
	_can.name = "SweetPea"
	add_child(_can)
	var m := LOOM.new()
	m.oval(Vector3(0,-0.099,0.064),Vector3(0.114,0.101,0.119),"844228","eaa449",0.0,0.24)
	m.loop(Vector3(0,-0.023,0.064),Vector3.RIGHT*0.088,Vector3.BACK*0.091,0.012,"ffdc90")
	m.loop(Vector3(0,-0.081,0.064),Vector3.RIGHT*0.115,Vector3.BACK*0.119,0.007,"bd5534")
	# Bent hazel bail, wide enough for a second hand to share the weight.
	var r := PALMS.GRIP
	var l := r + Vector3.RIGHT * PALMS.CROSSBAR
	m.cord([Vector3(-0.079,-0.071,0.006),r + Vector3(-0.038,0.0,0.036),r,
		l,l + Vector3(0.038,0.0,0.036),Vector3(0.079,-0.071,0.006)],[0.018],"855030",8)
	for x: float in [-0.032,0.032]:
		m.loop(Vector3(x,r.y,r.z),Vector3.UP * 0.018,Vector3.BACK * 0.018,0.004,"ffcc70")
	m.cord([Vector3(0,-0.093,0.142),Vector3(0,-0.050,0.242),SPOT],[0.061,0.03,0.042],"89ab4e")
	m.oval(SPOT,Vector3(0.043,0.028,0.023),"688545","b4d76a")
	m.piece(_can,"AcornSpout")
	m.oval(Vector3.ZERO, Vector3(0.035,0.049,0.029),"a24721","ffcf51",0.45,0.22,9)
	m.cord([Vector3(-0.019,0.036,-0.004),Vector3(-0.031,0.002,0.014),
		Vector3(-0.013,-0.032,0.012)],[0.004],"ffe18d",5)
	_seed = m.piece(self,"MeadowSeed")
	# A small notched press to guide the reeds under the fastening.
	m.cord([Vector3(-0.094,0,0),Vector3(0.094,0,0)],[0.021],"a95429",8)
	m.cord([Vector3.ZERO,Vector3.BACK*0.41,Vector3.BACK*0.461],[0.021,0.014,0.024],"eeb862")
	for side: float in [-1.0,1.0]:
		m.cord([Vector3.BACK*0.45,Vector3(side*0.018,0.0,0.472),
			Vector3(side*0.022,0.0,0.50)],[0.014,0.011,0.006],"ffcf76")
	for z: float in [0.026,0.039,0.43]:
		m.loop(Vector3.BACK*z,Vector3.RIGHT*0.019,Vector3.UP*0.019,0.005,"874020")
	_batten = m.piece(self,"SplitHazel")
	m.oval(Vector3.ZERO,Vector3(0.015,0.031,0.015),"419fab","c9fff7",0.0,0.0,7)
	m.oval(Vector3(0.006,0.013,0.007),Vector3.ONE * 0.008,"dfffff","ffffff",0.0,0.0,6)
	var dew := m.piece(self,"FirstDrop")
	_beads.append(dew)
	for i in DROP_COUNT-1:
		var copy := MeshInstance3D.new()
		copy.mesh = dew.mesh
		add_child(copy)
		_beads.append(copy)
	_put_away()
	if DisplayServer.get_name() != "headless":
		for j in 4:
			var sound := AudioStreamPlayer.new()
			sound.bus = &"SFX"
			add_child(sound)
			_actors.append(sound)

func begin(action: StringName, root: Vector3) -> void:
	if active or not DURATION.has(action):
		return
	var opening = _trip.opening
	mode = action
	_elapsed = 0.0
	progress = 0.0
	focus = root
	_told = false
	_sound = 0
	_prior = _pivot.transform
	_from = global_transform.affine_inverse() * _pivot.global_transform
	_back = _player_eye.global_transform
	_fov = _player_eye.fov
	_near = _lens.near
	var dir := root - _from.origin
	dir.y = 0.0
	if dir.length_squared() < 0.001:
		dir = _from.basis.z
	dir = dir.normalized()
	var reach := 0.43
	match action:
		&"build": reach = 0.98
		&"gather": reach = 0.71
		&"water": reach = 0.66
	_mark = Transform3D(Basis.looking_at(-dir,Vector3.UP),root - dir * reach)
	_mark.origin.y = _from.origin.y
	_side = dir.cross(Vector3.UP)
	if _side.dot(to_local(_back.origin)-root) < 0.0:
		_side *= -1.0
	active = true
	_trip.traversal.retry_enabled = false
	opening._disable_runner()
	_face.set_expression("determined" if action == &"build" else "curious")

func _hand() -> Vector3:
	var rig: Skeleton3D = _trip.opening.player_skeleton()
	var hand := rig.find_bone("hand_r")
	if hand == -1:
		return _mark.origin + Vector3.UP * 0.47
	var grip := rig.get_bone_global_pose(hand)
	var local := ChibiPosePreset.station_palm_offset(rig, &"hand_r")
	return to_local(rig.to_global(grip * local.origin))

func _play(clip: AudioStream, pitch: float, volume: float) -> void:
	if _actors.is_empty():
		return
	var player := _actors[_cursor]
	player.stream = clip
	player.pitch_scale = pitch
	player.volume_db = volume
	player.play()
	_cursor = (_cursor + 1) % _actors.size()

func _pour(hand: Vector3) -> void:
	var p := progress
	var tilt := smoothstep(0.19,0.40,p) - smoothstep(0.68,0.815,p)
	var stretch := smoothstep(0.118,0.216,p) - smoothstep(0.784,0.88,p)
	_can.visible = stretch > 0.001
	var face := _mark.basis * Basis(Vector3.RIGHT,0.57 * tilt - 0.135)
	var handle := face.scaled(Vector3.ONE * maxf(0.01,stretch))
	_can.transform = Transform3D(handle,hand - handle * PALMS.GRIP)
	var start := _can.transform * SPOT
	for i in _beads.size():
		var u := (p - 0.309 - 0.349 * float(i)/DROP_COUNT)/0.133
		var drop := _beads[i]
		drop.visible = u >= 0.0 and u < 1.0
		if not drop.visible:
			continue
		var end := focus + Vector3(0.122*cos(3.1*i),0.05,0.135*sin(2.4*i))
		drop.position = start.lerp(end,u) + Vector3.UP * (start.y-end.y)*u*(1.0-u)
		drop.position += _side * 0.028 * sin(PI*u)*sin(2.7*i)
		drop.scale = Vector3.ONE * (0.8 + 0.2*cos(i*2.7))
	var cue := floori((p-0.44)/0.088)
	if cue >= _sound and cue <= 4:
		_play(DEW,0.83 + cue * 0.119,-19.0+cos(3.0*cue))
		_sound = cue+1

func _frame(u: float) -> void:
	# Give the hands a clear side view. On the seed bank one of those
	# views is inside a bellflower. At the stump the reed openings face
	# towards the kitchen garden, with blossoms on the opposite side.
	var side := _side
	var headroom := 0.482
	var reach := 1.84
	var above := 1.21
	if mode == &"gather":
		var clear := Vector3(0.63,0,0.78)
		if side.dot(clear) < 0.0:
			side = -side
		# Above the outermost husk, in front of the spring. Give the
		# reaching hand a clear edge against the grain, even from the door.
		headroom = 0.55
		reach = 1.92
		above = 1.36
	elif mode == &"build":
		var opening := Vector3(-0.43,0.0,0.90)
		if side.dot(opening) < 0.0:
			side = -side
		headroom = 0.64
		reach = 2.32
		above = 1.17
	var look := focus.lerp(_mark.origin,0.38) + Vector3.UP * headroom
	var shoulder := -0.245 if mode == &"build" else 0.19
	if mode == &"gather":
		shoulder = 0.035
	var eye := focus + side * reach + _mark.basis.z * shoulder + Vector3.UP * above
	var frame := Transform3D(Basis.looking_at(look-eye,Vector3.UP),to_global(eye))
	_lens.global_transform = _back.interpolate_with(frame,u)
	_lens.fov = lerpf(_fov,45.0,u)
	_lens.near = 0.035
	if not _lens.current:
		_lens.make_current()

func act(dt: float) -> bool:
	# True once on the contact frame, including when one frame spans a beat.
	if not active:
		return false
	_elapsed += dt
	progress = minf(1.0,_elapsed / float(DURATION[mode]))
	var p := progress
	var move := smoothstep(0.0,0.21,p) - smoothstep(0.786,1.0,p)
	var weight := smoothstep(0.09,0.26,p) - smoothstep(0.69,0.885,p)
	var stride := sin(move*PI)
	var pose := _from.interpolate_with(_mark,move)
	pose.origin.y += 0.049*stride
	_pivot.global_transform = global_transform * pose
	var opening = _trip.opening
	opening.adaptive_actor.stage_walk(stride * 1.41,dt)
	if not is_instance_valid(_arms):
		_arms = PALMS.new()
		_arms.name = "FieldHands"
		_arms.active = false
		opening.player_skeleton().add_child(_arms)
	_arms.pose_for(self,CLIPS[mode],p,weight)
	_face.advance_face(dt)
	_frame(smoothstep(0.0,0.29,p) - smoothstep(0.71,1.0,p))
	var hit := not _told and p >= float(CONTACT[mode])
	if hit:
		_told = true
		_face.set_expression("happy")
		if mode == &"plant" or mode == &"gather":
			_play(SHAKE, 1.19 if mode == &"plant" else 0.84,-13.0)
		elif mode == &"build":
			_play(TWINE,1.13,-15.0)
	if p >= 1.0:
		finish()
	return hit

func _put_away() -> void:
	_seed.hide()
	_can.hide()
	_batten.hide()
	for drop in _beads:
		drop.hide()

func finish() -> void:
	if not active:
		return
	_put_away()
	if is_instance_valid(_arms):
		_arms.queue_free()
		_arms = null
	_face.clear_expression_override()
	_lens.near = _near
	_pivot.transform = _prior
	_trip.opening._enable_runner()
	_trip.traversal.retry_enabled = true
	active = false
