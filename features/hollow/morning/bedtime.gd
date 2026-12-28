extends RefCounted
## One rig through the whole night. The motor waits on the safe side of
## the bed. Only the visible root takes the little step onto the mattress.
const LIE := preload("res://assets/characters/animations/clips/IdleToLay.res")
const RISE := preload("res://assets/characters/animations/clips/LayToIdle.res")
var _opening: Node
var _room: Node3D
var _face: Node
var _pivot: Node3D
var _rest: Transform3D
var _start: Transform3D
var _walking := false
var _goggles_removed := false
var _attachments: Array[Node3D] = []

func begin(day: Node) -> void:
	_opening = day.opening
	_room = day.house
	_face = _opening.meeting._face
	_pivot = _opening.runner.get_node("AnimationPresenter").visual_pivot
	_rest = _pivot.transform
	_start = _room.global_transform.affine_inverse() * _pivot.global_transform
	_opening._disable_runner()
	_walking = true
	# Remove the native goggles while sleeping and return them on waking.
	_goggles_removed = _opening.gear.goggles_worn
	if _goggles_removed:
		_opening.gear.set_goggles_visible(false)
	var map: Node3D = _opening.bank._carried_map
	if is_instance_valid(map) and map.visible:
		_attachments.append(map)
		map.hide()

func act(dt: float, beat: StringName, t: float) -> void:
	if not _walking:
		return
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
	var from := _start if beat == &"down" else landing
	var rest: Vector3 = _room.bed.position + Vector3(0, 0.42 + 0.031 * lying, -0.10)
	var pose := from.interpolate_with(Transform3D(Basis.IDENTITY, rest), transfer)
	pose.origin.y = lerpf(from.origin.y, rest.y, sin(transfer * PI * 0.5)) + 0.091 * sin(PI * transfer)
	_pivot.global_transform = _room.global_transform * pose
	_opening.adaptive_actor.stage_walk(sin(transfer * PI) * 1.15, dt)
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
