extends Node3D
## Temporary wordless performance. The opening owns the runner and the handoff.

const S := preload("res://features/act_opening/ride_shapes.gd")
const SOUND := preload("res://features/act_opening/lunch_sound.gd")
const CHIBI := preload("res://features/character/chibi_visual.tscn")
const SeatedChibi := preload("res://features/act_opening/seated_chibi.gd")
const MUM := preload("res://assets/characters/wardrobe/jade.glb")
const DAD := preload("res://assets/characters/wardrobe/shaun.glb")
const SIT := preload("res://assets/characters/animations/clips/Sitting_Idle.res")
const WALK := preload("res://assets/characters/animations/clips/Walk_Fwd.res")
const DETAILS := {
	"berry_tray": preload("res://features/houses/family_house/details/berry_tray.glb"),
	"sandwich": preload("res://features/houses/family_house/details/sandwich.glb"),
	"wrapper": preload("res://features/houses/family_house/details/wrapper.glb"),
	"napkin": preload("res://features/houses/family_house/details/napkin.glb"),
	"milk": preload("res://features/houses/family_house/details/milk.glb"),
	"coffee": preload("res://features/houses/family_house/details/coffee.glb"),
	"pen": preload("res://features/houses/family_house/details/pen.glb"),
	"binder": preload("res://features/houses/family_house/details/binder.glb"),
	"phone": preload("res://features/houses/family_house/details/phone.glb"),
	"keys": preload("res://features/houses/family_house/details/keys.glb"),
	"brochure_0": preload("res://features/houses/family_house/details/brochure_0.glb"),
	"brochure_1": preload("res://features/houses/family_house/details/brochure_1.glb"),
	"brochure_2": preload("res://features/houses/family_house/details/brochure_2.glb"),
}
const DURATION := 32.0
const TABLE := Vector3(2.55, 0.74, -4.95)
const CHILD_SEAT := Vector3(3.05, 0, -4.27)
const BESIDE_CHAIR := Vector3(3.56, 0, -4.23)
const MUM_SEAT := Vector3(2.05, 0, -5.78)
const DAD_SEAT := Vector3(3.05, 0, -5.78)
const HALL := Vector3(3, 0, -1)
const DOOR_NOTE := Vector3(2.91, 1.28, -0.06)
const PAPER := Color("f2e2b9")
const INK := Color("386b68")

signal finished
var elapsed := 0.0
var attempt_count := 0
var note_on_door := false
var _opening: Node
var _child: Node3D
var _seated_chibi := SeatedChibi.new()
var _mum: Node3D
var _dad: Node3D
var _rigs: Dictionary = {}
var _sitting: Dictionary = {}
var _note: Node3D
var _panels: Array[Node3D] = []
var _sound: Node
const CUE_TIMES := [5.3, 6.2, 7.2, 8.2, 10.6, 12.1, 14.0, 16.4, 19.2, 21.4, 24.6, 29.2]
const CUE_KINDS := ["slurp", "slurp", "laugh", "laugh", "murmur", "murmur", "breath", "breath", "paper", "pen", "paper", "keys"]
var _cue_index := 0
var _done := false
var _drawing: Array[MeshInstance3D] = []
var _ink_segments: Array[Vector4] = []
var _wrapper_fold: Node3D
var _pen: Node3D
var _binder: Node3D
var _phone: Node3D
var _keys: Node3D

func start(opening: Node) -> void:
	_opening = opening
	elapsed = 0.0
	attempt_count = 0
	note_on_door = false
	_cue_index = 0
	_done = false
	_opening._disable_runner()
	_opening.runner.visible = false
	if is_instance_valid(_opening.stage):
		_opening.stage.mother.visible = false
		_opening.stage.father.visible = false
	_child = _actor("Chibi", CHIBI, 1.0, true)
	_mum = _actor("Mum", MUM, 2.0, false)
	_dad = _actor("Dad", DAD, 2.0, false)
	_props()
	_sound = SOUND.new()
	add_child(_sound)
	_update()

