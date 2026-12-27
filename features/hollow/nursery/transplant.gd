extends Node3D
## Short reaching steps only. While the player walks, the live skeleton
## carries the load. The caller owns steering, camera, tickets and rollback.
const HANDS := preload("res://features/hollow/nursery/root_hands.gd")
const SLING := preload("res://features/hollow/nursery/soil_sling.gd")
const PLOT := preload("res://features/hollow/meadow/sites.gd")
const KNEEL := preload("res://assets/characters/animations/clips/PickUp_Kneeling.res")
const MEND := preload("res://assets/characters/animations/clips/Farm_PlantSeed.res")
const IDLE := preload("res://assets/characters/animations/clips/Idle.res")
const LENGTH := {&"lift":2.42, &"place":2.64, &"mend":2.23}
const AT := {&"lift":1.03, &"place":1.27, &"mend":1.22}
const REACH := 1.10

var phase: StringName = &""
var active := false
var contact := false
var progress := 0.0
var elapsed := 0.0
var focus := Vector3.ZERO
var pose := Transform3D.IDENTITY
var bloom: Node3D
var hands: HANDS
var _sling: SLING
var _route: Node
var _pivot: Node3D
var _face: Node
var _saved := Transform3D.IDENTITY
var _from := Transform3D.IDENTITY
var _mark := Transform3D.IDENTITY
var _bed := -1
var _mood := ""
var _clock := 0.0
var _last := Vector3.ZERO
var _stride := 0.0
var _pace := 0.0


func setup(route: Node, sling: SLING) -> void:
	reset()
	_route = route
	_sling = sling
	_pivot = route.opening.runner.get_node("AnimationPresenter").visual_pivot
	_face = route.meeting._face
	hands = HANDS.new()
	hands.name = "RootAndShoot"
	hands.meeting = route.meeting
	hands.active = false
	hands.task = self
	route.opening.player_skeleton().add_child(hands)


func _start(action: StringName, ground: Vector3) -> bool:
	if not is_instance_valid(hands) or not is_instance_valid(_pivot) or not ground.is_finite():
		return false
	var entry := global_transform.affine_inverse() * _pivot.global_transform
	var dir := ground - entry.origin
	if absf(dir.y) > 0.15:
		return false
	dir.y = 0.0
	if dir.length() > REACH + 0.0001:
		return false
	if dir.length() < 0.01:
		dir = entry.basis.z
		dir.y = 0.0
	dir = dir.normalized()
	_saved = _pivot.transform
	_from = entry
	_mark = Transform3D(Basis.looking_at(-dir,Vector3.UP),ground - dir * 0.396)
	_mark.origin.y = entry.origin.y
	_last = entry.origin
	focus = ground
	active = true
	contact = false
	progress = 0.0
	elapsed = 0.0
	phase = action
	hands.active = false
	_pose_face("determined" if action == &"place" else "curious")
	return true


func begin_lift(plant: Node3D, ground: Vector3) -> bool:
	if active or not is_instance_valid(plant) or not _start(&"lift",ground):
		return false
	bloom = plant
	pose = Transform3D(_mark.basis,focus + Vector3.UP*PLOT.DIRT)
	_clock = 0.0
	_stride = 0.0
	_pace = 0.0
	return true


func begin_place(ground: Vector3) -> bool:
	return phase == &"carry" and is_instance_valid(bloom) and _start(&"place",ground)


func begin_mend(mark: int, ground: Vector3) -> bool:
	if active or mark < 0 or mark >= 6 or not _start(&"mend",ground):
		return false
	_bed = mark
	return true


func _pose_face(mood: String) -> void:
	if _mood == mood or not is_instance_valid(_face):
		return
	_mood = mood
	if mood.is_empty():
		_face.clear_expression_override()
	else:
		_face.set_expression(mood)


func _walk(delta: float, t: float, down: float) -> void:
	# Step up to the rim, then retrace that single step before handing
	# the real runner back. Neither collision body nor camera is displaced.
	var home := float(LENGTH[phase])
	var in_step := smoothstep(0.0,0.50,t)
	var out_step := smoothstep(home-0.51,home,t)
	var move := in_step - out_step
	var frame := _from.interpolate_with(_mark,move)
	var gap := _from.origin.distance_to(_mark.origin)
	var turn := angle_difference(_from.basis.get_euler().y,_mark.basis.get_euler().y)
	var foot := sin(PI*move) * smoothstep(0.01,0.16,gap)
	frame.origin.y += foot * 0.019
	_pivot.global_transform = global_transform * frame
	var actor: Node = _route.opening.adaptive_actor
	var speed := gap * foot * 3.10
	actor.stage_walk(speed,delta)
	if speed > 0.08:
		_route.opening.bank._blend_clip(IDLE,1.0-smoothstep(0.085,0.55,speed),0.0,false)
	hands.step_arc = 0.0
	if gap < 0.14 and absf(turn) > 0.04 and move > 0.0 and move < 1.0:
		hands.step_arc = turn if out_step == 0.0 else -turn
		hands.step_phase = clampf(t/0.5 if out_step == 0.0 else (t-home+0.51)/0.51,0.0,1.0)
	var clip := MEND if phase == &"mend" else KNEEL
	_route.opening.bank._blend_clip(clip,0.075*down,clip.length*(0.21+0.26*down),false)
	_face.advance_face(delta)


