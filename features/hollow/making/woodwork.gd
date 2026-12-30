extends Node3D
## One ordinary span, within the existing crossing. The meadow owns the
## materials, the saved design, the knots and any work Chibi entrusts.
const BRIDGE := preload("res://features/hollow/making/woven_bridge.gd")
const TEAM := preload("res://features/hollow/making/bank_hand.gd")
const WOOD := preload("res://features/hollow/making/timber.gd")
const MODEL := preload("res://features/hollow/making/pattern.gd")
const HANDS := preload("res://features/hollow/nursery/transplant.gd")
const CHOICES := preload("res://features/hollow/moss/choices.gd")
const WORK := preload("res://features/hollow/making/workshop.gd")
const FLAX := preload("res://features/hollow/moss/labour/thread.gd")
var _cord: FLAX
const HEAP := WOOD.HEAP
const BANK := BRIDGE.HOME
const REACH := 1.03
const LOOSE := HEAP + Vector3(-0.56,0.0,0.15)
const LOAD_SPEED := 1.94
var bridge := BRIDGE.new()
var hand := TEAM.new()
var timber := WOOD.new()
var plan := MODEL.new()
var motion := HANDS.new()
var card := CHOICES.new()
var workshop: WORK
var opening: Node
var phase := &""
var spot := &""
var active := false
var invited := false
var _day: Node
var _route: Node
var _garden: Node
var _held := 0
var _piece := -1
var _both := false
var _locked := false
var _sealed := false
var _found_hazel := false
var _cap := false
var _old_limit := INF
var _old_retry := true
var _guarding := false
var _actor_visible := true
var _clock := 0.0
var _armed := false
var _say := ""
var _time := 0.0
var _rustle := 0.0
var _lost := false
var _current: Array = []
var _aim := Vector3.ZERO
var _angle := 0.0
var _near := 0.0
var _previous := Transform3D.IDENTITY
var _from_fov := 0.0


func setup(day: Node, restored: bool) -> void:
	_day = day
	_route = day.route
	opening = day.opening
	_garden = day.garden
	workshop = _garden.sim.making
	bridge.name = "TheWovenWay"
	add_child(bridge)
	bridge.setup()
	bridge.creak.connect(_creak)
	hand.setup(day,bridge,restored)
	timber.name = "CutHazel"
	add_child(timber)
	timber.setup()
	add_child(motion)
	motion.setup(_route,timber)
	timber.bind_work(self)
	add_child(plan)
	plan.setup(self,bridge,WOOD.MODEL)
	plan.packed.connect(_lift)
	plan.closed.connect(_close_page)
	add_child(card)
	card.setup(opening,_route.story._mode)
	card.chose.connect(_choose)
	Input.joy_connection_changed.connect(_pad_changed)
	var state := workshop.state()
	_sync(state)
	timber.advance(0.0,_route,state,false,false)


func _sync(state: Dictionary) -> void:
	var read := [] if state.is_empty() else [state.supplied,state.deck,state.lacing,state.placed,state.knots]
	if read != _current:
		if state.is_empty() or state.supplied:
			plan.forget()
		_current = read.duplicate(true)
		bridge.sync(state)
		_route.traversal.bridge_ready = bridge.walkable


func _creak(at: Vector3, strength: float) -> void:
	if at.distance_to(_route.traversal.local_feet) < 7.5:
		_route.sounds.cue(&"vine",lerpf(1.14,0.73,clampf(strength,0.0,1.0)))


func turn_page(which: int) -> void:
	if _rustle <= 0.0:
		_route.sounds.cue(&"fold",1.06+0.05*which,-15.0)
		_rustle = 0.44


func _no_retry(guard: bool) -> void:
	if guard == _guarding:
		return
	_guarding = guard
	if guard:
		_old_retry = _route.traversal.retry_enabled
		_route.traversal.retry_enabled = false
	else:
		_route.traversal.retry_enabled = _old_retry


func _player(hold: bool) -> void:
	if hold == _locked:
		return
	_locked = hold
	_no_retry(hold or _held != 0)
	if hold:
		_actor_visible = opening.runner.visible
		_previous = opening.gameplay_camera.global_transform
		_from_fov = opening.gameplay_camera.fov
		_near = opening.sequence_camera.near
		_angle = opening.sequence_camera.fov
		opening._disable_runner()
	else:
		opening.runner.visible = _actor_visible
		opening.sequence_camera.fov = _angle
		opening.sequence_camera.near = _near
		opening._enable_runner()
		opening.adaptive_actor.player.refresh_camera_target()
		opening.gameplay_camera.make_current()


