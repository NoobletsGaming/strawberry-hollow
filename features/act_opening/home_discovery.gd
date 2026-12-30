extends Node3D
## The shoes, box and discovery belong to the opening's temporary performance.
## The runner remains playable between the doorway and the box interaction.

const BOX := Vector3(0.81, 3.0, -1.68)
const WINDOW := Vector3(4.2, 3.0, -2.0)
const RETURN := Vector3(3.0, 0.0, -1.0)
const BOX_SECONDS := 5.2
const MUM := preload("res://features/act_opening/family/mum.gd")
const DAD := preload("res://features/act_opening/family/dad.gd")
const TOY := preload("res://features/act_opening/dormouse_toy.gd")
const SIT := preload("res://assets/characters/animations/clips/GroundSit_Idle.res")
const POSE := preload("res://features/character/chibi_pose_preset.gd")
const TWO_BONE := preload("res://addons/sh_character/pose/sh_two_bone_ik.gd")
const BEDROOM_FINISH := preload("res://features/act_opening/bedroom_finish.gd")
const DAYLIGHT := preload("res://features/act_opening/domestic_daylight.gd")
const TRAVEL_SHOES := preload("res://features/act_opening/travel_shoes.gd")
const REACH := preload("res://features/act_opening/hand_reach.gd")
const TOY_BOX := Vector3(0.81, 3.16, -1.68)
# The quilt's top is about 3.57 m at the toy's footprint.
const TOY_BED := Vector3(3.30, 3.575, -2.39)
const ROOM_WINDOW := Vector3(4.75, 3.8, -2.0)
const ROOM_LENS := Vector3(1.62, 3.95, -0.30)
var revealed := false
var window_seen := false
var window_view := false
var _casement := preload("res://features/hollow/art/casement.gd").new()
var room_view := false
var _room_pause := 0.0
var opening_box := false
var box_open_count := 0
var return_called := false
var box_time := 0.0
var entry_time := -1.0
var opening: Node
var shoes: Node3D
var loose_shoe: Node3D
var box_root: Node3D
var flaps: Array[Node3D] = []
var end_flaps: Array[Node3D] = []
var peel: Node3D
var goggles: Node3D
var box_trainers: Node3D
var box_scarf: Node3D
var toy: Node3D
var window_time := -1.0
var parents: Node3D
var mum: Node3D
var dad: Node3D
var mother := MUM.new()
var father := DAD.new()
var _rigs: Dictionary = {}
var _socks: Array[Node3D] = []
var _sounds: Dictionary = {}
var _audio: AudioStreamPlayer
var _materials: Dictionary = {}
var _box_start := Vector3.ZERO
var _box_camera := Vector3.ZERO

class RoomPose extends SkeletonModifier3D:
	var home: Node

	func _process_modification_with_delta(_delta: float) -> void:
		if is_instance_valid(home):
			home.apply_room_pose(get_skeleton())

func setup(owner: Node) -> void:
	opening = owner
	DAYLIGHT.setup(owner.get_node("Survey/House") as Node3D)
	_casement.install(owner.get_node("Survey/House") as Node3D)
	var old := owner.get_node("Survey/House/StrawberryBox") as Node3D
	old.visible = false
	_build_box()
	BEDROOM_FINISH.setup(owner.get_node("Survey/House/Bed/BedModel") as Node3D, box_root, self)
	TRAVEL_SHOES.finish(owner.runner as Node3D)
	toy = TOY.new()
	toy.name = "RepairedDormouse"
	add_child(toy)
	_build_shoes()
	_build_parents()
	_build_socks()
	if DisplayServer.get_name() != "headless":
		_audio = AudioStreamPlayer.new()
		add_child(_audio)
		_audio.volume_db = -15
		for kind in ["step", "tape", "paper", "tap", "call", "reply", "wonder"]:
			_sounds[kind] = _synth(kind)
	reset()

func reset() -> void:
	_stop_looking()
	revealed = false
	window_seen = false
	window_view = false
	room_view = false
	_room_pause = 0.0
	window_time = -1.0
	opening_box = false
	box_open_count = 0
	return_called = false
	box_time = 0.0
	entry_time = -1.0
	visible = true
	if is_instance_valid(toy):
		toy.position = TOY_BOX
		toy.rotation = Vector3.ZERO
		toy.hide()
	if is_instance_valid(shoes):
		shoes.visible = false
		loose_shoe.show()
		loose_shoe.rotation.y = 0.85
	if is_instance_valid(parents):
		parents.visible = false
	for sock in _socks:
		sock.visible = false
	if is_instance_valid(box_root):
		for flap in flaps:
			flap.rotation.z = 0
		for flap: Node3D in end_flaps:
			flap.rotation.x = 0
		peel.visible = true
		peel.rotation.x = 0
		goggles.visible = true
		goggles.position = Vector3(0.81, 3.32, -1.68)
		goggles.rotation = Vector3.ZERO
		goggles.scale = Vector3.ONE
	set_gear_taken(&"trainers", false)
	set_gear_taken(&"scarf", false)
	_set_worn_shoes(true)

