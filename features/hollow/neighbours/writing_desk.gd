extends Node3D
## One letter travels each morning. Friends keep their own drawings. The card canvas belongs to Day.
## No player/camera capture, no resource cost and no change to the trip until Send.
const PRESS := preload("res://features/hollow/neighbours/press.gd")
const ROUTE := preload("res://features/hollow/neighbours/outgoing.gd")
const NOTES := preload("res://features/hollow/journal/observations.gd")
const LOOM := preload("res://features/hollow/moss/loom.gd")
const RUSTLE := preload("res://assets/audio/grove/SFX_Grove_FruitScuff.wav")
const IMPRESSION := preload("res://assets/audio/grove/SFX_Grove_DewTok.wav")
const PAPER := Vector3(1.726,0.743,-2.60)
const FRIENDS := {"briar":"Briar","bee":"the bee","snail":"the postman"}
const DESIGNS := {"sun":"A bit of sunshine","sprig":"A berry sprig","cups":"Tea for two","flower":"My flower"}
const PETALS := ["Rose","Honey","Lilac"]
const SAMPLE := 0.25

var day: Node
var sheet: Node3D
var letters: ROUTE
var _earlier: Array[ROUTE] = []
var phase := &""
var motif := "sun"
var pigment := 0
var recipient := "briar"
var _options: Array[String] = []
var _friends: Array[String] = []
var _t := 0.0
var _clock := 0.0
var _close := 0.0
var _following := false
var _flight_view := Transform3D.IDENTITY
var _fold := 0.0
var _stamp: Node3D
var _hush := false
var _wait_tick := 0.0
var _failed := false
var _pressed := false
var _folded := false
var _last := {}
var _audio: AudioStreamPlayer3D


func setup(host: Node) -> void:
	day = host
	sheet = PRESS.new()
	sheet.name = "WoodblockPaper"
	add_child(sheet)
	sheet.position = PAPER
	sheet.rotation.y = -0.49
	_stamp = _handle()
	letters = ROUTE.new()
	letters.name = "Posted"
	day.add_child(letters)
	letters.setup(day)
	if DisplayServer.get_name() != "headless":
		_audio = AudioStreamPlayer3D.new()
		_audio.bus = &"Foley"
		_audio.max_distance = 9.0
		# The reading camera comes within half a metre of the paper.
		_audio.unit_size = 1.65
		_audio.max_db = -12.0
		_audio.volume_db = -14.0
		add_child(_audio)
		_audio.position = PAPER
	_draw_sheet()


func _handle() -> Node3D:
	var m := LOOM.new()
	m.oval(Vector3(0,0.009,0),Vector3(0.06,0.009,0.047),"61152b","a33647",0,0,24)
	m.oval(Vector3(0,0.019,0),Vector3(0.067,0.012,0.052),"784127","eda856",0,0,24)
	m.cord([Vector3(0,0.019,0),Vector3(0,0.041,0),Vector3(0,0.060,0)],[0.031,0.012,0.021],"924c2e",16)
	m.oval(Vector3(0,0.063,0),Vector3(0.029,0.015,0.027),"2a5b4c","9bd3ab",0,0,20)
	m.loop(Vector3(0,0.065,0),Vector3.RIGHT*0.028,Vector3.BACK*0.026,0.002,"ffc96d")
	m.oval(Vector3(0.004,0.077,0),Vector3(0.008,0.002,0.007),"f9b043","ffeb9e")
	return m.piece(self,"AcornPress")


func _tap(sound: AudioStream, pitch: float) -> void:
	if _audio and not day.away and not day.opening._is_paused():
		_audio.stream = sound
		_audio.pitch_scale = pitch
		_audio.play()


func _inside() -> bool:
	var p := to_local(day.opening.runner.global_position)
	return absf(p.y)<0.34 and p.x>=0.55 and p.x<1.47 and p.z <= -1.65 and p.z>=-3.42 and day.route.traversal.grounded


func _free() -> bool:
	if day.beat!=&"morning" or day.away or day._garden_problem or day._wait!=&"" or not _inside():
		return false
	var g = day.garden
	return day._solo and is_instance_valid(g) and is_instance_valid(day.maker) and is_instance_valid(day.rounds) \
		and not day.maker.active and day.maker.phase==&"" and not day.rounds.active and not day.rounds.watching \
		and not g.watching and not g.hands.active and g.tending.phase==&"" and not day.opening._is_paused()


func _change(next: StringName) -> void:
	day.armed = false
	day.reply.clear()
	_wait_tick = 0.0
	phase = next
	_t = 0.0


func interrupted() -> void:
	if phase != &"":
		_change(&"")
	_hush = false
	_failed = false
	_close = 0.0
	_following = false
	_fold = 0.0
	if _audio:
		_audio.stop()


