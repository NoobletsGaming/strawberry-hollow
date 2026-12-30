extends RefCounted
## One rig through the whole night. The motor waits on the safe side of
## the bed. Only the visible root takes the little step onto the mattress.
const LIE := preload("res://assets/characters/animations/clips/IdleToLay.res")
const RISE := preload("res://assets/characters/animations/clips/LayToIdle.res")
const SIT_IN := preload("res://assets/characters/animations/clips/Sitting_Enter.res")
const SIT := preload("res://assets/characters/animations/clips/Sitting_Idle.res")
const PHOTO := preload("res://features/hollow/home/night_photo.gd")
const SEATED := preload("res://features/act_opening/seated_chibi.gd")
const PHOTO_AT := Vector3(-0.48, 0.535, -3.35)
const SEAT_AT := Vector3(-0.87, 0.0, -2.40)
var _opening: Node
var _room: Node3D
var _face: Node
var _pivot: Node3D
var _rest: Transform3D
var _start: Transform3D
var _walking := false
var _goggles_removed := false
var _attachments: Array[Node3D] = []
var _photo: PHOTO
var _look_time := 0.0
var _seat: Transform3D
var _hands := SEATED.new()

func prepare_photo(day: Node, show_keepsake := false) -> void:
	# A cold morning can restore the keepsake without replaying the night.
	if is_instance_valid(_photo):
		return
	var image := day.opening.get("photo_frame") as Texture2D
	if not image:
		return
	_room = day.house
	_photo = PHOTO.new()
	_room.add_child(_photo)
	_photo.build(image)
	_photo.transform = _book_rest()
	_photo.visible = show_keepsake

func _book_rest() -> Transform3D:
	var turn := Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.RIGHT, -PI * 0.5)
	return Transform3D(turn.scaled_local(Vector3.ONE * 0.76), PHOTO_AT)

func _book_held() -> Transform3D:
	# The pages tip towards Chibi as she holds them above her lap.
	var turn := Basis(Vector3.UP, PI * 0.5) * Basis(Vector3.RIGHT, -1.62)
	return Transform3D(turn.scaled_local(Vector3.ONE * 0.76), Vector3(-0.67, 0.50, -2.40))

func begin(day: Node) -> void:
	_opening = day.opening
	_room = day.house
	_face = _opening.meeting._face
	_pivot = _opening.runner.get_node("AnimationPresenter").visual_pivot
	_rest = _pivot.transform
	_start = _room.global_transform.affine_inverse() * _pivot.global_transform
	_seat = Transform3D(Basis(Vector3.UP, PI * 0.5), SEAT_AT)
	_opening._disable_runner()
	_walking = true
	_look_time = 0.0
	if not day.awake:
		prepare_photo(day)
		if is_instance_valid(_photo):
			_look_time = 4.5
	# Remove the native goggles while sleeping and return them on waking.
	_goggles_removed = _opening.gear.goggles_worn
	if _goggles_removed:
		_opening.gear.set_goggles_visible(false)
	var map: Node3D = _opening.bank._carried_map
	if is_instance_valid(map) and map.visible:
		_attachments.append(map)
		map.hide()

func sleep_time(t: float) -> float:
	# The first night includes a pause with the actual picture. Old saves
	# without a picture still have a complete, unhurried sleep transition.
	return maxf(0.0, t - _look_time)

func photo_view(t: float) -> bool:
	if _look_time <= 0.0 or not is_instance_valid(_photo) or t >= _look_time + 0.40:
		return false
	var wide_eye := _room.to_global(Vector3(0.40, 1.25, -1.24))
	var close_eye := _room.to_global(Vector3(0.34, 1.21, -2.82))
	var wide_aim := _room.to_global(Vector3(-0.70, 0.65, -2.40))
	var close_aim := _photo.global_position + _room.global_basis * Vector3(-0.12, 0.15, -0.03)
	var inspect := smoothstep(0.90, 1.78, t) * (1.0 - smoothstep(3.12, 4.15, t))
	var eye := wide_eye.lerp(close_eye, inspect)
	var aim := wide_aim.lerp(close_aim, inspect)
	var camera: Camera3D = _opening.sequence_camera
	var close := Transform3D(Basis.IDENTITY.looking_at(aim - eye, Vector3.UP), eye)
	var side: Vector3 = _room.bedside.position
	var first := _room.to_global(side + Vector3(0.47, 1.54, 2.24))
	var toward := _room.to_global(side + Vector3(-0.33, 0.78, -0.18))
	var wide := Transform3D(Basis.IDENTITY.looking_at(toward - first, Vector3.UP), first)
	var out := smoothstep(_look_time - 0.20, _look_time + 0.40, t)
	camera.global_transform = close.interpolate_with(wide, out)
	camera.fov = lerpf(lerpf(44.0, 39.0, inspect), 44.0, out)
	camera.near = 0.04
	if not camera.current:
		camera.make_current()
	return true