func _actor(label: String, scene: PackedScene, factor: float, child: bool) -> Node3D:
	var actor := Node3D.new()
	actor.name = label
	add_child(actor)
	var model := scene.instantiate() as Node3D
	actor.add_child(model)
	model.rotation.y = PI
	model.scale = Vector3.ONE * factor
	var rigs := model.find_children("*", "Skeleton3D", true, false)
	var rig: Skeleton3D
	if not rigs.is_empty():
		rig = rigs[0] as Skeleton3D
		_rigs[actor] = rig
	if child:
		_seated_chibi.setup(actor, model, rig)
	return actor

func _detail(parent: Node3D, kind: String, pos: Vector3) -> Node3D:
	var item := (DETAILS[kind] as PackedScene).instantiate() as Node3D
	parent.add_child(item)
	item.position = pos
	return item

func _props() -> void:
	# The same individual pieces remain in place as the family leaves.
	for pos: Vector3 in [Vector3(2.04, 0.742, -5.19), Vector3(3.04, 0.742, -5.19), Vector3(3.04, 0.742, -4.67)]:
		_detail(self, "berry_tray", pos)
		_detail(self, "sandwich", pos + Vector3(0, 0, 0.133))
		_detail(self, "napkin", pos + Vector3(0.143, 0, 0))
	_detail(self, "milk", Vector3(3.32, 0.742, -4.64))
	_detail(self, "coffee", Vector3(1.88, 0.742, -5.32))
	_detail(self, "coffee", Vector3(3.27, 0.742, -5.32))
	_pen = _detail(self, "pen", Vector3(2.32, 0.742, -4.97))
	_binder = _detail(self, "binder", Vector3(1.83, 0.742, -5.04))
	_phone = _detail(self, "phone", Vector3(1.83, 0.761, -5.04))
	_keys = _detail(self, "keys", Vector3(3.27, 0.742, -5.02))
	_note = Node3D.new()
	_note.name = "Brochure"
	add_child(_note)
	# Each panel has its own printed front and reverse and pivots at its crease.
	for i in 3:
		var panel := Node3D.new()
		_note.add_child(panel)
		_panels.append(panel)
		_detail(panel, "brochure_" + str(i), Vector3(-0.099 if i == 0 else 0, 0, 0))
	# The drawing sits in the clear margin of the middle panel.
	var middle := _panels[1]
	var before := middle.get_child_count()
	_line(middle, Vector2(0.010, 0.068), Vector2(0.022, 0.056), 0.0018, INK)
	_line(middle, Vector2(0.022, 0.056), Vector2(0.034, 0.068), 0.0018, INK)
	_line(middle, Vector2(0.013, 0.068), Vector2(0.013, 0.086), 0.0018, INK)
	_line(middle, Vector2(0.013, 0.086), Vector2(0.031, 0.086), 0.0018, INK)
	_line(middle, Vector2(0.031, 0.086), Vector2(0.031, 0.068), 0.0018, INK)
	for j in 16:
		var a := TAU * j / 16
		var b := TAU * (j + 1) / 16
		_line(middle, Vector2(0.066, 0.076) + Vector2(cos(a), sin(a)) * 0.012,
			Vector2(0.066, 0.076) + Vector2(cos(b), sin(b)) * 0.012, 0.0016, INK)
	_line(middle, Vector2(0.066, 0.076), Vector2(0.066, 0.066), 0.0017, INK)
	_line(middle, Vector2(0.066, 0.076), Vector2(0.075, 0.080), 0.0017, INK)
	for i in range(before, middle.get_child_count()):
		_drawing.append(middle.get_child(i) as MeshInstance3D)
	_wrapper_fold = Node3D.new()
	_wrapper_fold.name = "FoldableWaxCorner"
	add_child(_wrapper_fold)
	_wrapper_fold.position = Vector3(3.24, 0.746, -4.49)
	_detail(_wrapper_fold, "wrapper", Vector3(-0.035, 0, 0))

func _line(parent: Node3D, a: Vector2, b: Vector2, width: float, color: Color) -> MeshInstance3D:
	_ink_segments.append(Vector4(a.x, a.y, b.x, b.y))
	var d := b - a
	var m := S.box(parent, Vector3((a.x + b.x) * 0.5, 0.0023, (a.y + b.y) * 0.5),
		Vector3(d.length(), 0.0007, width), color)
	m.rotation.y = -atan2(d.y, d.x)
	return m

