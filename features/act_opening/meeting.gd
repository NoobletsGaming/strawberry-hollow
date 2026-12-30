extends Node3D
## The clearing performance runs without player input. Coordinates are metres
## in the miniature study's enlarged frame, with one Chibi height per unit.

const ACTING := preload("res://features/character/finishes/chibi_expression.gd")
const SeatPose := preload("res://features/character/finishes/clearing_seat_pose.gd")
const PipRig := preload("res://features/fairies/pip_rig.gd")
# The playable model's neutral soles to chestnut crown, excluding the sprout.
# FairyVisual converts Pip's 60 cm master into metres before this stage fit.
const CHIBI_CROWN := 1.230315
const PIP_SCALE := CHIBI_CROWN * (4.0 / 5.0) / 0.60
const PIP_SEAT := Vector3(1.495, -0.12 * CHIBI_CROWN, 0.0)
const DIPPER_HOLD := Vector3(0.15, 0.014, 0.0)
const SEATED_ARM := Vector3(0.045, -0.12, -0.13)
const PIP := preload("res://features/fairies/fairy_visual.tscn")
const SPIDER := preload("res://features/fairies/grove/dew_spider.glb")
const WEB := preload("res://features/hollow/silk/lace.gd")
const LEAF := preload("res://assets/environment/woodland/grove_flora/leaf_shelter.glb")
const SIT := preload("res://assets/characters/animations/clips/GroundSit_Idle.res")
const CARD := preload("res://features/act_opening/end_card.gd")
const LINE := "...but we don't have to face it alone."
const FADE_START := 32.5
const BLACK := 34.0
const END := 34.5
const FIRST_WORDS := "Change can be scary…"
var _first_line: Label
const GLADE := "res://features/hollow/art/bower.scn"
const PORTRAIT := preload("res://features/hollow/clearing_light.gd")
var _portrait: PORTRAIT
var _bower: Node3D
const WEAVER := preload("res://features/hollow/silk/weaver.gd")
var _web_frame: Node3D
var _weaver: WEAVER
var _web: WEB
var _feelers: Array[Node3D] = []
var _step := 0.0

class MeetingPose extends SkeletonModifier3D:
	var source: Node
	func _process_modification_with_delta(_delta: float) -> void:
		if is_instance_valid(source):
			source.call("apply_pose", get_skeleton())

var opening: Node
var trail: Node
var phase: StringName = &"idle"
var finished := false
var time := 0.0
var _start := Vector3.ZERO
var _seat := Vector3.ZERO
var _start_camera := Transform3D.IDENTITY
var _props: Node3D
var _static_props: Node3D
var _pip: Node3D
var _pip_rig: Skeleton3D
var _pip_controls: PipRig
var _spider: Node3D
var _beetle: Node3D
var _legs: Array[Node3D] = []
var _dipper: Node3D
var _gleam: Node3D
var _tear: Node3D
var _drop: Node3D
var _face: Node
var _expression := ""
var _overlay: CanvasLayer
var _fade: ColorRect
var _line: Label
var _card
var _audio: AudioStreamPlayer
var _cues: Dictionary = {}
var _played: Dictionary = {}
var _material_cache: Dictionary = {}

func setup(owner: Node, field: Node) -> void:
	opening = owner
	trail = field
	_seat = trail.mini_point(220, 55, 0)
	_props = Node3D.new()
	_props.name = "ClearingPerformers"
	add_child(_props)
	_props.global_position = _seat
	_build_props()
	if DisplayServer.get_name() != "headless":
		_bower = (load(GLADE) as PackedScene).instantiate()
		_props.add_child(_bower)
	_face = opening.runner.get_node_or_null("HeroFace")
	var rig: Skeleton3D = opening.player_skeleton()
	if rig:
		var modifier := MeetingPose.new()
		modifier.source = self
		rig.add_child(modifier)
		_build_tear(rig)
	_build_overlay()
	_card = CARD.new()
	add_child(_card)
	_card.atlas_requested.connect(func(): opening.return_to_atlas())
	_audio = AudioStreamPlayer.new()
	add_child(_audio)
	_audio.volume_db = -19
	if DisplayServer.get_name() != "headless":
		for cue in ["drop", "snort", "laugh", "finish"]:
			_cues[cue] = _make_cue(cue)
	reset()

