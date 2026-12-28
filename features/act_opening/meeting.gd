extends Node3D
## The clearing performance runs without player input. Coordinates are metres
## in the miniature study's enlarged frame, with one Chibi height per unit.

const PipRig := preload("res://features/fairies/pip_rig.gd")
# The playable model's neutral soles to chestnut crown, excluding the sprout.
# FairyVisual converts Pip's 60 cm master into metres before this stage fit.
const CHIBI_CROWN := 1.230315
const PIP_SCALE := CHIBI_CROWN * (4.0 / 5.0) / 0.60
const PIP_SEAT := Vector3(2.4, -0.12 * CHIBI_CROWN, 0.0)
const DIPPER_HOLD := Vector3(0.15, 0.014, 0.0)
const SEATED_ARM := Vector3(0.045, -0.12, -0.13)
const PIP := preload("res://features/fairies/fairy_visual.tscn")
const SPIDER := preload("res://features/fairies/grove/dew_spider.glb")
const WEB := preload("res://assets/environment/grove_props/dew_web.glb")
const LEAF := preload("res://assets/environment/woodland/grove_flora/leaf_shelter.glb")
const SIT := preload("res://assets/characters/animations/clips/GroundSit_Idle.res")
const CARD := preload("res://features/act_opening/end_card.gd")
const LINE := "...but we don't have to face it alone."
const FADE_START := 17.5
const BLACK := 19.0
const END := 19.5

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
	_overlay.visible = true
	_update_scene()

func reset() -> void:
	phase = &"idle"
	time = 0.0
	finished = false
	_played.clear()
	_expression = ""
	_pip_controls.face({})
	_pip_rig.reset_bone_poses()
	if is_instance_valid(_face):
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
	time = minf(time + delta, END)
	if time >= FADE_START:
		phase = &"fade"
	_update_scene()
	if time >= END:
		finished = true
		if continuation:
			phase = &"clearing"
			_line.hide()
		else:
			show_card()

