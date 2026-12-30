extends Node3D
## The bank owns the scripted fall and recovery. The player owns movement again
## after the first step. Survey metres and miniature centimetres share one frame.

const STUDY := preload("res://levels/act_i/layout/miniature_study.tscn")
const SIT := preload("res://assets/characters/animations/clips/GroundSit_Idle.res")
const LAY := preload("res://assets/characters/animations/clips/IdleToLay.res")
const UNITS_PER_CM := 0.2
const FALL_END := 5.2
const RECOVERY_END := 12.0
const MEETING := Vector3(220, 55, 0)
const MAP_OPEN := 0.5
const ACTING := preload("res://features/character/finishes/chibi_expression.gd")
const BankPagePose := preload("res://features/character/finishes/bank_page_pose.gd")
const BankTumblePose := preload("res://features/character/finishes/bank_tumble_pose.gd")
const FALL_LENS := preload("res://features/hollow/bank/fall_lens.gd")
const CONTACT := preload("res://features/character/finishes/bank_contact.gd")
const EARTH := preload("res://features/hollow/bank/earth_contact.gd")
var _face: Node
var _contact: CONTACT
var _earth: EARTH
var _thought := preload("res://features/hollow/bank/inward.gd").new()

class FreePose extends SkeletonModifier3D:
	var bank: Node

	func _process_modification_with_delta(_delta: float) -> void:
		if is_instance_valid(bank):
			bank.call("apply_free_pose")

var study: Node3D
var is_miniature := false
var control_restored := false
var meeting_ready := false
var phase: StringName = &"waiting"
var elapsed := 0.0
var sigil_light := 0.0
var map_checks := 0
var _opening: Node
var _trail: Node
var _runner: Node3D
var _rig: Skeleton3D
var _bank_ground: Node3D
var _flash: Node3D
var _flash_light: OmniLight3D
const CARVING := preload("res://features/hollow/bank/carving.gd")
var _mark: CARVING
var _wisp := preload("res://features/hollow/bank/wisp.gd").new()
var _paper: Node3D
var _carried_map: Node3D
var _fly: Node3D
const BankWonders := preload("res://features/hollow/solitary/bank_wonders.gd")
var _wonders: BankWonders
var _drop: Node3D
var _drop_scale := Vector3.ONE
var _sound: AudioStreamPlayer3D
var _sounds: Dictionary = {}
var _cue_index := 0
var _free_time := 0.0
var _map_time := -1.0
var _last_pos := Vector3.ZERO
var _last_safe := Vector3.ZERO
var _limits: StaticBody3D
var _still := 0.0
var _leaf_cued := false
var _rustle_cued := false
var _plip_cued := false


func setup(opening: Node, trail: Node) -> void:
	_opening = opening
	_trail = trail
	_runner = opening.get("runner") as Node3D
	_rig = opening.player_skeleton()
	_face = _runner.get_node_or_null("HeroFace")
	_contact = CONTACT.new(_rig)
	_thought.name = "AfterTheSlide"
	add_child(_thought)
	_thought.bind(_runner)
	_wisp.name = "TurningLeaf"
	add_child(_wisp)
	if _rig:
		var pose := FreePose.new()
		pose.name = "BankFreePose"
		pose.bank = self
		_rig.add_child(pose)
	_build_limits()
	_build_flash()
	_build_paper()
	if is_instance_valid(trail.get("butterfly")):
		_fly = (trail.get("butterfly") as Node3D).duplicate() as Node3D
		_fly.name = "ReturningButterfly"
		add_child(_fly)
	_sound = AudioStreamPlayer3D.new()
	_sound.volume_db = -13
	_sound.max_distance = 35
	_sound.unit_size = 2
	add_child(_sound)
	if DisplayServer.get_name() != "headless":
		for cue in ["scrape", "slide", "bark", "shimmer", "leaves", "breath", "drop", "rustle", "plip"]:
			_sounds[cue] = _synth(cue)
	reset()


func reset() -> void:
	if is_miniature and not control_restored:
		ACTING.release(_face)
	if _wonders:
		_wonders.reset()
	if is_instance_valid(_earth):
		_earth.reset()
	_wisp.hide()
	_thought.clear()
	is_miniature = false
	control_restored = false
	meeting_ready = false
	phase = &"waiting"
	elapsed = 0.0
	sigil_light = 0.0
	if _mark: _mark.shine(.0)
	map_checks = 0
	_cue_index = 0
	_free_time = 0.0
	_map_time = -1.0
	_still = 0.0
	_leaf_cued = false
	_rustle_cued = false
	_plip_cued = false
	if is_instance_valid(study):
		study.hide()
		study.process_mode = Node.PROCESS_MODE_DISABLED
		var props := study.get_node_or_null("MeetingProps") as Node3D
		if props:
			props.show()
	if _bank_ground:
		_bank_ground.hide()
		_bank_ground.process_mode = Node.PROCESS_MODE_DISABLED
	if _limits:
		_limits.hide()
		_set_limits_enabled(false)
	if _flash:
		_flash.hide()
	if _paper:
		_paper.hide()
	if is_instance_valid(_carried_map):
		_carried_map.show()
	if _fly:
		_fly.hide()
	if _sound:
		_sound.stop()


func prepare_slope() -> void:
	if is_miniature or is_instance_valid(_bank_ground):
		return
	_build_bank()


## One covered camera pass can submit the study without placing Chibi,
## consuming the map, making the floor live or triggering the meeting.
func draw_covered_study(eye: Camera3D) -> void:
	if is_miniature or not is_instance_valid(study):
		return
	# Look across the full ribbon, including the clover beyond the first
	# angle of the slip. The real fall camera and its timing stay untouched.
	eye.global_position = study.to_global(Vector3(-1.75, 3.2, 7.4))
	eye.look_at(study.to_global(Vector3(-1.75, 1.0, 0.0)))
	eye.near = 0.045
	eye.fov = 58.0
	study.show()
	eye.make_current()