func _balance(delta: float) -> void:
	var feet := to_local(_pivot.global_position)
	var gap := feet - _last
	var stride := minf(0.095,Vector2(gap.x,gap.z).length())
	_last = feet
	_stride += stride * 7.72
	_pace = lerpf(_pace,clampf(stride / maxf(0.001,delta*1.36),0.0,1.0),1.0-exp(-9.0*delta))
	var high := 0.0
	if is_instance_valid(bloom):
		high = smoothstep(0.26,0.67,bloom.crown_global().y - bloom.global_position.y)
	hands.tall = high
	hands.rock = _pace * sin(_stride)
	hands.breath = 0.012*sin(_clock*3.26)
	hands.peek = high * (0.26 + 0.74*sin(PI*smoothstep(0.15,2.88,fposmod(elapsed,4.6)))) if phase == &"carry" else 0.26*high


# A tall flower brushes the outside of a sleeve as Chibi leans across
# the rim. Guide the stem, never the root or the two solved hands.
func clear_cheek(plant: Node3D) -> Vector3:
	if not active or plant != bloom or not is_instance_valid(hands):
		return Vector3.ZERO
	var height := smoothstep(1.54,3.28,plant.maturity)
	if height < 0.001:
		return Vector3.ZERO
	var walk := phase == &"carry"
	var bend := hands.down if not walk else 0.0
	var side := (0.49+0.025*hands.rock) * hands.load_share
	var ahead := 0.23*hands.load_share + 0.63 * bend
	var along := _pivot.global_basis.z
	along.y = 0.0
	along = along.normalized()
	return height*(along*ahead + Vector3.UP.cross(along)*side)


func _show(frame: Transform3D, lift: float) -> void:
	pose = global_transform.affine_inverse() * frame
	_sling.carry(bloom,pose,lift)


## Call once per update, including the player-steered carry. True once at
## hands closed / planted / pressed. Never commits a world change itself.
func act(delta: float) -> bool:
	if not active or delta <= 0.0 or _route.opening._is_paused():
		return false
	if phase != &"mend" and not is_instance_valid(bloom):
		finish()
		return false
	_clock += delta
	elapsed += delta
	if phase == &"carry":
		_balance(delta)
		return false
	var t := elapsed
	progress = minf(1.0,t/float(LENGTH[phase]))
	var hit := not contact and t >= float(AT[phase])
	contact = contact or hit
	var lift := phase == &"lift"
	var mend := phase == &"mend"
	var drop := smoothstep(0.43,1.0 if lift else 1.25,t)
	var up := smoothstep(1.12,1.86,t) if lift else smoothstep(1.69,2.15,t)
	if mend:
		drop = smoothstep(0.44,0.99,t)
		up = smoothstep(1.36,1.79,t)
	hands.down = drop - up
	hands.hold = smoothstep(0.56,1.025,t) if lift else 1.0-smoothstep(1.31,1.57,t)
	hands.load_share = up if lift else 1.0-drop
	hands.press = smoothstep(1.34,1.56,t) * (1.0-smoothstep(1.74,2.12,t)) if not lift else 0.0
	hands.beat = (t-1.55)*15.2
	if mend:
		hands.load_share = 0.0
		hands.hold = 0.0
		# Close around the cord before the wrist loads it. Patting down
		# the earth still meets the ground at the bottom of the bend.
		var touch := smoothstep(0.34,0.73,t) if hands.draw_cord else smoothstep(0.56,1.0,t)
		hands.press = touch * (1.0-smoothstep(1.36,1.74,t))
		hands.beat = (t-1.05)*13.4
		if not contact or hit:
			_sling.tend(_bed,smoothstep(0.74,1.25,t))
	_walk(delta,t,hands.down)
	_balance(delta)
	hands.work = to_global(focus + Vector3.UP * PLOT.DIRT)
	hands.solve()
	if hit:
		_pose_face("determined" if lift else "relieved")
	if progress >= 1.0:
		if lift:
			_pivot.transform = _saved
			phase = &"carry"
			progress = 0.0
			elapsed = 0.0
			contact = false
			hands.active = true
		else:
			finish()
	return hit


## Caller restores the bloom to its authoritative bed after cancellation.
func finish() -> void:
	if is_instance_valid(hands):
		hands.active = false
	if active and phase != &"carry" and is_instance_valid(_pivot):
		_pivot.transform = _saved
	if is_instance_valid(_sling):
		_sling.release()
	_pose_face("")
	phase = &""
	active = false
	bloom = null
	_bed = -1


func reset() -> void:
	finish()
	if is_instance_valid(hands):
		hands.task = null
		hands.queue_free()
	hands = null


func _exit_tree() -> void:
	reset()