func _put_away() -> void:
	_change(&"")
	_failed = false
	_hush = true


func _possible() -> void:
	var trip = day.opening.trip
	_options.clear()
	_friends.clear()
	for friend in FRIENDS.keys():
		if trip.can_reply(friend,"sun"):
			_friends.append(friend)
	if _friends.is_empty():
		return
	for print_name in ["flower","cups","sun","sprig"]:
		if trip.can_reply(_friends[0],print_name):
			_options.append(print_name)
	if "flower" in _options:
		var page: Dictionary = trip.read().get("journal",{})
		pigment = NOTES.pigment(day.garden.sim,int(page.get("flower_id",0)))


func _ask(delta: float, id: String, a: String, b: String, msg: String) -> bool:
	day.reply.ask(delta,StringName("stationery_"+id),a,b,msg)
	day.armed = day.reply.armed and a!=""
	return true


func _paper() -> bool:
	if _last.is_empty():
		return day.opening.trip.can_reply()
	if not _last.delivered or _last.get("kept",[]).size()>=FRIENDS.size()-1:
		return false
	for who in FRIENDS.keys():
		if day.opening.trip.can_reply(who,"sun"):
			return true
	return false


func ask(delta: float) -> bool:
	if not _free():
		if phase != &"":
			_change(&"")
		_hush = false
		_failed = false
		return false
	# Reaching the desk counts as leaving the pillow even on the
	# short route straight across the rug, including an empty desk.
	if day._later:
		day._later = false
		day._defer_time = 0.0
	if _hush:
		return false
	if _wait_tick > 0.0:
		# Only carry an actual press across the minute boundary. Changing
		# station, interrupting or leaving cancels the queued press.
		if not day.opening.trip.reply_waiting_for_tick():
			_wait_tick = 0.0
			answer(true)
		else:
			_wait_tick = maxf(0.0,_wait_tick - delta)
			if _wait_tick > 0.0:
				return true
	if phase==&"":
		if not _paper():
			return false
		_change(&"offer")
	_t += delta
	match phase:
		&"offer":
			return _ask(delta,"offer","Make a card","Not now","")
		&"print":
			var design: String = DESIGNS[motif]
			if motif=="flower":
				design = "My flower   ·   " + str(PETALS[pigment])
			return _ask(delta,"print_"+motif,"Press here","Next print",design)
		&"putaway":
			return _ask(delta,"putaway","Tidy away","First print","")
		&"pressing":
			if _t >= 0.4 and not _pressed:
				_pressed = true
				_tap(IMPRESSION,1.26)
			if _t >= 0.98:
				_change(&"address")
			return _ask(delta,"ink","","","")
		&"address":
			var last := _friends.find(recipient)==_friends.size()-1
			return _ask(delta,"address_"+recipient,"For "+str(FRIENDS[recipient]),"Print again" if last else "Next friend","")
		&"fold":
			if _t >= 0.23 and not _folded:
				_tap(RUSTLE,1.17)
				_folded = true
			if _t >= 0.79:
				_change(&"seal")
			return _ask(delta,"fold","","","")
		&"seal":
			var words := "For "+str(FRIENDS[recipient])+". With the morning post."
			if _failed:
				words = "It’s still here. Couldn’t save the card."
			return _ask(delta,"seal","Try again" if _failed else "Send it","Unfold",words)
		&"sent":
			if _t >= 2.35:
				_put_away()
				return false
			var tomorrow := floori(float(_last.pickup)/1440.0)>floori(float(_last.sent)/1440.0)
			var line := "On the step for tomorrow’s post." if tomorrow else "On the step for this morning’s post."
			if _last.get("picked_up",false):
				line = "Just in time. There it goes!"
			return _ask(delta,"sent","","",line)
	return false


func answer(yes: bool) -> void:
	if not _free():
		interrupted()
		return
	if yes and phase in [&"offer",&"seal"] and day.opening.trip.reply_waiting_for_tick():
		_wait_tick = 0.38
		return
	_wait_tick = 0.0
	match phase:
		&"offer":
			if not yes:
				_put_away()
				return
			_possible()
			if _options.is_empty() or _friends.is_empty():
				_change(&"")
				return
			motif = _options[0]
			recipient = _friends[0]
			_tap(RUSTLE,0.99)
			_change(&"print")
		&"print":
			if yes:
				_pressed = false
				_change(&"pressing")
			else:
				var which := _options.find(motif)+1
				if which==_options.size():
					_change(&"putaway")
				else:
					motif = _options[which]
					_change(&"print")
		&"putaway":
			if yes:
				_put_away()
			else:
				motif = _options[0]
				_change(&"print")
		&"address":
			if yes:
				_folded = false
				_change(&"fold")
			else:
				var who := _friends.find(recipient)+1
				if who==_friends.size():
					recipient = _friends[0]
					_change(&"print")
				else:
					recipient = _friends[who]
					_change(&"address")
		&"seal":
			if not yes:
				_failed = false
				_tap(RUSTLE,0.94)
				_change(&"address")
			elif day.opening.trip.send_reply(recipient,motif):
				_last = day.opening.trip.reply()
				_failed = false
				letters.send(_last)
				_tap(RUSTLE,1.33)
				_change(&"sent")
			else:
				_failed = true
				_change(&"seal")


