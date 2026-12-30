extends "res://tests/test_glen_rain_diary.gd"
## An interrupted song, a first answer, sleep and two copies of the same
## morning. Three real water marks, one returning frog and the ordinary book.
const TUNE := preload("res://features/hollow/glen/rain/song.gd")
var _reply_before := ""
var _reply_after := ""
var _reply_one := {}

func _finger(point: Vector2, down: bool, lost := false, slot := 3) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = slot
	ev.position = point
	ev.pressed = down
	ev.canceled = lost
	root.push_input(ev,true)

func _pad(button: JoyButton) -> void:
	var ev := InputEventJoypadButton.new()
	ev.button_index = button
	ev.pressed = true
	root.push_input(ev,true)
	ev.pressed = false
	root.push_input(ev,true)

func _water_point(index: int) -> Vector2:
	var spot: Vector3 = glen.rain.skipper.spot(index)
	return root.get_camera_3d().unproject_position(glen.rain.to_global(spot))

func _strike_note(_index: int, _returning: bool) -> void:
	pass

func _heard(_tag: String) -> void:
	await process_frame

func _mark_note(_name: String) -> void:
	await process_frame

func _song_start() -> bool:
	if not await _ready_paper() or not await _shape(0):
		return false
	await _bank_place(0)
	if not _check(not _garden().has(TUNE.KEY) and TUNE.valid(_garden()),"The older garden has no tune"):
		return false
	if not _check(scene.album.slots.manual(1,"At the quiet water"),"Save before listening"):
		return false
	_reply_before = FileAccess.get_file_as_string(scene.album.slots.path(1))
	return await _at_work("play_splash")

func _offer_three() -> bool:
	var duet = glen.rain.play.paper.duet
	if not _check(duet.quiet() and duet.cursor==1 and duet.count()==3 and not glen.rain.still_for_visitors(),
			"The three original pools wait in silence"):
		return false
	var at := _water_point(2)
	if not _check(at.x<_water_point(1).x and _water_point(1).x<_water_point(0).x
			and duet.across(2)==0 and duet.across(0)==2 and duet.across(duet.HEAR)==3,
			"The slip, fingers and D-pad share the actual view from the bank"):
		return false
	_finger(at,true)
	_finger(at,false,true)
	await _beat(.25)
	if not _check(duet.quiet() and duet.turns=="" and duet.cursor==1, "A withdrawn touch leaves the frog alone"):
		return false
	await _mark_note("before")
	var guest: Node3D = glen.rain.frog
	for i in 3:
		var place := 2-i
		if i==0:
			at = _water_point(2)
			_finger(at,true)
		elif i==1:
			_pad(JOY_BUTTON_DPAD_RIGHT)
			await _beat(.31)
		else:
			await _answer_on(KEY_D,.31)
		_strike_note(place,false)
		if i==0:
			_finger(at,false)
		elif i==1:
			_pad(JOY_BUTTON_X)
		else:
			_tap(KEY_E)
		await _beat(.15)
		if not _check(duet.note==place and not duet.listening and guest.visible,
				"One splash at the chosen spot "+str(place)):
			print("DIP miss ",place," at ",at," got ",duet.note," selected ",duet.cursor)
			return false
		await _mark_note("dip"+str(i))
		await _beat(2.46)
		if not _check(duet.quiet() and duet.turns=="210".left(i+1) and glen.rain.frog==guest
				and not _garden().has(TUNE.KEY),"The same frog settles without writing a song "+str(i)):
			return false
	await _mark_note("invitation")
	return _check(duet.cursor==duet.HEAR and duet.count()==4 and not glen.rain.still_for_visitors(),
		"Listening becomes a choice after the third touch")

func _reply_210() -> bool:
	var duet = glen.rain.play.paper.duet
	var guest: Node3D = glen.rain.frog
	var recorded := 0
	_tap(KEY_E)
	# Inspect the frame preceding each splash. Do not derive the sounds from
	# the number of key events, as an idle bob and a jump arrive differently.
	for i in 320:
		if not duet.listening or not glen.busy() or glen.rain.still_for_visitors():
			break
		var strike: bool = duet.note>=0 and not duet.sung and glen.rain.skipper.until_splash()<=.04001
		if strike:
			_strike_note(duet.note,true)
		scene.advance(.04)
		if strike:
			recorded += 1
			await _mark_note("reply"+str(recorded))
		if duet.listening and _garden().has(TUNE.KEY):
			return _check(false,"Partial reply must stay unwritten")
		if i%12==5:
			await process_frame
	if not _check(not duet.listening and duet.quiet() and recorded==3 and glen.rain.frog==guest and
			TUNE.previous(_garden())=="210" and TUNE.revision(_garden())==1 and R.valid(_garden()),
			"All three physical landings earn a single answer"):
		print("REPLY ",recorded," saved ",_garden().get(TUNE.KEY)," listening ",duet.listening," heard ",duet._heard," mode ",glen.mode)
		return false
	_reply_one = _garden()[TUNE.KEY].duplicate(true)
	await _heard("210")
	await _mark_note("answered")
	return true

