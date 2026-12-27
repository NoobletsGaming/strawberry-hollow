extends "res://tests/sandboxed_test.gd"
## Input and drawing fixtures. The companion letter_record test exercises
## actual saved trips, catch-up, wearers and time. No production profile.
const DESK := preload("res://features/hollow/neighbours/writing_desk.gd")
const CARD := preload("res://features/hollow/moss/choices.gd")
const PRESS := preload("res://features/hollow/neighbours/press.gd")

class Ledger extends RefCounted:
	var note := {}
	var fail := true
	var calls := 0
	var lag := false
	func reply_waiting_for_tick() -> bool:
		return lag
	func can_reply(to := "briar", which := "sun") -> bool:
		return not lag and note.is_empty() and to in ["briar","snail"] and which in ["sun","sprig"]
	func send_reply(to: String, which: String) -> bool:
		if not can_reply(to,which):
			return false
		calls+=1
		if fail:
			return false
		note = {"recipient":to,"motif":which,"sent":1861,"picked_up":false,
			"delivered":false,"pickup":1918,"arrival":2016}
		return true
	func reply() -> Dictionary:
		return note.duplicate()

class Host extends Node3D:
	var trip := Ledger.new()
	var runner := Node3D.new()
	var phase := &"hollow"
	var sequence_camera := Camera3D.new()
	var paused := false
	func _is_paused() -> bool:
		return paused

class Company extends Node:
	var active := false
	var watching := false
	var phase := &""
	var visits := {}
	var hands := {"active":false}
	var tending := {"phase":&""}

class Post extends Node3D:
	var snail := Node3D.new()
	var _letter := Node3D.new()

class Day extends Node3D:
	var opening := Host.new()
	var garden := Company.new()
	var maker := Company.new()
	var rounds := Company.new()
	var reply := CARD.new()
	var armed := false
	var beat := &"morning"
	var _wait := &""
	var _garden_problem := false
	var _solo := true
	var _later := true
	var _defer_time := 1.7
	var _clock := {"world_minutes":1861.0}
	var route := {"traversal":{"grounded":true}}
	var away := false
	var lens := {"_inside":true}

var d := Day.new()
var desk := DESK.new()
var post := Post.new()
var faults := 0
var mark := Vector3(0.86,0,-2.86)


func _initialize() -> void:
	call_deferred("_run")


func _expect(ok: bool, why: String) -> void:
	if not ok:
		push_error("LETTER " + why)
		faults += 1


func _build() -> void:
	root.add_child(d)
	for n in [d.garden,d.maker,d.rounds,d.opening,d.reply,post,desk]:
		d.add_child(n)
	d.opening.add_child(d.opening.runner)
	d.opening.add_child(d.opening.sequence_camera)
	d.opening.runner.position = mark
	post.add_child(post.snail)
	post.snail.add_child(post._letter)
	d.rounds.visits.post = post
	d.reply.setup(d.opening,&"keys")
	d.reply.chose.connect(_answer)
	desk.setup(d)


func _answer(yes: bool) -> void:
	if d.armed and not d.opening.paused:
		d.armed = false
		d.reply.clear()
		desk.answer(yes)


func _tick(n := 1) -> void:
	for i in n:
		if not desk.ask(0.05):
			d.reply.clear()
		d.opening.sequence_camera.transform = Transform3D.IDENTITY
		desk.frame(0.05)