## Call after disabling the normal player at the surveyed slip point.
func begin() -> void:
	if is_miniature:
		return
	# A direct scene start, an interrupted curtain or a restored journey
	# can arrive here without either covered load step having run.
	prepare_study()
	prepare_slope()
	_wonders.setup(_drop)
	is_miniature = true
	phase = &"slip"
	elapsed = 0.0
	_cue_index = 0
	_use_original_map()
	study.process_mode = Node.PROCESS_MODE_INHERIT
	_bank_ground.process_mode = Node.PROCESS_MODE_INHERIT
	study.show()
	_bank_ground.show()
	_limits.show()
	_set_limits_enabled(true)
	_place_fall(0.0, 0.0)
	# The side camera cuts directly to the bank. Start the body's
	# interpolation here too, clear of its final stride in the woods.
	_runner.reset_physics_interpolation()


## The clover is generated by the study's _ready. Its parent and transform
## matter. Keep it here, with the floor and catching root out of physics.
func prepare_study() -> void:
	if is_miniature or is_instance_valid(study):
		return
	study = STUDY.instantiate() as Node3D
	study.name = "MiniatureRoute"
	study.process_mode = Node.PROCESS_MODE_DISABLED
	study.position = _trail.mini_point(0, 0, 0)
	study.scale = Vector3.ONE * 20.0
	study.visible = false
	add_child(study)
	_mark = study.get_node_or_null("LeafPrint")
	for label in ["LandingChibi", "SeatChibi", "SeatPip", "HumanContact"]:
		var proxy := study.get_node_or_null(label) as Node3D
		if proxy:
			proxy.hide()
	_drop = study.get_node_or_null("WalkLeaf/Drop") as Node3D
	if _drop:
		_drop_scale = _drop.scale


func advance(delta: float) -> void:
	if not is_miniature or control_restored or delta <= 0.0:
		return
	var before := elapsed
	elapsed = minf(RECOVERY_END, elapsed + delta)
	if before < .84 and elapsed >= .84:
		_trail.mark_sleeve()
	ACTING.apply(_face, ACTING.bank(elapsed))
	if elapsed < FALL_END:
		phase = &"slip" if elapsed < 1.65 else &"catch" if elapsed < 2.85 \
			else &"step" if elapsed < 3.55 else &"tumble"
		_place_fall(elapsed, delta)
	else:
		phase = &"land" if elapsed < 6.0 else &"sit_up" if elapsed < 7.6 \
			else &"map" if elapsed < 10.1 else &"brave"
		_place_recovery(elapsed, delta)
	if _rig and is_instance_valid(_bank_ground):
		var floor_frame := _bank_ground.global_transform
		var hit := _contact.support(floor_frame, _contact_height) if EARTH.wants_contact(elapsed) else {}
		var amount := _contact.correction(floor_frame, _contact_height, elapsed, hit)
		_runner.global_position.y += amount
		var pivot := smoothstep(1.94, 2.29, elapsed) * (1. - smoothstep(3.19, 3.37, elapsed))
		var sitting := smoothstep(6.32, 6.74, elapsed) * (1. - smoothstep(9.96, 10.68, elapsed))
		var heel := smoothstep(.38, .64, elapsed) * (1. - smoothstep(1.30, 1.63, elapsed))
		# The back of her hood meets the ground first. Let the nearer heel
		# fall after the rebound and the far knee uncurl a beat later. Ease
		# out of the reach as the seated pose takes her weight.
		var landing := Vector2(smoothstep(5.55, 6.14, elapsed), smoothstep(5.28, 5.66, elapsed))
		landing *= 1.0 - smoothstep(6.36, 6.84, elapsed)
		_contact.brace(floor_frame, _contact_height, pivot + sitting, heel, landing)
		if is_instance_valid(_earth):
			# The turn and the seated pose leave no skid. During the two
			# contacts the solver translates this exact support point.
			var point := Vector3.INF
			if not hit.is_empty() and is_finite(float(hit.gap)):
				point = _bank_ground.to_local(hit.point + Vector3.UP * amount)
			_earth.advance(elapsed, point, _runner.scale.x)
	_thought.advance(elapsed)
	for cue in [[0.1, "scrape"], [0.48, "slide"], [1.7, "bark"],
			[3.35, "shimmer"], [3.7, "leaves"], [5.0, "breath"]]:
		if before < float(cue[0]) and elapsed >= float(cue[0]):
			_play(cue[1], _runner.global_position)
	sigil_light = smoothstep(3.28, 3.38, elapsed) * (1.0 - smoothstep(3.48, 3.90, elapsed))
	_flash.visible = sigil_light > 0.001
	if _mark: _mark.shine(sigil_light)
	_flash_light.light_energy = .649 * sigil_light
	_paper.visible = elapsed >= 7.55 and elapsed < 10.45
	_sync_carried_map()
	if _paper.visible:
		_show_paper(smoothstep(7.55, 8.1, elapsed) * (1.0 - smoothstep(9.9, 10.45, elapsed)))
	if elapsed >= RECOVERY_END:
		release_fall()
		_runner.scale = Vector3.ONE
		_runner.rotation = Vector3(0, -PI / 2.0, 0)
		_runner.global_position = _trail.mini_point(3, 0, 0.15)
		_runner.reset_physics_interpolation()
		_last_pos = _runner.global_position
		_last_safe = _last_pos