func _camera(at: Vector3, offset: Vector3, angle: float, blend: float) -> void:
	var eye := Transform3D(Basis.looking_at(-offset,Vector3.UP),to_global(at+offset))
	var lens: Camera3D = opening.sequence_camera
	lens.near = 0.016
	lens.fov = lerpf(_from_fov,angle,blend)
	lens.global_transform = _previous.interpolate_with(eye,blend)
	if not lens.current:
		lens.make_current()


func _begin_book() -> void:
	if not plan.start(card._mode):
		return
	_player(true)
	opening.runner.hide()
	phase = &"plan"
	_camera(WOOD.MODEL,Vector3(0.0,1.31,0.82),39.0,1.0)
	timber.load_up.hide()
	turn_page(1)


func _leave_book() -> void:
	plan.finish()
	bridge.sync(workshop.state())
	timber.put_back()
	_player(false)
	phase = &""


func _close_page() -> void:
	_leave_book()
	turn_page(0)


func _lift(ticket: int) -> void:
	_leave_book()
	_held = ticket
	if _route.traversal.local_feet.distance_to(HEAP) > REACH:
		_drop()
		return
	_player(true)
	timber.reeds.visible = plan.deck.has(1)
	if motion.begin_lift(timber.load_up,HEAP):
		phase = &"lift"
	else:
		_drop()


func _uncap() -> void:
	var runner = opening.runner
	if _cap and is_instance_valid(runner) and runner.get_external_speed_cap() == LOAD_SPEED:
		runner.set_external_speed_cap(_old_limit)
	_cap = false


func _physics_process(_delta: float) -> void:
	if not is_instance_valid(opening):
		return
	var runner = opening.runner
	# Keep the existing step() taps for Briar and the bridge's response.
	# Only a grounded walk by Chibi can bring a leaf home.
	if bridge.walkable and not opening._is_paused() and not _day.away:
		var walking: bool = phase == &"" and _day.beat == &"morning" and runner.is_on_floor() \
			and not runner.is_external_control_active() and not _route.traversal.stations.has_active_station() \
			and opening.adaptive_actor.player._controls_enabled
		bridge.windfall.foot(bridge.to_local(runner.global_position),walking)
	if phase == &"carry" and runner.is_on_floor() and not runner.is_external_control_active() \
			and runner.get_external_speed_cap() >= LOAD_SPEED:
		if not _cap or runner.get_external_speed_cap() != LOAD_SPEED:
			_old_limit = runner.get_external_speed_cap()
			_cap = runner.set_external_speed_cap(LOAD_SPEED)
	else:
		_uncap()


# Keep both paths along the shelf open. A fall, swing takeover or a
# return to the nursery gives the unpaid bundle back to the pile.
func _on_path() -> bool:
	var feet: Vector3 = _route.traversal.local_feet
	if opening.runner.is_external_control_active() or feet.y < 2.04:
		return false
	if feet.x < -4.95 or feet.x > 10.38 or feet.z < -34.48:
		return false
	return feet.z <= (-30.98 if feet.x > 4.88 else -26.75)


func _next_anchor(state: Dictionary) -> Vector3:
	if not state.supplied or state.placed < 4:
		return BANK
	var knot := BRIDGE.KNOT_L if state.knots == 0 else BRIDGE.KNOT_R
	return Vector3(knot.x,BANK.y,knot.z-0.09)


func _where(state: Dictionary) -> StringName:
	if state.is_empty() or not _route.traversal.grounded:
		return &""
	var feet: Vector3 = _route.traversal.local_feet
	if feet.z < -27.0 and (feet.distance_to(BANK) <= REACH or feet.distance_to(_next_anchor(state)) <= REACH):
		return &"bank"
	if feet.distance_to(HEAP) <= REACH or feet.distance_to(LOOSE) <= REACH:
		return &"wood"
	if hand.available() and not hand.away and is_instance_valid(hand.actor) \
			and feet.distance_to(to_local(hand.actor.global_position)) < 1.42:
		return &"teacher"
	return &""


