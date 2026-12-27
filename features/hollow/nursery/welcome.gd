extends Node3D
## The morning controller owns the ticket and input suppression. Advance
## after glade._space(). This script never advances the bee's own clock.
const HANDS := preload("res://features/hollow/nursery/offering.gd")
const KIT := preload("res://features/hollow/nursery/leaf_lift.gd")
const BEE := preload("res://features/hollow/meadow/bee.gd")
const BODY := preload("res://features/hollow/meadow/bee_body.gd")
const PLUCK := preload("res://assets/audio/grove/SFX_Grove_FruitScuff.wav")
const STRAIN := preload("res://assets/audio/grove/SFX_Grove_SlingCreak.wav")
const HUM := preload("res://assets/audio/grove/SFX_Grove_BeeBuzz.wav")
const STEP := Vector3(0,0.524,0.581)

var active := false
var verb := &""
var contact := false
var elapsed := 0.0
var tools: KIT
var _garden: Node
var _opening: Node
var _bee: BEE
var _animal: BODY
var _hands: HANDS
var _pivot: Node3D
var _saved := Transform3D.IDENTITY
var _face: Node
var _first := Transform3D.IDENTITY
var _lens: Camera3D
var _eye: Camera3D
var _near := 0.0
var _fov := 0.0
var _home: Node3D
var _source := Vector3.ZERO
var _dest := Vector3.ZERO
var _feet := Vector3.ZERO
var _turn := 0.0
var _call := Vector3.INF
var _door := false
var _wait := 0.0
var _rest := 0.0
var _stroke := 0.0
var _journey := 0.0
var _closing := false
var _accepted := false
var _after := 0.0
var _reverse := 0.0
var _away := 0.0
var _requests := 0
var _pull := 0.0
var _sound: AudioStreamPlayer3D
var _from := Transform3D.IDENTITY


func setup(garden: Node) -> void:
	reset()
	_garden = garden
	_opening = garden.route.opening
	_home = garden.terrain.reed_bank
	_bee = garden.guest
	_pivot = _opening.runner.get_node("AnimationPresenter").visual_pivot
	_face = garden.route.meeting._face
	_eye = _opening.gameplay_camera
	_lens = _opening.sequence_camera
	tools = KIT.new()
	add_child(tools)
	tools.setup()
	if DisplayServer.get_name() != "headless":
		_guest_player()


func _guest_player() -> void:
	_sound = AudioStreamPlayer3D.new()
	_sound.bus = &"SFX"
	_sound.max_distance = 15.0
	_sound.unit_size = 2.0
	add_child(_sound)


func _cue(clip: AudioStream, at: Vector3, pitch: float, volume: float) -> void:
	if is_instance_valid(_sound):
		_sound.position = at
		_sound.stream = clip
		_sound.pitch_scale = pitch
		_sound.volume_db = volume
		_sound.max_db = volume
		_sound.play()


func _stance(focus: Vector3) -> float:
	var forward := _from.basis.z
	var yaw := atan2(forward.x,forward.z)
	var base := atan2(focus.x-_feet.x,focus.z-_feet.z)
	var best := -INF
	var turn := 0.0
	# Offer the leaf beside the bank, leaving room for both the eaves
	# and a separate flight from the leaf to the entrance.
	for choice: float in [-0.73,-1.12,-1.46,-1.74,-1.93]:
		var angle := base+choice
		var point := _feet + Basis(Vector3.UP,angle)*Vector3(0.103,0.54,0.263)
		var door := focus + _home.basis*STEP
		var gap := Vector2(focus.x-point.x,focus.z-point.z).length()
		var clear := minf(0.76,gap)+minf(0.59,point.distance_to(door))-absf(choice)*0.09
		if clear > best:
			best = clear
			turn = angle_difference(yaw,angle)
	return turn


