extends "res://tests/test_glen_walk.gd"
## Disposable fixture only. Earn the two prints through the garden's commands,
## then exercise a missing, stale and recoverable level record against real
## album pages. The setup stages positions; this is a save test, not a walk.
const SLOTS := preload("res://features/hollow/album/bookmarks.gd")
const LABEL := preload("res://features/hollow/morning/bedside_postcard.gd")
const SILL := preload("res://features/hollow/glen/rain/sill_book.gd")
const EAST := Vector3(105.46,8.20,-39.75)

var scratch := ""


func _run() -> void:
	scratch = OS.get_environment(SANDBOX_ENV)
	var hub := root.get_node("SaveHub")
	clock = root.get_node("WorldClock")
	var identity := root.get_node("AdventureIdentity")
	if not _check(DisplayServer.get_name() == "headless"
			and sandbox_problem(scratch,OS.get_user_data_dir()).is_empty()
			and is_inside(ProjectSettings.globalize_path(hub.app.dir),scratch)
			and is_inside(ProjectSettings.globalize_path(SaveScope.resolve(hub.worlds_dir)),scratch)
			and root.get_node("GameSettings").settings_path_override == ""
			and clock.save_path == "" and identity.is_selected("chibi"),
			"Disposable character, clock and world"):
		quit(2)
		return
	owner = identity.chibi_id()
	home = identity.home_adventure_id()
	dt = 1.0 / Engine.physics_ticks_per_second
	var ticking: bool = clock.is_processing()
	clock.set_process(false)
	_open()
	var ok: bool = await _visit()
	if is_instance_valid(scene):
		scene.queue_free()
		await scene.tree_exited
	clock.set_process(ticking)
	for i in 4:
		await process_frame
	print("GARDEN RECOVERY ","PASS" if ok else "FAIL")
	quit(0 if ok else 1)


func _close() -> void:
	scene.queue_free()
	await scene.tree_exited
	glen = null
	path = null
	await process_frame


func _reopen_disk() -> void:
	clock.load_saved()
	_open()
	await _wait(.35)
	if is_instance_valid(scene.hollow.route):
		path = scene.hollow.route.traversal
		glen = scene.hollow.route.day.glen


func _raw(pathname: String, text: String) -> bool:
	# Never write outside the fresh runner's user directory, even if a scope
	# unexpectedly resolves somewhere else.
	if not _check(is_inside(ProjectSettings.globalize_path(pathname),scratch),"Private fixture path"):
		return false
	var file := FileAccess.open(pathname,FileAccess.WRITE)
	if not file:
		return _check(false,"Open private fixture")
	var ok := file.store_string(text)
	file.close()
	return _check(ok,"Write private fixture")


func _remove(pathname: String) -> bool:
	if not _check(is_inside(ProjectSettings.globalize_path(pathname),scratch),"Private removal path"):
		return false
	return not FileAccess.file_exists(pathname) or _check(
		DirAccess.remove_absolute(ProjectSettings.globalize_path(pathname)) == OK,"Remove private fixture")


func _act(verb: String, side := -1, value: Variant = "") -> bool:
	var ok: bool = glen._commit(verb,side,value)
	if not ok:
		print("GARDEN ",verb," ",glen._brief," ",glen.record.problem)
	return _check(ok,"Fixture action "+verb)


func _page(index: int, title: String) -> bool:
	scene.thoughts.refresh()
	return _check(scene.album.slots.manual(index,title),"Save "+title)