func begin() -> void:
	if phase != &"idle":
		return
	_static_props = opening.find_child("MeetingProps", true, false) as Node3D
	if is_instance_valid(_static_props):
		_static_props.visible = false
	_start = opening.player_position()
	_start_camera = opening.gameplay_camera.global_transform
	phase = &"meeting"
	time = 0.0
	finished = false
	_props.visible = true
	lift_clover(0.0)
	_portrait = PORTRAIT.new()
	_portrait.name = "UnderClover"
	_props.add_child(_portrait)
	_portrait.setup(self,true)
	_overlay.visible = true
	_update_scene()

# The petioles spring up as Pip takes off. Leave headroom over the
# playable path from the first step, including when entering from a save.
func lift_clover(rise: float) -> void:
	if is_instance_valid(_bower):
		var height := 1.18 * clampf(rise,0.,1.)
		_bower.get_node("Canopy").position.y = height
		_bower.get_node("TallStems").scale.y = 1.0+height/1.64

func hand_over_light(parent: Node3D) -> PORTRAIT:
	var lens := _portrait
	_portrait = null
	if is_instance_valid(lens):
		lens.reparent(parent)
	else:
		lens = PORTRAIT.new()
		parent.add_child(lens)
		lens.setup(self,true)
	lens.clear_floor()
	return lens

func reset() -> void:
	if is_instance_valid(_portrait):
		_portrait.reset()
		_portrait.free()
	_portrait = null
	phase = &"idle"
	time = 0.0
	finished = false
	_played.clear()
	_expression = ""
	_pip_controls.face({})
	_pip_rig.reset_bone_poses()
	if is_instance_valid(_face):
		ACTING.release(_face)
		_face.clear_expression_override()
	if is_instance_valid(_static_props):
		_static_props.visible = true
	if is_instance_valid(_props):
		_props.visible = false
	if is_instance_valid(_tear):
		_tear.visible = false
	if is_instance_valid(_overlay):
		_overlay.visible = false
	if is_instance_valid(_card):
		_card.hide_card()
	if is_instance_valid(_audio):
		_audio.stop()

func advance(delta: float, continuation := false) -> void:
	if phase not in [&"meeting", &"fade"] or delta <= 0:
		return
	_step = delta
	time = minf(time + delta, END)
	if time >= FADE_START:
		phase = &"fade"
	_update_scene()
	if time >= END:
		ACTING.release(_face)
		finished = true
		if continuation:
			phase = &"clearing"
			_line.hide()
			_first_line.hide()
		else:
			show_card()

func show_card() -> void:
	phase = &"card"
	_overlay.visible = false
	_card.show_card()

func _hold(first: float, on: float, off: float, last: float) -> float:
	return smoothstep(first,on,time) * (1.0 - smoothstep(off,last,time))