func _change_mind() -> bool:
	# Three repeated notes are three real bobs, including the one after
	# the first song. Leave during the last answer, before the water settles.
	var duet = glen.rain.play.paper.duet
	for i in 3:
		if duet.cursor!=0:
			await _answer_on(KEY_A,.32)
		if not _check(duet.cursor==0 and duet.quiet(),"Choose the root "+str(i)):
			return false
		await _answer_on(KEY_E,.21)
		if not _check(duet.note==0 and glen.rain.skipper._same,"A repeated place is a bob"):
			return false
		await _beat(1.33)
	if not _check(duet.turns=="000" and duet.cursor==duet.HEAR,"The new tune is still a choice"):
		return false
	_tap(KEY_E)
	for i in 165:
		scene.advance(.04)
		if duet.beat==2 and duet.note==0 and duet.sung:
			break
	if not _check(duet.listening and duet.beat==2 and duet.note==0 and duet.sung,
			"The third visible splash has not finished"):
		return false
	await _mark_note("last-bob")
	_pad(JOY_BUTTON_B)
	await _beat(.46)
	if not _check(not glen.busy() and not glen.rain.scene and player._controls_enabled and scene.gameplay_camera.current
			and not glen.rain.play.tabs.visible and not glen.pen.visible, "Controller hands the bank back to Chibi"):
		return false
	await _heard("cancel")
	await _beat(.56)
	return _check(_garden().get(TUNE.KEY)==_reply_one and not duet.listening and not glen.busy(),
			"Changing my mind leaves our earlier song alone")

func _music_visit() -> bool:
	if not await _song_start() or not await _offer_three() or not await _reply_210():
		return false
	return await _change_mind()

func _return_to_song() -> bool:
	if not _check(scene.album.slots.manual(2,"A song to carry home"),"Save the answer at the water"):
		return false
	_reply_after = FileAccess.get_file_as_string(scene.album.slots.path(2))
	if not await _sleep_at_home():
		return false
	if not _check(scene.album.capture(false,true),"Save the waking morning") or not await _continue_from_title():
		return false
	if not _check(TUNE.earlier(_garden()) and _garden().get(TUNE.KEY)==_reply_one,
			"The first morning recalls only what we heard to the end"):
		return false
	await _bank_place(0)
	if not await _at_work("play_splash"):
		return false
	var duet = glen.rain.play.paper.duet
	if not _check(duet.cursor==duet.HEAR and duet.old=="210" and duet.later and duet.turns=="",
			"An old song is offered with no compulsory performance"):
		return false
	await _mark_note("reunion")
	await _answer_on(KEY_E,.32)
	if not _check(duet.listening and duet.reply=="210" and not glen.rain.still_for_visitors(),
			"Listen to the same song before making another"):
		return false
	await _beat(10.3)
	if not _check(not duet.listening and duet._heard=="210" and _garden().get(TUNE.KEY)==_reply_one,
			"A returning tune plays without rewriting history") or not await _leave_rain():
		return false
	if not scene.album.slots.activate(1) or not await _reload():
		return false
	if not _check(not _garden().has(TUNE.KEY) and _rain().bank[0]>=0 and R.valid(_garden()),
			"Opening the earlier page restores a silent bank"):
		return false
	if not scene.album.slots.activate(2) or not await _reload():
		return false
	return _check(_garden().get(TUNE.KEY)==_reply_one and not TUNE.earlier(_garden()) and R.valid(_garden())
		and FileAccess.get_file_as_string(scene.album.slots.path(1))==_reply_before
		and FileAccess.get_file_as_string(scene.album.slots.path(2))==_reply_after,
		"Both pages keep their own song and their own morning")

func _visit() -> bool:
	if not await _music_visit():
		return false
	return await _return_to_song()
