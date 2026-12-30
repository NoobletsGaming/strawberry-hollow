extends "res://tests/sandboxed_test.gd"
## Real scene reloads, including returning to a pre-meadow manual page.
const OPEN := preload("res://levels/act_i/opening.tscn")
const PLACE := preload("res://features/hollow/album/place.gd")
const POST := preload("res://features/hollow/album/postcard.gd")
var s
var clock
var failures := 0
var tests := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> bool:
	tests += 1
	if ok:
		print("PASS ",label)
	else:
		failures += 1
		push_error("FAIL "+label)
	return ok

func _run() -> void:
	clock = root.get_node("WorldClock")
	var scratch := OS.get_environment(SANDBOX_ENV)
	if not check(sandbox_problem(scratch,OS.get_user_data_dir()).is_empty() and
			is_inside(ProjectSettings.globalize_path(SaveScope.resolve(root.get_node("SaveHub").worlds_dir)),scratch) and
			clock.save_path=="" and root.get_node("AdventureIdentity").is_selected("chibi"),"Sandbox and active owner"):
		quit(2)
		return
	clock.set_process(false)
	var ok := await _cycle()
	if is_instance_valid(s):
		s.queue_free()
		await s.tree_exited
	for i in 3:
		await process_frame
	clock.set_process(true)
	print("ALBUM ",tests," checks, ",failures," failed")
	quit(0 if ok and failures==0 else 1)

func _open() -> void:
	s = OPEN.instantiate()
	s.automatic = false
	root.add_child(s)
	current_scene = s

func _reopen(part: StringName, page := -1) -> bool:
	if page>=0 and not check(s.album.slots.activate(page),"Choose page %d, %s" % [page,s.album.slots.problem]):
		return false
	s.queue_free()
	await s.tree_exited
	await process_frame
	clock.load_saved()
	_open()
	if not check(s.album.owns() and s.phase==part,"Expected %s, opened %s" % [part,s.phase]):
		return false
	await physics_frame
	await process_frame
	return true

func _save(index: int, title: String) -> bool:
	var ok: bool = s.album.slots.manual(index,title) if index>0 else s.album.capture(false,true)
	if not ok:
		print("SAVE ",s.album.problem," ",s.album.slots.problem," ",s.trip.problem, " at ",PLACE.describe(s))
	return check(ok,"Save "+title)