func _message(line: String) -> void:
	_say = line
	_time = 2.65


func _drop() -> void:
	if phase in [&"carry",&"set"]:
		bridge.carry_loops(false)
	if phase == &"plan":
		_leave_book()
	if _held:
		workshop.cancel(_held)
	_held = 0
	if phase == &"work":
		bridge.work(-1,0.0)
	_uncap()
	if is_instance_valid(_cord):
		_cord.hide()
	if is_instance_valid(motion.hands):
		motion.hands.draw_cord = false
	motion.finish()
	timber.put_back()
	_player(false)
	_no_retry(false)
	phase = &""
	_sealed = false
	_piece = -1
	_both = false
	_lost = false
	_hide_card()


func _hide_card() -> void:
	spot = &""
	_armed = false
	active = phase != &""
	card.clear()


func _offer(dt: float, target: StringName, one: String, two: String, say: String) -> void:
	spot = target
	active = true
	card.ask(dt,target,one,two,_say if _time > 0.0 else say)
	_armed = card.armed


func _prompt(dt: float, state: Dictionary) -> void:
	var where := _where(state)
	if phase == &"carry":
		var here := where == &"bank"
		_offer(dt,&"delivery","Set down" if here else "","Put back","" if here else "To the two gold rings beside the vine.")
		return
	if where == &"teacher" and (not state.learned or state.capacity == 2 or opening.thoughts != null):
		var news := "Where’s Pip?" if opening.thoughts != null else ""
		if not state.learned:
			_offer(dt,where,"Ask Briar",news,"Briar   ·   See that bend in the hazel?")
		elif state.capacity > 2:
			_offer(dt,where,"",news,"")
		elif state.cord > 0:
			_offer(dt,where,"Widen satchel",news,"A seam and one length of cord.")
		else:
			_offer(dt,where,"",news,"Briar   ·   One cord will widen that pocket.")
	elif where == &"wood" and (not state.supplied or state.capacity == 2):
		var feet: Vector3 = _route.traversal.local_feet
		_found_hazel = true
		var free: bool = state.cord < state.capacity
		var cut: bool = state.ready and free and feet.distance_to(LOOSE) <= REACH
		var plan_now: bool = state.learned and not state.supplied and feet.distance_to(HEAP) <= REACH
		var stock := "%d of %d cords" % [state.cord,state.capacity]
		if state.ready and free and not cut:
			stock = "There’s a loose end on the left."
		elif state.learned and not state.supplied and not plan_now:
			stock = "Closer to the cut hazel."
		elif not state.learned:
			stock = "Briar’s by the moss nest." if hand.available() and not hand.away else "Briar might know what to make."
		elif not state.ready and state.cord < state.capacity:
			stock += "   ·   a fresh strand is unfurling."
		_offer(dt,where,"Take cord" if cut else "","Plan a bridge" if plan_now else "",stock)
	# You can see the pale bark from the path. Touching anything still
	# requires walking up to the bundle or the loose end.
	elif where == &"" and not _found_hazel and not state.supplied and _route.traversal.grounded \
			and _route.traversal.local_feet.distance_to(HEAP) < 2.56:
		var hint := "There’s the cut hazel." if state.learned else "Someone’s been cutting hazel."
		spot = &""
		_armed = false
		active = false
		card.ask(dt,&"by_hazel","","",hint)
	elif where == &"bank" and not state.complete:
		if not state.supplied:
			_offer(dt,where,"","","Hazel, between the Tree and the nest." if state.learned else "A long step home.")
		elif state.delegated:
			_offer(dt,where,"","","Briar’s working on it.")
		elif _route.traversal.local_feet.distance_to(_next_anchor(state)) > REACH:
			_offer(dt,where,"","","A little closer to the loose loop.")
		elif invited and hand.ready:
			_offer(dt,where,"Together","Finish for me","Briar   ·   Hold the end?")
		elif invited:
			_offer(dt,where,"","","Briar’s coming. I’ll hold this end.")
		else:
			var label := "Set a panel" if state.placed < 4 else "Tie a loop"
			_offer(dt,where,label,"Ask Briar" if hand.available() else "","")
	elif _time > 0.0 and not _say.is_empty():
		# A load can be returned while Chibi is far from any offer.
		# Leave both hands free and show the answer for its full duration.
		spot = &""
		_armed = false
		active = false
		card.ask(dt,&"wood_notice","","",_say)
	else:
		_hide_card()