func _update_scene() -> void:
	var walk := smoothstep(0.0, 2.2, time)
	var runner: Node3D = opening.runner
	runner.global_position = _start.lerp(_seat, walk)
	if time < 2.2:
		var d := _seat - _start
		runner.rotation.y = atan2(-d.x, -d.z)
	else:
		runner.rotation.y = -2.05
	# Animation is sampled by the same presenter used for the incoming stride.
	var stride := 6.0 * clampf(time / 2.2, 0.0, 1.0) * (1.0-clampf(time / 2.2,0.0,1.0))
	opening.adaptive_actor.stage_walk(stride * _seat.distance_to(_start) / 2.2, _step)
	# Pip sees the stranger from work. She glides down, makes the last
	# approach on foot, and gives Chibi a little space when she flinches.
	var peek := smoothstep(3.45, 4.56, time) * (1.0 - smoothstep(8.86, 10.69, time))
	var fly := smoothstep(5.18, 7.52, time)
	var step_in := smoothstep(7.75, 8.89, time)
	var step_out := smoothstep(8.92, 9.73, time)
	var sit_pip := smoothstep(10.04, 11.57, time)
	var pip_pos := (Vector3(2.49, 0.03, -0.34)+WEB.OFFSET).lerp(Vector3(2.29, 0.0, 0.025), fly)
	pip_pos.y += 0.45 * sin(PI * fly) - 0.06 * sin(PI * smoothstep(7.34, 7.89, time))
	pip_pos.x -= 0.28 * peek + 0.60 * step_in - 0.17 * step_out
	pip_pos.z += sin(fly * PI) * 0.48
	pip_pos.y += 0.028 * absf(sin(PI * (step_in * 2.0 + step_out)))
	_pip.position = pip_pos.lerp(PIP_SEAT, sit_pip)
	_pip.rotation.y = lerpf(2.55, 1.72, peek) - 0.50 * sit_pip
	_pose_pip(peek, sit_pip)
	_pip.global_position.y += (_seat.y - SeatPose.pip_floor_y(_pip_rig))*smoothstep(0.65,1.0,sit_pip)
	var flinch := _hold(8.45,8.71,9.08,9.92)
	for side in ["_l","_r"]:
		var sign_leg := -1.0 if side == "_l" else 1.0
		_pip_turn("leg"+side,Vector3.RIGHT,sign_leg*(0.23*sin(step_in*TAU) - 0.18*sin(step_out*PI)))
		_pip_turn("wing"+side,Vector3.UP,sign_leg*sin(fly*PI)*sin(time*34.0)*0.39)
		_pip_turn("wing_upper"+side,Vector3.BACK,sign_leg*(flinch*0.11+sin(fly*PI)*0.27))
	# The spider's single correction moves with the bead along the strand.
	var nudge := smoothstep(3.21,4.37,time)
	var part := smoothstep(4.55,5.29,time)
	_drop.position = Vector3(1.90-0.14*nudge,0.63-0.028*sin(nudge*PI),-0.48)
	var paws := _drop.position + Vector3(0.132,0.016,0.0)*part
	_weaver.pose(paws,0.23+0.13*sin(PI*nudge),0.07*sin(time*2.57),1.-part,0.027)
	_weaver.plush.blink(time+0.7)
	if time < 6.0 or _step > 0.15:
		_web.at_work(_weaver.body, _drop.position, time - 4.2)
		_web.brace(_weaver.feet)
	# Follow the posed palm, keeping the bowl level as Pip sits.
	# When both turn back to the beetle Pip sets down the scoop and folds
	# her hands over her knees. She retrieves it under the closing fade.
	var palm := _props.to_local(_pip_controls.palm_world("_l"))
	var grip := Transform3D(Basis.IDENTITY, palm - DIPPER_HOLD)
	var moss := Transform3D(Basis(Vector3.UP, -2.73), Vector3(2.105,0.045,0.043))
	_dipper.transform = grip.interpolate_with(moss,_hold(17.77,18.48,33.02,33.98))
	# Front legs find the crest before the hind pair slips. He takes a
	# moment to straighten his feelers, then marches on with great dignity.
	# Approach from the far side and tumble *toward* the camera. A fall
	# behind the raised twig obscured the whole punchline on short screens.
	var crawl := smoothstep(10.65, 14.57, time)
	var tip := _hold(14.67,15.32,17.92,18.81)
	var righting := smoothstep(17.87,18.84,time)
	var tumble := smoothstep(14.67,15.32,time)
	var march := smoothstep(20.61,24.60,time)
	var strut := sin(time * 13.0) * _hold(20.55,20.95,23.95,24.59)
	var hop := 0.208 * sin(PI * righting) + 0.068 * sin(PI*tumble)
	# His little flip carries him back over the twig. On safe ground
	# he checks each feeler before marching into the clover behind Pip.
	_beetle.position = Vector3(0.855 - .063*righting + march*2.30,
			0.097 + 0.102 * smoothstep(0.42,0.85,crawl) - 0.100*tumble + hop + absf(strut)*0.012,
			lerpf(-0.16,0.265,crawl) + 0.30*tumble - righting*.647 - march*.94)
	_beetle.rotation = Vector3(-PI * tip + 0.63 * _hold(12.73,13.64,14.05,14.62),
			PI + 0.27 - 0.54*tip + 1.73*smoothstep(19.5,20.55,time),
			0.22*sin(time*11.0)*tip + 0.07*strut)
	for i in _legs.size():
		var pace := maxf(0.1, sin(crawl*PI)+absf(strut))
		_legs[i].rotation.z = sin(time * (17.0 if tip > 0.8 else 9.0) + i * 2.1) * (0.45 if tip > 0.8 else 0.20*pace)
	for i in _feelers.size():
		var correct := smoothstep(19.02 + 0.29 * i, 19.23 + 0.29 * i, time)
		_feelers[i].rotation.x = -0.92 * (righting-correct) + sin(time*5.0+i*3.0)*0.055
		_feelers[i].rotation.z = (1.0 if i == 0 else -1.0) * (0.5*tip + 0.32*sin(correct*PI))
	var cam: Camera3D = opening.sequence_camera
	cam.near = .034
	# Cut from Chibi to the little sound on the silk, then follow
	# Pip's dive from that side of the frame into the shared clearing.
	var wide := smoothstep(5.05,7.68,time)
	var look := _hold(12.07,13.31,15.59,16.75) + _hold(17.83,18.55,19.95,20.83)
	var rest := smoothstep(22.35,25.19,time)
	var viewport := cam.get_viewport().get_visible_rect().size
	var aspect := maxf(1.0,(16.0/9.0)/viewport.aspect())
	var focus := Vector3(0.11,0.60,0.0)
	var eye := Vector3(0.95,0.77,1.67*aspect)
	if time >= 3.12:
		var lift := 0.24*sin(PI*wide)
		focus = (Vector3(2.00,0.61,-0.40)+WEB.OFFSET).lerp(Vector3(0.815,0.565,0),wide)
		eye = (Vector3(2.08,0.68,1.00*aspect)+WEB.OFFSET).lerp(Vector3(0.83,0.84,2.55*aspect),wide)
		focus.y += 1.72*lift
		eye.z += 0.47*sin(PI*wide)
		eye.y += lift
	# Let the eye follow their gaze down, and return to their faces for
	# each answer. Keep the second glance in an unbroken two-shot.
	focus = focus.lerp(_beetle.position+Vector3(0,0.035,0),look)
	eye = eye.lerp(Vector3(1.45,0.70,1.32+0.18*tumble),look)
	focus += Vector3(-.067,.043,0.)*sit_pip*(1.-look)
	eye += Vector3(-.07,.046,.147*aspect)*sit_pip*(1.-look)
	focus.y += rest * 0.026
	eye.y -= rest * 0.18
	eye.z -= rest * 0.04
	var target_cam := Transform3D(Basis.IDENTITY.looking_at(focus-eye, Vector3.UP), _seat+eye)
	cam.global_transform = _start_camera.interpolate_with(target_cam, smoothstep(0.0, 2.76, time))
	cam.fov = lerpf(59.0, 38.0, smoothstep(0.0, 3.0, time))
	cam.make_current()
	if is_instance_valid(_portrait):
		_portrait.advance(_step,0.0)
	var fade := smoothstep(FADE_START, BLACK, time)
	_first_line.visible = time >= 25.1
	_first_line.modulate.a = smoothstep(25.1,26.2,time) * (1.0-fade)
	_line.visible = time >= 27.63
	_line.modulate.a = smoothstep(27.63,28.72,time) * (1.0-fade)
	_fade.color = Color(0,0,0,fade)
	var expression := "sad" if time >= 2.5 and time < 16.30 else "neutral"
	if time >= 16.3:
		expression = "happy" if time < 17.95 or (time >= 21.18 and time < 23.00) else "affectionate"
	if is_instance_valid(_face) and expression != _expression:
		_expression = expression
		_face.set_expression(expression)
	ACTING.apply(_face, ACTING.meeting(time))
	for cue in [["drop",4.2],["snort",15.96],["laugh",16.52],["again",21.21],["answer",21.76],["finish",24.04]]:
		if time >= float(cue[1]) and not _played.has(cue[0]):
			_played[cue[0]] = true
			var sound: String = "laugh" if cue[0] in ["again","answer"] else cue[0]
			if _cues.has(sound):
				_audio.pitch_scale = 1.16 if cue[0] == "again" else (0.96 if cue[0] == "answer" else 1.0)
				_audio.stream = _cues[sound]
				_audio.play()