func begin(action: StringName, source: Vector3, destination: Vector3) -> bool:
	if active or action not in [&"brush",&"reeds",&"invite"] or not is_instance_valid(_home) \
			or not source.is_finite() or source.distance_to(_home.position) > 0.036:
		return false
	var moving := action != &"brush"
	var target := destination if moving else source
	if not target.is_finite() or (moving and target.distance_to(source) < 1.0):
		return false
	_feet = to_local(_opening.runner.global_position)
	var range_m := Vector2(target.x-_feet.x,target.z-_feet.z).length()
	if range_m > 1.1001 or absf(target.y-_feet.y) > 0.14 or (moving and range_m < 0.74):
		return false
	_animal = _bee.guest as BODY
	if _bee._call.is_finite() or not is_instance_valid(_animal) or not _garden.terrain.bundles.is_visible_in_tree():
		return false
	if action == &"reeds":
		if _animal.is_visible_in_tree():
			return false
	elif not _animal.is_visible_in_tree() or _bee.sleeping:
		return false
	_source = source
	_dest = target
	_saved = _pivot.transform
	_from = global_transform.affine_inverse() * _pivot.global_transform
	_first = global_transform.affine_inverse() * _eye.global_transform
	_near = _lens.near
	_fov = _lens.fov
	_turn = _stance(target)
	_hands = HANDS.new()
	_hands.active = false
	_hands.meeting = _garden.route.meeting
	_hands.name = "MakeRoom"
	_opening.player_skeleton().add_child(_hands)
	contact = false
	_closing = false
	_accepted = false
	_door = false
	_wait = 0.0
	_rest = 0.0
	_after = 0.0
	_away = 0.0
	_stroke = 0.0
	_journey = 0.0
	_requests = 0
	_pull = 0.0
	_call = Vector3.INF
	elapsed = 0.0
	verb = action
	active = true
	if moving:
		tools.take(_home,source,target,action == &"invite")
		tools.sill.hide()
	_face.set_expression("curious")
	return true


func _request(point: Vector3) -> void:
	_wait = 0.0
	_rest = 0.0
	_call = point
	_requests += 1
	_bee.visit(point)


func _release() -> void:
	# The postmaster may already have taken over the same visitor.
	if is_instance_valid(_bee) and _call.is_finite() and _bee._call == _call:
		_bee.end_visit()
	_call = Vector3.INF


func _perched() -> bool:
	return _call.is_finite() and _bee._call == _call and _bee.mode == &"visit" \
		and _animal.is_visible_in_tree() and _animal.position.distance_to(_call) < 0.009


func _pose(dt: float) -> void:
	var u := clampf(elapsed/0.63,0.0,1.0)
	var yaw := smoothstep(0.04,0.96,u)*(1.0-_away)
	var actor := _from
	actor.basis = Basis(Vector3.UP,yaw*_turn)*_from.basis
	_pivot.global_transform = global_transform*actor
	_opening.adaptive_actor.stage_walk(0.0,dt)
	_hands.step_arc = _turn if u < 1.0 else 0.0
	_hands.step_phase = u
	if _away > 0.0:
		_hands.step_arc = -_turn
		_hands.step_phase = _away
	var hold := smoothstep(0.27,0.86,elapsed)*(1.0-_away)
	var comb := smoothstep(0.38,0.96,_rest)*(1.0-smoothstep(1.96,2.39,_rest)) if verb == &"brush" else 0.0
	var watch := _animal.global_position if verb != &"reeds" else tools.carrier.to_global(Vector3.UP*0.6)
	_hands.offer(watch,hold,comb,_pull,elapsed)
	_face.advance_face(dt)
	tools.tray.visible = verb != &"reeds" and hold > 0.005
	var basis := actor.basis.scaled(Vector3.ONE*maxf(hold,0.001))
	tools.tray.transform = Transform3D(basis,to_local(_hands.left))
	if verb != &"brush":
		tools.pull(to_local(_hands.right),_dest,_pull)


func _load() -> void:
	var onset := 1.79 if verb == &"invite" else 0.89
	if not _closing:
		_journey = clampf((elapsed-onset)/4.23,0.0,1.0)
	elif not _accepted:
		_journey = _reverse*(1.0-smoothstep(0.0,2.59*_reverse,_after)) if _reverse > 0.0 else 0.0
	var strength := smoothstep(0.0,0.57,elapsed)*(1.0-smoothstep(0.94,1.0,_journey))
	if _closing:
		strength *= 1.0-_away
	if not _accepted:
		tools.travel(_journey,strength)
	tools.sill.visible = verb == &"invite" and _journey > 0.84
	tools.sill.scale.z = maxf(0.001,smoothstep(0.84,1.0,_journey))
	_pull = smoothstep(0.36,0.92,elapsed)*strength


func _accept() -> void:
	if not _perched():
		return
	var lean := smoothstep(0.11,0.41,_rest)
	var nod := sin(PI*smoothstep(0.19,0.78,_rest))
	var outward := _from.basis.rotated(Vector3.UP,_turn)
	# The guest offers the dusty shoulder as the plume approaches.
	var turn := smoothstep(0.34,0.98,_rest)*(1.0-smoothstep(1.93,2.34,_rest)) if verb == &"brush" else 0.0
	var face := (outward*Basis(Vector3.UP,-1.06+0.58*turn)) if not _door else _home.basis
	_animal.basis = Basis(Vector3.UP,-0.39).slerp(face.orthonormalized(),lean)
	_animal.pose(0.0,0.0,0.0,nod*0.27,0.53,0.19*lean)
	if verb == &"brush":
		var settle := smoothstep(0.79,1.07,_rest)*(1.0-smoothstep(1.86,2.06,_rest))
		_animal._head.rotation.z -= 0.19*settle
		for i in 2:
			_animal._wings[i].rotation.z *= 1.0-0.49*settle
			if settle > 0.84:
				_animal._eyes[i].hide()
				_animal._lids[i].show()