func _choose(first: bool) -> void:
	# The card clears itself on a validated release before emitting.
	if _lost or _day.away or not _armed or not active or opening._is_paused() or _day.beat != &"morning" \
			or _garden.sim.pending or not _garden.sim._owns():
		return
	_armed = false
	if (card.first if first else card.second).is_empty():
		return
	var state := workshop.state()
	var where := _where(state)
	var feet: Vector3 = _route.traversal.local_feet
	if spot == &"delivery" and phase == &"carry":
		card.clear()
		if not first:
			_drop()
			_message("I left the hazel by the path.")
		elif where == &"bank" and workshop.carrying() and motion.begin_place(BANK):
			_uncap()
			_player(true)
			phase = &"set"
		return
	if phase != &"" or where != spot:
		return
	var reply := card.second
	card.clear()
	match where:
		&"teacher":
			if not first:
				if opening.thoughts:
					_message(opening.thoughts.field.ask_briar())
					_time = 4.5
				return
			# The same friend Chibi helped now returns the favour. Make
			# space to see both faces without moving either actor.
			_aim = to_local(hand.actor.global_position)
			if not state.learned:
				_player(true)
				phase = &"lesson"
				_clock = 0.0
				_route.voice.play(&"question",0.86,-22)
			elif state.capacity == 2 and state.cord > 0:
				var d := _aim-feet
				d.y = 0.0
				_stroke(&"sew",feet+d.normalized()*0.39)
		&"wood":
			if first and state.ready and state.cord < state.capacity:
				if feet.distance_to(LOOSE) <= REACH:
					_stroke(&"cord",LOOSE)
				else:
					_message("The loose end’s on the left.")
			elif not first and state.learned and not state.supplied and feet.distance_to(HEAP) <= REACH:
				_begin_book()
		&"bank":
			if not state.supplied or state.complete or state.delegated:
				return
			if first:
				var shared := invited and hand.ready and hand.available() and card.first == "Together"
				if invited and not shared:
					invited = false
				var to := _next_anchor(state)
				if feet.distance_to(to) > REACH:
					_message("A little closer to the cord.")
					return
				_piece = state.next_piece
				_both = shared
				_stroke(&"work",to)
			elif invited and reply == "Finish for me" and hand.available() and hand.ready:
				if workshop.delegate():
					_message("Briar   ·   I’ve got it.")
					invited = false
					_route.voice.play(&"answer",0.87,-22)
			elif reply == "Ask Briar" and not invited and hand.available():
				invited = true
				_route.voice.play(&"question",1.12,-22)


func _stroke(verb: StringName, at: Vector3) -> void:
	_aim = at
	if not motion.begin_mend(0,at):
		_drop()
		return
	motion.hands.draw_cord = verb == &"work"
	_player(true)
	phase = verb
	_clock = 0.0
	_sealed = false


func _lesson(delta: float) -> void:
	_clock += delta
	var feet: Vector3 = _route.traversal.local_feet
	var face := _aim-feet
	face.y = 0.0
	if face.length_squared() < 0.0001:
		face = Vector3.RIGHT
	var side := face.normalized().cross(Vector3.UP)
	if side.z < 0.0:
		side = -side
	var t := smoothstep(0.0,0.45,_clock)*(1.0-smoothstep(2.61,3.14,_clock))
	_camera((feet+_aim)*0.5+Vector3.UP*0.56,side*2.07+Vector3.UP*0.31,42.0,t)
	if not _sealed and _clock >= 0.90:
		_sealed = true
		if not hand.available() or not workshop.learn():
			_drop()
			return
		_route.voice.play(&"answer",0.87,-21.0)
		_route.sounds.rustle(opening.bank,hand.actor.global_position)
	if _sealed:
		card.ask(delta,&"hazel_lesson","","","Briar   ·   Four panels. Then tie both ends.")
	if _clock >= 3.14:
		_drop()
		_message("Cut hazel, halfway to the Tree.")