func advance(delta: float) -> void:
	if _done or delta <= 0:
		return
	elapsed = minf(DURATION, elapsed + delta)
	while _cue_index < CUE_TIMES.size() and elapsed >= CUE_TIMES[_cue_index]:
		_sound.cue(CUE_KINDS[_cue_index], _cue_index)
		_cue_index += 1
	_update()
	if elapsed >= DURATION:
		_done = true
		_child.hide()
		_mum.hide()
		_dad.hide()
		finished.emit()

func _update() -> void:
	var t := elapsed
	var approach := smoothstep(0.0, 3.85, t)
	var leave := smoothstep(25.5, 30.0, t)
	var child_pos := _path([HALL, Vector3(3.85, 0, -3.35), BESIDE_CHAIR], approach)
	if t >= 24.7:
		child_pos = _path([BESIDE_CHAIR, Vector3(3.85, 0, -3.35), Vector3(2.9, 0, -1.7)], leave)
		child_pos = child_pos.lerp(HALL, smoothstep(31.5, 32.0, t))
	var sit_child := smoothstep(3.8, 5.0, t) * (1.0 - smoothstep(24.7, 25.5, t))
	# Climb onto the front edge from the side. The chair is 0.477 m
	# high and Chibi's seated shorts are 0.25 m above her root.
	child_pos = child_pos.lerp(CHILD_SEAT, sit_child)
	child_pos.y = 0.227 * sit_child + 0.12 * sin(PI * sit_child)
	var child_yaw := lerpf(-0.55, 0.0, smoothstep(2.5, 4.7, t))
	child_yaw = lerpf(child_yaw, PI, smoothstep(24.7, 26.0, t))
	var child_walk := smoothstep(0.0, 0.5, t) * (1.0 - smoothstep(3.7, 4.6, t))
	child_walk += smoothstep(25.2, 25.7, t) * (1.0 - smoothstep(29.0, 30.0, t))
	var adults_leave := smoothstep(25.0, 29.7, t)
	var mum_pos := _path([MUM_SEAT, Vector3(1.35, 0, -5.6), Vector3(1.35, 0, -2.5), Vector3(2.30, 0, -0.85)], adults_leave)
	var dad_pos := _path([DAD_SEAT, Vector3(3.95, 0, -5.7), Vector3(4.12, 0, -2.5), Vector3(3.60, 0, -0.85)], adults_leave)
	var departure := smoothstep(30.7, 32.0, t)
	mum_pos = mum_pos.lerp(Vector3(2.70, 0, 0.75), departure)
	dad_pos = dad_pos.lerp(Vector3(3.08, 0, 1.20), smoothstep(30.9, 32.0, t))
	_mum.visible = t < 31.95
	_dad.visible = t < 32.0
	var adult_yaw := lerpf(PI, 0.0, smoothstep(25.0, 26.2, t))
	var adult_walk := smoothstep(25.4, 25.9, t) * (1.0 - smoothstep(28.8, 29.7, t))
	_place(_mum, mum_pos, adult_yaw, 1.0 - smoothstep(25, 25.8, t), adult_walk, t)
	_place(_dad, dad_pos, adult_yaw, 1.0 - smoothstep(25, 25.8, t), adult_walk, t + 0.22)
	# Three attempts diminish in amplitude. The adults keep their attention on the map.
	var attempt := 0.0
	attempt_count = 0
	for i in 3:
		var at: float = [8.0, 11.7, 15.7][i]
		if t >= at:
			attempt_count = i + 1
		attempt += (1.0 - i * 0.25) * smoothstep(at, at + 0.7, t) * (1.0 - smoothstep(at + 1.7, at + 2.5, t))
	var joke := smoothstep(5.1, 5.8, t) * (1.0 - smoothstep(7.1, 7.7, t))
	var fold_reach := smoothstep(18.0, 18.8, t) * (1.0 - smoothstep(20.3, 21.0, t))
	_place(_child, child_pos, child_yaw, sit_child, child_walk, t, maxf(attempt, fold_reach))
	# Suggest the window with a glance to the side, keeping the reaching
	# hand in front of her shoulder.
	var to_window := smoothstep(8.8, 9.4, t) * (1.0 - smoothstep(9.9, 10.5, t))
	var point := Vector3(2.68, 0.81, -4.91)
	if t < 10.5:
		point = Vector3(3.18, 0.92, -4.78).lerp(Vector3(3.51, 1.00, -4.57), to_window)
	elif t < 15.5:
		point.x += 0.025 * sin((t - 11.7) * 15.0)
	else:
		point = Vector3(2.92, 0.94, -4.55)
	_aim(_child, "hand_r" if t < 10.5 else "hand_l", point, attempt)
	_aim(_child, "hand_r", Vector3(3.30, 0.82, -4.64), joke)
	var corner := _wrapper_fold.global_position + Vector3.UP * (0.02 + 0.04 * smoothstep(18.8, 20.5, t))
	_aim(_child, "hand_r", corner, fold_reach)
	var focus := Vector3(2.58, 1.10, -5.68).lerp(Vector3(3.06, 1.18, -5.68), joke)
	focus = focus.lerp(Vector3(4.2, 1.16, -4.90), to_window)
	focus = focus.lerp(corner, 0.80 * smoothstep(17.55, 18.8, t))
	_seated_chibi.look_at(_rigs[_child], focus, sit_child)
	var play := smoothstep(6.8, 8.2, t) * (1.0 - smoothstep(19.0, 21.0, t))
	var stroke := sin(t * 2.0) * play
	_aim(_mum, "hand_r", TABLE + Vector3(-0.22 + stroke * 0.28, 0.04 + absf(stroke) * 0.34, -0.05), 0.7 * (1.0 - adults_leave))
	_aim(_dad, "hand_l", TABLE + Vector3(0.18 - stroke * 0.27, 0.07 + absf(stroke) * 0.33, -0.05), 0.6 * (1.0 - adults_leave))
	var write := smoothstep(20.6, 21.5, t)
	var ink_progress := clampf((t - 21.4) / 1.6, 0.0, 0.99999) * _ink_segments.size()
	var ink_index := mini(int(ink_progress), _ink_segments.size() - 1)
	var segment := _ink_segments[ink_index]
	var ink_point := Vector2(segment.x, segment.y).lerp(Vector2(segment.z, segment.w), fposmod(ink_progress, 1.0))
	var pen_tip := Vector3(2.499 + ink_point.x, 0.751, -4.95 + ink_point.y)
	var pen_rotation := Basis.from_euler(Vector3(0.7, 0.65, 0))
	var pen_at := pen_tip - pen_rotation * Vector3(0, 0.007, 0.072)
	_pen.position = Vector3(2.32, 0.742, -4.97).lerp(pen_at, write)
	_pen.basis = Basis.IDENTITY.slerp(pen_rotation, write)
	# Lift clear of the ink before the paper starts folding.
	_pen.position = _pen.position.lerp(mum_pos + Vector3(0.18, 0.93, -0.10), smoothstep(23.05, 23.5, t))
	_pen.visible = t < 31.95
	_aim(_mum, "hand_l", _pen.position + _pen.basis * Vector3(0, 0.012, -0.035),
		write)
	var carry_binder := smoothstep(24.8, 25.8, t)
	_binder.position = Vector3(1.83, 0.742, -5.04).lerp(mum_pos + Vector3(-0.19, 0.94, 0), carry_binder)
	_binder.rotation.z = -0.8 * carry_binder
	_phone.transform = _binder.transform * Transform3D(Basis.IDENTITY, Vector3(0, 0.019, 0))
	_keys.position = Vector3(3.27, 0.742, -5.02).lerp(dad_pos + Vector3(0.19, 0.95, -0.08), carry_binder)
	_keys.rotation.x = carry_binder * (1.1 + 0.18 * sin(t * 14))
	_binder.visible = t < 31.95
	_phone.visible = _binder.visible
	_keys.visible = t < 32.0
	_turn(_mum, "head", Vector3.UP, 0.55 * sin(t * 2.0) * (1.0 - adults_leave))
	_turn(_dad, "head", Vector3.UP, -0.55 * sin(t * 2.0) * (1.0 - adults_leave))
	# Mum writes, folds the same sheet, carries it and leaves it inside the door.
	var fold := smoothstep(24.0, 24.7, t)
	var carry := smoothstep(24.7, 29.4, t)
	note_on_door = t >= 29.4
	var base := Vector3(2.40, 0.748, -4.95)
	var carried := base.lerp(mum_pos + Vector3(0.12, 0.99, -0.12), smoothstep(24.7, 25.4, t))
	carried = carried.lerp(DOOR_NOTE, smoothstep(28.5, 29.4, t))
	_opening.stage.close_door(1.0 - smoothstep(30.7, 31.3, t) + smoothstep(31.7, 32.0, t))
	_note.position = carried
	_note.rotation = Vector3(-PI * 0.5 * smoothstep(28.5, 29.4, t), 0, 0)
	if t >= 29.4:
		var hinge: Node3D = _opening.stage.door_hinge
		var on_door := Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), DOOR_NOTE)
		var closed_hinge := Transform3D(Basis.IDENTITY, Vector3(3.59, 0.02, 0))
		_note.global_transform = hinge.global_transform * closed_hinge.affine_inverse() * on_door
	_panels[0].position = Vector3(0.099, 0, 0)
	_panels[1].position = Vector3(0.099, 0, 0)
	_panels[2].position = Vector3(0.198, 0, 0)
	_panels[0].rotation.z = -PI * fold
	_panels[0].position.y = 0.002 * fold
	_panels[2].rotation.z = PI * fold
	_panels[2].position.y = 0.004 * fold
	for i in _drawing.size():
		_drawing[i].visible = t >= 21.4 + 1.6 * float(i) / maxf(1.0, float(_drawing.size()))
	_wrapper_fold.rotation.x = -0.95 * smoothstep(18.8, 20.5, t)
	# Brief affectionate goodbye, with the child remaining in the hall.
	var goodbye := smoothstep(29.4, 30.1, t) * (1.0 - smoothstep(30.7, 31.4, t))
	_seated_chibi.update_face(maxf(joke * 0.85, goodbye * 0.55), maxf(attempt * 0.60, fold_reach * 0.45), t)
	_turn(_mum, "head", Vector3.RIGHT, -0.32 * goodbye)
	_turn(_mum, "spine_02", Vector3.RIGHT, -0.22 * goodbye)
	_aim(_mum, "hand_r", child_pos + Vector3(-0.1, 0.81, 0), goodbye * 0.55)
	_aim(_dad, "hand_r", child_pos + Vector3(0, 0.81, 0), goodbye * 0.9)
	_camera(t)