func _sweep() -> bool:
	var reach := smoothstep(0.58,1.04,_rest)*(1.0-smoothstep(1.98,2.34,_rest))
	var size := smoothstep(0.28,0.66,_rest)*(1.0-smoothstep(2.13,2.45,_rest))
	tools.brush.visible = size > 0.01
	if not tools.brush.visible:
		return false
	# The two strokes pass through the actual pollen on one shoulder.
	# Keep the plume below the root of the near wing and clear of her eye.
	var across := sin((_rest-1.0)*TAU*1.45)
	var at := Vector3(-0.066,0.027+0.009*across,0.038-0.011*across)
	var contact_point := to_local(_animal._breast.to_global(at))
	var hand := to_local(_hands.right)
	var tip := contact_point+_animal.basis*Vector3(-0.043,0.058,0.013)*(1.0-reach)
	var along := tip-hand
	var orient := Basis.looking_at(-along.normalized(),Vector3.UP)
	var extent := clampf(along.length()/KIT.BRISTLES,0.45,1.58)
	tools.brush.transform = Transform3D(orient.scaled_local(Vector3(1,1,extent)*size),hand)
	var end := tools.brush.transform * (Vector3.BACK*KIT.BRISTLES)
	return reach > 0.99 and tools.brush.is_visible_in_tree() and end.distance_to(contact_point) < 0.009 \
			and _lens.current and _lens.is_position_in_frustum(to_global(contact_point))


func _film() -> void:
	# Interpolate around the shared point of interest so a turn through
	# 180 degrees cannot pass through Chibi's head on the way to the hand.
	var across := _from.basis.rotated(Vector3.UP,_turn)
	var hand := tools.tray.transform*KIT.PAD + Vector3.UP*0.084
	var close := smoothstep(0.05,0.88,_rest) if verb == &"brush" else 0.0
	var offset := across*Vector3(-0.91,0.36,0.62)
	var target := hand+Vector3.UP*0.071*(1.0-close)
	var field := 43.0
	if verb == &"brush":
		# Settle beside the saucer. Looking down puts Chibi's fringe
		# directly in front of the brush and the little closed eyes.
		offset = across*Vector3(-0.80,0.17,0.79).lerp(Vector3(-0.56,0.028,0.41),close)
		target += Vector3.UP*0.031*close
	else:
		var seat := _dest+_home.basis*STEP
		var end_view := Vector3(-0.71,0.3,0.91)
		var person := _feet-seat
		person.y = 0.0
		if person.normalized().dot(end_view.normalized()) > 0.68:
			end_view = Vector3(0.32,0.34,1.13) if person.x < -0.4 else Vector3(-1.08,0.36,0.29)
		var span := tools.carrier.position+Vector3.UP*0.71
		# Stay below the dock leaf over the west edge. Open the lens to
		# keep both ends in view as the cradle rises through the grass.
		# The diagonal can be short while the basket is still high above
		# the far bank. Keep the crown and Chibi's boots in the same shot.
		var rise := smoothstep(0.23,1.52,span.y-seat.y)
		var gap := maxf(span.distance_to(seat),3.15 + 1.60*rise)
		var wide := Vector3(-1.19-0.465*gap,0.52+0.113*gap,0.18+0.023*gap)
		wide = wide.rotated(Vector3.UP,0.45*smoothstep(0.45,0.81,_journey))
		var tour := smoothstep(0.22,1.50,elapsed) if verb == &"invite" else 1.0
		var arrive := smoothstep(0.74,1.0,_journey)
		field += 14.5*tour*(1.0-arrive)*smoothstep(1.4,5.9,gap)
		var middle := seat.lerp(span,0.51)
		target = target.lerp(middle.lerp(seat+Vector3.UP*0.092,arrive),tour)
		offset = offset.lerp(wide.lerp(end_view,arrive),tour)
	var frame := smoothstep(0.0,1.02,elapsed)*(1.0-_away)
	var b := _first.basis.orthonormalized().slerp(Basis.looking_at(-offset,Vector3.UP),frame)
	var radius := maxf(0.56,_first.origin.distance_to(_feet+Vector3.UP*0.85))
	var center := (_first.origin-_first.basis.z*radius).lerp(target,frame)
	var local := Transform3D(b,center+b.z*lerpf(radius,offset.length(),frame))
	_lens.global_transform = global_transform*local
	_lens.near = 0.028
	_lens.fov = lerpf(_eye.fov,field,frame)
	if not _lens.current:
		_lens.make_current()