## Restoring a day also enters the bank and calls update_camera once. That
## first frame owns a screen-wide focus plane. End the shot on both paths,
## before another camera can inherit its focus distance and rim lighting.
func release_fall() -> void:
	ACTING.release(_face)
	_wisp.hide()
	_thought.clear()
	_paper.hide()
	_flash.hide()
	phase = &"free"
	control_restored = true


## Cubic Hermite interpolation with explicit velocities at the beats. The
## skid gathers speed, brakes against the root, then launches into the roll.
static func _motion_curve(t: float, keys: Array) -> float:
	if t <= float(keys[0][0]): return float(keys[0][1])
	for i in range(1, keys.size()):
		var a: Array = keys[i - 1]
		var b: Array = keys[i]
		if t > float(b[0]): continue
		var span := float(b[0]) - float(a[0])
		var u := clampf((t - float(a[0])) / span, 0., 1.)
		var u2 := u * u
		var u3 := u2 * u
		return (2.*u3 - 3.*u2 + 1.) * float(a[1]) + (u3 - 2.*u2 + u) * span * float(a[2]) \
			+ (-2.*u3 + 3.*u2) * float(b[1]) + (u3 - u2) * span * float(b[2])
	return float(keys[-1][1])

## The path is sampled in centimetres. Tilt is a backward rotation in radians.
static func fall_sample(t: float) -> Dictionary:
	var slide := _motion_curve(t, [[.08, 0., .25], [.34, .22, 1.35], \
		[.82, .61, .72], [1.36, .90, .35], [1.8, 1., 0.]])
	var pivot := smoothstep(1.8, 2.85, t)
	var step := smoothstep(2.85, 3.43, t)
	var tumble := _motion_curve(t, [[3.52, 0., .20], [3.94, .28, .97], \
		[4.48, .75, .52], [5.2, 1., 0.]])
	var turn := _motion_curve(t, [[3.52, 0., .10], [3.89, .17, .84], \
		[4.32, .63, 1.05], [4.79, .95, .30], [5.2, 1., 0.]])
	var x := lerpf(-600.0, -136.0, slide)
	x = lerpf(x, -120.0, pivot)
	x = lerpf(x, -60.0, step)
	x = lerpf(x, 3.0, tumble)
	var tilt := 1.17 * smoothstep(0.02, 0.6, t) * (1.0 - pivot)
	tilt += -0.12 * step * (1.0 - turn)
	tilt += (TAU + PI / 2.0) * turn
	var scale_factor := lerpf(20.0, 1.0, smoothstep(3.55, 4.35, t))
	var flight := clampf((t - 3.52) / (5.2 - 3.52), 0., 1.)
	return {"x": x, "height": maxf(0.0, -x / 3.0),
		"tilt": tilt, "scale": scale_factor, "arc": sin(PI * flight)}


func _place_fall(t: float, delta: float) -> void:
	var s := fall_sample(t)
	var x: float = s.x
	var scale_factor: float = s.scale
	var tilt: float = s.tilt
	var at: Vector3 = _trail.mini_point(x, 0, s.height)
	# Lead with the hips. Keep the chin tucked as the back meets the grade,
	# then open the shoulder to catch the ribbon end of the root.
	var back := smoothstep(0.12, 0.65, t) * (1.0 - smoothstep(1.8, 2.85, t))
	var skid := smoothstep(.13, .63, t) * (1. - smoothstep(1.36, 2.01, t))
	var lift := lerpf(.032, .164, skid) * (1. - smoothstep(1.27, 1.83, t))
	tilt -= .185 * skid
	at.y += scale_factor * lift
	# Catching the root turns her back towards it. The free foot slips
	# backwards, leaving her leading foot on the ancient marking.
	var brace := smoothstep(2.36,3.27,t)*(1.-smoothstep(3.749,4.57,t))
	var strain := smoothstep(2.97,3.318,t)*(1.-smoothstep(3.58,3.89,t))
	var bank := sin(PI * smoothstep(3.55, 5.2, t))
	var rotation := Vector3(tilt-.193*strain, -PI / 2.0 - PI*brace + .11*bank, .27*bank)
	var tumble_weight := smoothstep(3.52, 3.72, t)
	at += _body_pivot_offset(rotation, scale_factor) * tumble_weight
	# The top of the hairstyle travels a wider arc than the neck. Give
	# her crown room to roll over the uneven soil before the soft landing.
	var roll := smoothstep(3.97,4.225,t)*(1.-smoothstep(4.288,4.626,t))
	# A small ballistic rise carries the hips over the lip. The extra crown
	# clearance peaks only while she is upside down.
	at.y += scale_factor * (.15 * float(s.arc) + .10 * roll)
	_place(at, rotation, scale_factor, delta)
	if not _rig:
		return
	_blend_clip(LAY, 0.30 * back, LAY.length * 0.7, false)
	var grip := smoothstep(1.25, 1.8, t) * (1.0 - smoothstep(2.6, 2.95, t))
	_turn_bone("spine_01", Vector3.RIGHT, -.25 * back + .21 * skid)
	_turn_bone("spine_02", Vector3.RIGHT, .055 * skid)
	_turn_bone("head", Vector3.RIGHT, .16 * skid)
	_turn_bone("upperarm_l", Vector3.RIGHT, -0.55 * back)
	_turn_bone("thigh_l", Vector3.RIGHT, -.311*strain)
	_turn_bone("calf_l", Vector3.RIGHT, .136*strain)
	_turn_bone("spine_02",Vector3.RIGHT,.279*strain)
	_turn_bone("head",Vector3.RIGHT,.232*strain)
	BankTumblePose.apply(_rig, t, scale_factor)
	if grip > 0.0:
		var anchor: Vector3 = _trail.mini_point(-120, 0, 58)
		_place_catch_hand(anchor, grip, smoothstep(1.97, 2.61, t))
	# The free foot reaches the carved leaves before the scale change.
	var step_contact := smoothstep(3.03, 3.38, t) * (1.0 - smoothstep(3.49, 3.62, t))
	if step_contact > 0.0:
		var foot := _rig.find_bone("foot_l")
		if foot >= 0:
			var sole := ChibiPosePreset._sole_offset_for_bone(_rig, &"foot_l")
			var actual: Vector3 = _rig.global_transform * _rig.get_bone_global_pose(foot) * sole.origin
			var mark: Vector3 = _trail.mini_point(-60, 0, 20.6)
			_runner.global_position += (mark - actual) * step_contact
	# Unweight the planted toe as her hips turn. The release and the
	# beginning of the roll overlap, so the ankle has to clear the slope.
	var push := smoothstep(3.49, 3.59, t) * (1.0 - smoothstep(3.59, 3.75, t))
	_runner.global_position.y += .056 * scale_factor * push