func _path(points: Array, u: float) -> Vector3:
	var total := 0.0
	for i in range(1, points.size()):
		total += (points[i] as Vector3).distance_to(points[i - 1])
	var d := total * clampf(u, 0, 1)
	for i in range(1, points.size()):
		var a: Vector3 = points[i - 1]
		var b: Vector3 = points[i]
		var length := a.distance_to(b)
		if d <= length and length > 0.0001:
			return a.lerp(b, d / length)
		d -= length
	return points[-1]

func _place(actor: Node3D, pos: Vector3, yaw: float, seated: float, walk: float, t: float,
		lean: float = 0.0) -> void:
	actor.position = pos
	actor.rotation.y = yaw
	var rig: Skeleton3D = _rigs.get(actor)
	if rig == null:
		return
	rig.reset_bone_poses()
	if walk > 0 and WALK.length > 0:
		var sample := fmod(t * 1.3, WALK.length)
		for track in WALK.get_track_count():
			if WALK.track_get_type(track) != Animation.TYPE_ROTATION_3D:
				continue
			var idx := rig.find_bone(str(WALK.track_get_path(track)).get_slice(":", 1))
			if idx >= 0:
				rig.set_bone_pose_rotation(idx, rig.get_bone_pose_rotation(idx).slerp(WALK.rotation_track_interpolate(track, sample), walk))
	if actor == _child:
		_seated_chibi.pose(rig, seated, lean)
		return
	for track in SIT.get_track_count():
		if SIT.track_get_type(track) != Animation.TYPE_ROTATION_3D:
			continue
		var idx := rig.find_bone(str(SIT.track_get_path(track)).get_slice(":", 1))
		if idx >= 0:
			var rest := rig.get_bone_pose_rotation(idx)
			rig.set_bone_pose_rotation(idx, rest.slerp(SIT.rotation_track_interpolate(track, 0), seated))