func _seated() -> bool:
	return _journey >= 1.0 and tools.carrier.is_visible_in_tree() \
		and tools.carrier.position.distance_to(_dest) < 0.002 \
		and _garden.terrain.bundles.get_parent() == tools.carrier \
		and _garden.terrain.bundles.is_visible_in_tree()


func _close(ok: bool) -> void:
	if _closing:
		return
	_closing = true
	_reverse = _journey
	_after = 0.0
	_accepted = ok and (verb == &"brush" or _home.position.distance_to(_dest) < 0.005)
	if _accepted and verb != &"brush":
		tools.dock()
	if not _accepted:
		_release()
		tools.brush.hide()
	_face.set_expression("affectionate" if _accepted else "relieved")


func succeed(accepted: bool) -> void:
	if active and contact:
		_close(accepted)


## True on one witnessed frame. A missed appointment returns quietly with
## no contact. The caller must then cancel the still uncommitted ticket.
func advance(delta: float) -> bool:
	if not active or delta <= 0.0 or _opening._is_paused():
		return false
	if not is_instance_valid(_animal) or _bee.guest != _animal or not is_instance_valid(_home):
		finish()
		return false
	var dt := minf(0.10,delta)
	elapsed += dt
	var visitor := verb != &"reeds"
	if not _closing and (elapsed >= 13.6 or (visitor and (not _animal.is_visible_in_tree() \
			or _bee.sleeping or _bee._call != _call))):
		_close(false)
	if _closing:
		_after += dt
		var unwind := 2.59*_reverse if not _accepted else 0.0
		_away = smoothstep(unwind+0.53,unwind+1.47,_after)
		if _after > 0.57 and _call.is_finite():
			# Carry the last accepted heading into the take-off arc.
			_accept()
			_release()
			tools.brush.hide()
	if verb != &"brush":
		var before := _journey
		_load()
		if before <= 0.01 and _journey > 0.01:
			_cue(STRAIN,tools.carrier.position,0.85,-18)
		if before < 1.0 and _journey >= 1.0:
			_cue(PLUCK,_dest,0.82,-17)
	_pose(dt)
	if visitor and not _closing and _requests == 0 and elapsed >= 0.91:
		_request(tools.tray.transform*KIT.PAD)
	if visitor and _call.is_finite():
		if _perched():
			if not _closing and _requests == 1 and _rest == 0.0:
				_cue(HUM,to_local(_animal.global_position),1.11,-25)
			_rest += dt
			_accept()
		else:
			_wait += dt
			if _wait > 5.2:
				_close(false)
	if not _closing and verb == &"invite" and _seated() and not _door and _perched() and _rest > 0.50:
		_door = true
		_request(tools.carrier.transform*STEP)
	_film()
	var observed := false
	if verb == &"brush" and _perched():
		if _sweep():
			if _stroke == 0.0:
				_cue(PLUCK,to_local(_animal.global_position),1.24,-25)
			_stroke += dt
		observed = _stroke > 0.43 and _rest >= 1.79
	elif verb == &"invite":
		observed = _door and _seated() and _perched() and _rest >= 0.47 \
			and _lens.is_position_in_frustum(_animal.global_position)
	elif verb == &"reeds":
		observed = _seated() and _lens.is_position_in_frustum(to_global(_dest+Vector3.UP*0.45))
	if _closing and _away >= 1.0:
		finish()
		return false
	if observed and not contact and not _closing:
		contact = true
		return true
	return false


func finish() -> void:
	if not active:
		return
	active = false
	_release()
	tools.clear()
	if is_instance_valid(_hands):
		_hands.queue_free()
	_hands = null
	if is_instance_valid(_pivot):
		_pivot.transform = _saved
	if is_instance_valid(_face):
		_face.clear_expression_override()
	if is_instance_valid(_lens):
		_lens.near = _near
		_lens.fov = _fov
		if _lens.current and is_instance_valid(_eye) and _eye.is_inside_tree():
			_eye.make_current()
	if is_instance_valid(_sound):
		_sound.stop()
	verb = &""


func reset() -> void:
	finish()
	for node in [tools,_sound]:
		if is_instance_valid(node):
			node.free()
	tools = null
	_sound = null


func _exit_tree() -> void:
	finish()