func _key(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	root.push_input(e,true)


func _choose(yes: bool, at: StringName) -> void:
	_tick(6)
	_expect(at==desk.phase and d.reply.armed and d.reply.visible,"Unarmed "+str(at))
	var k := KEY_E if yes else KEY_Q
	_key(k,true)
	_key(k,false)


func _boundaries() -> void:
	for p: Vector3 in [Vector3(-0.39,0,-2.4),Vector3(0.54,0,-2.41),
			Vector3(0.76,2,-2.0),Vector3(0.76,0,0.10)]:
		d.opening.runner.position=p
		_expect(not desk.ask(0.30),"Whispered at the pillow or outside")
	d.opening.runner.position = mark
	d.maker.phase = &"carry"
	_expect(not desk.ask(0.3),"Cancelled a delivery")
	d.maker.phase = &""
	d.garden.tending.phase = &"carry"
	_expect(not desk.ask(0.3),"Took the sling")
	d.garden.tending.phase = &""
	d.rounds.watching=true
	_expect(not desk.ask(0.3),"Took the cups")
	d.rounds.watching=false
	d.away=true
	_expect(not desk.ask(0.3),"Away")
	d.away=false
	d._wait=&"wake"
	_expect(not desk.ask(0.3),"Covered Retry")
	d._wait=&""
	d.route.traversal.grounded=false
	_expect(not desk.ask(0.3),"Reached in the air")
	d.route.traversal.grounded=true
	_expect(d._later,"An unavailable desk rearmed the pillow")
	_choose(false,&"offer")
	_expect(not d._later and d._defer_time==0.0,"Direct return to bed stayed locked")
	_tick(9)
	_expect(not d.reply.visible and d.opening.trip.calls==0,"Decline was ignored")
	d.opening.runner.position=Vector3.ZERO
	_tick()
	d.opening.runner.position=mark


func _letter() -> void:
	_tick(6)
	d.opening.trip.lag = true
	_key(KEY_E,true)
	_tick(2)
	_expect(desk.phase==&"offer" and not desk._hush and desk._wait_tick>0.0,"Lost the offered sheet at the minute")
	d.opening.trip.lag = false
	_tick(12)
	_key(KEY_E,true)
	_expect(desk.phase==&"print" and not d.armed,"Held key pressed twice")
	_key(KEY_E,false)
	_choose(false,&"print")
	_expect(desk.motif=="sprig","Print cycle")
	_choose(true,&"print")
	_tick(22)
	_choose(false,&"address")
	_expect(desk.recipient=="snail","Wrong address")
	_choose(true,&"address")
	_tick(18)
	_expect(desk.sheet._closed==1.0 and d.opening.trip.calls==0,"Fold spent the card")
	_choose(false,&"seal")
	_tick(17)
	_expect(desk.sheet._closed==0.0 and d.opening.trip.calls==0,"Unfold failed")
	_choose(true,&"address")
	_tick(20)
	d.opening.trip.lag=true
	_choose(true,&"seal")
	_tick(1)
	_expect(desk._wait_tick>0 and not desk._failed and d.opening.trip.calls==0,"False save error on a minute")
	d.opening.runner.position=Vector3.ZERO
	_tick(1)
	d.opening.trip.lag=false
	_expect(desk._wait_tick==0.0,"Letter sent after leaving")
	_key(KEY_E,true)
	_key(KEY_E,false)
	_expect(d.opening.trip.calls==0,"Stale choice sent from the path")
	_tick(10)
	d.opening.runner.position=mark
	_choose(true,&"offer")
	_choose(true,&"print")
	_tick(22)
	_choose(true,&"address")
	_tick(18)
	_choose(true,&"seal")
	_tick(7)
	_expect(desk._failed and d.opening.trip.calls==1 and desk.sheet.visible and not desk.letters.visible,"Lost failed letter")
	d.opening.trip.fail=false
	d.opening.trip.lag=true
	_choose(true,&"seal")
	_tick(2)
	_expect(d.opening.trip.calls==1,"Retried on a stale clock")
	d.opening.trip.lag=false
	_tick(56)
	_expect(d.opening.trip.calls==2 and not desk.sheet.visible and desk.letters.visible and
		desk.letters._slot==&"step" and not d.reply.visible,"Not one folded letter")
	_expect(desk.letters.sheet.position.is_equal_approx(desk.letters.WINDOW),"Missed the step")
	# Crossing the room and going straight to bed must not leave
	# yesterday's drawing in mid-air over the table at dawn.
	var usual: Dictionary = d.opening.trip.note.duplicate()
	d._clock.world_minutes=1922.0
	d.opening.trip.note.merge({"sent":1922,"pickup":3358,"arrival":3456},true)
	desk.letters.send(d.opening.trip.note)
	_tick(3)
	_expect(desk.letters._flutter>0.0,"Missing outgoing flight")
	d.beat=&"down"
	_tick()
	_expect(not desk.letters.visible and desk.letters._tick<0.0,"Slept with the paper aloft")
	d._clock.world_minutes=3300.0
	d.beat=&"morning"
	_tick()
	_expect(desk.letters.visible and desk.letters.sheet.position.is_equal_approx(desk.letters.WINDOW)
		and desk.letters._flutter<0.0,"Yesterday’s walk to the step played twice")
	d.opening.trip.note=usual
	# Catch the sheet while it is only a fraction of the way to the sill.
	d._clock.world_minutes=1917.9
	desk.letters.send(d.opening.trip.note)
	_tick(3)
	var aloft := desk.letters.sheet.position
	d.opening.trip.note.picked_up=true
	d._clock.world_minutes=1918.0
	_tick()
	_expect(aloft.distance_to(desk.letters.WINDOW)>2.0 and desk.letters.sheet.position.distance_to(aloft)<0.22,"Card jumped to the sill at pickup")
	d._clock.world_minutes=1919.8
	_tick()
	_expect(desk.letters._slot==&"pocket","Missed the post")
	post.snail.hide()
	_tick()
	_expect(not desk.letters.visible,"Paper hanging in the air")
	d._clock.world_minutes=2016.0
	d.opening.trip.note.delivered=true
	_tick(4)
	_expect(desk.letters._slot==&"kept" and desk.letters._peg.visible and
		desk.letters.sheet.position.distance_to(Vector3(16.45,2.58,-32.08))<0.02,"Lost the drawing")
	_expect(desk.letters.sheet._closed==0.0 and desk.letters.sheet._block==0,"Wrong keepsake")


func _run() -> void:
	_build()
	_boundaries()
	_letter()
	desk.reset()
	d.queue_free()
	await process_frame
	await process_frame
	print("HOLLOW_REPLY ", "PASS" if not faults else "FAIL")
	quit(0 if faults==0 else 1)