func _turn(actor: Node3D, bone: String, axis: Vector3, angle: float) -> void:
	var rig: Skeleton3D = _rigs.get(actor)
	if rig == null:
		return
	var idx := rig.find_bone(bone)
	if idx < 0:
		return
	var global_rest := rig.get_bone_global_rest(idx).basis.get_rotation_quaternion()
	rig.set_bone_pose_rotation(idx, rig.get_bone_pose_rotation(idx) * Quaternion((global_rest.inverse() * axis).normalized(), angle))

# Aim the forearm and upper arm toward a visible point on the table or child.
func _aim(actor: Node3D, hand: String, target: Vector3, weight: float) -> void:
	var rig: Skeleton3D = _rigs.get(actor)
	if rig == null or weight <= 0:
		return
	if actor == _child:
		_seated_chibi.reach(rig, hand, target, weight)
		return
	var side := "_r" if hand.ends_with("_r") else "_l"
	var end := rig.find_bone(hand)
	if end < 0:
		return
	var local_target := rig.global_transform.affine_inverse() * target
	for bone in ["upperarm" + side, "lowerarm" + side, "upperarm" + side, "lowerarm" + side]:
		var idx := rig.find_bone(bone)
		if idx < 0:
			continue
		var pose := rig.get_bone_global_pose(idx)
		var origin := pose.origin
		var tip := rig.get_bone_global_pose(end).origin
		var from := (tip - origin).normalized()
		var to := (local_target - origin).normalized()
		if from.length_squared() < 0.5 or to.length_squared() < 0.5:
			continue
		var q := Quaternion(from, to)
		var basis := pose.basis.orthonormalized().get_rotation_quaternion()
		var correction := basis.inverse() * q * basis
		var rotation := rig.get_bone_pose_rotation(idx)
		rig.set_bone_pose_rotation(idx, rotation * Quaternion.IDENTITY.slerp(correction, weight))