func enter() -> void:
	entry_time = 0.0
	shoes.visible = true
	parents.visible = true
	for sock in _socks:
		sock.visible = true
	_set_worn_shoes(false)
	_play("step")

func _set_worn_shoes(show: bool) -> void:
	if not is_instance_valid(opening):
		return
	var pivot: Node3D = opening.runner as Node3D
	if pivot:
		for shoe in pivot.find_children("TravelShoe*", "MeshInstance3D", true, false):
			if str(shoe.name).begins_with("TravelShoe"):
				shoe.visible = show

func can_open(pos: Vector3) -> bool:
	return not revealed and not opening_box and absf(pos.y - BOX.y) < 0.65 \
		and Vector2(pos.x - BOX.x, pos.z - BOX.z).length() < 1.1

func restore_discovered() -> void:
	revealed = true
	return_called = true
	opening_box = false
	box_open_count = 1
	box_time = BOX_SECONDS
	flaps[0].rotation.z = 3.55
	flaps[1].rotation.z = -3.55
	end_flaps[0].rotation.x = -1.95
	end_flaps[1].rotation.x = 1.95
	peel.hide()
	toy.position = TOY_BED
	toy.rotation = Vector3.ZERO
	toy.show()

func can_look_window(pos: Vector3) -> bool:
	return not window_view and absf(pos.y - WINDOW.y) < 0.65 \
		and Vector2(pos.x - WINDOW.x, pos.z - WINDOW.z).length() < 1.0

func look_window(pos: Vector3) -> bool:
	if not can_look_window(pos):
		return false
	window_time = 0.0
	window_view = true
	window_seen = true
	_play("wonder")
	return true

func _stop_looking() -> void:
	_casement.release(opening)
	window_view = false
	window_time = -1.0

func begin_box(pos: Vector3) -> bool:
	if not can_open(pos):
		return false
	_stop_looking()
	opening_box = true
	room_view = false
	_room_pause = 0.0
	box_time = 0
	box_open_count += 1
	_box_start = pos
	# Choose a view across the lid from the child's side of the box.
	# Keep the lens inside the room and clear of the bed.
	var toward_child := Vector2(pos.x - BOX.x, pos.z - BOX.z).normalized()
	var best := -INF
	for i in 24:
		var dir := Vector2(cos(TAU * i / 24.0), sin(TAU * i / 24.0))
		var candidate := Vector3(BOX.x + dir.x * 1.45, 4.12, BOX.z + dir.y * 1.45)
		if candidate.x < 0.7 or candidate.x > 2.0 or candidate.z < -2.12 or candidate.z > -0.35:
			continue
		var score := -dir.dot(toward_child)
		if score > best:
			best = score
			_box_camera = candidate
	return true

