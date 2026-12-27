extends Node3D
## Chibi chooses a shoot, carries it herself, and picks the soil only
## when she reaches it. Neither the sling nor a visit owns a second bloom.
const POCKETS := preload("res://features/hollow/nursery/pockets.gd")
const SLING := preload("res://features/hollow/nursery/soil_sling.gd")
const MOVE := preload("res://features/hollow/nursery/transplant.gd")
const WELCOME := preload("res://features/hollow/nursery/welcome.gd")
const REACH := 1.06
var phase: StringName = &""
var sling := SLING.new()
var motion := MOVE.new()
var _detail := preload("res://features/hollow/nursery/root_view.gd").new()
var welcome := WELCOME.new()
var _garden: Node
var _n: POCKETS
var _ticket := 0
var _verb := &""
var _subject := 0
var _original := -1
var _locked := false
var _guarding := false
var _prior_retry := true
var _choice := {}
var _placed := false
var _now := -1
var _loose := false
var _interrupted := false


func setup(garden: Node) -> void:
	_garden = garden
	_n = garden.sim.nursery
	sling.name = "Basket"
	add_child(sling)
	sling.setup()
	add_child(motion)
	motion.setup(garden.route,sling)
	add_child(welcome)
	welcome.setup(garden)
	sync()


func sync() -> void:
	if is_instance_valid(_garden) and _garden.sim.enabled:
		var view: Dictionary = _garden.refresh_layout(_garden._layout.carried_id)
		sling.sync(view)
		_now = _garden.sim._world.tick
		# Sample at the existing garden tick, only within a few strides.
		_loose = false
		if view.get("home_id",0) and not _garden.watching \
				and _garden.route.traversal.local_feet.distance_to(sling.cradle.position) < 5.8:
			for slot: int in _garden.flowers:
				if _n.can_begin(&"move",_garden._plants[slot].id,view.spare):
					_loose = true
					break


func _guard_retry(guard: bool) -> void:
	if guard == _guarding:
		return
	_guarding = guard
	if guard:
		_prior_retry = _garden.route.traversal.retry_enabled
		_garden.route.traversal.retry_enabled = false
	else:
		_garden.route.traversal.retry_enabled = _prior_retry


func _lock(yes: bool) -> void:
	if not yes:
		_detail.release()
	_guard_retry(yes or _ticket != 0)
	if _locked != yes:
		_locked = yes
		if yes:
			_garden.route.opening._disable_runner()
		else:
			_garden.route.opening._enable_runner()
			_garden.route.opening.gameplay_camera.make_current()


func _ask(delta: float, key: StringName, id: int, dest: int, one: String, two: String, line: String) -> bool:
	_choice = {"verb":key, "id":id, "dest":dest}
	# The brush is an extra invitation at the same reed door. The
	# secondary look still belongs to that shelter, wherever it moved.
	_garden.site = _garden.STUMP if key == &"brush" else -1
	_garden._offer(delta,StringName("soil_%s_%s_%s" % [key,id,dest]),&"tend",one,two,line)
	return true


func _clear() -> void:
	_choice.clear()
	_garden.site = -1
	_garden.armed = false
	_garden.choices.clear()


func _put_down() -> void:
	if _ticket:
		_n.cancel(_ticket)
	_ticket = 0
	motion.finish()
	welcome.finish()
	_clear()
	sling.release()
	sling.sync(_garden.refresh_layout())
	_lock(false)
	_verb = &""
	phase = &""
	_subject = 0
	_original = -1
	_placed = false
	_interrupted = false


func _lose(line: String) -> void:
	_put_down()
	_garden._hint(line,2.6)


func _place(feet: Vector3) -> int:
	if not _garden.route.traversal.grounded:
		return -1
	for i in 4:
		if feet.distance_to(POCKETS.bed_position(i)) <= REACH:
			return i
	return -1


func _can_stand(feet: Vector3, where: Vector3) -> bool:
	# Leave room for the solid stump at the other bank.
	var gap := feet.distance_to(where)
	return _garden.route.traversal.grounded and gap <= REACH and gap >= 0.75


func _walk(delta: float, feet: Vector3, v: Dictionary) -> bool:
	if feet.x < 23.40 or feet.x > 32.1 or feet.z < -39.18 or feet.z > -29.0:
		_lose("Back in the meadow.")
		return false
	var mark := _place(feet)
	if phase == &"choose":
		var slot: int = v.beds.find(mark)
		if slot >= 0 and _garden.flowers.has(slot):
			var plant: int = _garden._plants[slot].id
			if _n.can_begin(&"move",plant,v.spare):
				return _ask(delta,&"lift",plant,slot,"Lift gently","Fold sling","")
			return _ask(delta,&"",0,-1,"","Fold sling","Someone’s tending this one.")
		return _ask(delta,&"",0,-1,"","Fold sling","Which one shall we move?")
	if mark == _original:
		return _ask(delta,&"return",_subject,mark,"Nestle back","","")
	var occupied: int = v.beds.find(mark)
	if mark >= 0 and (occupied < 0 or not _garden.flowers.has(occupied)):
		return _ask(delta,&"place",_subject,mark,"Tuck in","Put back","")
	var hint := "Find the empty ring." if _garden.flowers.size() == 3 else "Soft earth or the empty ring."
	return _ask(delta,&"",0,-1,"","Put back",hint)


