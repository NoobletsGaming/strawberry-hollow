extends "res://tests/sandboxed_test.gd"
## A real local meadow without the renderer. finish(..., true) represents
## one witnessed contact from the player view, never an elapsed-time reward.
const ROUNDS := preload("res://features/hollow/rounds/rounds.gd")
const GARDEN := preload("res://features/hollow/meadow/meadow_sim.gd")
const GLADE := preload("res://features/hollow/meadow/glade.gd")
const POCKETS := preload("res://features/hollow/nursery/pockets.gd")
const RECORD := preload("res://features/hollow/morning/journey_record.gd")

class Visit extends Node3D:
	var continue_story := true
	var trip := preload("res://features/hollow/morning/checkpoint.gd").new()


# Reuse the day's actual invitation and handover. Only the final playback
# is replaced. Range, thresholds, assets and source routing are production code.
const POST_VIEW := preload("res://features/hollow/neighbours/visits.gd")

class Ear extends "res://features/hollow/neighbours/visits.gd":
	var heard: Array[AudioStream] = []

	func _play_contact() -> void:
		heard.append(_touch.stream)


class SoundBank extends Node3D:
	var route: Node
	var traversal := {"local_feet": Vector3.ZERO}
	var guest := preload("res://features/hollow/meadow/bee.gd").new()
	var ear := Ear.new()
	var crowns: Array[Vector3] = []

	func mount() -> void:
		route = self
		add_child(guest)
		guest.setup(null)
		ear.setup(self,self)
		ear._attach_listener(self)

	func watch(view: Dictionary, frames: int) -> void:
		for i in frames:
			guest.advance(0.1,fposmod(float(view.now),1440.0)/60.0,traversal.local_feet,crowns)
			ear.advance(0.1,view)

	func buses(settings: Node) -> bool:
		var water := preload("res://features/hollow/rounds/round_view.gd").new()
		var bank := preload("res://features/hollow/trail/listening.gd").new()
		var brush := preload("res://features/hollow/nursery/welcome.gd").new()
		add_child(water)
		add_child(bank)
		add_child(brush)
		water._water_player()
		brush._guest_player()
		var leaf := bank._layer(null)
		var fx := AudioServer.get_bus_index(&"SFX")
		var foley := AudioServer.get_bus_index(&"Foley")
		if fx < 0 or foley < 0:
			return false
		var prior := AudioServer.is_bus_mute(fx)
		var gain := AudioServer.get_bus_volume_db(fx)
		settings._set_bus_volume(&"SFX",0.0)
		var muted := AudioServer.is_bus_mute(fx) and AudioServer.get_bus_send(foley) == &"SFX" \
				and AudioServer.get_bus_send(fx) == &"Master" and ear._touch.bus == &"Foley" \
				and water._voice.bus == &"SFX" and leaf.bus == &"SFX" and brush._sound.bus == &"SFX"
		AudioServer.set_bus_volume_db(fx,gain)
		AudioServer.set_bus_mute(fx,prior)
		return muted


var clock: Node
var level: Visit
var garden: GARDEN
var rounds: ROUNDS
var nursery: POCKETS
var root_id := 0
var home := 0
var _views := {}

func _sample_post(steps: Array) -> bool:
	for minutes in steps:
		clock.advance_minutes(minutes)
		if not garden.sync():
			return _check(false,garden.problem)
		var v := rounds.post()
		if v.is_empty():
			return _check(false,"No current visit state")
		_views[floori(v.now) % 1440] = v
	return true


func _listener_test() -> bool:
	if not _check(_views.has_all([475,476,491,492,527,528,530]) and not _views[527].pouch and _views[528].pouch,
			"Samples straddle the first real handover"):
		return false
	var yard := SoundBank.new()
	level.add_child(yard)
	yard.mount()
	var ok := _check(yard.buses(root.get_node("GameSettings")),"Foley and every meadow player follow SFX mute")
	if ok:
		ok = _listen(yard)
	yard.ear.reset()
	yard.free()
	return ok