func advance(delta: float, phase: StringName) -> void:
	if entry_time >= 0:
		entry_time += delta
	if phase == &"inside" or (phase == &"home_complete" and window_view):
		if phase == &"inside": _place_parents()
		var pos: Vector3 = opening.player_position()
		var cam: Camera3D = opening.gameplay_camera
		var near_box := not revealed and absf(pos.y - BOX.y) < 0.65 \
			and Vector2(pos.x - BOX.x, pos.z - BOX.z).length() < 1.25
		if near_box and not opening._is_moving() and not window_view:
			_room_pause += delta
		else:
			_room_pause = 0.0
		room_view = _room_pause >= 0.15
		if window_view:
			window_time += delta
			if window_time > 4.0 or pos.distance_to(WINDOW) > 1.30:
				_stop_looking()
		if window_view:
			_casement.observe(opening, window_time)
		elif room_view:
			# Keep the lens inside the bedroom, clear of the open door leaf.
			# Any movement immediately restores control.
			var room_lens: Camera3D = opening.sequence_camera
			room_lens.global_position = Vector3(1.62, 3.95, -0.30)
			room_lens.fov = 72.0
			room_lens.look_at(Vector3(2.17, 3.58, -1.85), Vector3.UP)
			room_lens.make_current()
		else:
			cam.make_current()
	elif phase == &"box" and opening_box:
		var before := box_time
		box_time = minf(BOX_SECONDS, box_time + delta)
		for cue in [[0.45, "tape"], [1.25, "paper"], [2.4, "tap"], [4.35, "tap"], [4.65, "call"], [4.95, "reply"]]:
			if before < float(cue[0]) and box_time >= float(cue[0]):
				_play(cue[1])
		var u := smoothstep(0.65, 1.6, box_time)
		# Fold the long flaps down outside the carton, clear of her torso.
		flaps[0].rotation.z = u * 3.55
		flaps[1].rotation.z = -u * 3.55
		var ends := smoothstep(0.85, 1.75, box_time)
		end_flaps[0].rotation.x = -ends * 1.95
		end_flaps[1].rotation.x = ends * 1.95
		peel.rotation.x = -smoothstep(0.18, 0.82, box_time) * 1.35
		peel.visible = box_time < 0.85
		var lift_toy := smoothstep(1.85, 2.85, box_time)
		var place_toy := smoothstep(4.45, 5.12, box_time)
		var actor: Node3D = opening.runner
		var away := Vector3(_box_start.x - BOX.x, 0, _box_start.z - BOX.z).normalized()
		if away.length_squared() < 0.01:
			away = Vector3.RIGHT
		var edge := minf(0.215 / maxf(absf(away.x), 0.001), 0.325 / maxf(absf(away.z), 0.001))
		var stand := BOX + away * (edge + 0.16)
		stand.y = _box_start.y
		if _box_start.distance_to(BOX) < edge + 0.16:
			stand = _box_start
		var carry := smoothstep(3.25, 4.62, box_time)
		# Stop outside the bed's front edge, leaving the shoes and legs clear.
		var bed_stand := Vector3(3.30, _box_start.y, -1.98)
		var walk_pos := _box_start.lerp(stand, smoothstep(0.0, 0.5, box_time)).lerp(bed_stand, carry)
		var look := BOX.lerp(TOY_BED, smoothstep(3.25, 4.25, box_time))
		opening._place_scripted_runner(walk_pos, look, delta)
		toy.visible = box_time >= 1.85
		# Carry the toy against her chest as she walks to the bed. It remains
		# in her hands until the final, short move onto the quilt.
		var chest := actor.global_transform * Vector3(0, 0.55, -0.17)
		toy.global_position = TOY_BOX.lerp(chest, lift_toy).lerp(TOY_BED, place_toy)
		toy.global_rotation.y = lerp_angle(0.0, actor.global_rotation.y, lift_toy * (1.0 - place_toy))
		goggles.position = Vector3(0.81, 3.32, -1.68)
		goggles.rotation = Vector3.ZERO
		var cam: Camera3D = opening.sequence_camera
		cam.fov = lerpf(70.0, 62.0, carry)
		cam.global_position = _box_camera.lerp(Vector3(2.05, 3.88, -2.60), carry)
		cam.look_at((BOX + Vector3.UP * 0.4).lerp(toy.global_position + Vector3.UP * 0.08, lift_toy * 0.85))
		cam.make_current()
		if box_time >= BOX_SECONDS:
			opening_box = false
			revealed = true
			return_called = true