## Blend the seated clip after the normal character pose, keeping the feet
## clear of the ground. The hand rests at the cheek until the smile settles.
func apply_pose(rig: Skeleton3D) -> void:
	if not is_instance_valid(rig) or phase not in [&"meeting", &"fade", &"card", &"clearing"]:
		return
	var weight := smoothstep(2.1, 3.6, time)
	if weight <= 0:
		return
	for track in SIT.get_track_count():
		var path := SIT.track_get_path(track)
		if path.get_subname_count() == 0:
			continue
		var bone_name := String(path.get_subname(0))
		if bone_name == "root":
			continue
		var bone := rig.find_bone(bone_name)
		if bone < 0:
			continue
		var sample := fposmod(time, maxf(SIT.length, 0.001))
		if SIT.track_get_type(track) == Animation.TYPE_ROTATION_3D:
			var rot := rig.get_bone_pose_rotation(bone).slerp(SIT.rotation_track_interpolate(track, sample), weight)
			rig.set_bone_pose_rotation(bone, rot)
		elif SIT.track_get_type(track) == Animation.TYPE_POSITION_3D and bone_name == "pelvis":
			var pos := SIT.position_track_interpolate(track, sample) + Vector3.UP * 0.064
			rig.set_bone_pose_position(bone, rig.get_bone_pose_position(bone).lerp(pos, weight))
	var head := rig.find_bone("head")
	var pelvis := rig.find_bone("pelvis")
	if pelvis >= 0:
		var hip: Vector3 = rig.global_transform * rig.get_bone_global_pose(pelvis).origin
		var shift := _seat.y + 0.10 - hip.y
		for side in ["_l", "_r"]:
			var foot := rig.find_bone("foot" + side)
			if foot >= 0:
				var sole := ChibiPosePreset._sole_offset_for_bone(rig, StringName("foot" + side))
				var contact: Vector3 = rig.global_transform * rig.get_bone_global_pose(foot) * sole.origin
				shift = maxf(shift, _seat.y - contact.y)
		var local_shift := rig.global_basis.inverse() * (Vector3.UP * clampf(shift, -0.25, 0.25) * smoothstep(0.7, 1, weight))
		var parent := rig.get_bone_parent(pelvis)
		if parent >= 0:
			local_shift = rig.get_bone_global_pose(parent).basis.inverse() * local_shift
		rig.set_bone_pose_position(pelvis, rig.get_bone_pose_position(pelvis) + local_shift)
	SeatPose.chibi_legs(rig, _seat.y, weight)
	if head >= 0:
		var look := _hold(11.25,12.26,16.16,17.07) + _hold(17.83,18.7,19.94,20.87)
		var shy := _hold(8.53,8.82,9.19,10.28)
		_turn(rig,"spine_02",Vector3.RIGHT,-0.16*shy)
		_turn(rig,"head",Vector3.BACK,0.105*shy)
		# Let her lift her chin from the tucked shoulders to answer Pip.
		var meet := smoothstep(15.85,16.64,time)
		_turn(rig, "head", Vector3.RIGHT, 0.31 * look - weight*(.21+.169*meet))
		_turn(rig, "head", Vector3.UP, 0.076 * smoothstep(19.92, 20.97, time) - 0.048 * smoothstep(23.2,24.1,time))
		var laugh := _hold(16.21,16.61,17.32,18.15) + _hold(21.06,21.36,22.52,23.13)
		_turn(rig, "spine_01", Vector3.RIGHT, 0.09 * sin(time * 19.0) * laugh)
		var cheek := smoothstep(2.8, 3.7, time) * (1.0 - smoothstep(15.21, 16.78, time))
		var target: Vector3 = rig.global_transform * (rig.get_bone_global_pose(head).origin + Vector3(0.07, -0.03, 0.11))
		SeatPose.chibi_hands(rig,weight,weight*(1.0-cheek))
		_aim(rig, "hand_r", target, cheek)
	if is_instance_valid(_tear):
		_tear.visible = time >= 3.06 and time < 18.36
		_tear.scale = Vector3.ONE * maxf(0.01,_hold(3.06,4.78,16.99,18.36))
	if phase == &"clearing" and is_instance_valid(opening.hollow):
		opening.hollow.pose_chibi(rig)