## Place the palm on the top of the root while the shoulder remains on
## the downhill side. The wrist is offset from the palm contact frame.
func _place_catch_hand(anchor: Vector3, weight: float, pivot: float) -> void:
	var shoulder := _rig.find_bone("upperarm_r")
	var elbow := _rig.find_bone("lowerarm_r")
	var hand := _rig.find_bone("hand_r")
	if shoulder < 0 or elbow < 0 or hand < 0:
		return
	var palm_offset := ChibiPosePreset.station_palm_offset(_rig, &"hand_r")
	var forward := Vector3(-1.0, -0.35, 0.0).normalized()
	var right := forward.cross(Vector3.UP).normalized()
	var palm_basis := Basis(right, right.cross(forward), -forward)
	var hand_basis := (palm_basis * palm_offset.basis.inverse()).orthonormalized()
	var scale_factor := _rig.global_basis.get_scale().x
	var wrist := anchor - hand_basis * (palm_offset.origin * scale_factor)
	var to_world := _rig.global_transform
	var shoulder_pos: Vector3 = to_world * _rig.get_bone_global_pose(shoulder).origin
	var elbow_pos: Vector3 = to_world * _rig.get_bone_global_pose(elbow).origin
	var wrist_pos: Vector3 = to_world * _rig.get_bone_global_pose(hand).origin
	var reach := shoulder_pos.distance_to(elbow_pos) + elbow_pos.distance_to(wrist_pos)
	# Swing the shoulder over the wrist as the feet find the ground. Solve
	# the *held* pose first, and ease into it once. A second translation
	# based on a partly bent elbow used to jerk the whole body at contact.
	var shoulder_dir := Vector3(.45, .85, -1.25).normalized().slerp(
		Vector3(.48, 1.2, -.37).normalized(), pivot)
	var desired_shoulder := wrist + shoulder_dir * reach * lerpf(.88, .946, pivot)
	_runner.global_position += (desired_shoulder - shoulder_pos) * weight
	var inverse := to_world.basis.inverse()
	var aim := _rig.get_bone_global_pose(shoulder).origin + inverse * (wrist - desired_shoulder)
	var pole := (inverse * Vector3(0., 1., .65)).normalized()
	var pose := (inverse * hand_basis).orthonormalized()
	BankTumblePose.solve_limb(_rig, shoulder, elbow, hand, aim, pole, weight, pose, true)
	for digit in ["index", "middle", "ring", "pinky"]:
		for joint in 3:
			var bone := _rig.find_bone("hand_r_%s_%02d" % [digit, joint + 1])
			if bone >= 0:
				var bend := Quaternion(Vector3.RIGHT, deg_to_rad([18.0, 26.0, 18.0][joint]) * weight)
				_rig.set_bone_pose_rotation(bone, _rig.get_bone_pose_rotation(bone) * bend)


func _place_recovery(t: float, delta: float) -> void:
	var sit := smoothstep(5.8, 7.5, t)
	var rise := smoothstep(9.9, 11.0, t)
	var turn := smoothstep(6.9, 8.0, t)
	var tilt := lerpf(PI / 2.0, 0.0, sit)
	var impact_u := clampf((t - 5.2) / .16, 0., 1.)
	var compression := (1. - pow(1. - impact_u, 3.)) * (1. - smoothstep(5.36, 5.83, t))
	tilt += .115 * compression
	tilt -= 0.32 * sin(PI * rise)
	var at: Vector3 = _trail.mini_point(3, 0, 0.1)
	var rotation := Vector3(tilt, -PI / 2.0 + PI * turn, 0)
	# Keep the torso above the ground as the body rotates about its centre.
	at += _body_pivot_offset(rotation, 1.0)
	_place(at, rotation, 1.0, delta)
	var seated := sit * (1.0 - rise)
	_blend_clip(SIT, seated, 0.0, true)
	if _rig:
		BankTumblePose.apply(_rig, t, 1.)
	var shake := smoothstep(6.25, 6.45, t) * (1.0 - smoothstep(6.95, 7.15, t))
	_turn_bone("head", Vector3.UP, sin((t - 6.25) * 27.0) * 0.65 * shake)
	var look := smoothstep(7.0, 7.7, t) * (1.0 - smoothstep(7.8, 8.2, t))
	_turn_bone("head", Vector3.RIGHT, -0.6 * look)
	var brave := smoothstep(10.5, 11.1, t) * (1.0 - smoothstep(11.65, 12.0, t))
	_turn_bone("spine_01", Vector3.RIGHT, -0.14 * brave)
	_turn_bone("head", Vector3.RIGHT, -.128 * brave)
	# Keep one hand against her scarf as the paper goes away. The other
	# drops at her side, clear of the bulky cuff and shorts.
	if t > 9.97:
		BankPagePose.gather(_rig, t)
	if t >= 7.55 and t < 10.45:
		var hold := smoothstep(7.55, 8.1, t) * (1.0 - smoothstep(9.9, 10.45, t))
		var search := smoothstep(8.27,8.94,t)*(1.0-smoothstep(9.5,9.88,t))
		_turn_bone("head",Vector3.RIGHT, (.345+.07*search)*hold)
		_turn_bone("spine_02",Vector3.RIGHT,.089*hold-.062*sin(PI*smoothstep(9.4,10.53,t)))
		BankPagePose.apply(_rig, _page(), hold, search, _house())