func _place_parents() -> void:
	# Mum pauses at the entrance to straighten the sideways shoe.
	var stage = opening.stage
	stage.mother.visible = false
	stage.father.visible = false
	var t := maxf(entry_time, 0.0)
	var a := smoothstep(0.0, 1.2, t)
	var b := smoothstep(2.3, 5.0, t)
	var bend := smoothstep(0.8, 1.25, t) * (1.0 - smoothstep(2.1, 2.6, t))
	loose_shoe.rotation.y = lerpf(0.85, 0.0, smoothstep(1.25, 2.1, t))
	# Stop in front of the rack with the loose shoe under her right hand.
	var start := Vector3(3.4, 0, -2.5)
	var shoe_stop := Vector3(3.73, 0, -1.02)
	var finish := Vector3(3.7, 0, -4.15)
	var pos := start.lerp(shoe_stop, a).lerp(finish, b)
	# The studio grip sits above the fingertips. Follow the turning instep.
	var shoe_point := loose_shoe.to_global(Vector3(0, 0.17, -0.03))
	var family_point := Vector3(2.55, 1.25, -4.95)
	var turn := smoothstep(2.25, 2.95, t)
	var yaw := lerp_angle(_yaw_toward(pos, loose_shoe.position + Vector3.RIGHT * 0.13),
		_yaw_toward(pos, family_point), turn)
	var travel := start.distance_to(shoe_stop) * a + shoe_stop.distance_to(finish) * b
	var motion := clampf(4.0 * (a * (1.0 - a) + b * (1.0 - b)), 0.0, 1.0)
	mother.place(pos, yaw, travel, motion, t, 0.0, bend)
	mother.look(shoe_point.lerp(to_global(family_point), turn), 0.45)
	# In a squat her elbow must pass in front of the raised knee.
	mother.reach("r", shoe_point, bend, Vector3(-0.35, 0, 1.0))
	var dad_start := Vector3(3.05, 0, -2.75)
	var dad_finish := Vector3(3.7, 0, -5.6)
	var dad_pos := dad_start.lerp(dad_finish, b)
	var dad_yaw := lerp_angle(_yaw_toward(dad_start, loose_shoe.position),
		_yaw_toward(dad_pos, family_point), smoothstep(2.0, 2.85, t))
	father.place(dad_pos, dad_yaw, dad_start.distance_to(dad_finish) * b,
		4.0 * b * (1.0 - b), t)
	father.look(shoe_point.lerp(to_global(family_point), turn), 0.42)
	# Once he reaches the dining room, Dad gestures toward the table for
	# Chibi. His hand clears the chair as he comes to a stop.
	var invite := smoothstep(3.45, 4.10, t) * (1.0 - smoothstep(4.55, 5.25, t))
	father.reach("l", to_global(Vector3(3.34, 0.98, -4.93)), 0.72 * invite)

func _yaw_toward(pos: Vector3, target: Vector3) -> float:
	var direction := target - pos
	return atan2(direction.x, direction.z)

func leave_for_lunch() -> void:
	parents.visible = false

func _build_parents() -> void:
	parents = Node3D.new()
	parents.name = "FamilyAtHome"
	add_child(parents)
	mum = mother.mount(parents)
	dad = father.mount(parents)

func _turn(actor: Node3D, bone: String, axis: Vector3, angle: float) -> void:
	var rig: Skeleton3D = _rigs.get(actor)
	if not rig:
		return
	var idx := rig.find_bone(bone)
	if idx < 0:
		return
	var rest := rig.get_bone_global_rest(idx).basis.get_rotation_quaternion()
	rig.set_bone_pose_rotation(idx, rig.get_bone_pose_rotation(idx) * Quaternion((rest.inverse() * axis).normalized(), angle))

func _build_socks() -> void:
	var rig: Skeleton3D = opening.player_skeleton()
	if rig == null:
		return
	_rigs[opening.runner] = rig
	_finish_socks()
	var pose := RoomPose.new()
	pose.name = "BedroomRestPose"
	pose.home = self
	rig.add_child(pose)

func _finish_socks() -> void:
	# The unshod house pose needs a warm, readable wool surface in direct sun.
	var knit := Image.create(64, 64, false, Image.FORMAT_RGB8)
	for y in 64:
		for x in 64:
			var v := TAU * (float(x) / 8.0 + 0.16 * sin(TAU * float(y) / 8.0))
			knit.set_pixel(x, y, Color(0.5 + 0.14 * cos(v), 0.5 + 0.08 * sin(v), 1.0))
	knit.generate_mipmaps()
	var normal := ImageTexture.create_from_image(knit)
	for item: Node in (opening.runner as Node3D).find_children("*", "MeshInstance3D", true, false):
		var part := item as MeshInstance3D
		if not part or not part.mesh:
			continue
		for surface in part.mesh.get_surface_count():
			var source := part.get_active_material(surface) as StandardMaterial3D
			if not source or ("everyday socks" not in str(part.name).to_lower()
				and "everyday socks" not in source.resource_name.to_lower()):
				continue
			var wool := source.duplicate() as StandardMaterial3D
			wool.albedo_color = source.albedo_color.lerp(Color("c6a474"), 0.80)
			wool.roughness = 0.92
			wool.metallic = 0.0
			wool.normal_enabled = true
			wool.normal_texture = normal
			wool.normal_scale = 0.28
			wool.uv1_scale = Vector3(6, 6, 1)
			part.set_surface_override_material(surface, wool)