func _turn(rig: Skeleton3D, bone: String, axis: Vector3, angle: float) -> void:
	var idx := rig.find_bone(bone)
	if idx < 0:
		return
	var rest := rig.get_bone_global_rest(idx).basis.orthonormalized().get_rotation_quaternion()
	rig.set_bone_pose_rotation(idx, rig.get_bone_pose_rotation(idx) * Quaternion((rest.inverse() * axis).normalized(), angle))

func _aim(rig: Skeleton3D, hand: String, target: Vector3, weight: float) -> void:
	if weight <= 0:
		return
	var end := rig.find_bone(hand)
	if end < 0:
		return
	var side := "_r" if hand.ends_with("_r") else "_l"
	var local := rig.global_transform.affine_inverse() * target
	for name in ["upperarm" + side, "lowerarm" + side]:
		var idx := rig.find_bone(name)
		if idx < 0:
			continue
		var pose := rig.get_bone_global_pose(idx)
		var from := (rig.get_bone_global_pose(end).origin - pose.origin).normalized()
		var to := (local - pose.origin).normalized()
		if from.length_squared() < 0.01 or to.length_squared() < 0.01:
			continue
		var basis := pose.basis.orthonormalized().get_rotation_quaternion()
		var correction := basis.inverse() * Quaternion(from, to) * basis
		rig.set_bone_pose_rotation(idx, rig.get_bone_pose_rotation(idx) * Quaternion.IDENTITY.slerp(correction, weight * 0.85))