func _visit() -> bool:
	if not _fixture() or not await _reload():
		return false
	# The first page is genuinely before the Glen. The second has a
	# same-owner, valid garden and an east-bank position, but no prints.
	if not _page(1,"Before the gate"):
		return false
	for action in ["arrive","tickle","mend","brush","mend","reach_stream","meet_cress","grow_crossing","reach_east"]:
		var site := 6 if action == "tickle" else -1
		var value: Variant = "1111" if action == "grow_crossing" else ""
		if not _act(action,site,value):
			return false
	for side in 3:
		if not _act("rain_find",side):
			return false
	if not _act("rain_tip",0) or not _act("rain_bowl") or not _act("rain_tip",0):
		return false
	for side in 2:
		var stamp := [side,"0000",0,""]
		if not _act("rain_launch",side,stamp):
			return false
		clock.advance_minutes(10.)
		if not _act("rain_greet",side,glen.record.state.rain.cast) or not _act("rain_bank",side):
			return false
	path.at_mark(EAST,-PI*.5)
	await _wait(.52)
	if not _check(path.local_feet.x >= 103.5 and path.grounded,"Stand at the east pool") or not _page(2,"Before the prints"):
		return false
	var book = scene.album.slots
	var early: Dictionary = SaveFile.parse(book.path(2))
	var home_page: Dictionary = SaveFile.parse(book.path(1))
	var garden_path: String = glen.record.scope().path_of(glen.record)
	var earlier: Dictionary = early.records.hollow_glen
	if not _check(glen.record._check(earlier.data).is_empty(),"Earlier garden is valid and belongs to this owner"):
		return false
	if not _act("sill_sow",0,[0,"1111"]) or not _act("sill_sow",1,[0,"0000"]):
		return false
	if not _act("rain_bowl") or not _act("rain_tip",0):
		return false
	clock.advance_minutes(10.)
	if not _act("sill_print",0,[1,"hum"]) or not _act("sill_print",1,[1,"look"]):
		return false
	await _wait(.16)
	if not _page(3,"A stream between us"):
		return false
	var later: Dictionary = SaveFile.parse(book.path(3))
	var good: Dictionary = later.records.hollow_glen
	var page_bytes := FileAccess.get_file_as_string(book.path(3))
	var home_bytes := FileAccess.get_file_as_string(book.path(1))
	if not _check("glen_kept_rain_garden" in later.records.hollow_album.data.notes.memories
			and SILL.both(good.data.garden),"The saved page contains the earned pair"):
		return false
	if not _check(SLOTS.garden_matches(later.records.hollow_album.data,good.data.garden)
			and not SLOTS.garden_matches(later.records.hollow_album.data,earlier.data.garden)
			and not SLOTS.garden_matches(later.records.hollow_album.data,{}),"Pair needs the matching garden"):
		return false
	if not _check(SLOTS.garden_matches(home_page.records.hollow_album.data,earlier.data.garden)
			and SLOTS.garden_matches(home_page.records.hollow_album.data,{}),"Earlier home needs no Glen"):
		return false
	# A return to the cottage still carries the paired print in the book.
	# This isolates the memory requirement from the east-position requirement.
	path.at_mark(Vector3(27.,2.2,-36.7),.45)
	await _wait(.52)
	if not _page(4,"The prints at home"):
		return false
	var west: Dictionary = SaveFile.parse(book.path(4))
	var west_album: Dictionary = west.records.hollow_album.data
	if not _check(west_album.has("rain_pair") and SLOTS.valid_pair(west_album.rain_pair,west_album.minute),
			"Both first print identities travel with the photograph"):
		return false
	var legacy: Dictionary = west_album.duplicate(true)
	legacy.erase("rain_pair")
	var other_branch: Dictionary = west.records.duplicate(true)
	other_branch.hollow_album.data.rain_pair[0][0] = "2222"
	if not _check(SLOTS.garden_matches(legacy,good.data.garden)
			and not book._validate_parts(other_branch).is_empty(),
			"An older paired page is valid but another line cannot silently replace a print"):
		return false
	var mixed: Dictionary = west.records.duplicate(true)
	mixed.hollow_glen = earlier.duplicate(true)
	if not _check(float(west_album.place.feet[0]) < 33.4
			and "glen_kept_rain_garden" in west_album.notes.memories
			and not SLOTS.garden_matches(west_album,{})
			and not SLOTS.garden_matches(west_album,earlier.data.garden)
			and book._validate_parts(west.records).is_empty()
			and not book._validate_parts(mixed).is_empty(),
			"A valid earlier garden cannot stand in for the paired prints at home"):
		return false
	path.at_mark(EAST,-PI*.5)
	await _wait(.52)
	if not _check(scene.album.capture(true),"Keep the east viewpoint on Continue"):
		return false
	await _close()
	var card := Node.new()
	root.add_child(card)
	if not _check(LABEL.caption(card,true).contains("Rainwater Hollow"),
			"Title recognises the intact east garden"):
		card.queue_free()
		return false
	# Both files missing must not silently reset an earned garden.
	if not _remove(garden_path) or not _remove(garden_path + SaveFile.BACKUP):
		card.queue_free()
		return false
	if not _check(LABEL.caption(card,true).is_empty(),"Title does not promise a missing garden"):
		card.queue_free()
		return false
	await _reopen_disk()
	if not _check(scene.album.recovery_only and not scene.album.capture(true)
			and not scene.album.slots.manual(4,"Do not overwrite") and scene.album.slots.info(3).name == "A stream between us",
			"Missing garden permits recovery without a new save"):
		card.queue_free()
		return false
	if not _check(scene.album.slots.activate(3),"Recover the complete page") or not await _reload():
		card.queue_free()
		return false
	if not _check(SILL.both(glen.record.state) and path.local_feet.distance_to(EAST)<.4,
			"Recovered both prints and the east position"):
		card.queue_free()
		return false
	# A valid earlier garden from the same owner is still not the paired page.
	await _close()
	if not _raw(garden_path,SaveFile.encode(earlier,"")) or not _remove(garden_path + SaveFile.BACKUP):
		card.queue_free()
		return false
	if not _check(LABEL.caption(card,true).is_empty(),"Title refuses a stale same-owner garden"):
		card.queue_free()
		return false
	await _reopen_disk()
	if not _check(scene.album.recovery_only and scene.album.slots.activate(3),"Recover over the stale garden") \
			or not await _reload():
		card.queue_free()
		return false
	if not _check(SILL.both(glen.record.state),"The second recovery restores the pair"):
		card.queue_free()
		return false
	# Explicit recovery may replace truncated JSON, never a recognizable
	# foreign adventure or a garden from a later version of the game.
	await _close()
	if not _raw(garden_path,"{") or not _raw(garden_path + SaveFile.BACKUP,"["):
		card.queue_free()
		return false
	await _reopen_disk()
	if not _check(scene.album.recovery_only,"Two damaged copies offer safe pages"):
		card.queue_free()
		return false
	var protected: Dictionary = good.duplicate(true)
	protected.version += 1
	if not _raw(garden_path,SaveFile.encode(protected,"")) or not _check(
			not scene.album.slots.activate(3) and SaveFile.parse(garden_path) == protected,
			"Newer garden replaced nothing and is still intact"):
		card.queue_free()
		return false
	protected = good.duplicate(true)
	protected.data.home_adventure_id = "another-world"
	if not _raw(garden_path,SaveFile.encode(protected,"")) or not _check(
			not scene.album.slots.activate(3) and SaveFile.parse(garden_path) == protected,
			"A foreign garden is left untouched"):
		card.queue_free()
		return false
	if not _raw(garden_path,"{") or not _check(scene.album.slots.activate(3)
			and FileAccess.get_file_as_string(garden_path + SaveFile.DAMAGED) == "{",
			"Confirmed page repairs the garden and preserves the damaged bytes") or not await _reload():
		card.queue_free()
		return false
	if not _check(SILL.both(glen.record.state),"Both flowers survive damaged-file recovery"):
		card.queue_free()
		return false
	# The ordinary loader may use a checked backup; the title never repairs it.
	await _close()
	if not _raw(garden_path,"{") or not _raw(garden_path + SaveFile.BACKUP,SaveFile.encode(good,"")):
		card.queue_free()
		return false
	if not _check(LABEL.caption(card,true).is_empty(),"Title leaves backup recovery to Play"):
		card.queue_free()
		return false
	await _reopen_disk()
	if not _check(scene.album.owns() and glen.record.load_result == SaveLoad.Result.BACKUP
			and SILL.both(glen.record.state),"A valid backup restores the paired garden"):
		card.queue_free()
		return false
	if not _check(FileAccess.get_file_as_string(scene.album.slots.path(3)) == page_bytes
			and FileAccess.get_file_as_string(scene.album.slots.path(1)) == home_bytes,"Recovery leaves manual pages intact"):
		card.queue_free()
		return false
	if not _check(scene.album.slots.activate(1),"Return to the early home") or not await _reload():
		card.queue_free()
		return false
	await _close()
	if not _remove(garden_path) or not _remove(garden_path + SaveFile.BACKUP):
		card.queue_free()
		return false
	var allowed := _check(not LABEL.caption(card,true).is_empty(),"An earlier home may have no Glen file")
	card.queue_free()
	return allowed