# The idle basket gets a turn only if no closer plant, work or visit owns
# the same pair of buttons. Pressing Q on flowers still means Look closer.
func _near(delta: float, feet: Vector3, v: Dictionary) -> bool:
	if not _garden.route.traversal.grounded:
		return false
	var spare := POCKETS.bed_position(v.spare)
	var current := _n.reed_position(v.reed)
	var other: int = 1-v.reed
	var vacant := _n.reed_position(other)
	var slot: int = _garden._nearest(feet)
	var gap: float = INF if slot < 0 else feet.distance_to(_garden._position(slot))
	var mark := _place(feet)
	if slot == _garden.STUMP and v.resident_id > 0 and not v.trusted and _can_stand(feet,current) \
			and _n.can_begin(&"brush",v.resident_id):
		return _ask(delta,&"brush",v.resident_id,-1,"Offer a brush","Look closer","")
	var distance := feet.distance_to(vacant)
	if distance < gap and _can_stand(feet,vacant) \
			and (not _garden._wake.rounds or _garden._wake.rounds.visits.spot(feet,distance) == &""):
		var repair := "Pat the moss" if _n.can_begin(&"mend",v.home_id,4+other) else ""
		if v.trusted and _n.can_begin(&"invite",v.resident_id,other):
			return _ask(delta,&"invite",v.resident_id,other,"Invite here",repair,"A new nook for the reeds?")
		if _n.can_begin(&"reeds",v.home_id,other):
			return _ask(delta,&"reeds",v.home_id,other,"Move the nest",repair,"The reeds are empty.")
		if not repair.is_empty():
			return _ask(delta,&"mend",v.home_id,4+other,repair,"","")
		if v.trusted and _garden._wake.rounds:
			var visit: Dictionary = _garden._wake.rounds.service.post()
			# She is busy. Keep this a passing thought at the vacant
			# doorstep, with no button, destination or countdown.
			if visit.get("meeting",false):
				_choice.clear()
				_garden.site = -1
				_garden._offer(delta,&"visiting",&"","","","She’s visiting. I’ll ask later.")
				return true
	if mark == v.spare and feet.distance_to(spare) < gap:
		var two := "Pat the moss" if _n.can_begin(&"mend",v.home_id,mark) else ""
		var one := "Take sling" if not _garden.flowers.is_empty() else ""
		if one != "" or two != "":
			var how := "A sling for lifting roots." if not one.is_empty() and mark == 3 else ""
			return _ask(delta,&"choose",v.home_id,mark,one,two,how)
	if mark >= 0 and mark != v.spare and _n.can_begin(&"mend",v.home_id,mark):
		return _ask(delta,&"mend",v.home_id,mark,"Pat the moss","","")
	return false