func _build_props() -> void:
	_pip = Node3D.new()
	_pip.name = "Pip"
	_props.add_child(_pip)
	var visual := PIP.instantiate() as Node3D
	_pip.add_child(visual)
	preload("res://features/character/finishes/pip_finish.gd").apply(visual)
	visual.scale = Vector3.ONE * PIP_SCALE
	# The meeting owns the pose until the handoff to the next scene.
	for player in visual.find_children("*", "AnimationPlayer", true, false):
		(player as AnimationPlayer).stop()
	_pip_controls = PipRig.new(visual)
	_pip_rig = _pip_controls.skeleton
	_pip_rig.reset_bone_poses()
	_web_frame = Node3D.new()
	_web_frame.name = "SilkBower"
	_props.add_child(_web_frame)
	_web_frame.position = WEB.OFFSET
	_web = WEB.new()
	_web.name = "DewWeb"
	_web_frame.add_child(_web)
	_web.weave(1)
	_spider = Node3D.new()
	_spider.name = "Spider"
	_web_frame.add_child(_spider)
	var spider_model := SPIDER.instantiate() as Node3D
	_spider.add_child(spider_model)
	spider_model.scale = Vector3.ONE * 0.75
	_weaver = WEAVER.new()
	_weaver.setup(_spider)
	# The upright leaf is separate from the canopy.
	var leaf := LEAF.instantiate() as Node3D
	var leaf_holder := Node3D.new()
	leaf_holder.name = "Shelter"
	_props.add_child(leaf_holder)
	leaf_holder.add_child(leaf)
	var bounds := _bounds(leaf, Transform3D.IDENTITY)
	if bounds.size.length_squared() > 0:
		var fit := 1.25 / maxf(bounds.size.x, bounds.size.y)
		leaf_holder.scale = Vector3.ONE * fit
		leaf_holder.rotation.z = -0.72
		leaf.position -= Vector3(bounds.get_center().x, bounds.position.y, bounds.get_center().z)
	leaf_holder.position = Vector3(3.15, 0, -0.30)+WEB.OFFSET
	_drop = Node3D.new()
	_web_frame.add_child(_drop)
	_ball(_drop, Vector3.ZERO, Vector3(0.056, 0.061, 0.056), Color("a6d5e1"))
	var water := ShaderMaterial.new()
	water.shader = preload("res://features/hollow/silk/water.gdshader")
	(_drop.get_child(0) as MeshInstance3D).material_override = water
	_dipper = Node3D.new()
	_props.add_child(_dipper)
	_dipper.name = "Dipper"
	_rod(_dipper, Vector3.ZERO, Vector3(0.22, 0.02, 0), 0.012, Color("a78050"))
	_ball(_dipper, Vector3(0.23, 0.025, 0), Vector3(0.095, 0.048, 0.075), Color("b9945d"))
	_ball(_dipper, Vector3(0.23, 0.05, 0), Vector3(0.05, 0.012, 0.045), Color("99cbd1"))
	_gleam = preload("res://features/hollow/art/dipper.gd").carve(self, _dipper)
	preload("res://features/hollow/art/snap.gd").build(_props)
	_beetle = Node3D.new()
	_beetle.name = "Beetle"
	_props.add_child(_beetle)
	preload("res://features/hollow/art/beetle.gd").build(_beetle, _legs, _feelers)