func _place(pos: Vector3, rot: Vector3, size_factor: float, delta: float) -> void:
	_runner.scale = Vector3.ONE * size_factor
	_runner.rotation = rot
	_runner.global_position = pos
	var actor: Node = _opening.get("adaptive_actor")
	actor.stage_walk(0.0, delta)


func _body_pivot_offset(rotation: Vector3, size_factor: float) -> Vector3:
	var basis := Basis.from_euler(rotation)
	var horizontal := absf(sin(rotation.x))
	var centre_height := 0.5 - 0.14 * horizontal
	return (Vector3.UP * centre_height - basis * Vector3.UP * 0.5) * size_factor


func _blend_clip(clip: Animation, weight: float, time: float, pelvis: bool) -> void:
	if not _rig or weight <= 0.0:
		return
	for track in clip.get_track_count():
		var path := clip.track_get_path(track)
		if path.get_subname_count() == 0:
			continue
		var name := String(path.get_subname(0))
		if name == "root":
			continue
		var bone := _rig.find_bone(name)
		if bone < 0:
			continue
		var sample := clampf(time, 0.0, maxf(0.0, clip.length - 0.001))
		if clip.track_get_type(track) == Animation.TYPE_ROTATION_3D:
			var old := _rig.get_bone_pose_rotation(bone)
			_rig.set_bone_pose_rotation(bone, old.slerp(clip.rotation_track_interpolate(track, sample), weight))
		elif pelvis and name == "pelvis" and clip.track_get_type(track) == Animation.TYPE_POSITION_3D:
			var old := _rig.get_bone_pose_position(bone)
			var next := clip.position_track_interpolate(track, sample) + Vector3.UP * 0.064
			_rig.set_bone_pose_position(bone, old.lerp(next, weight))


func _turn_bone(name: String, axis: Vector3, angle: float) -> void:
	if not _rig or is_zero_approx(angle):
		return
	var bone := _rig.find_bone(name)
	if bone < 0:
		return
	var rest := _rig.get_bone_global_rest(bone).basis.orthonormalized().get_rotation_quaternion()
	_rig.set_bone_pose_rotation(bone, _rig.get_bone_pose_rotation(bone) \
		* Quaternion((rest.inverse() * axis).normalized(), angle))


func _aim(hand_name: String, target: Vector3, weight: float) -> void:
	if not _rig or weight <= 0.0:
		return
	var hand := _rig.find_bone(hand_name)
	if hand < 0:
		return
	var side := "_r" if hand_name.ends_with("_r") else "_l"
	var local_target := _rig.global_transform.affine_inverse() * target
	for name in ["upperarm" + side, "lowerarm" + side, "upperarm" + side, "lowerarm" + side]:
		var bone := _rig.find_bone(name)
		if bone < 0:
			continue
		var pose := _rig.get_bone_global_pose(bone)
		var from := (_rig.get_bone_global_pose(hand).origin - pose.origin).normalized()
		var to := (local_target - pose.origin).normalized()
		if from.length_squared() < 0.5 or to.length_squared() < 0.5:
			continue
		var basis := pose.basis.orthonormalized().get_rotation_quaternion()
		var correction := basis.inverse() * Quaternion(from, to) * basis
		_rig.set_bone_pose_rotation(bone, _rig.get_bone_pose_rotation(bone) \
			* Quaternion.IDENTITY.slerp(correction, weight))


func _build_bank() -> void:
	_bank_ground = Node3D.new()
	_bank_ground.name = "BankSlope"
	_bank_ground.hide()
	_bank_ground.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(_bank_ground)
	_bank_ground.position = _trail.mini_point(0, 0, 0)
	_bank_ground.scale = Vector3.ONE * 20.0
	_earth = EARTH.new()
	_bank_ground.add_child(_earth)
	_earth.mount(_contact_height)
	# A continuous earth surface surrounds the playable study. Keep the
	# measured centreline unchanged and roll the ground out into the wood.
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_smooth_group(0)
	var count := 100
	var spacing := 0.7
	for ix in count:
		for iz in count:
			var x := -35.0 + ix * spacing
			var z := -35.0 + iz * spacing
			var a := Vector3(x, _ground_height(x, z), z)
			var b := Vector3(x + spacing, _ground_height(x + spacing, z), z)
			var c := Vector3(x, _ground_height(x, z + spacing), z + spacing)
			var d := Vector3(x + spacing, _ground_height(x + spacing, z + spacing), z + spacing)
			for vertex in [a, c, b, b, c, d]:
				surface.add_vertex(vertex)
	surface.generate_normals()
	var mesh := MeshInstance3D.new()
	mesh.mesh = surface.commit()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://features/act_opening/bank_ground.gdshader")
	mesh.material_override = mat
	_bank_ground.add_child(mesh)
	var body := StaticBody3D.new()
	_bank_ground.add_child(body)
	var shape := CollisionShape3D.new()
	var concave := ConcavePolygonShape3D.new()
	concave.set_faces((mesh.mesh as ArrayMesh).get_faces())
	shape.shape = concave
	body.add_child(shape)
	_build_bank_plants()
	# A small baked stand belongs to the slope. It remains in place
	# when Chibi turns and the ribbon is suddenly high above her.
	_bank_ground.add_child(preload("res://features/hollow/bank/sorrel.scn").instantiate())
	_wonders = BankWonders.new()
	_bank_ground.add_child(_wonders)
	_wonders.drop_fell.connect(_play_bank_drop)