func _listen(yard: SoundBank) -> bool:
	var ear := yard.ear
	var sill := POST_VIEW.ROUTE.LETTER
	var tray := POST_VIEW.POST.TEA
	ear.advance(0.0,_views[475])
	yard.traversal.local_feet = sill+Vector3.BACK*3.16
	yard.watch(_views[476],2)
	yard.traversal.local_feet = sill+Vector3.BACK*3.14
	yard.watch(_views[476],2)
	if not _check(ear.delivered and ear.heard.is_empty(),"A distant letter stays quiet after approaching"):
		return false
	ear.advance(0.0,_views[475])
	yard.watch(_views[476],3)
	if not _check(ear.heard == [POST_VIEW.SLIDE],"One in-range contact when the seal settles"):
		return false
	yard.traversal.local_feet = tray+Vector3.BACK*0.84
	yard.watch(_views[491],52)
	yard.watch(_views[492],14)
	if not _check(ear.heard.size() == 1 and ear.post._together > 1.38,"Both seated before the drop"):
		return false
	yard.watch(_views[492],5)
	yard.watch(_views[527],2)
	yard.watch(_views[528],5)
	if not _check(ear.heard == [POST_VIEW.SLIDE,POST_VIEW.DROP] and ear.post._worn > 0.70,
			"The cup answers once and the pouch is still in motion"):
		return false
	yard.watch(_views[528],7)
	if not _check(ear.heard == [POST_VIEW.SLIDE,POST_VIEW.DROP,POST_VIEW.FOLD],
			"One brush of the shoulder, no duplicate taps"):
		return false
	ear.heard.clear()
	ear.advance(0.0,_views[527])
	yard.watch(_views[527],3)
	yard.watch(_views[530],10)
	if not _check(ear.post._worn == 1.0 and ear.heard.is_empty(),"Skip the exchange silently"):
		return false
	ear.reset()
	ear.setup(yard,yard)
	ear._attach_listener(yard)
	ear.advance(0.0,_views[530])
	yard.watch(_views[530],20)
	return _check(ear.delivered and ear.post._together > 1.5 and ear.post._worn == 1.0 \
			and ear.heard.is_empty() and not ear._touch.playing,"Replay the seated view without past sounds")


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, why: String) -> bool:
	if ok:
		print("PASS: ",why)
	else:
		push_error("FAIL: " + why)
	return ok