func _cycle() -> bool:
	_open()
	if not check(s.album.owns() and s.phase==&"ride","A new journey opens at the car"):
		return false
	s.advance(15.45)
	s.album.advance(.55)
	var first: Dictionary = s.album.slots.info(0)
	if not check(first.get("clock")=="10:30" and first.get("name")=="Autosave",
			"The early autosave uses the light and clock Chibi sees"):
		return false
	if not _save(1,"Up the hill") or not await _reopen(&"ride"):
		return false
	var frozen := FileAccess.get_file_as_string(s.album.slots.path(1))
	check(absf(s.ride.elapsed-15.45)<.02 and absf(s.elapsed-15.45)<.02,"Camera journey resumes within a frame")
	s.advance(42.5)
	s.album.advance(26.)
	check(s.album.slots.info(0).elapsed > 55. and FileAccess.get_file_as_string(s.album.slots.path(1)) == frozen,
		"Periodic Continue advances without touching the named page")
	for i in 3:
		s.request_enter()
		s.advance(1.25)
	s.set_player_position(s.PHOTO_MARK)
	s.photo_pose = &"bunny"
	s.request_photo_join()
	s.advance(1.5)
	if not check(s.phase==&"photo","Pose chosen") or not _save(0,"In the garden") or not await _reopen(&"photo"):
		return false
	s.advance(16.)
	if not check(s.phase==&"inside" and s.shutter_count==1 and s.photo_pose==&"bunny","The shutter fires once, in the chosen pose"):
		return false
	# Verify the PNG round trip even on the headless test renderer.
	var paint := Image.create(64,36,false,Image.FORMAT_RGB8)
	paint.fill(Color("d48853"))
	s.album.keep_photo(paint)
	var photo: String = s.album.photo
	s.album.notes.memories.append("moving_day")
	s.set_player_position(Vector3(1.65,3.10,-1.68))
	s.request_home_box()
	s.advance(1.1)
	if not _save(0,"The box") or not await _reopen(&"box"):
		return false
	check(s.album.photo==photo and s.photo_frame!=null and s.photo_frame.get_size()==Vector2(64,36)
			and s.album.notes.memories==["moving_day"],"The photograph and the page survived")
	s.advance(6.)
	s.set_player_position(Vector3(3.56,.12,-4.23))
	s.request_interaction(&"lunch")
	s.advance(12.)
	if not _save(0,"Lunch") or not await _reopen(&"lunch"):
		return false
	check(absf(s.lunch.elapsed-12.)<.1,"No replay of the early part of lunch")
	s.advance(21.)
	s.set_player_position(Vector3(1.65,3.1,-1.68))
	s.request_interaction(&"trainers")
	if not _save(2,"Just one thing left") or not await _reopen(&"home_complete"):
		return false
	check(s.gear.has_item(&"trainers") and not s.gear.has_item(&"scarf"),"Partial outfit")
	check(s.player_position().distance_to(Vector3(1.65,3.1,-1.68)) < .24,"A safe upstairs position")
	check(s.album.slots.info(2).name=="Just one thing left","Custom name")
	check(FileAccess.get_file_as_string(s.album.slots.path(1))==frozen,"Several autosaves leave the first page byte-identical")
	var mismatched := PLACE.describe(s)
	mismatched.part = "departed"
	check(not PLACE.valid(mismatched),"An indoor checkpoint cannot masquerade as the park")
	# Resume an adventure with an established bed but no photograph in its
	# older journey record. This is also the pre-expansion migration.
	var before := {"stage":"home","chibi_id":s.trip._chibi,"home_adventure_id":s.trip._home,
		"took_dipper":false,"returned_with":0,"beads":[[1.76,.6552,.036],[2.21,.55,.026]],
		"gestures":{"climbed":true,"balanced":true,"swung":true,"stood_beside":true,"heard_elders":true},
		"deferred":true,"gathered":2,"spent":2,"seams":2,"helped":true,"delegated":true}
	if not check(s.trip._store(before) and s.trip.sleep_to_morning(),"Older home wakes once") or not await _reopen(&"hollow"):
		return false
	s.advance(.25)
	var route = s.hollow.route
	var day = route.day
	if not check(day.awake and is_instance_valid(day.glen) and day.glen.record.owns(),"One garden owner"):
		return false
	var dawn: float = clock.world_minutes
	route.traversal.at_mark(Vector3(27.,2.23,-36.7),.45)
	await physics_frame
	await physics_frame
	s.advance(.2)
	s.album.notes.tracked = "glen_path"
	if not _save(3,"A bag of seeds"):
		return false
	var meadow := FileAccess.get_file_as_string(s.album.slots.path(3))
	var p: Vector3 = route.traversal.local_feet
	if not await _reopen(&"home_complete",2):
		return false
	check(s.trip.read().is_empty() and clock.world_minutes<dawn and s.gear.has_item(&"trainers"),"Early page restores clock and active journey")
	if not _save(0,"Room again") or not await _reopen(&"hollow",3):
		return false
	var back = s.hollow.route
	check(s.trip.read().get("stage")=="morning" and clock.world_minutes==dawn and s.album.notes.tracked=="glen_path","Return to same morning")
	print("CLEARING ",p," after ",back.traversal.to_local(s.player_position()))
	check(back.traversal.to_local(s.player_position()).distance_to(p)<.4,"Return to the saved clearing")
	check(meadow==FileAccess.get_file_as_string(s.album.slots.path(3)) and frozen==FileAccess.get_file_as_string(s.album.slots.path(1)),"Loading and sleeping leave manual pages byte-identical")
	var book = s.album.slots
	var doc: Dictionary = SaveFile.parse(book.path(2))
	var bad := doc.duplicate(true)
	bad.records.hollow_album.data.chibi_id = "somebody_else"
	check(not book._check(bad).is_empty(),"Cross-character page refused")
	bad = doc.duplicate(true)
	bad.records.hollow_glen.version += 1
	check(not book._check(bad).is_empty(),"Newer garden version refused")
	bad = doc.duplicate(true)
	bad.records.hollow_album.data.place.feet = [NAN,0,0]
	check(not book._check(bad).is_empty(),"Nonfinite saved position refused")
	# Crash after a durable load request, before writing any live records.
	if not check(SaveFile.write(book._pending(),doc,book._intent,""),"Simulated interrupted load") or not await _reopen(&"home_complete"):
		return false
	check(s.trip.read().is_empty() and SaveFile.parse(s.album.slots._pending()).get("done",false),"Completed the pending request on mount")
	if not await _reopen(&"ride",1):
		return false
	check(s.album.photo.is_empty() and s.photo_frame==null and s.album.notes.memories.is_empty(),"Earlier memories stay earlier")
	return true