func _play_bank_drop(point: Vector3) -> void:
	_play("plip", point)


func _ground_height(x: float, z: float) -> float:
	var grade := clampf(-x / 3.0, 0.0, 2.067)
	var outer := smoothstep(1.7, 5.5, absf(z))
	outer = maxf(outer, smoothstep(7.0, 14.0, -x))
	outer = maxf(outer, smoothstep(3.5, 9.0, x))
	var rolling := 0.34 * sin(x * 0.7 + z * 0.2) + 0.24 * cos(z * 0.8 - x * 0.3)
	return grade - 0.012 + outer * rolling


# The feet cross from the bank's underlay onto the miniature floor.
# Both the shadow and support solver use the surface that is on top.
func _contact_height(x: float,z: float) -> float:
	return maxf(EARTH.FLOOR_Y, _ground_height(x,z))


func _build_bank_plants() -> void:
	# At Chibi's second scale the tops of these distant trees are almost
	# 100 m wide. Once the path has its own woodland it takes their place.
	var grove := Node3D.new()
	grove.name = "HighBranches"
	_bank_ground.add_child(grove)
	var rng := RandomNumberGenerator.new()
	rng.seed = 333
	var bark := StandardMaterial3D.new()
	bark.albedo_color = Color("67503a")
	bark.roughness = 0.96
	var leaf_mats: Array[StandardMaterial3D] = []
	for color in ["446b48", "567a4c", "718c53", "81955d"]:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(color)
		mat.roughness = 0.95
		leaf_mats.append(mat)
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.30
	trunk.bottom_radius = 0.50
	trunk.height = 1.0
	trunk.radial_segments = 9
	var crown := SphereMesh.new()
	crown.radius = 0.5
	crown.height = 1.0
	crown.radial_segments = 9
	crown.rings = 5
	for row in 3:
		for i in 14:
			var x := -25.0 + i * 3.2 + rng.randf_range(-0.8, 0.8)
			var z := -5.0 - row * 5.0 + rng.randf_range(-1.2, 1.2)
			var base := Vector3(x, _ground_height(x, z), z)
			var height := rng.randf_range(7.0, 13.0)
			var width := rng.randf_range(0.65, 1.35)
			var stem := MeshInstance3D.new()
			stem.mesh = trunk
			stem.material_override = bark
			stem.position = base + Vector3.UP * height * 0.5
			stem.scale = Vector3(width, height, width)
			grove.add_child(stem)
			for k in 3:
				var angle := TAU * k / 3.0 + rng.randf_range(-0.3, 0.3)
				var canopy := MeshInstance3D.new()
				canopy.mesh = crown
				canopy.material_override = leaf_mats[rng.randi_range(0, 3)]
				canopy.position = base + Vector3(cos(angle) * 1.3, height - k * 0.75, sin(angle) * 1.3)
				canopy.scale = Vector3(5.0, 3.7, 5.0) * rng.randf_range(0.85, 1.2)
				grove.add_child(canopy)
	# Batches of bent blades make the bank edge and the low woodland floor
	# read at both the large and the miniature camera heights.
	var blades := SurfaceTool.new()
	blades.begin(Mesh.PRIMITIVE_TRIANGLES)
	var colors := [Color("526e36"), Color("6b873d"), Color("8b9f54"), Color("416537")]
	for i in 2200:
		var x := rng.randf_range(-9.0, 7.0)
		var z := rng.randf_range(-6.0, 4.0)
		var corridor := x > -6.2 and x < 2.6 and z > -0.85 and z < 0.8
		if corridor:
			continue
		var base := Vector3(x, _ground_height(x, z) + 0.006, z)
		for k in 4:
			var angle := rng.randf_range(0, TAU)
			var side := Vector3(cos(angle), 0, sin(angle)) * rng.randf_range(0.008, 0.019)
			var height := rng.randf_range(0.045, 0.19)
			var tip := base + Vector3(sin(angle) * height * 0.46, height, cos(angle) * height * 0.46)
			var col: Color = colors[rng.randi_range(0, colors.size() - 1)]
			blades.set_color(col)
			for point in [base - side, base + side, tip]:
				blades.add_vertex(point)
	blades.generate_normals()
	var grass := MeshInstance3D.new()
	grass.mesh = blades.commit()
	var grass_mat := StandardMaterial3D.new()
	grass_mat.vertex_color_use_as_albedo = true
	grass_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	grass_mat.roughness = 0.95
	grass.material_override = grass_mat
	_bank_ground.add_child(grass)


## Invisible limits follow the study's planted edges. The opening to the
## clearing spans the full passage between the two planted shoulders.
func _build_limits() -> void:
	_limits = StaticBody3D.new()
	_limits.name = "WoodlandEdges"
	add_child(_limits)
	_wall(-36, -65, -36, 125)
	_wall(-36, -65, 250, -65)
	_wall(-36, 125, 250, 125)
	_wall(250, -65, 250, 125)
	_wall(185, -65, 185, 25)
	_wall(185, 78, 185, 125)
	_limits.hide()
	_set_limits_enabled(false)


func _wall(x1: float, n1: float, x2: float, n2: float) -> void:
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(maxf(absf(x2 - x1) * UNITS_PER_CM, 0.6), 45.0,
		maxf(absf(n2 - n1) * UNITS_PER_CM, 0.6))
	collider.shape = shape
	collider.position = _trail.mini_point((x1 + x2) * 0.5, (n1 + n2) * 0.5, 100.0)
	_limits.add_child(collider)