## After a pause by the box, sit on the floor and look towards the window.
## Movement immediately releases the pose and leaves the runner in control.
func apply_room_pose(rig: Skeleton3D) -> void:
	if not rig or not is_instance_valid(opening):
		return
	if opening_box and opening.phase == &"box":
		_apply_box_pose(rig)
		return
	if opening.phase != &"inside" or not room_view:
		return
	var weight := smoothstep(0.35, 1.35, _room_pause)
	var sample := fposmod(_room_pause, maxf(SIT.length, 0.001))
	for track in SIT.get_track_count():
		var path := SIT.track_get_path(track)
		if path.get_subname_count() == 0:
			continue
		var label := String(path.get_subname(0))
		var bone := rig.find_bone(label)
		if bone < 0 or label == "root":
			continue
		var kind := SIT.track_get_type(track)
		if kind == Animation.TYPE_ROTATION_3D:
			var current := rig.get_bone_pose_rotation(bone)
			var sitting := SIT.rotation_track_interpolate(track, sample)
			rig.set_bone_pose_rotation(bone, current.slerp(sitting, weight))
		elif kind == Animation.TYPE_POSITION_3D and label == "pelvis":
			var current := rig.get_bone_pose_position(bone)
			var sitting := SIT.position_track_interpolate(track, sample) + Vector3.UP * 0.064
			rig.set_bone_pose_position(bone, current.lerp(sitting, weight))
	# Turn the actual posed skeleton towards the window. The imported model's
	# facing axis differs from the movement body's axis during a seated pose.
	var root := rig.find_bone("root")
	var head := rig.find_bone("head")
	var body_gaze := ROOM_WINDOW.lerp(ROOM_LENS, 0.25)
	if root >= 0 and head >= 0:
		var head_pose := rig.global_transform * rig.get_bone_global_pose(head)
		var forward := head_pose.basis.z
		var direction := body_gaze - head_pose.origin
		forward.y = 0.0
		direction.y = 0.0
		if forward.length_squared() > 0.001 and direction.length_squared() > 0.001:
			var yaw := forward.normalized().signed_angle_to(direction.normalized(), Vector3.UP)
			var turn := smoothstep(0.12, 0.65, _room_pause)
			var axis := rig.get_bone_global_pose(root).basis.orthonormalized().inverse() \
				* rig.global_basis.orthonormalized().inverse() * Vector3.UP
			rig.set_bone_pose_rotation(root, rig.get_bone_pose_rotation(root) \
				* Quaternion(axis.normalized(), yaw * turn))
	# Keep the soles and pelvis above the floor as the sit pose settles.
	var pelvis := rig.find_bone("pelvis")
	if pelvis >= 0:
		var floor_y: float = opening.runner.global_position.y
		var hip: Vector3 = rig.global_transform * rig.get_bone_global_pose(pelvis).origin
		var lift := floor_y + 0.10 - hip.y
		for side in ["_l", "_r"]:
			var foot := rig.find_bone("foot" + side)
			if foot >= 0:
				var sole := POSE._sole_offset_for_bone(rig, StringName("foot" + side))
				var contact: Vector3 = rig.global_transform * rig.get_bone_global_pose(foot) * sole.origin
				lift = maxf(lift, floor_y - contact.y)
		var shift := rig.global_basis.inverse() * (Vector3.UP * clampf(lift, -0.25, 0.25) \
			* smoothstep(0.7, 1.0, weight))
		var parent := rig.get_bone_parent(pelvis)
		if parent >= 0:
			shift = rig.get_bone_global_pose(parent).basis.inverse() * shift
		rig.set_bone_pose_position(pelvis, rig.get_bone_pose_position(pelvis) + shift)
	if head >= 0:
		var pose := rig.get_bone_global_pose(head)
		var head_world := rig.global_transform * pose
		var forward := head_world.basis.z
		var direction := ROOM_WINDOW.lerp(ROOM_LENS, 0.65) - head_world.origin
		forward.y = 0.0
		direction.y = 0.0
		if forward.length_squared() > 0.001 and direction.length_squared() > 0.001:
			var yaw := clampf(forward.normalized().signed_angle_to(direction.normalized(), Vector3.UP), -0.75, 0.75)
			_turn(opening.runner, "head", Vector3.UP, yaw * weight)
	for side in ["_l", "_r"]:
		_rest_hand(rig, side, weight)