func _read_photo(dt: float, t: float) -> void:
	var transfer := smoothstep(0.02, 0.79, t)
	var pose := _start.interpolate_with(_seat, transfer)
	pose.origin.y += 0.075 * sin(PI * transfer)
	_pivot.global_transform = _room.global_transform * pose
	_opening.adaptive_actor.stage_walk(sin(PI * transfer) * 0.85, dt)
	if t < 0.98:
		_opening.bank._blend_clip(SIT_IN, smoothstep(0.05, 0.32, t), SIT_IN.length * smoothstep(0.0, 0.98, t), true)
	else:
		_opening.bank._blend_clip(SIT, 1.0, fposmod(t - 0.98, SIT.length), true)
	var take := smoothstep(0.56, 1.30, t)
	var put := smoothstep(3.19, 4.35, t)
	var held := _book_held()
	var pocket := Transform3D(held.basis, Vector3(-0.72, 0.45, -2.40))
	var book := pocket.interpolate_with(held, take).interpolate_with(_book_rest(), put)
	book.origin.y += 0.065 * sin(PI * take) + 0.043 * sin(PI * put)
	_photo.transform = book
	_photo.visible = t >= 0.56
	var grip := smoothstep(0.63, 1.18, t) * (1.0 - smoothstep(3.85, 4.42, t))
	var glance := smoothstep(0.63, 1.46, t) * (1.0 - smoothstep(3.45, 4.40, t))
	_opening.bank._turn_bone("spine_01", Vector3.RIGHT, 0.08 * glance)
	_opening.bank._turn_bone("spine_02", Vector3.RIGHT, 0.03 * glance)
	# The right edge of the page is on Chibi's left. Solve at the palms
	# so the fingers support the cover rather than crossing the book.
	_hands.reach(_opening.player_skeleton(), "hand_l", _photo.grip_r.global_position, grip)
	_hands.reach(_opening.player_skeleton(), "hand_r", _photo.grip_l.global_position, grip)
	# The sitting clip already tips the chin toward the lap. Let the head
	# follow the lower page gently while keeping the face in the frame.
	_opening.bank._turn_bone("head", Vector3.RIGHT, 0.04 * glance)
	_face.set_control("Blink", 0.34 * (smoothstep(2.42, 2.58, t) - smoothstep(2.63, 2.85, t)))
	_face.set_control("Happy", 0.15 + 0.38 * glance)
	_face.advance_face(dt)
	_room.tuck(0.0)

func act(dt: float, beat: StringName, t: float) -> void:
	if not _walking:
		return
	if beat == &"down" and _look_time > 0.0:
		if t < _look_time:
			_read_photo(dt, t)
			return
		_photo.transform = _book_rest()
		_photo.show()
		t = sleep_time(t)
	var lying := 1.0
	var cover := 1.0
	var eyes := 1.0
	var transfer := 1.0
	var clip: Animation = LIE
	var sample := LIE.length
	var mix := 1.0
	if beat == &"down":
		transfer = smoothstep(0.02, 0.82, t)
		cover = smoothstep(2.46, 3.56, t)
		sample = clampf(0.48 + t - 0.65, 0.48, LIE.length)
		mix = smoothstep(0.49, 0.85, t)
		lying = smoothstep(1.75, 2.82, sample)
		eyes = 0.57 * (smoothstep(1.48, 1.77, t) - smoothstep(1.93, 2.52, t)) + smoothstep(2.77, 3.54, t)
	elif beat == &"up":
		clip = RISE
		sample = maxf(0.0, t - 0.68)
		lying = 1.0 - smoothstep(0.12, 0.67, sample)
		cover = 1.0 - smoothstep(0.46, 1.30, t)
		eyes = 1.0 - smoothstep(0.08,0.56,t) + 0.48 * (smoothstep(0.65,0.76,t) - smoothstep(0.76,1.0,t))
		transfer = 1.0 - smoothstep(2.05, 2.83, t)
		mix = 1.0 - smoothstep(2.08,2.43,t)
	var landing := Transform3D(Basis.IDENTITY, _room.bedside.position)
	var from := (_seat if _look_time > 0.0 else _start) if beat == &"down" else landing
	var rest: Vector3 = _room.bed.position + Vector3(0, 0.42 + 0.031 * lying, -0.10)
	var pose := from.interpolate_with(Transform3D(Basis.IDENTITY, rest), transfer)
	pose.origin.y = lerpf(from.origin.y, rest.y, sin(transfer * PI * 0.5)) + 0.091 * sin(PI * transfer)
	_pivot.global_transform = _room.global_transform * pose
	_opening.adaptive_actor.stage_walk(sin(transfer * PI) * 1.15, dt)
	if beat == &"down" and _look_time > 0.0 and t < 0.85:
		_opening.bank._blend_clip(SIT, 1.0, 0.0, true)
	_opening.bank._blend_clip(clip, mix, sample, true)
	_opening.bank._turn_bone("spine_01", Vector3.RIGHT, 0.31 * lying)
	_opening.bank._turn_bone("spine_02", Vector3.RIGHT, 0.24 * lying)
	_opening.bank._turn_bone("head", Vector3.UP, 0.13 * lying)
	_face.set_control("Blink", eyes)
	_face.set_control("Happy", 0.12 + 0.25 * (1.0 - eyes))
	_face.advance_face(dt)
	_room.tuck(cover * (1.0 + sin(_opening.elapsed * 2.1) * 0.014))

func release(route: Node, wake: bool) -> void:
	if not _walking:
		return
	_walking = false
	for item in _attachments:
		if is_instance_valid(item):
			item.show()
	_attachments.clear()
	if _goggles_removed:
		_opening.gear.set_goggles_visible(true)
	_goggles_removed = false
	_face.clear_control("Blink")
	_face.clear_control("Happy")
	_pivot.transform = _rest
	_room.tuck(0.0)
	if wake:
		_opening._enable_runner()
		route.day.at_bedside()