func _camera(t: float) -> void:
	var cam: Camera3D = _opening.sequence_camera
	var pos := Vector3(4.55, 1.25, -3.12)
	var focus := Vector3(2.55, 1.03, -4.95)
	cam.fov = 68.0
	if t < 5:
		pos = Vector3(4.55, 1.15, -1.65).lerp(pos, smoothstep(0, 5, t))
	elif t < 8:
		pos = Vector3(2.50, 1.10, -5.21)
		focus = Vector3(3.04, 1.02, -4.30)
		cam.fov = 56.0
	elif t >= 10.5 and t < 15.5:
		# On the second attempt show where her parents' attention went.
		pos = Vector3(0.48, 1.21, -3.76)
		focus = Vector3(2.55, 1.03, -4.95)
	elif t < 20:
		pos = Vector3(3.71, 1.13, -5.22)
		focus = Vector3(3.06, 1.015, -4.30)
		cam.fov = 58.0
	elif t < 24.7:
		pos = Vector3(2.55, 1.28, -4.52)
		focus = TABLE
		cam.fov = 22.0
	elif t < 29.4:
		pos = Vector3(0.65, 1.35, -2.55)
		focus = _mum.position + Vector3.UP * 1.0
	else:
		pos = Vector3(0.80, 1.45, -2.55)
		focus = Vector3(3.0, 1.04, -0.55)
	cam.global_position = pos
	cam.look_at(focus, Vector3.UP)
	cam.near = 0.045
	cam.make_current()

## Keep the very same folded sheet on the moving door after the goodbye.
func attach_brochure_to_door() -> void:
	if not is_instance_valid(_note):
		return
	var hinge: Node3D = _opening.stage.door_hinge
	_note.reparent(hinge, true)

func hide_brochure() -> void:
	if is_instance_valid(_note):
		_note.hide()