## Follow the tape and folding lids, then cradle the toy through the walk.
## This runs after the ordinary character pose, so the hands stay on the props.
func _apply_box_pose(rig: Skeleton3D) -> void:
	var t := box_time
	var opening_lean := smoothstep(0.05, 0.48, t) * (1.0 - smoothstep(1.65, 2.2, t))
	var lift_lean := smoothstep(1.65, 1.95, t) * (1.0 - smoothstep(2.35, 2.85, t))
	var place_lean := smoothstep(4.40, 4.78, t) * (1.0 - smoothstep(5.04, BOX_SECONDS, t))
	_turn(opening.runner, "spine_01", Vector3.RIGHT, 0.62 * opening_lean + 0.55 * lift_lean + 0.52 * place_lean)
	_turn(opening.runner, "head", Vector3.RIGHT, 0.12 * maxf(opening_lean, maxf(lift_lean, place_lean)))
	var right_weight := smoothstep(0.0, 0.38, t) * (1.0 - smoothstep(1.62, 1.95, t))
	var right_target := (peel.global_transform * Vector3(0, 0, 0.53)).lerp(
		flaps[1].global_transform * Vector3(-0.16, 0.012, 0), smoothstep(0.60, 0.95, t))
	REACH.solve(rig, "_r", right_target, right_weight)
	var left_weight := smoothstep(0.45, 0.85, t) * (1.0 - smoothstep(1.65, 2.0, t))
	REACH.solve(rig, "_l", flaps[0].global_transform * Vector3(0.16, 0.012, 0), left_weight)
	var cradle := smoothstep(1.70, 2.05, t) * (1.0 - smoothstep(5.02, BOX_SECONDS, t))
	for side: String in ["_l", "_r"]:
		var x := -0.10 if side == "_l" else 0.10
		REACH.solve(rig, side, toy.global_transform * Vector3(x, 0.075, -0.025), cradle)

func _rest_hand(rig: Skeleton3D, side: String, weight: float) -> void:
	if weight <= 0.0:
		return
	var upper := rig.find_bone("upperarm" + side)
	var lower := rig.find_bone("lowerarm" + side)
	var hand := rig.find_bone("hand" + side)
	var knee := rig.find_bone("calf" + side)
	var foot := rig.find_bone("foot" + side)
	if mini(mini(upper, lower), mini(hand, mini(knee, foot))) < 0:
		return
	var old_upper := rig.get_bone_pose_rotation(upper)
	var old_lower := rig.get_bone_pose_rotation(lower)
	var old_hand := rig.get_bone_pose_rotation(hand)
	var knee_pos := rig.get_bone_global_pose(knee).origin
	var foot_pos := rig.get_bone_global_pose(foot).origin
	var up := (rig.global_basis.orthonormalized().inverse() * Vector3.UP).normalized()
	var palm := knee_pos + up * 0.035
	var offset := POSE.station_palm_offset(rig, StringName("hand" + side))
	var palm_basis := TWO_BONE.basis_from_forward_up(foot_pos - knee_pos, up)
	var hand_basis := (palm_basis * offset.basis.inverse()).orthonormalized()
	var wrist := palm - hand_basis * offset.origin
	var other := rig.find_bone("upperarm" + ("_r" if side == "_l" else "_l"))
	var outward := Vector3.RIGHT if side == "_l" else Vector3.LEFT
	if other >= 0:
		outward = (rig.get_bone_global_pose(upper).origin - rig.get_bone_global_pose(other).origin).normalized()
	# The elbows sit outside the knees while the palms rest on their tops.
	var solved := TWO_BONE.solve_chain(rig.get_bone_global_pose(upper),
		rig.get_bone_global_pose(lower), rig.get_bone_global_pose(hand), wrist, outward + Vector3.DOWN * 0.65)
	TWO_BONE.apply_chain_to_skeleton(rig, upper, lower, hand, solved, hand_basis, true)
	var amount := clampf(weight, 0.0, 1.0)
	if amount < 1.0:
		rig.set_bone_pose_rotation(upper, old_upper.slerp(rig.get_bone_pose_rotation(upper), amount))
		rig.set_bone_pose_rotation(lower, old_lower.slerp(rig.get_bone_pose_rotation(lower), amount))
		rig.set_bone_pose_rotation(hand, old_hand.slerp(rig.get_bone_pose_rotation(hand), amount))


func _build_shoes() -> void:
	shoes = Node3D.new()
	shoes.name = "TravelShoes"
	add_child(shoes)
	for i in 2:
		var shoe := Node3D.new()
		shoes.add_child(shoe)
		shoe.position = Vector3(3.40 + i * 0.20, 0, -0.68)
		shoe.add_child(TRAVEL_SHOES.prop())
		if i == 1:
			loose_shoe = shoe

