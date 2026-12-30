extends "res://tests/test_glen_rain_visit.gd"
## Two real manual pages on the same adventure. The first predates the
## margin field, the second owns two touched prints. Sleep on foot, open
## Continue from the title card, then turn back to each unchanged page.

const BANK := W.SILL
const KNEEL := preload("res://features/hollow/glen/rain/sill_play.gd")
const CARD := preload("res://ui/menu/atlas/atlas_postcard.tscn")
const ATLAS := preload("res://ui/menu/atlas/atlas_catalog.gd")
var early_bytes := ""
var late_bytes := ""
var early_minute := 0.0
var late_minute := 0.0
var early_feet := Vector3.ZERO
var late_feet := Vector3.ZERO
var first_code := ""

func _bank_place(side: int) -> void:
	if side==0:
		await _spot(HOLLOW.WATCH,-1.58)
	else:
		await _spot(HOLLOW.LOOK,1.51)

func _shape(side: int) -> bool:
	await _bank_place(side)
	var stamp: Array = [side,_garden().selected,1,""]
	if not glen._commit("rain_launch",side,stamp):
		return _check(false,"Launch the setup skiff: "+glen._brief)
	var cast_at: int = _rain().cast
	clock.world_minutes = cast_at+W.TOW+.10
	await _beat(.23)
	return _check(glen._commit("rain_greet",side,cast_at) and glen._commit("rain_bank",side),
		"Welcome and shape bank "+str(side))

func _memories(count: int) -> bool:
	var notes = scene.thoughts
	notes.refresh()
	var model: Dictionary = notes.model()
	var rain: Array = model.memories.filter(func(row):return row.id=="glen_kept_rain")
	var garden: Array = model.memories.filter(func(row):return row.id=="glen_kept_rain_garden")
	if not _check(rain.size()==1 and garden.size()==count and model.draw_pressing.is_valid(),
			"The book draws the boat and only the earned garden"):
		return false
	if count==1:
		return _check(garden[0].code==first_code and first_code=="rain:garden:1111:0000",
			"The first two prints keep their own illustration")
	return true

func _page(index: int, title: String) -> bool:
	if not _check(scene.album.slots.manual(index,title),"Write "+title):
		return false
	var doc: Variant = SaveFile.parse(scene.album.slots.path(index))
	if not _check(doc is Dictionary and scene.album.slots._check(doc).is_empty(),
			"The manual page contains a coherent adventure"):
		return false
	var d: Dictionary = doc.records.hollow_glen.data.garden
	if index==1:
		return _check(not d.has(BANK.KEY) and d.brush=="", "The old page has no margin field or pollen")
	return _check(BANK.both(d) and d.brush=="" and d.rain_garden.prints[0].line=="1111"
		and d.rain_garden.prints[1].line=="0000", "The later page has both paid prints and a clean brush")

func _print(side: int) -> bool:
	await _bank_place(side)
	if not await _at_work("tend_sill"):
		return false
	var p = glen.rain.play
	# The first entry is the current flower. Its action is a print once
	# open, and a look after the first print. Use the actual hand sequence.
	await _answer_on(KEY_E,.21)
	if not _check(p.stage==KNEEL.REACH and BANK.print_at(_garden(),side).is_empty(),
			"A preview does not pay for a print"):
		return false
	await _beat(1.19)
	if not _check(p.saved and not BANK.print_at(_garden(),side).is_empty(),
			"The petal touches the page"):
		return false
	return await _leave_rain()

func _continue_from_title() -> bool:
	# Exit the real scene first. The postcard only offers Continue with no
	# mounted world scope. Press the actual button and launch its normal
	# opening scene after the signal, as the main menu does.
	scene.queue_free()
	await scene.tree_exited
	await process_frame
	clock.load_saved()
	var catalog := ATLAS.new()
	catalog.read_catalog()
	var card = CARD.instantiate()
	root.add_child(card)
	card.present(catalog.destinations[&"intro"])
	var launched := [false]
	card.launch_requested.connect(func():launched[0]=true)
	var button := card.get_node("LaunchButton") as BaseButton
	if not _check(not button.disabled and card.get_node("LaunchButton/LaunchLabel").text=="Continue",
			"The title offers the verified morning"):
		card.queue_free()
		return false
	button.pressed.emit()
	card.queue_free()
	await card.tree_exited
	if not _check(launched[0], "Continue requests the normal launch"):
		return false
	_open()
	if not _check(scene.phase==&"hollow" and not scene._read_problem, "Continue opens the same adventure"):
		return false
	day = scene.hollow.route.day
	path = scene.hollow.route.traversal
	player = scene.adaptive_actor.player
	glen = day.glen
	await _wait(.42)
	return _check(day.awake and path.grounded and player._controls_enabled, "The morning returns control")