func _seal() -> void:
	_sealed = true
	var ok := false
	match phase:
		&"set":
			bridge.carry_loops(false)
			ok = workshop.deliver(_held)
			_held = 0
			if ok:
				timber.load_up.hide()
		&"work":
			if not _both or (hand.available() and hand.ready and invited):
				ok = workshop.place(_piece,_both)
		&"sew":
			ok = workshop.upgrade()
			if ok:
				_message("Room for four cords.")
		&"cord":
			ok = workshop.gather()
			if ok:
				_message("One more coil.")
	if not ok:
		_drop()
		_message("It can wait.")
		return
	var made := workshop.state()
	_sync(made)
	if phase == &"work" and _piece >= 4:
		_route.sounds.cue(&"vine",1.07 if _piece == 4 else 0.93,-11.0)
	elif phase == &"set":
		_route.sounds.cue(&"vine",0.76,-9.0)
	elif phase == &"work" and not made.is_empty():
		if made.deck[_piece] == 1:
			_route.sounds.cue(&"fold",0.86,-9.0)
		else:
			_route.voice.play(&"reed",0.76+0.046*_piece,-19.0)
	elif phase == &"sew":
		_route.sounds.cue(&"vine",1.27,-14.0)
	elif phase == &"cord":
		_route.sounds.cue(&"fold",1.18,-11.0)


func _act(delta: float) -> void:
	if phase == &"plan":
		plan.advance(delta)
		return
	if phase == &"lesson":
		_lesson(delta)
		return
	if phase == &"carry":
		if not _on_path():
			_drop()
			_message("The hazel’s safe by the path.")
			return
		motion.act(delta)
		if not motion.active or not workshop.carrying():
			_drop()
		return
	if phase == &"":
		return
	_clock += delta
	if motion.act(delta):
		if phase == &"lift":
			_route.sounds.cue(&"vine",0.90,-12.0)
		elif not _sealed:
			_seal()
	if phase == &"set" and not _sealed:
		bridge.carry_loops(true,smoothstep(0.52,1.21,motion.elapsed))
	if not motion.active:
		_drop()
	elif motion.phase == &"carry":
		_player(false)
		phase = &"carry"
		bridge.carry_loops(true)
	elif phase in [&"work",&"cord",&"sew"]:
		var t := smoothstep(0.0,0.49,motion.elapsed)*(1.0-smoothstep(1.62,2.22,motion.elapsed))
		if phase == &"work" and _piece < 4:
			var center := BANK.lerp(BRIDGE.anchor(_piece),0.474)+Vector3.FORWARD*0.17
			var reach := BANK.distance_to(center)
			# Follow the line from her hand to the new surface as it opens.
			var eye := Vector3(-1.61-reach*0.85,1.03+reach*0.64,0.83+reach*0.24)
			var rise := 0.49 * smoothstep(0.56,1.52,motion.elapsed)
			eye = eye.rotated(eye.cross(Vector3.UP).normalized(),rise)
			_camera(center+Vector3.UP*0.17,eye,48.0,t)
		elif phase == &"work":
			# Chibi holds the loose end with the same hand at either peg.
			var cord_side := motion._mark.basis * Vector3(-1.27,0.125,0.07)
			_camera(_aim+Vector3.UP*0.226,cord_side,40.0,t)
		elif phase == &"sew":
			# Stay low on the sewing hand's side. Arc around Chibi on the way in and out.
			var facing := motion._mark.basis
			var seam := _aim + facing*Vector3(0.035,0.132,-0.12)
			var eye := facing*Vector3(0.82,0.32,-0.30)
			var radius := _previous.origin.distance_to(to_global(motion._mark.origin+Vector3.UP*0.6))
			var start := to_local(_previous.origin-_previous.basis.z*radius)
			var turn := _previous.basis.slerp(Basis.looking_at(-eye,Vector3.UP),t)
			_camera(start.lerp(seam,t),turn.z*lerpf(radius,eye.length(),t),lerpf(_from_fov,39.0,t),1.0)
		else:
			_camera(_aim+Vector3.UP*0.19,Vector3(-0.54,0.62,1.22),42.0,t)


