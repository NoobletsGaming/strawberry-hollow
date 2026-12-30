extends "res://tests/sandboxed_test.gd"
## Integrated pause and navigation. The HUD owns the paused SceneTree,
## including when the body has been suspended by a performance.
const OPEN := preload("res://levels/act_i/opening.tscn")
const BOOK := preload("res://ui/menu/journal/pause_journal.gd")
var s
var clock
var checks := 0
var failed := false

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool,line: String) -> bool:
	checks += 1
	if not ok:
		failed=true
		push_error("FAIL "+line)
	else:
		print("PASS ",line)
	return ok

func _key(code: Key) -> void:
	for pressed in [true,false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = pressed
		root.push_input(e,true)

func _idle(count: int) -> void:
	for i in count:
		await process_frame

func _picture(tag: String) -> void:
	await _idle(3)
	print("CHECKPOINT ",tag," ",s.phase," paused=",paused," lens=",s.get_viewport().get_camera_3d().name)

func _open() -> void:
	s=OPEN.instantiate()
	s.automatic=false
	root.add_child(s)
	current_scene=s

func _run() -> void:
	var scratch := OS.get_environment(SANDBOX_ENV)
	clock=root.get_node("WorldClock")
	if not check(sandbox_problem(scratch,OS.get_user_data_dir()).is_empty()
		and is_inside(ProjectSettings.globalize_path(SaveScope.resolve(root.get_node("SaveHub").worlds_dir)),scratch)
		and clock.save_path=="" and root.get_node("AdventureIdentity").is_selected("chibi"),"Private home"):
		quit(2)
		return
	_open()
	var ok := await _visit()
	if is_instance_valid(s):
		if s.adaptive_actor.hud.menu_open:
			s.adaptive_actor.hud.set_menu_open(false)
		s.queue_free()
		await s.tree_exited
	paused=false
	await _idle(6)
	print("STORY BOOK ", checks," checks ", "PASS" if ok and not failed else "FAIL")
	quit(0 if ok and not failed else 1)

func _visit() -> bool:
	s.advance(2.25)
	await _idle(3)
	var b = s.book
	var hud = s.adaptive_actor.hud
	var t: float = s.elapsed
	_key(KEY_ESCAPE)
	await _picture("01-car-options")
	if not check(paused and hud.menu_open and hud.visible and not s._leaving and b.journal._active_page==BOOK.Page.OPTIONS,"Esc in the car opens Options"):
		return false
	var last: Button = b.journal._settings_control._tabs.back()
	var save_area: Rect2 = b._save.get_global_rect()
	var load_area: Rect2 = b._load.get_global_rect()
	check(last.get_global_rect().end.y < save_area.position.y and last.get_global_rect().end.y < load_area.position.y
		and not save_area.intersects(load_area),"Save and Load have a clear row below every category")
	s.advance(11.)
	check(t==s.elapsed and s.phase==&"ride","The car waits for the reader")
	b.journal._tab_buttons[BOOK.Page.GEAR].pressed.emit()
	await _idle(2)
	check(b.gear.is_visible_in_tree() and not b.journal._gear_preview.is_visible_in_tree(),
		"The story gear leaf replaces the ordinary practice inventory")
	b.journal._tab_buttons[BOOK.Page.OPTIONS].pressed.emit()
	_key(KEY_ESCAPE)
	check(not paused and not hud.visible and not hud.menu_open,"Escape restores the film")
	s.advance(56.6)
	s.set_player_position(Vector3(-2.96,-.45,5.35))
	s.advance(.25)
	s.thoughts.refresh()
	await _picture("02-first-thought")
	_key(KEY_F1)
	await _picture("03-expand")
	check(s.compass.ribbon.is_expanded(),"Expand current thought")
	_key(KEY_J)
	await _picture("04-today")
	if not check(paused and b.journal._active_page==BOOK.Page.JOURNAL and b.today.is_visible_in_tree() and not b.journal._journal_art.visible,"J opens Today directly"):
		return false
	b.today.archive_requested.emit()
	check(b._archive and not b.today.visible,"The old field notes are still here")
	_key(KEY_ESCAPE)
	check(paused and b.today.visible,"Escape from an entry returns to Today")
	_key(KEY_ESCAPE)
	check(not paused and hud.visible,"Return to the same exploration HUD")
	s.set_player_position(s.PHOTO_MARK)
	s._ready_for_photo()
	s.photo_pose=&"bunny"
	s.request_photo_join()
	s.advance(3.04)
	await _picture("05-shutter")
	s.advance(14.6)
	s.set_player_position(Vector3(1.65,3.10,-1.68))
	s.advance(.35)
	s.thoughts.refresh()
	await _picture("06-at-box")
	_key(KEY_J)
	await _idle(4)
	b.today.show_memories()
	await _picture("07-moving-day")
	check("moving_day" in s.album.notes.memories and s.phase==&"inside","The picture automatically takes its place in Memories")
	b.journal._tab_buttons[BOOK.Page.OPTIONS].pressed.emit()
	b._save.pressed.emit()
	await _picture("08-save")
	var page = b.pages
	if not check(page.is_visible_in_tree() and paused and not b.journal._settings_control.visible,"A save is inside the book"):
		return false
	page._rows[1].pressed.emit()
	page._action.pressed.emit()
	page._edit.text = "My strawberry box"
	page._action.pressed.emit()
	await _picture("09-named")
	if not check(s.album.slots.info(1).get("name")=="My strawberry box","Store a named page via the pause book"):
		print(s.album.problem," ",s.album.slots.problem)
		return false
	if DisplayServer.get_name()!="headless":
		check(not s.album.photo.is_empty() and not s.album.slots.info(1).preview.is_empty(),"Actual photo and game preview are separate images")
	for i in 3:
		if page.visible and not page._waiting: page.back()
	if not check(not page.visible,"Return to Options after saving"): return false
	b.journal._settings_control._footer.pressed.emit()
	await _picture("10-return")
	check(b._confirm.visible and not s._leaving,"Returning requires confirmation")
	b._cancel.pressed.emit()
	check(not b._confirm.visible and paused and current_scene==s,"Cancel stays in Options")
	_key(KEY_ESCAPE)
	s.request_home_box()
	s.advance(5.8)
	s.thoughts.refresh()
	_key(KEY_J)
	await _picture("11-lunch")
	check(s.thoughts.current.id=="lunch","Completing the box advances the main thought")
	if s.thoughts.list.size()>1:
		b.today.track.emit(&"window")
		check(s.thoughts.current.id=="window" and s.thoughts.list[0].main,"An optional track leaves the main thought in the book")
		s.home.window_seen=true
		s.thoughts.refresh()
		check(s.thoughts.current.id=="lunch" and s.album.notes.tracked=="","The main thought returns when the detour finishes")
	b.journal.select_page(BOOK.Page.OPTIONS)
	b._load.pressed.emit()
	page._rows[1].pressed.emit()
	page._action.pressed.emit()
	await _picture("12-load")
	check(page.visible and current_scene==s and paused,"Load confirmation has not moved the player")
	page._action.pressed.emit()
	var prior: int = s.get_instance_id()
	for i in 45:
		await process_frame
		if is_instance_valid(current_scene) and current_scene.get_instance_id()!=prior:
			break
	if not check(is_instance_valid(current_scene) and current_scene.get_instance_id()!=prior and not paused,"Load remounts the scene, resuming time"):
		return false
	s=current_scene
	s.automatic=false
	await _picture("13-returned")
	if not check(s.phase==&"inside" and not s.home.revealed and s.player_position().distance_to(Vector3(1.65,3.10,-1.68))<.25 and s.photo_pose==&"bunny","Back at the original box with the same pose"):
		return false
	if DisplayServer.get_name()!="headless":
		check(s.photo_frame!=null and s.photo_frame.get_size().x<=640,"The shutter picture came back from disk")
	var prior_story := {"stage":"home","chibi_id":s.trip._chibi,"home_adventure_id":s.trip._home,
		"took_dipper":false,"returned_with":0,"beads":[[1.76,.6552,.036],[2.21,.55,.026]],
		"gestures":{"climbed":true,"balanced":true,"swung":true,"stood_beside":true,"heard_elders":true},
		"deferred":true,"gathered":2,"spent":2,"seams":2,"helped":true,"delegated":true}
	if not check(s.trip._store(prior_story) and s.trip.sleep_to_morning(),"First morning"):
		return false
	s.queue_free()
	await s.tree_exited
	await process_frame
	_open()
	s.advance(.55)
	await _idle(5)
	s.thoughts.refresh()
	await _picture("14-cottage")
	var day = s.hollow.route.day
	var before: float = clock.world_minutes
	var at: Vector3 = day.rounds.neighbours.pip.global_position
	var elapsed: float = day.elapsed
	print("DAY ",s.thoughts.list.map(func(row): return row.id))
	_key(KEY_J)
	await _picture("15-what-now")
	s.advance(3.)
	await _idle(8)
	check(paused and clock.world_minutes==before and day.elapsed==elapsed and at.is_equal_approx(day.rounds.neighbours.pip.global_position),"Time, Pip and the day all pause")
	check(s.thoughts.current.id in ["seeds","glen_call","glen_breakfast","glen_ramble"],"First morning has a current thought")
	check(s.thoughts.list.any(func(row): return row.id=="glen_path"),"A way east before the Glen is discovered")
	s.book.today.track.emit(&"glen_path")
	_key(KEY_ESCAPE)
	await _idle(3)
	check(not paused and s.thoughts.current.id=="glen_path","A playable detour")
	_key(KEY_M)
	await _picture("16-map")
	check(paused and s.book.journal._active_page==BOOK.Page.MAP,"Map shortcut pauses too")
	_key(KEY_ESCAPE)
	return true