func _build_box() -> void:
	box_root = Node3D.new()
	box_root.name = "StrawberryBoxContents"
	add_child(box_root)
	var cardboard := Color("bd8955")
	var light := Color("d5a466")
	var edge := Color("99683d")
	_box(box_root, Vector3(0.81, 3.03, -1.68), Vector3(0.43, 0.06, 0.65), cardboard)
	for x in [0.605, 1.015]:
		_box(box_root, Vector3(x, 3.24, -1.68), Vector3(0.02, 0.4, 0.65), cardboard)
	for z in [-1.995, -1.365]:
		_box(box_root, Vector3(0.81, 3.24, z), Vector3(0.41, 0.4, 0.02), cardboard)
	# The drawing stays on the side panel as the lid opens.
	_crayon(Vector2(-1.68, 3.20), Color("c44b3e"), [
		[Vector2(-0.078, 0.030), Vector2(-0.053, 0.052), Vector2(-0.017, 0.044),
		 Vector2(0.008, 0.048), Vector2(0.044, 0.039), Vector2(0.070, 0.012),
		 Vector2(0.049, -0.032), Vector2(0.004, -0.072), Vector2(-0.025, -0.054),
		 Vector2(-0.062, -0.015), Vector2(-0.078, 0.030)],
		[Vector2(-0.062, 0.015), Vector2(-0.025, -0.030), Vector2(0.032, 0.026)],
		[Vector2(-0.050, 0.031), Vector2(-0.013, 0.008), Vector2(0.047, 0.028)]
	])
	_crayon(Vector2(-1.68, 3.20), Color("627b39"), [
		[Vector2(0, 0.044), Vector2(-0.047, 0.070), Vector2(-0.069, 0.066),
		 Vector2(-0.029, 0.043), Vector2(0, 0.044), Vector2(-0.008, 0.094),
		 Vector2(0.008, 0.101), Vector2(0.015, 0.057), Vector2(0.051, 0.079),
		 Vector2(0.063, 0.075), Vector2(0.027, 0.045), Vector2(0, 0.044)]
	])
	_crayon(Vector2(-1.68, 3.20), Color("e8ac47"), [
		[Vector2(-0.039, 0.014), Vector2(-0.033, 0.002)],
		[Vector2(0.005, 0.024), Vector2(0.010, 0.010)],
		[Vector2(0.043, 0.005), Vector2(0.035, -0.007)],
		[Vector2(-0.020, -0.018), Vector2(-0.012, -0.030)],
		[Vector2(0.012, -0.025), Vector2(0.008, -0.039)]
	])
	for i in 2:
		var flap := Node3D.new()
		box_root.add_child(flap)
		flap.position = Vector3(0.595 if i == 0 else 1.025, 3.44, -1.68)
		flaps.append(flap)
		var side := 1.0 if i == 0 else -1.0
		_box(flap, Vector3(side * 0.1075, 0, 0), Vector3(0.215, 0.022, 0.65), light)
		_box(flap, Vector3(side * 0.1075, -0.011, 0), Vector3(0.20, 0.003, 0.63), cardboard)
		# A thin exposed edge catches light at the fold.
		_box(flap, Vector3(side * 0.213, 0, 0), Vector3(0.004, 0.014, 0.63), edge)
	for i in 2:
		var flap := Node3D.new()
		box_root.add_child(flap)
		flap.position = Vector3(0.81, 3.425, -1.995 if i == 0 else -1.365)
		end_flaps.append(flap)
		var direction := 1.0 if i == 0 else -1.0
		_box(flap, Vector3(0, 0, direction * 0.12), Vector3(0.39, 0.016, 0.24), cardboard)
	peel = Node3D.new()
	box_root.add_child(peel)
	peel.position = Vector3(0.81, 3.455, -1.995)
	_box(peel, Vector3(0, 0, 0.32), Vector3(0.065, 0.004, 0.64), Color("ddba82"))
	_box(peel, Vector3(0, -0.046, 0.638), Vector3(0.065, 0.09, 0.004), Color("ddba82"))
	# Torn tape ends remain on the carton after the centre strip is lifted.
	_box(box_root, Vector3(0.81, 3.403, -1.352), Vector3(0.064, 0.07, 0.004), Color("d6b078"))
	box_trainers = Node3D.new()
	box_trainers.name = "PackedTrainers"
	box_root.add_child(box_trainers)
	for x in [0.70, 0.83]:
		_ball(box_trainers, Vector3(x, 3.17, -1.79), Vector3(0.105, 0.045, 0.25), Color("e3c29a"))
		_ball(box_trainers, Vector3(x, 3.22, -1.79), Vector3(0.098, 0.115, 0.235), Color("f3a587"))
		_ball(box_trainers, Vector3(x, 3.264, -1.708), Vector3(0.064, 0.025, 0.082), Color("b47a65"))
		for z in [-1.83, -1.78]:
			_box(box_trainers, Vector3(x, 3.27, z), Vector3(0.082, 0.009, 0.018), Color("ac92d2"))
		for z in [-1.865, -1.84]:
			_box(box_trainers, Vector3(x, 3.277, z), Vector3(0.05, 0.009, 0.008), Color("f4d8b1"))
	box_scarf = Node3D.new()
	box_scarf.name = "PackedScarf"
	box_root.add_child(box_scarf)
	for j in 3:
		_box(box_scarf, Vector3(0.81, 3.18 + j * 0.027, -1.49), Vector3(0.32, 0.026, 0.14), Color("dd8178"))
	for j in 7:
		_box(box_scarf, Vector3(0.68 + j * 0.042, 3.18, -1.412), Vector3(0.016, 0.018, 0.048), Color("d27269"))
	# A small closed notebook stays packed beneath the gear.
	_box(box_root, Vector3(0.81, 3.092, -1.68), Vector3(0.33, 0.018, 0.51), Color("8d777d"))
	_box(box_root, Vector3(0.81, 3.103, -1.68), Vector3(0.31, 0.008, 0.49), Color("e0cda9"))
	goggles = Node3D.new()
	box_root.add_child(goggles)
	for x in [-0.065, 0.065]:
		var ring := TorusMesh.new()
		ring.inner_radius = 0.042
		ring.outer_radius = 0.059
		var frame := _mesh(goggles, Vector3(x, 0, 0), ring, Color("da994d"))
		frame.rotation.x = PI / 2
		_ball(goggles, Vector3(x, 0, 0), Vector3(0.083, 0.083, 0.018), Color("79aeb8"))
	_box(goggles, Vector3.ZERO, Vector3(0.04, 0.025, 0.025), Color("da994d"))
	goggles.position = Vector3(0.81, 3.32, -1.68)