func _set_limits_enabled(enabled: bool) -> void:
	for child in _limits.get_children():
		if child is CollisionShape3D:
			(child as CollisionShape3D).disabled = not enabled


func _build_flash() -> void:
	_flash = Node3D.new()
	_flash.name = "SigilFlash"
	add_child(_flash)
	var seed := CARVING.MARK * 100.
	_flash.global_position = _trail.mini_point(seed.x,-seed.z,seed.y+5.71)
	_flash_light = OmniLight3D.new()
	_flash_light.omni_range = 6.14
	_flash_light.omni_attenuation = 1.65
	_flash_light.light_color = Color("ffbf5a")
	_flash_light.light_energy = 0.
	_flash_light.light_specular = .37
	_flash.add_child(_flash_light)
	_flash.hide()


func _build_paper() -> void:
	# A journey resumed beyond the cottage still has the same artwork,
	# creases and drawing that Mum made at lunch.
	_paper = preload("res://features/act_opening/lunch.gd").printed_map()
	_paper.name = "RecoveryMap"
	add_child(_paper)
	_paper.hide()


func _use_original_map() -> void:
	var original := _opening.get("_brochure") as Node3D
	if not is_instance_valid(original) or original.get_child_count() != 3:
		return
	var copy := original.duplicate() as Node3D
	if not copy:
		return
	_paper.hide()
	_paper.queue_free()
	_paper = copy
	_paper.name = "RecoveryMap"
	add_child(_paper)
	_paper.top_level = false
	_paper.transform = Transform3D.IDENTITY
	_paper.hide()


func _sync_carried_map() -> void:
	if not is_instance_valid(_carried_map) and _rig:
		_carried_map = _rig.find_child("FoldedMap", true, false) as Node3D
	if is_instance_valid(_carried_map):
		_carried_map.visible = not _paper.visible


