extends Node3D
## Temporary wordless performance. The opening owns the runner and the handoff.

const S := preload("res://features/act_opening/ride_shapes.gd")
const SOUND := preload("res://features/act_opening/lunch_sound.gd")
const CHIBI := preload("res://features/character/chibi_visual.tscn")
const SeatedChibi := preload("res://features/act_opening/seated_chibi.gd")
const MUM := preload("res://features/act_opening/family/mum.gd")
const DAD := preload("res://features/act_opening/family/dad.gd")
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
const CHILD_SEAT := Vector3(3.05, 0, -4.27)
const BESIDE_CHAIR := Vector3(3.56, 0, -4.23)
const MUM_SEAT := Vector3(2.05, 0, -5.78)
const DAD_SEAT := Vector3(3.05, 0, -5.78)
const HALL := Vector3(3, 0, -1)
const DOOR_NOTE := Vector3(2.91, 1.28, -0.06)
const WRITING := Vector3(2.18, 0.748, -5.12)
const KEYS_REST := Vector3(3.14, 0.742, -5.39)
# The rim and the pad of Dad's little finger, in his palm's local frame.
const KEY_RIM := Vector3(0.003, 0.0051, 0.015)
const KEY_HOOK := Vector3(-0.030211, -0.056395, 0.085774)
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
var mother := MUM.new()
var father := DAD.new()
var _child_rig: Skeleton3D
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
	_child = _make_chibi()
	_mum = mother.mount(self)
	_dad = father.mount(self)
	_props()
	_sound = SOUND.new()
	add_child(_sound)
	_update()