func _sleep_at_home() -> bool:
	if not await _follow(Vector3(32.05,2.24,-35.4),.40):
		return false
	if not await _walk([Vector2(27,35.4)]+BED):
		return false
	await _wait(.45)
	if not _check(day.armed and scene.sequence_camera.current,"The pillow offers sleep"):
		return false
	var old_day := int(clock.day)
	var hero: Node = scene.runner
	_tap(KEY_E)
	for i in 82:
		scene.advance(.16)
		if day.beat==&"morning":
			break
	await _wait(.51)
	return _check(int(clock.day)==old_day+1 and day.beat==&"morning" and scene.runner==hero
		and clock.is_counting() and player._controls_enabled, "A real night advances the physical clock once")

func _visit() -> bool:
	if not await _ready_paper() or not await _shape(0) or not await _shape(1):
		return false
	if not _memories(0) or not _page(1,"Before the margins"):
		return false
	early_bytes=FileAccess.get_file_as_string(scene.album.slots.path(1))
	early_minute=clock.world_minutes
	early_feet=path.local_feet
	for side in 2:
		var line := "1111" if side==0 else "0000"
		if not glen._commit("sill_sow",side,[0,line]):
			return _check(false,"Plant the setup seed: "+glen._brief)
	if not glen._commit("rain_bowl") or not glen._commit("rain_moss") \
			or not glen._commit("rain_turn",-2) or not glen._commit("rain_tip",-2):
		return _check(false,"Send the real overflow: "+glen._brief)
	var wet: int = _rain().pour
	if not _check(BANK.at(_garden(),0).wet==wet and BANK.at(_garden(),1).wet==wet,
			"Both planted margins received the same overflow"):
		return false
	clock.world_minutes=wet+BANK.UNFURL+.12
	await _beat(.41)
	if not _check(BANK.ready(_garden(),0) and BANK.ready(_garden(),1),"Both flowers unfold on the clock"):
		return false
	if not await _print(0) or not _memories(0):
		return false
	if not await _print(1):
		return false
	first_code="rain:garden:1111:0000"
	if not _memories(1):
		return false
	# Carry and clean a real pollen sample. The saved page must not invent
	# a brush after cleaning, or erase the earned garden drawing.
	if not glen._commit("sill_pollen",0,[1,"hum",""]) \
			or not _check(_garden().brush=="1111","Pollen reaches the brush") \
			or not glen._commit("put_away") or not _check(_garden().brush=="","The brush is clean"):
		return false
	if not _page(2,"A stream between us"):
		return false
	late_bytes=FileAccess.get_file_as_string(scene.album.slots.path(2))
	late_minute=clock.world_minutes
	late_feet=path.local_feet
	if not await _sleep_at_home() or not _memories(1):
		return false
	var morning: float = clock.world_minutes
	if not _check(scene.album.capture(false,true),"Save the waking morning") or not await _continue_from_title():
		return false
	if not _check(is_equal_approx(clock.world_minutes,morning) and BANK.both(_garden())
			and _garden().brush=="" and _memories(1),"Continue restores the morning and both drawings"):
		return false
	if not scene.album.slots.activate(1) or not await _reload():
		return false
	if not _check(is_equal_approx(clock.world_minutes,early_minute) and path.local_feet.distance_to(early_feet)<.32
			and not _garden().has(BANK.KEY) and _garden().brush=="" and _memories(0),
			"The old page restores its clock and has no invented garden or brush"):
		return false
	if not scene.album.slots.activate(2) or not await _reload():
		return false
	return _check(is_equal_approx(clock.world_minutes,late_minute) and path.local_feet.distance_to(late_feet)<.32
		and BANK.both(_garden()) and _garden().brush=="" and _memories(1)
		and FileAccess.get_file_as_string(scene.album.slots.path(1))==early_bytes
		and FileAccess.get_file_as_string(scene.album.slots.path(2))==late_bytes,
		"Both manual pages survive sleep and reopening without changing their bytes")