func answer(primary: bool) -> void:
	if _choice.is_empty():
		return
	var pick := _choice.duplicate()
	_clear()
	var feet: Vector3 = _garden.route.traversal.local_feet
	var v := _n.state()
	if v.is_empty() or _garden.sim.pending:
		_put_down()
		return
	if not primary:
		if pick.verb == &"brush":
			if _garden._nearest(feet) == _garden.STUMP:
				_garden.site = _garden.STUMP
				_garden._examine()
			return
		if pick.verb == &"choose":
			pick.verb = &"mend"
		elif pick.verb in [&"invite",&"reeds"]:
			pick.verb = &"mend"
			pick.id = v.home_id
			pick.dest = 4 + int(pick.dest)
		else:
			_put_down()
			return
	match pick.verb:
		&"choose":
			if phase == &"" and _place(feet) == v.spare and not _garden.flowers.is_empty():
				phase = &"choose"
				_garden.route.sounds.cue(&"fold",1.16,-15.0)
		&"lift":
			var slot: int = pick.dest
			if phase != &"choose" or slot < 0 or not _garden.flowers.has(slot) \
					or _garden._plants[slot].id != pick.id or _place(feet) != v.beds[slot]:
				return
			_ticket = _n.begin(&"move",pick.id,v.spare)
			if not _ticket:
				_lose("She’s busy with that one.")
				return
			_original = v.beds[slot]
			_subject = pick.id
			_garden.refresh_layout(_subject)
			_lock(true)
			if not motion.begin_lift(_garden.flowers[slot],POCKETS.bed_position(_original)):
				_put_down()
				return
			_verb = &"move"
			phase = &"lift"
		&"place",&"return":
			if phase != &"carry" or not _n.active() or _place(feet) != pick.dest \
					or _subject != pick.id or not _garden.route.traversal.grounded:
				return
			if pick.verb == &"place" and not _n.aim(_ticket,pick.dest):
				return
			if pick.verb == &"return" and pick.dest != _original:
				return
			_lock(true)
			if not motion.begin_place(POCKETS.bed_position(pick.dest)):
				_put_down()
				return
			phase = pick.verb
		&"mend":
			var spot := POCKETS.bed_position(pick.dest) if pick.dest < 4 else _n.reed_position(pick.dest-4)
			if phase != &"" or not _garden.route.traversal.grounded or feet.distance_to(spot) > REACH:
				return
			_ticket = _n.begin(&"mend",pick.id,pick.dest)
			if not _ticket:
				return
			_lock(true)
			if not motion.begin_mend(pick.dest,spot):
				_put_down()
				return
			_verb = &"mend"
			phase = &"mend"
		&"brush",&"reeds",&"invite":
			var current := _n.reed_position(v.reed)
			var destination := current if pick.verb == &"brush" else _n.reed_position(pick.dest)
			if phase != &"" or not _can_stand(feet,destination):
				return
			_ticket = _n.begin(pick.verb,pick.id,pick.dest)
			if not _ticket:
				return
			_lock(true)
			if not welcome.begin(pick.verb,current,destination):
				_put_down()
				return
			_verb = pick.verb
			phase = &"visit"


func _commit() -> void:
	var ticket := _ticket
	_ticket = 0
	if phase == &"return":
		_n.cancel(ticket)
	else:
		_placed = _n.finish(ticket,true)
	_garden._refresh()
	if _placed and phase != &"visit":
		_garden.route.sounds.cue(&"soil",0.84 if _verb == &"move" else 1.14,-13.5)
	if phase == &"visit":
		welcome.succeed(_placed)
	elif not _placed and phase != &"return":
		_lose("Perhaps later.")


func _work(delta: float) -> void:
	_clear()
	if phase == &"visit":
		if welcome.advance(delta):
			_commit()
		if not welcome.active:
			_put_down()
		return
	if motion.elapsed == 0.0:
		_detail.begin(_garden,motion)
	if motion.act(delta):
		if phase == &"lift":
			_garden.route.sounds.cue(&"vine",1.20,-12.0)
		else:
			_commit()
	if not motion.active:
		_put_down()
	elif phase == &"lift" and motion.phase == &"carry":
		phase = &"carry"
		_lock(false)
	else:
		_detail.frame(motion.elapsed)


func advance(delta: float, feet: Vector3) -> bool:
	if _interrupted or (_ticket and not _n.active()) or (_garden.sim.pending and phase != &""):
		_lose("A moment to rest.")
	if _garden.sim.pending:
		return false
	if not _garden.sim._owns():
		if phase != &"":
			_put_down()
		return false
	if _garden.sim._world.tick != _now and phase == &"":
		sync()
	var lift := 0.0
	if _loose and phase == &"" and not _garden.watching and _garden.route.traversal.grounded:
		lift = 1.0 - smoothstep(1.42,3.28,feet.distance_to(sling.cradle.position))
	sling.lift_grip(delta,lift)
	if phase == &"" and (_garden.watching or feet.x < 23.40 or feet.z < -39.18 or feet.z > -29.0):
		return false
	if phase not in [&"",&"choose",&"carry"]:
		_work(delta)
		return true
	if phase == &"carry":
		if _garden.route.opening.runner.is_external_control_active() or feet.y < 2.04:
			_lose("Safe in the old bed.")
			return false
		motion.act(delta)
		if motion.phase != &"carry":
			_put_down()
			return false
	var v := _n.state()
	if v.is_empty() or not v.home_id:
		if phase != &"":
			_put_down()
		return false
	if phase != &"":
		return _walk(delta,feet,v)
	if _garden._wake.rounds and _garden._wake.rounds.visits.spot(feet,0.63) != &"":
		return false
	return _near(delta,feet,v)


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT,NOTIFICATION_WM_WINDOW_FOCUS_OUT,NOTIFICATION_APPLICATION_PAUSED] and phase != &"":
		_interrupted = true
		_detail.release()


func _exit_tree() -> void:
	_detail.release()


func reset() -> void:
	_detail.release()
	if is_instance_valid(_garden):
		_put_down()
	motion.reset()
	welcome.reset()
	sling.reset()
	_garden = null