func _draw_cord() -> void:
	if phase != &"work" or _piece < 0 or _piece > 5 or not motion.active:
		if is_instance_valid(_cord):
			_cord.hide()
		return
	var reach := smoothstep(0.56,0.77,motion.elapsed)*(1.0-smoothstep(1.28,1.56,motion.elapsed))
	if reach <= 0.01:
		if is_instance_valid(_cord):
			_cord.hide()
		return
	var rig: Skeleton3D = motion.hands.get_skeleton()
	if not is_instance_valid(rig):
		return
	var wrist := rig.get_bone_global_pose(rig.find_bone("hand_r"))
	var palm: Transform3D = motion.hands._palm(rig,"_r")
	var grip := rig.to_global((wrist*palm).origin)
	# On a shared turn Briar holds the opposite edge. Both lines follow
	# their own moving corner as the unfinished panel rolls into place.
	var guide := bridge.to_global(BRIDGE.KNOT_R if _piece == 5 else BRIDGE.KNOT_L)
	var corner := guide + Vector3.UP*0.044
	if _piece < 4:
		var bay: Node3D = bridge._bays[_piece]
		if bay.visible:
			corner = bay.to_global(Vector3(-0.40,0.064,BRIDGE.BAY*0.49))
	if not is_instance_valid(_cord):
		_cord = FLAX.new()
		_cord.name = "ChibisTurn"
		add_child(_cord)
	var taut := smoothstep(0.48,1.18,motion.elapsed)
	var curve := Vector3(-0.028,lerpf(0.099,0.028,taut),0.0)
	_cord.draw_end(grip,corner,curve,1.66*reach)


func advance(delta: float) -> void:
	if delta <= 0.0 or opening._is_paused():
		return
	_time -= delta
	_rustle = maxf(0.0,_rustle-delta)
	var feet: Vector3 = _route.traversal.local_feet
	var state := workshop.state()
	var free: bool = not _day.away and _day.beat == &"morning" and not state.is_empty() and not _garden.sim.pending \
		and not _garden.hands.active and not _garden.watching and _garden.tending.phase == &"" \
		and not _day.reply.visible and not _day.rounds.active and not _day.rounds.watching
	if _lost or not free:
		if phase != &"" or _lost:
			_drop()
		invited = false
		_hide_card()
	elif phase != &"":
		_act(delta)
		state = workshop.state()
	if phase != &"plan":
		_sync(state)
	if invited and (feet.distance_to(BANK) > 3.20 or state.is_empty() or state.complete or state.delegated):
		invited = false
	var progress := 0.0
	var piece := -1
	if phase == &"work" and not _sealed:
		piece = _piece
		progress = smoothstep(0.405,HANDS.AT[&"mend"],motion.elapsed)
		bridge.work(piece,progress,-1,smoothstep(0.09,0.59,motion.elapsed))
	elif not state.is_empty() and state.delegated and not state.complete:
		bridge.work(state.next_piece,state.progress)
	bridge.advance(delta,feet,_route.traversal.grounded)
	_draw_cord()
	hand.advance(delta,state,invited,piece if _both else -1,progress)
	timber.advance(delta,_route,state,phase in [&"lift",&"carry",&"set"],phase == &"plan")
	if free and phase in [&"",&"carry"] and not state.is_empty() and not _garden.sim.pending:
		_prompt(delta,state)


func _pad_changed(device: int, connected: bool) -> void:
	if connected:
		return
	# A lost controller may never send its release. Do not release a
	# different pad, keyboard key or ongoing touch on its behalf.
	for key: String in card._down.keys():
		if key.begins_with("pad-%d-" % device):
			card._down.erase(key)
	plan.pad_removed(device)


func _notification(what: int) -> void:
	if not is_instance_valid(_day):
		return
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_WM_WINDOW_FOCUS_OUT,NOTIFICATION_APPLICATION_PAUSED]:
		# Invalidate the pending release immediately, even at an idle
		# prompt. Let advance() unwind motion and restore control once.
		_lost = phase != &""
		card._down.clear()
		_hide_card()


func reset() -> void:
	if Input.joy_connection_changed.is_connected(_pad_changed):
		Input.joy_connection_changed.disconnect(_pad_changed)
	_drop()
	if is_instance_valid(_cord):
		_cord.free()
	_cord = null
	hand.reset()
	_route.traversal.bridge_ready = false
	bridge.reset()
	motion.reset()
	timber.reset()
	plan.finish()
	plan.forget()
	invited = false
	opening = null
	_day = null
	_route = null
	_garden = null