func _bounds(node: Node, parent: Transform3D) -> AABB:
	var frame := parent
	if node is Node3D:
		frame = parent * (node as Node3D).transform
	var result := AABB()
	if node is MeshInstance3D and (node as MeshInstance3D).mesh:
		result = frame * (node as MeshInstance3D).get_aabb()
	for child in node.get_children():
		var child_box := _bounds(child, frame)
		if child_box.size.length_squared() > 0:
			result = result.merge(child_box) if result.size.length_squared() > 0 else child_box
	return result

func _pose_pip(peek: float, seated: float) -> void:
	_pip_rig.reset_bone_poses()
	var watching := _hold(10.75,11.85,15.71,16.69) + _hold(17.73,18.43,19.67,20.32)
	var startle := _hold(14.8,15.26,15.68,16.20) + 0.72 * _hold(3.32,3.76,4.06,4.73)
	var laugh := _hold(15.82,16.15,17.15,17.88) + _hold(21.63,21.96,22.70,23.37)
	var warmth := smoothstep(17.3,18.2,time)
	var breath := sin(time * 3.8)
	var bob := sin(time * 17.5) * laugh
	_pip_turn("spine_02", Vector3.RIGHT, 0.02 * breath + 0.065 * bob - 0.08 * startle)
	_pip_sit(seated)
	for side in ["_l", "_r"]:
		var sign_side := 1.0 if side == "_l" else -1.0
		_pip_turn("wing" + side, Vector3.UP, sign_side * (0.045 * breath + 0.09 * laugh))
		_pip_turn("wing_upper" + side, Vector3.BACK, sign_side * (0.09 * startle + 0.05 * bob))
	_pip_turn("head", Vector3.RIGHT, 0.24 * watching - 0.09 * laugh - 0.09 * warmth)
	_pip_turn("head", Vector3.UP, -0.28 * peek + 0.25 * seated - 0.16 * warmth)
	_pip_turn("head", Vector3.BACK, 0.14 * peek - 0.11 * warmth + 0.05 * bob)
	# Bring her free hand up as she catches herself laughing.
	_pip_turn("upperarm_r", Vector3.RIGHT, -0.30 * peek - 0.51 * laugh)
	_pip_turn("lowerarm_r", Vector3.RIGHT, -0.29 * peek - 1.26 * laugh)
	var working := Vector3(-0.05, -0.02, -0.14)
	var bend := _hold(17.50,18.27,18.48,19.37) + _hold(32.72,33.08,33.30,33.99)
	_pip_turn("spine_02",Vector3.RIGHT,0.27*bend)
	var reach := (_pip.global_basis * working.lerp(SEATED_ARM, seated)).normalized()
	reach = reach.lerp(Vector3(0.31,-0.92,0.18),bend)
	var clasp := _hold(18.42,19.32,32.64,33.06)
	_pip_controls.aim_arm("_l", reach, 1.0, 0.84*(1.0-clasp))
	SeatPose.pip_clasp(_pip_rig,clasp)
	# The look goes to the beetle before the shared laugh, then back to Chibi.
	var blink := maxf(_pip_controls.blink(time), laugh)
	_pip_controls.face({
		"Expr_Sad": 0.58 * peek,
		"Expr_Surprised": startle,
		"Expr_Happy": laugh,
		"Mouth_Smile": 0.84 * warmth,
		"Brow_Raise_R": 0.48 * watching * (1.0 - startle),
		"Look_Down": 0.70 * watching * (1.0 - laugh),
		"Look_Right": 0.62 * (peek + warmth),
		"Blink_L": blink,
		"Blink_R": blink,
	})


func _pip_sit(weight: float) -> void:
	if weight <= 0.0:
		return
	SeatPose.pip_kneel(_pip_rig, weight)
	# Raise the front of both petal tiers with the knees. The rear stays down.
	for petal in ["hem_01", "hem_13", "top_01", "top_02", "top_11"]:
		_pip_turn("petal_" + petal, Vector3.RIGHT, -0.47 * weight)