func _make_chibi() -> Node3D:
	var actor := Node3D.new()
	actor.name = "Chibi"
	add_child(actor)
	var model := CHIBI.instantiate() as Node3D
	actor.add_child(model)
	model.rotation.y = PI
	var rigs := model.find_children("*", "Skeleton3D", true, false)
	if not rigs.is_empty():
		_child_rig = rigs[0] as Skeleton3D
	_seated_chibi.setup(actor, model, _child_rig)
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
	_pen = _detail(self, "pen", Vector3(2.18, 0.742, -5.1))
	_binder = _detail(self, "binder", Vector3(1.83, 0.742, -5.04))
	_phone = _detail(self, "phone", Vector3(1.83, 0.761, -5.04))
	_keys = _detail(self, "keys", KEYS_REST)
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
	var adults_leave := smoothstep(25.0, 29.35, t)
	var mum_pos := _path([MUM_SEAT, Vector3(1.35, 0, -5.6), Vector3(1.35, 0, -2.5), Vector3(2.785, 0, -0.435)], adults_leave)
	var dad_pos := _path([DAD_SEAT, Vector3(3.95, 0, -5.7), Vector3(4.12, 0, -2.5), Vector3(3.41, 0, -1.46)], adults_leave)
	# After pinning the note, step clear of the inward swinging door.
	var step_back := smoothstep(29.38, 30.16, t)
	mum_pos += Vector3(-0.50, 0, -0.30) * step_back
	var departure := smoothstep(30.78, 32.0, t)
	var follow := smoothstep(30.99, 32.0, t)
	mum_pos = mum_pos.lerp(Vector3(2.81, 0, 1.24), departure)
	dad_pos = dad_pos.lerp(Vector3(3.06, 0, 0.69), follow)
	_mum.visible = t < 31.95
	_dad.visible = t < 32.0
	var farewell := _beat(t, 29.36, 30.06, 30.7, 31.15)
	var dad_turn := _beat(t, 28.4, 29.71, 30.5, 31.24)
	var fold_in := _beat(t, 19.1, 20.8, 24.6, 25.35)
	mum_pos += Vector3(0.16, 0, 0.23) * fold_in
	var mum_yaw := 0.29 * fold_in - 1.27 * _beat(t, 24.9, 25.5, 25.7, 26.2)
	mum_yaw += 0.62 * _beat(t, 27.4, 28.25, 28.7, 29.15) + 2.58 * farewell + 0.28 * smoothstep(30.76, 31.3, t)
	var dad_yaw := 1.27 * _beat(t, 24.9, 25.45, 25.66, 26.12) - 1.65 * dad_turn
	var adult_walk := _beat(t, 25.32, 25.86, 28.8, 29.35) + _beat(t, 30.68, 31.04, 31.88, 32.0)
	var seat := 1.0 - smoothstep(25.0, 25.72, t)
	mother.place(mum_pos, mum_yaw, 6.23 * adults_leave + 0.58 * step_back + 2.05 * departure,
		maxf(adult_walk, _beat(t, 29.38, 29.6, 29.96, 30.16)), t, seat, 0.80 * fold_in)
	father.place(dad_pos, dad_yaw, 5.57 * adults_leave + 2.18 * follow, adult_walk, t, seat)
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
	_place_child(child_pos, child_yaw, sit_child, child_walk, t, maxf(attempt, fold_reach))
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
	_seated_chibi.reach(_child_rig, "hand_r" if t < 10.5 else "hand_l", point, attempt)
	_seated_chibi.reach(_child_rig, "hand_r", Vector3(3.30, 0.82, -4.64), joke)
	var corner := _wrapper_fold.global_position + Vector3.UP * (0.02 + 0.04 * smoothstep(18.8, 20.5, t))
	_seated_chibi.reach(_child_rig, "hand_r", corner, fold_reach)
	var focus := mother.eyes().lerp(father.eyes(), joke)
	focus = focus.lerp(Vector3(4.2, 1.16, -4.90), to_window)
	focus = focus.lerp(corner, 0.80 * _beat(t, 17.55, 18.8, 20.3, 21.4))
	# Catch Dad's glance before turning to Mum as the door opens.
	var goodbye := _beat(t, 29.1, 29.65, 31.1, 31.6)
	focus = focus.lerp(father.eyes().lerp(mother.eyes(), smoothstep(29.8, 30.42, t)), goodbye)
	_seated_chibi.look_at(_child_rig, focus, maxf(sit_child, goodbye))
	var play := _beat(t, 6.8, 8.2, 19.0, 21.0)
	var stroke := sin(t * 2.0) * play
	# Bring the sheet closer before drawing on it.
	var write := _beat(t, 20.55, 21.39, 23.07, 23.80)
	var base := Vector3(2.40, 0.748, -4.95).lerp(WRITING, smoothstep(19.15, 20.25, t))
	var ink_progress := clampf((t - 21.4) / 1.6, 0.0, 0.99999) * _ink_segments.size()
	var segment := _ink_segments[mini(int(ink_progress), _ink_segments.size() - 1)]
	var ink_point := Vector2(segment.x, segment.y).lerp(Vector2(segment.z, segment.w), fposmod(ink_progress, 1.0))
	var pen_tip := base + Vector3(0.099 + ink_point.x, 0.003, ink_point.y)
	var pen_rotation := Basis.from_euler(Vector3(0.7, 0.65, 0))
	var pen_at := pen_tip - pen_rotation * Vector3(0, 0.007, 0.072)
	_pen.position = Vector3(2.18, 0.742, -5.1).lerp(pen_at, write) + Vector3.UP * (0.057 * sin(PI * write))
	_pen.basis = Basis.IDENTITY.slerp(pen_rotation, write)
	var take := smoothstep(24.74, 25.52, t)
	mother.carry(take)
	var gaze := Vector3(2.6 + 0.35 * stroke, 0.79, -4.87)
	var toward := gaze.lerp(Vector3(3.05, 1.10, -5.6), joke)
	toward = toward.lerp(pen_tip, fold_in).lerp(Vector3(2.95, 1.26, -0.05), smoothstep(24.8, 25.6, t))
	mother.look(to_global(toward.lerp(child_pos + Vector3.UP * 0.92, farewell)), 0.4 + joke * 0.4 + 0.6 * farewell,
		-0.08 * farewell, 0.048 * joke * sin(t * 12.0))
	var dad_gaze := gaze.lerp(Vector3(2.05, 1.1, -5.6), joke).lerp(Vector3(2.95, 1.25, 0), smoothstep(24.7, 26.2, t))
	father.look(to_global(dad_gaze.lerp(child_pos + Vector3.UP * 0.92, dad_turn)), 0.48 + 0.46 * farewell,
		0.09 * farewell, 0.044 * sin(t * 14.0) * joke)
	mother.reach("l", to_global(Vector3(2.34 + stroke * 0.12, 0.89 + absf(stroke) * 0.17, -5.27)), play)
	father.reach("r", to_global(Vector3(2.81 - stroke * 0.12, 0.9 + absf(stroke) * 0.14, -5.34)), play)
	mother.write(_pen.global_transform, _beat(t, 20.03, 20.57, 23.8, 24.1))
	var grab := _beat(t, 24.06, 24.73, 24.78, 25.53)
	mother.reach("r", to_global(Vector3(1.90, 0.80, -5.1)), grab)
	var scoop := smoothstep(24.74, 25.04, t)
	var pick := Vector3(3.18, 0.823, -5.44) + Vector3(0, 0.15, -0.08) * scoop
	father.reach("l", to_global(pick), _beat(t, 24.06, 24.73, 25.04, 25.53))
	_binder.global_transform = global_transform.translated_local(Vector3(1.83, 0.742, -5.04)).interpolate_with(mother.binder(), take)
	_phone.global_transform = global_transform.translated_local(Vector3(1.83, 0.761, -5.04)).interpolate_with(mother.phone(), take)
	var palm := father.socket("l")
	_keys.rotation.x = take * (1.1 + 0.18 * sin(t * 14))
	var hooked := to_local(palm * KEY_HOOK) - _keys.basis * KEY_RIM
	_keys.position = KEYS_REST.lerp(hooked, smoothstep(24.74, 24.79, t)).lerp(
		to_local(palm.origin), smoothstep(24.95, 25.52, t))
	_binder.visible = _mum.visible
	_phone.visible = _mum.visible
	_keys.visible = _dad.visible
	var fold := smoothstep(24.0, 24.7, t)
	note_on_door = t >= 29.4
	var lift := smoothstep(24.7, 25.46, t)
	var stick := smoothstep(28.54, 29.4, t)
	var carried := base.lerp(mum_pos + Basis(Vector3.UP, mum_yaw) * Vector3(0.08, 1.018, 0.28), lift)
	carried = carried.lerp(DOOR_NOTE, stick)
	_opening.stage.close_door(1.0 - smoothstep(30.46, 31.03, t) + smoothstep(31.83, 32.0, t))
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
	# Keep the note in Mum's left hand until it meets the door.
	var edge := _note.to_global(Vector3(0.131, 0.012, 0.05))
	mother.reach("l", edge, _beat(t, 23.92, 24.6, 29.41, 29.81))
	if t > 24.7 and t < 29.4:
		var grip := _beat(t, 24.7, 25.25, 29.13, 29.4)
		_note.global_position += (mother.hand("l") - edge) * grip
	mother.goodbye(farewell)
	father.reach("r", to_global(child_pos + Vector3(0.12, 1.055, 0.011)), farewell)
	_seated_chibi.update_face(maxf(joke * 0.85, farewell * 0.55), maxf(attempt * 0.60, fold_reach * 0.45), t)
	_camera(t)


static func _beat(t: float, a: float, b: float, c: float, d: float) -> float:
	return smoothstep(a, b, t) * (1.0 - smoothstep(c, d, t))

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

func _place_child(pos: Vector3, yaw: float, seated: float, walk: float, t: float,
		lean: float = 0.0) -> void:
	_child.position = pos
	_child.rotation.y = yaw
	var rig := _child_rig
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
	_seated_chibi.pose(rig, seated, lean)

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
		pos = Vector3(2.41, 1.28, -4.52)
		focus = WRITING + Vector3(0.15, 0, 0.055)
		cam.fov = 26.0
	elif t < 29.4:
		pos = Vector3(0.65, 1.35, -2.55)
		focus = _child.position + Vector3.UP * 0.92
	else:
		pos = Vector3(0.80, 1.45, -2.55)
		focus = _child.position + Vector3.UP * 0.92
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