func _crayon(center: Vector2, color: Color, strokes: Array) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for stroke in strokes:
		for i in range(1, stroke.size()):
			var a: Vector2 = center + stroke[i - 1] * 1.5
			var b: Vector2 = center + stroke[i] * 1.5
			var normal := (b - a).orthogonal().normalized() * (0.0025 if i % 2 else 0.0035)
			var corners := [a - normal, a + normal, b + normal, b - normal]
			for k in [0, 1, 2, 0, 2, 3]:
				var pt: Vector2 = corners[k]
				surface.set_normal(Vector3.RIGHT)
				surface.add_vertex(Vector3(1.027, pt.y, pt.x))
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	surface.set_material(mat)
	var mark := MeshInstance3D.new()
	mark.mesh = surface.commit()
	box_root.add_child(mark)

## Hide only the selected item, leaving the other available in the box.
func set_gear_taken(item: StringName, taken: bool) -> void:
	var prop: Node3D = box_trainers if item == &"trainers" else box_scarf if item == &"scarf" else null
	if is_instance_valid(prop):
		prop.visible = not taken

func _mesh(parent: Node3D, pos: Vector3, mesh: Mesh, color: Color) -> MeshInstance3D:
	if not _materials.has(color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		_materials[color] = mat
	var item := MeshInstance3D.new()
	item.mesh = mesh
	item.material_override = _materials[color]
	parent.add_child(item)
	item.position = pos
	return item

func _box(parent: Node3D, pos: Vector3, size: Vector3, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_mesh(parent, pos, mesh, color)

func _ball(parent: Node3D, pos: Vector3, size: Vector3, color: Color) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = 12
	mesh.rings = 6
	var item := _mesh(parent, pos, mesh, color)
	item.scale = size

func _play(kind: String) -> void:
	if is_instance_valid(_audio) and _sounds.has(kind):
		_audio.stream = _sounds[kind]
		_audio.play()

func _synth(kind: String) -> AudioStreamWAV:
	var rate := 22050
	var seconds := 0.5
	var data := PackedByteArray()
	data.resize(int(rate * seconds) * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 293
	for i in int(rate * seconds):
		var t := float(i) / rate
		var n := rng.randf_range(-1, 1)
		var value := 0.0
		match kind:
			"tape":
				value = n * sin(PI * t / seconds) * 0.48
			"paper", "step", "tap":
				value = n * exp(-t * (18.0 if kind == "paper" else 45.0)) * 0.48
			_:
				var hz := 420.0 if kind == "call" else 580.0
				value = sin(TAU * (hz * t + 12 * sin(t * 9))) * sin(PI * t / seconds) * 0.22
		data.encode_s16(i * 2, int(clampf(value, -1, 1) * 28000))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.data = data
	return stream