func _run() -> void:
	clock = root.get_node("WorldClock")
	var hub := root.get_node("SaveHub")
	var scratch := OS.get_environment(SANDBOX_ENV)
	if not _check(DisplayServer.get_name() == "headless" and sandbox_problem(scratch,OS.get_user_data_dir()).is_empty()
			and is_inside(ProjectSettings.globalize_path(hub.app.dir),scratch)
			and is_inside(ProjectSettings.globalize_path(SaveScope.resolve(hub.worlds_dir)),scratch)
			and clock.save_path == "" and root.get_node("AdventureIdentity").is_selected("chibi"), "Disposable home"):
		quit(1)
		return
	var ticking := clock.is_processing()
	clock.set_process(false)
	var ok := _validation() and _open(true) and _prepare()
	if ok and await _reload():
		ok = _roots() and _care() and _resident()
		if ok:
			ok = await _return()
	else:
		ok = false
	await _close()
	clock.set_process(ticking)
	print("HOLLOW_NURSERY ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)


func _validation() -> bool:
	var card := preload("res://features/hollow/moss/choices.gd").new()
	card._down = {"touch-2":true,"key-69":true,"pad-4-2":true,"pad-44-2":true}
	card._owner = "touch-2"
	card._hit = &"take"
	card.armed = true
	card._controller(4,false)
	var releases := not card._down.has("pad-4-2") and card._down.size() == 3 and card.armed
	card.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
	releases = releases and not card.armed and card._down.is_empty() and card._owner.is_empty()
	card.free()
	if not _check(releases,"Lose only the disconnected controller and never sow from a stale release"):
		return false
	var isolated := GARDEN.new()
	var world := SimWorld.new()
	isolated._world = world
	isolated._meadow = world.spawn({GARDEN.MEADOW: {"built":0}})
	world.once(GARDEN.SITES[0])
	var desk := isolated.nursery
	var ok := desk.bind(isolated) and not desk._vacant([0,1,2],0)
	world.add_component(isolated._meadow,POCKETS.KEY,POCKETS.ORIGINAL.merged({"bed1":0},true))
	ok = ok and not desk.bind(isolated)
	world.set_field(isolated._meadow,POCKETS.KEY,&"bed1",1)
	world.set_field(isolated._meadow,POCKETS.KEY,&"soil0",1)
	ok = ok and not desk.bind(isolated)
	isolated.free()
	return _check(ok,"Respect a set-aside root and reject duplicate beds or a future ground mark")


func _open(fresh := false) -> bool:
	level = Visit.new()
	root.add_child(level)
	var id := root.get_node("AdventureIdentity")
	if not level.trip.can_open(level):
		return _check(false,level.trip.problem)
	clock.bind_adventure(id.adventure_id())
	rounds = ROUNDS.new()
	var session := LivingWorld.open(level,&"act_i",null,true,[rounds])
	if not level.trip.mount(session):
		return _check(false,level.trip.problem)
	if fresh:
		var data := {"stage":"home", "chibi_id":id.chibi_id(), "home_adventure_id":id.home_adventure_id(),
			"took_dipper":false, "returned_with":0, "beads":[[1.76,0.6552,0.036],[2.21,0.55,0.026]],
			"gestures":{"climbed":true,"balanced":true,"swung":true,"stood_beside":true,"heard_elders":true},
			"deferred":true, "gathered":2, "spent":2, "seams":2, "helped":true, "delegated":true}
		if not _check(level.trip.read().is_empty() and level.trip._check(data).is_empty()
				and level.trip._store(data) and level.trip.sleep_to_morning(), "First morning"):
			return false
	elif not _check(level.trip.load_result == SaveLoad.Result.SAVE and level.trip.read().get("stage") == "morning",
			"Restore the saved morning"):
		return false
	garden = GARDEN.new()
	level.add_child(garden)
	if not _check(garden.bind_world_session(session) and rounds.begin(garden,level.trip), "Bind the real care rule"):
		return false
	nursery = garden.nursery
	return true


func _close() -> void:
	if is_instance_valid(level):
		level.queue_free()
		await level.tree_exited
		await process_frame


func _reload() -> bool:
	if not _check(garden.flush(), "Settle the current state through SimRecord"):
		return false
	await _close()
	clock.load_saved()
	return _open()


func _act(verb: StringName, id: int, dest := -1) -> bool:
	var token := nursery.begin(verb,id,dest)
	return token > 0 and nursery.finish(token,true) and not nursery.finish(token,true)


func _prepare() -> bool:
	if not _check(garden.gather() and garden.build() and garden.plant(0), "A planted meadow and an empty shelter"):
		return false
	home = nursery.state().home_id
	root_id = garden.flower(0).id
	var note := RECORD.blank_journal()
	note.flower_id = root_id
	note.flower_pose = 0
	note.observed_minute = floori(clock.world_minutes)
	return _check(home > 0 and root_id > 0 and level.trip.remember(note)
		and not garden._world.has_component(home,POCKETS.KEY), "One witnessed seedling on a pre-nursery save")


# Same real plant, controls and care service on both sides of a move.
func _water_prompt(first: String, line: String) -> bool:
	var plant := garden.flower(0)
	return plant.get("id") == root_id and GLADE.water_label(plant,0,rounds) == first \
		and GLADE._observe_plant(plant,false) == line


func _roots() -> bool:
	if not _check(_water_prompt("Water",""),"A fresh shoot can take its first drink"):
		return false
	var world := garden._world
	var old := nursery.state()
	if not _check(old.beds == [0,1,2] and old.spare == 3 and old.reed == 0
			and not world.has_component(home,POCKETS.KEY) and not nursery.begin(&"move",root_id,4)
			and not nursery.begin(&"move",home,1), "Legacy homes load unchanged and only roots use flower pockets"):
		return false
	var token := nursery.begin(&"move",root_id,1)
	if not _check(token > 0 and rounds._rule.reserved(world,root_id) and not rounds.reserve(0)
			and nursery.cancel(token) and not nursery.finish(token,true) and nursery.state() == old,
			"Interrupted lift leaves no change and releases the flower"):
		return false
	if not _check(rounds.reserve(0) and not nursery.begin(&"move",root_id,1) and rounds.help(&"flower",0)
			and world.pending_commands() == 1 and not nursery.begin(&"move",root_id,1),
			"A raised can and its pending command own the root"):
		return false
	if not _check(_water_prompt("","A bead runs down the stem."),"The drink is still on its way"):
		return false
	clock.advance_minutes(1)
	if not garden.sync():
		return _check(false,garden.problem)
	var live := garden.flower(0)
	if not _check(live.watered_by == "chibi" and _act(&"move",root_id,1) and garden.flower(0) == live
			and nursery.state().beds == [1,0,2] and nursery.root_position(0) == POCKETS.bed_position(1)
			and nursery.state().marks[0] == world.tick and level.trip.read().journal.flower_id == root_id,
			"Move the very same watered plant and preserve its journal identity"):
		return false
	if not _check(_water_prompt("","All watered for now.") and GLADE._observe_plant(live) == GLADE.FIRST_MARKS[live.petal],
			"The moved shoot can rest and the close view still notices its leaves"):
		return false
	if not _check(garden.flower(0).petal == 0 and not world.get_component(root_id,GARDEN.SITE).has("petal")
			and not garden.plant(1,-1) and not garden.plant(1,3) and garden.state().seeds == 2
			and garden.can_plant(1) and garden.can_plant(2), "Original flower and unspent seeds on invalid choice"):
		return false
	if not _check(garden.plant(1,1) and garden.plant(2,2) and nursery.state().marks[0] == -1
			and not nursery.begin(&"move",root_id,0) and garden.state().seeds == 0,
			"Replant the old patch without consuming an occupied pocket"):
		return false
	# Drop authority in the ordinary clock save callback, before the
	# simulation can write. Retry must persist the one pending change.
	token = nursery.begin(&"move",root_id,3)
	if not _check(token > 0,"Reserve the real spare before the next clock tick"):
		return false
	var due := world.tick + 1
	clock.advance_minutes(1)
	var scope: SaveScope = level.trip.scope()
	var timer: SaveParticipant = clock.get("_participant")
	var revoke := func(_p: SaveParticipant, _ok: bool) -> void: scope.authority = false
	timer.scope().written.connect(revoke,CONNECT_ONE_SHOT)
	var saved := nursery.finish(token,true)
	if timer.scope().written.is_connected(revoke):
		timer.scope().written.disconnect(revoke)
	var isolated := not scope.authority and nursery.state().is_empty()
	scope.authority = true
	if not _check(isolated and not saved and world.tick == due and garden.pending and not nursery.begin(&"move",root_id,1)
			and garden.flush() and not nursery.finish(token,true) and nursery.state().spare == 1
			and nursery.root_position(0) == POCKETS.CRADLE and garden.flower(0).id == root_id,
			"An interrupted save retries once in a full garden with a real spare"):
		return false
	return _check(_act(&"reeds",home,1) and nursery.reed_position() == POCKETS.EAST_REEDS
		and nursery.state().cover[4] == 0.0 and nursery.state().cover[1] == 0.0
		and _act(&"mend",home,1) and nursery.state().cover[1] == 1.0 and not nursery.begin(&"mend",home,1),
		"Move empty reeds, mend one of two disturbed places and leave the other alone")


func _care() -> bool:
	clock.advance_minutes(360)
	if not _check(garden.sync() and is_equal_approx(nursery.state().cover[4],0.5),"The other patch heals on world time"):
		return false
	if not _check(_water_prompt("Add a drop","All watered for now.") and rounds.can_help(&"flower",0)
			and garden.flower(0).watered_by == "chibi" and nursery.root_position(0) == POCKETS.CRADLE,
			"Six hours later the same root can take another drop without asking for water"):
		return false
	var guarded := false
	for i in 360:
		clock.advance_minutes(1)
		if not garden.sync():
			return _check(false,garden.problem)
		var visit := rounds.state()
		if not guarded and visit.kind == "flower" and visit.phase == "travel":
			guarded = visit.target == garden.flower(visit.site).id and not nursery.begin(&"move",visit.target,1)
			if not guarded:
				return _check(false,"A helper lost her target mid-flight")
	return _check(guarded and nursery.state().cover[4] == 1.0 and not nursery.begin(&"mend",home,4),
		"Fairy care keeps its target and an old scuff heals unattended")


func _resident() -> bool:
	for i in 6:
		if not level.trip.sleep_to_morning(true) or not garden.sync():
			return _check(false,"Advance to dawn")
		if garden.state().resident:
			break
	var bee: int = garden.state().resident_id
	var record := garden._world.get_component(bee,GARDEN.BEE)
	var brush := nursery.begin(&"brush",bee)
	if not _check(bee > 0 and brush > 0 and not nursery.finish(brush,false) and not nursery.state().trusted
			and not nursery.begin(&"reeds",home,0) and not nursery.begin(&"invite",bee,0),
			"An actual resident settles at the new berth and cannot be moved by surprise"):
		return false
	if not _sample_post([55,1,3]):  # 07:55, 07:56, 07:59
		return false
	# Lift a free root just before tea, then place it at the actual
	# invitation tick. Unrelated work must not hold up either friend.
	var spare: int = nursery.state().spare
	var ticket := 0
	var flower := 0
	for i in 3:
		flower = garden.flower(i).id
		ticket = nursery.begin(&"move",flower,spare)
		if ticket:
			break
	if not _check(ticket > 0 and rounds._rule.reserved(garden._world,flower),"Hold the selected root at 07:59"):
		return false
	clock.advance_minutes(1)
	if not _check(garden.sync() and rounds.post().meeting and nursery.aim(ticket,spare)
			and nursery.finish(ticket,true) and not nursery.active() and nursery.state().spare != spare
			and not nursery.begin(&"brush",bee) and rounds.post().meeting,
			"Nestle a flower during tea and leave the bee to finish her visit"):
		return false
	if not _sample_post([11,1,35,1,2,50]) or not _listener_test():
		return false
	if not _check(garden.sync() and rounds.post().pouch and not nursery.state().trusted
			and _act(&"brush",bee) and nursery.state().trusted and not nursery.begin(&"brush",bee),
			"The postmaster's friendship is separate from Chibi's gentle brush"):
		return false
	var invitation := nursery.begin(&"invite",bee,0)
	return _check(invitation > 0 and not nursery.finish(invitation,false) and nursery.state().reed == 1
		and _act(&"invite",bee,0) and nursery.state().reed == 0 and nursery.state().marks[5] >= 0
		and garden._world.get_component(bee,GARDEN.BEE) == record and rounds.post().pouch,
		"Only an accepted invitation moves occupied reeds, preserving this bee and her pouch")


func _return() -> bool:
	var view := nursery.state()
	var old := nursery
	var unfinished := old.begin(&"mend",home,5)
	if not _check(unfinished > 0,"Begin a repair before interruption") or not await _reload():
		return false
	if not _check(nursery.state() == view and not nursery.active() and not old.finish(unfinished,true)
			and not nursery.finish(unfinished,true) and garden._world.query([GARDEN.BEE]).size() == 1
			and rounds.post().pouch and garden.flower(0).id == root_id and level.trip.read().journal.flower_id == root_id
			and level.trip.read().journal.flower_pose == 0 and garden._world.query([GARDEN.SITE]).size() == 3
			and garden.flower(0).petal == 0 and garden.flower(1).petal == 1 and garden.flower(2).petal == 2,
			"Reload restores real identities and patches without a phantom repair or unwitnessed bloom"):
		return false
	level.trip.disable()
	return _check(nursery.state().is_empty() and not nursery.begin(&"mend",home,5),"Replay cannot spend this save")