func _frame(delta: float) -> void:
	var flight: bool = phase==&"sent" and letters.visible and not _last.get("picked_up",false)
	var wanted: bool = phase not in [&"",&"offer",&"sent"] or (flight and _t<2.12)
	_close = move_toward(_close,1.0 if wanted else 0.0,delta/0.55)
	if _close<=0.0 or not day.lens._inside or day.beat!=&"morning":
		_following = false
		return
	# Descend between the low shelf and the stool, keeping the whole
	# folded sheet and stamp above the choice leaves.
	var cam: Camera3D = day.opening.sequence_camera
	var eye := to_global(PAPER+Vector3(-0.20,0.319,0.28))
	var target := to_global(PAPER+Vector3(-0.022,0.0,0.035))
	# Keep the actual folded drawing between the curtains and the
	# player. Leaving early eases out from here, without a cut back
	# to the desk, and never delays a step or a choice.
	if flight:
		var travel := smoothstep(0.0,0.63,_t)
		var paper: Vector3 = letters.sheet.global_position
		eye = eye.lerp(paper+Vector3(-0.104,0.594,0.530),travel)
		target = target.lerp(paper+Vector3(0,-0.048,0.0),travel)
		_flight_view = Transform3D(Basis.IDENTITY.looking_at(target-eye,Vector3.UP),eye)
		_following = true
	elif wanted:
		_following = false
	var shot := _flight_view if _following else Transform3D(Basis.IDENTITY.looking_at(target-eye,Vector3.UP),eye)
	var weight := smoothstep(0,1,_close)
	cam.global_transform = cam.global_transform.interpolate_with(shot,weight)
	cam.fov = lerpf(cam.fov,31.0,weight)


func _draw_sheet() -> void:
	var strike := 0.0
	var ink := 0.0
	var rest := Vector3(1.939,0.744,-2.545)
	_stamp.visible = true
	sheet.visible = _last.is_empty() or (_last.delivered and phase!=&"")
	if sheet.visible:
		match phase:
			&"pressing":
				strike = smoothstep(0.0,0.40,_t)*(1.0-smoothstep(0.49,0.93,_t))
				ink = 0.26+0.74*smoothstep(0.39,0.46,_t)
			&"print","putaway": ink = 0.26*smoothstep(0.0,0.20,_t)
			&"address","fold","seal": ink = 1.0
		sheet.present(motif,pigment,recipient,smoothstep(0,1,_fold),ink)
	_stamp.position = rest.lerp(PAPER+Vector3.UP*0.003,strike)+Vector3.UP*(0.091*sin(PI*strike))
	_stamp.rotation.z = 0.14*sin(PI*strike)


# Keep an independent peg for earlier rounds. A travelling snail can
# still wear his own card while collecting one addressed to someone else.
func _keepsakes(delta: float) -> void:
	var prior: Array = _last.get("kept",[])
	while _earlier.size()<prior.size():
		var paper := ROUTE.new()
		paper.name = "Kept%d"%_earlier.size()
		day.add_child(paper)
		paper.setup(day)
		_earlier.append(paper)
	for i in _earlier.size():
		if i<prior.size():
			_earlier[i].advance(delta,prior[i])
		else:
			_earlier[i].hide()


func frame(delta: float) -> void:
	if day.beat!=&"morning":
		sheet.hide()
		_stamp.hide()
		# Sleeping before the paper reaches the step finishes the flight.
		letters.advance(delta,{})
		for old in _earlier:
			old.advance(delta,{})
		if phase!=&"":
			interrupted()
		return
	_clock += delta
	_fold = move_toward(_fold,1.0 if phase in [&"seal",&"fold"] else 0.0,delta/0.68)
	_last = day.opening.trip.reply()
	letters.advance(delta,_last)
	_keepsakes(delta)
	_frame(delta)
	_draw_sheet()


func reset() -> void:
	interrupted()
	if is_instance_valid(letters):
		letters.queue_free()
	for old in _earlier:
		if is_instance_valid(old):
			old.queue_free()
	_earlier.clear()
	day = null
	queue_free()