func _box(parent: Node3D, pos: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	var item := MeshInstance3D.new()
	item.mesh = mesh
	item.material_override = mat
	parent.add_child(item)
	item.position = pos
	return item


func _paper_target() -> Vector3:
	var forward := -_runner.global_basis.z.normalized()
	if control_restored:
		return _runner.global_position + forward * .272 + Vector3.UP * .428
	return _runner.global_position + forward * .24 + Vector3.UP * .48


# At first she finds the time. The paper slips across her hands and her
# fingertip comes to rest on the house. Keep the same reach as the sheet moves.
func _house() -> float:
	return smoothstep(8.90, 9.234, elapsed) * (1.0 - smoothstep(9.50, 9.88, elapsed))


func _page() -> Transform3D:
	var forward := -_runner.global_basis.z.normalized()
	var target := _paper_target()
	var page_axis := _runner.global_basis.x.normalized()
	var normal := Vector3.UP.lerp(-forward, .56).normalized()
	if not control_restored:
		var pull := smoothstep(9.08,9.83,elapsed)*(1.-smoothstep(9.98,10.41,elapsed))
		var turn := sin(TAU*smoothstep(7.63,8.83,elapsed))
		var breath := sin(PI*smoothstep(9.36,10.31,elapsed))
		normal = Vector3.UP.lerp(-forward,.408+.019*pull).normalized()
		target += forward*(-.030-.002*pull)+Vector3.UP*(-.147+.023*pull+.011*breath)
		page_axis = page_axis.rotated(normal,.092*turn-.055*pull)
		target += page_axis * .046 * _house()
	normal = normal.slide(page_axis).normalized()
	return Transform3D(Basis(page_axis,normal,page_axis.cross(normal)),target)


func _show_paper(open: float) -> void:
	_paper.global_transform = _page().translated_local(Vector3(-.1485,0,0))
	var left := _paper.get_child(0) as Node3D
	var center := _paper.get_child(1) as Node3D
	var right := _paper.get_child(2) as Node3D
	left.position = Vector3(0.099, -0.002 * (1.0 - open), 0)
	center.position = Vector3(0.099, 0, 0)
	right.position = Vector3(0.198, -0.004 * (1.0 - open), 0)
	left.rotation.z = PI * (1.0 - open)
	right.rotation.z = -PI * (1.0 - open)


## Free exploration keeps movement and view under player control.
func advance_free(delta: float, pos: Vector3) -> void:
	if not control_restored or delta <= 0.0:
		return
	if not inside_walk_area(pos):
		# Recover from a fall or a teleport outside the study without replaying
		# the fall. The last safe point is always on the walkable side.
		fold_map()
		_opening.call("set_player_position", _last_safe)
		_last_pos = _last_safe
		return
	_last_safe = pos
	_free_time += delta
	var p: Vector3 = _trail.mini_to_cm(pos)
	_wonders.advance(delta, p)
	meeting_ready = at_meeting(pos)
	_still = _still + delta if pos.distance_to(_last_pos) < delta * 0.12 else 0.0
	if _map_time >= 0.0:
		_map_time = minf(_map_time + delta, MAP_OPEN)
		if meeting_ready or pos.distance_to(_last_pos) > delta * 0.3:
			fold_map()
	if _paper:
		_paper.visible = _map_time >= 0.0
		_sync_carried_map()
		if _paper.visible:
			_show_paper(smoothstep(0., MAP_OPEN, _map_time))
	var near_leaf := Vector2(p.x - 55.0, p.y - 20.0).length() < 13.0
	if near_leaf and not _leaf_cued:
		_leaf_cued = true
		_play("drop", _trail.mini_point(48, 20, 8.8))
	if not near_leaf:
		_leaf_cued = false
	var near_rustle := Vector2(p.x - 115.0, p.y - 45.0).length() < 20.0
	if near_rustle and not _rustle_cued:
		_rustle_cued = true
		_play("rustle", _trail.mini_point(115, 45, 6))
	if not near_rustle:
		_rustle_cued = false
	if p.x >= 165.0 and not _plip_cued:
		_plip_cued = true
		_play("plip", _trail.mini_point(237, 66, 5))
	if _drop:
		_drop.scale = _drop_scale * (1.0 + sin(_free_time * 4.0) * 0.035)
	if _fly:
		_fly.visible = p.x >= 155.0
		if _fly.visible:
			var fly_x := 172.0 + sin(_free_time * 1.8) * 7.0
			_fly.global_position = _trail.mini_point(fly_x, 42.0 + sin(_free_time * 2.0) * 3.0,
				5.0 + sin(_free_time * 3.0) * 0.7)
			for wing in _fly.get_children():
				if wing is Node3D and str(wing.name) != "Part001":
					var side := -1.0 if (wing as Node3D).position.x < 0 else 1.0
					(wing as Node3D).rotation.z = side * (0.36 + 0.22 * sin(_free_time * 13.0))
	_last_pos = pos


## This modifier runs after normal locomotion and is silent during the meeting.
func apply_free_pose() -> void:
	if not control_restored or meeting_ready or not _rig:
		return
	if _map_time >= 0.0:
		var hold := smoothstep(0., MAP_OPEN, _map_time)
		# Blend out the large idle arm circle while the sheet is in view.
		# SkeletonModifier3D automatically restores the pose on its next pass.
		for key in ["pelvis", "spine_01", "spine_02", "spine_03", "clavicle_l", "clavicle_r", "neck", "head"]:
			var i := _rig.find_bone(key)
			if i < 0:
				continue
			var rest := _rig.get_bone_rest(i)
			_rig.set_bone_pose_rotation(i, _rig.get_bone_pose_rotation(i).slerp(rest.basis.get_rotation_quaternion(), hold))
			_rig.set_bone_pose_position(i, _rig.get_bone_pose_position(i).lerp(rest.origin, hold))
		_turn_bone("head", Vector3.RIGHT, .26 * hold)
		BankPagePose.apply(_rig,_page(),hold)
		return
	var p: Vector3 = _trail.mini_to_cm(_last_pos)
	var wonder := smoothstep(0.2, 0.8, _still) * (1.0 - smoothstep(8.0, 14.0, _still))
	if Vector2(p.x - 55.0, p.y - 20.0).length() < 18.0:
		_turn_bone("head", Vector3.RIGHT, -0.35 * wonder)
		_turn_bone("spine_01", Vector3.RIGHT, -0.16 * wonder)
	if Vector2(p.x - 115.0, p.y - 45.0).length() < 20.0:
		_aim("hand_l", _runner.global_position + Vector3.UP * 0.85, wonder * 0.65)
	if p.x < 45.0:
		var back := smoothstep(0.5, 1.5, _still)
		_turn_bone("head", Vector3.UP, 0.4 * back)


func at_meeting(pos: Vector3) -> bool:
	if not control_restored:
		return false
	var p: Vector3 = _trail.mini_to_cm(pos)
	return p.x >= 185.0 and p.x <= 250.0 and p.y >= 25.0 and p.y <= 78.0 and absf(p.z) < 3.0


func inside_walk_area(pos: Vector3) -> bool:
	var p: Vector3 = _trail.mini_to_cm(pos)
	return p.x >= -38.0 and p.x <= 252.0 and p.y >= -67.0 and p.y <= 127.0 \
		and p.z >= -3.0 and p.z <= maxf(20.0, -p.x / 3.0 + 12.0) \
		and (p.x < 183.0 or (p.y >= 23.0 and p.y <= 80.0))


func holding_map() -> bool:
	return control_restored and _map_time >= 0.


func reading_map() -> bool:
	return holding_map() and _map_time >= MAP_OPEN - .081 and not meeting_ready


func fold_map() -> bool:
	if not holding_map():
		return false
	_map_time = -1.
	if _paper:
		_paper.hide()
		_sync_carried_map()
	return true


func read_map(camera: Camera3D) -> void:
	if reading_map():
		FALL_LENS.paper_view(_page(), camera)


func can_check_map(_pos: Vector3) -> bool:
	return control_restored and _map_time < 0.0 and not meeting_ready


func check_map() -> bool:
	if not can_check_map(_last_pos):
		return false
	_map_time = 0.0
	map_checks += 1
	return true


## Frame the physical contact, then discovery at the new scale.
func update_camera(camera: Camera3D) -> void:
	if not is_miniature or not _runner:
		return
	var focus := FALL_LENS.view(self,camera)
	_wisp.frame(self,camera,focus)


func _play(cue: String, pos: Vector3) -> void:
	if _sound and _sounds.has(cue):
		_sound.global_position = pos
		_sound.stream = _sounds[cue]
		_sound.play()


func _synth(cue: String) -> AudioStreamWAV:
	var seconds := {"scrape": 0.22, "slide": 0.8, "bark": 0.26, "shimmer": 0.27,
		"leaves": 0.55, "breath": 0.40, "drop": 0.12, "rustle": 0.55, "plip": 0.12}
	var duration: float = seconds[cue]
	var rate := 22050
	var count := int(duration * rate)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 333
	var noise := 0.0
	for i in count:
		var t := float(i) / rate
		var u := float(i) / count
		noise = lerpf(noise, rng.randf_range(-1, 1), 0.35)
		var value := noise * sin(PI * u) * 0.55
		if cue == "shimmer" or cue == "drop" or cue == "plip":
			var hz := 1100.0 if cue == "shimmer" else 740.0
			value = (sin(TAU * (hz * t + 100.0 * t * t)) * 0.25 + noise * 0.07) * sin(PI * u)
		data.encode_s16(i * 2, int(clampf(value, -1, 1) * 28000))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.data = data
	return stream