func show_card() -> void:
	phase = &"card"
	_overlay.visible = false
	_card.show_card()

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
	opening.adaptive_actor.stage_walk(3.0 * (1.0 - walk) if time < 2.2 else 0.0, 0.05)
	var seated := smoothstep(2.1, 3.6, time)
	var peek := smoothstep(3.5, 4.8, time) * (1.0 - smoothstep(5.0, 6.0, time))
	var sit_pip := smoothstep(6.0, 7.3, time)
	var pip_pos := PIP_SEAT
	pip_pos.x += (1.0 - sit_pip) * (0.20 - 0.40 * peek)
	pip_pos.y *= sit_pip
	_pip.position = pip_pos
	_pip.rotation.y = lerp(2.55, 2.05, sit_pip)
	_pose_pip(peek, sit_pip)
	# The spider's single correction moves with the bead along the strand.
	var nudge := smoothstep(0.6, 1.8, time)
	_spider.position = Vector3(1.90 - 0.14 * nudge + 0.10 * smoothstep(3.0, 4.0, time), 0.53, -0.49)
	_drop.position = Vector3(1.90 - 0.14 * nudge, 0.63, -0.48)
	# Follow the posed palm, keeping the bowl level as Pip sits.
	_dipper.position = _props.to_local(_pip_controls.palm_world("_l")) - _dipper.basis * DIPPER_HOLD
	var crawl := smoothstep(6.0, 9.1, time)
	var tip := smoothstep(8.8, 9.35, time) * (1.0 - smoothstep(10.3, 11.3, time))
	_beetle.position = Vector3(1.22, 0.11 + sin(crawl * PI) * 0.10,
		lerpf(0.95, -0.40, crawl) - smoothstep(11.3, 13.0, time) * 0.6)
	_beetle.rotation.x = PI * tip
	for i in _legs.size():
		_legs[i].rotation.z = sin(time * (16 if tip > 0.8 else 8) + i * 2.1) * (0.38 if tip > 0.8 else 0.13)
	var cam: Camera3D = opening.sequence_camera
	# Keep both faces in a close, low view. The web sits just behind Pip's
	# working hand, between the seats, and the upright leaf stays in front.
	var reveal := 1.0 - smoothstep(4.5, 7.0, time)
	var viewport := cam.get_viewport().get_visible_rect().size
	var distance := 3.0 * maxf(1.0, (16.0 / 9.0) / viewport.aspect())
	var cam_pos := _seat + Vector3(1.20, 0.70, distance + 0.10 * reveal)
	var aim := _seat + Vector3(1.16 + 0.03 * reveal, 0.46, -0.05 - 0.16 * reveal)
	var target_cam := Transform3D(Basis.IDENTITY.looking_at(aim - cam_pos, Vector3.UP), cam_pos)
	cam.global_transform = _start_camera.interpolate_with(target_cam, smoothstep(0.0, 3.0, time))
	cam.fov = lerpf(59.0, 38.0, smoothstep(0.0, 3.0, time))
	cam.make_current()
	_line.visible = time >= 13.5
	_line.modulate.a = smoothstep(13.5, 14.1, time) * (1.0 - smoothstep(FADE_START, BLACK, time))
	_fade.color = Color(0, 0, 0, smoothstep(FADE_START, BLACK, time))
	var expression := "sad" if time >= 2.5 and time < 9.8 else "neutral"
	if time >= 9.8:
		expression = "happy" if time < 11.5 else "affectionate"
	if is_instance_valid(_face) and expression != _expression:
		_expression = expression
		_face.set_expression(expression)
	for cue in [["drop", 1.6], ["snort", 9.7], ["laugh", 10.4], ["finish", 12.5]]:
		if time >= float(cue[1]) and not _played.has(cue[0]):
			_played[cue[0]] = true
			if _cues.has(cue[0]):
				_audio.stream = _cues[cue[0]]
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
	if head >= 0:
		var look := smoothstep(6.5, 8.0, time) * (1.0 - smoothstep(11.5, 13.0, time))
		_turn(rig, "head", Vector3.RIGHT, 0.25 * look)
		_turn(rig, "head", Vector3.UP, 0.30 * smoothstep(11.5, 13.5, time))
		var laugh := smoothstep(9.8, 10.1, time) * (1.0 - smoothstep(11.1, 11.8, time))
		_turn(rig, "spine_01", Vector3.RIGHT, 0.09 * sin(time * 19.0) * laugh)
		var cheek := smoothstep(2.8, 3.7, time) * (1.0 - smoothstep(11.0, 12.6, time))
		var target: Vector3 = rig.global_transform * (rig.get_bone_global_pose(head).origin + Vector3(0.07, -0.03, 0.11))
		_aim(rig, "hand_r", target, cheek)
	if is_instance_valid(_tear):
		_tear.visible = time >= 3.6 and time < 9.8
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
	visual.scale = Vector3.ONE * PIP_SCALE
	# The meeting owns the pose until the handoff to the next scene.
	for player in visual.find_children("*", "AnimationPlayer", true, false):
		(player as AnimationPlayer).stop()
	_pip_controls = PipRig.new(visual)
	_pip_rig = _pip_controls.skeleton
	_pip_rig.reset_bone_poses()
	var web := WEB.instantiate() as Node3D
	_props.add_child(web)
	web.name = "DewWeb"
	web.position = Vector3(2.0, 0.32, -0.53)
	web.scale = Vector3.ONE * 0.77
	_spider = Node3D.new()
	_spider.name = "Spider"
	_props.add_child(_spider)
	var spider_model := SPIDER.instantiate() as Node3D
	_spider.add_child(spider_model)
	spider_model.scale = Vector3.ONE * 0.75
	for player in spider_model.find_children("*", "AnimationPlayer", true, false):
		var anim := player as AnimationPlayer
		for clip in anim.get_animation_list():
			if String(clip).ends_with("DrawThread"):
				anim.play(clip)
				break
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
	leaf_holder.position = Vector3(3.37, 0, 0.13)
	_drop = Node3D.new()
	_props.add_child(_drop)
	_ball(_drop, Vector3.ZERO, Vector3(0.043, 0.055, 0.043), Color("a6d5e1"))
	_dipper = Node3D.new()
	_props.add_child(_dipper)
	_dipper.name = "Dipper"
	_rod(_dipper, Vector3.ZERO, Vector3(0.22, 0.02, 0), 0.012, Color("a78050"))
	_ball(_dipper, Vector3(0.23, 0.025, 0), Vector3(0.095, 0.048, 0.075), Color("b9945d"))
	_ball(_dipper, Vector3(0.23, 0.05, 0), Vector3(0.05, 0.012, 0.045), Color("99cbd1"))
	_rod(_props, Vector3(0.52, 0.085, 0.25), Vector3(1.94, 0.12, 0.25), 0.034, Color("87633e"))
	_rod(_props, Vector3(1.55, 0.11, 0.25), Vector3(1.79, 0.17, 0.08), 0.018, Color("87633e"))
	_props.get_child(-2).name = "LooseTwig"
	_props.get_child(-1).name = "LooseFork"
	_beetle = Node3D.new()
	_beetle.name = "Beetle"
	_props.add_child(_beetle)
	_ball(_beetle, Vector3.ZERO, Vector3(0.105, 0.073, 0.17), Color("365da3"))
	_ball(_beetle, Vector3(0, 0, -0.086), Vector3(0.072, 0.057, 0.055), Color("343956"))
	for side in [-1.0, 1.0]:
		for i in 3:
			var leg := Node3D.new()
			_beetle.add_child(leg)
			leg.position = Vector3(side * 0.035, -0.015, (i - 1) * 0.05)
			_rod(leg, Vector3.ZERO, Vector3(side * 0.052, 0.008, (i - 1) * 0.024), 0.008, Color("393e50"))
			_rod(leg, Vector3(side * 0.052, 0.008, (i - 1) * 0.024),
				Vector3(side * 0.065, -0.045, (i - 1) * 0.033), 0.007, Color("393e50"))
			_legs.append(leg)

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
	var watching := smoothstep(6.4, 7.9, time) * (1.0 - smoothstep(10.7, 12.1, time))
	var startle := smoothstep(8.8, 9.4, time) * (1.0 - smoothstep(9.5, 9.93, time))
	var laugh := smoothstep(9.68, 10.08, time) * (1.0 - smoothstep(11.1, 11.93, time))
	var warmth := smoothstep(11.1, 12.3, time)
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
	_pip_controls.aim_arm("_l", _pip.global_basis * working.lerp(SEATED_ARM, seated), 1.0, 0.84)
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
	for side in ["_l", "_r"]:
		_pip_turn("leg" + side, Vector3.RIGHT, -1.30 * weight)
		_pip_turn("calf" + side, Vector3.RIGHT, 0.25 * weight)
		_pip_turn("foot" + side, Vector3.RIGHT, 0.16 * weight)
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
	_tear.transform = rest.affine_inverse() * Transform3D(Basis.IDENTITY, rest.origin + Vector3(0.087, 0.082, 0.147))
	_ball(_tear, Vector3.ZERO, Vector3(0.019, 0.038, 0.014), Color("91c8d5"))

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