func _pip_turn(bone: String, axis: Vector3, angle: float) -> void:
	var idx := _pip_rig.find_bone(bone)
	if idx < 0:
		return
	var rest := _pip_rig.get_bone_global_rest(idx).basis.orthonormalized().get_rotation_quaternion()
	_pip_rig.set_bone_pose_rotation(idx, _pip_rig.get_bone_pose_rotation(idx) * Quaternion((rest.inverse() * axis).normalized(), angle))

func _build_tear(rig: Skeleton3D) -> void:
	var head := rig.find_bone("head")
	if head < 0:
		return
	var socket := BoneAttachment3D.new()
	socket.bone_name = &"head"
	rig.add_child(socket)
	_tear = Node3D.new()
	socket.add_child(_tear)
	var rest := rig.get_bone_global_rest(head)
	_tear.transform = rest.affine_inverse() * Transform3D(Basis.IDENTITY, rest.origin + Vector3(-0.087, 0.082, 0.159))
	_ball(_tear, Vector3.ZERO, Vector3(0.017, 0.036, 0.016), Color("88c6dd"))
	_ball(_tear, Vector3(0.001, -0.011,0.002), Vector3(0.022,0.022,0.019),Color("88c6dd"))
	_ball(_tear, Vector3(-0.006, -0.009,0.008), Vector3(0.007,0.010,0.005),Color("effffc"))

func _build_overlay() -> void:
	_overlay = CanvasLayer.new()
	_overlay.layer = 70
	add_child(_overlay)
	_fade = ColorRect.new()
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(_fade)
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.color = Color(0, 0, 0, 0)
	_line = Label.new()
	_line.text = LINE
	_line.add_theme_font_override("font",preload("res://assets/fonts/lora/Lora.ttf"))
	_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_line.add_theme_font_size_override("font_size", 26)
	_line.add_theme_color_override("font_color", Color("fff1df"))
	_line.add_theme_color_override("font_shadow_color", Color("513b42"))
	_line.add_theme_constant_override("shadow_offset_y", 2)
	_overlay.add_child(_line)
	_line.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_line.offset_left = -300
	_line.offset_right = 300
	_line.offset_top = -80
	_line.offset_bottom = -30
	_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_first_line = _line.duplicate() as Label
	_first_line.text = FIRST_WORDS
	_overlay.add_child(_first_line)
	_first_line.offset_top -= 36
	_first_line.offset_bottom -= 36

func _material(color: Color) -> StandardMaterial3D:
	if not _material_cache.has(color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		_material_cache[color] = mat
	return _material_cache[color]

func _ball(parent: Node3D, pos: Vector3, size: Vector3, color: Color) -> void:
	var sphere := SphereMesh.new()
	sphere.radius = 0.5
	sphere.height = 1
	sphere.radial_segments = 12
	sphere.rings = 6
	var node := MeshInstance3D.new()
	node.mesh = sphere
	node.material_override = _material(color)
	parent.add_child(node)
	node.position = pos
	node.scale = size

func _rod(parent: Node3D, a: Vector3, b: Vector3, radius: float, color: Color) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius * 0.8
	mesh.bottom_radius = radius
	mesh.height = a.distance_to(b)
	mesh.radial_segments = 8
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _material(color)
	parent.add_child(node)
	node.position = (a + b) * 0.5
	node.quaternion = Quaternion(Vector3.UP, (b - a).normalized())

func _make_cue(kind: String) -> AudioStreamWAV:
	var rate := 22050
	var duration := 0.38 if kind in ["snort", "laugh"] else 0.24
	var data := PackedByteArray()
	data.resize(int(rate * duration) * 2)
	for i in int(rate * duration):
		var t := float(i) / rate
		var env := sin(PI * t / duration) * exp(-t * 4.0)
		var pitch := 550.0
		match kind:
			"drop": pitch = 1050.0 - t * 900.0
			"snort": pitch = 270.0 + sin(t * 65) * 70
			"laugh": pitch = 410.0 + sin(t * 48) * 110
			"finish": pitch = 330.0 if t < 0.12 else 440.0
		var value := sin(TAU * pitch * t) * env * 0.32
		data.encode_s16(i * 2, int(clampf(value, -1, 1) * 32767))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.data = data
	return stream
