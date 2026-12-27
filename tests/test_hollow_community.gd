extends "res://tests/sandboxed_test.gd"
## Service regression, not a walkthrough. A validated pre-sleep home and
## the contact/observation reports below stand in for the player view.
## After making, copy gift_witness.gd and apply draft-journal-friends/integration.patch,
## then draft-letter-join/clock.json. Use this test in place of the older
## three-argument friends test.patch. Apply the technique UI before the sewn page.
const GARDEN := preload("res://features/hollow/meadow/meadow_sim.gd")
const ROUNDS := preload("res://features/hollow/rounds/rounds.gd")
const ORDER := preload("res://features/hollow/making/receipt.gd")
const NURSERY := preload("res://features/hollow/nursery/pockets.gd")
const RECORD := preload("res://features/hollow/morning/journey_record.gd")
const POST := preload("res://features/hollow/neighbours/friendship.gd")
const WITNESS := preload("res://features/hollow/journal/gift_witness.gd")
const DECK := [1,0,1,0]

class Visit extends Node3D:
	var continue_story := true
	var trip := preload("res://features/hollow/morning/checkpoint.gd").new()

var level: Visit
var clock: Node
var garden: GARDEN
var rounds: ROUNDS
var who := ""
var adventure := ""
var home := 0
var flower := 0
var bee := 0
var care := 0
var settled := 0
var brushed := 0
var note := RECORD.blank_journal()
var paid := {}
var before_pickup := {}
var pickup := {}
var pickup_tick := 0
var kept := {}

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	clock = root.get_node("WorldClock")
	var hub := root.get_node("SaveHub")
	var sandbox := OS.get_environment(SANDBOX_ENV)
	var player := root.get_node("AdventureIdentity")
	if not (DisplayServer.get_name() == "headless" and sandbox_problem(sandbox,OS.get_user_data_dir()).is_empty()
			and is_inside(ProjectSettings.globalize_path(hub.app.dir),sandbox)
			and is_inside(ProjectSettings.globalize_path(SaveScope.resolve(hub.worlds_dir)),sandbox)
			and clock.save_path == "" and player.is_selected("chibi")):
		push_error("Disposable home required")
		quit(1)
		return
	who = player.chibi_id()
	adventure = player.home_adventure_id()
	var running := clock.is_processing()
	clock.set_process(false)
	var ok: bool = await _community()
	await _close()
	clock.set_process(running)
	print("HOLLOW_COMMUNITY ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)

func _open(first := false) -> bool:
	level = Visit.new()
	root.add_child(level)
	var player := root.get_node("AdventureIdentity")
	if player.chibi_id() != who or player.adventure_id() != adventure or not level.trip.can_open(level):
		return false
	clock.bind_adventure(adventure)
	rounds = ROUNDS.new()
	var session := LivingWorld.open(level,&"act_i",null,true,[rounds])
	if not level.trip.mount(session):
		return false
	if first:
		var prior := {"stage":"home", "chibi_id":who, "home_adventure_id":adventure,
			"took_dipper":false, "returned_with":0, "beads":[[1.76,0.6552,0.036],[2.21,0.55,0.026]],
			"gestures":{"climbed":true,"balanced":true,"swung":true,"stood_beside":true,"heard_elders":true},
			"deferred":true, "gathered":2, "spent":2, "seams":2, "helped":true, "delegated":true}
		if not level.trip.read().is_empty() or not level.trip._check(prior).is_empty() \
				or not level.trip._store(prior) or not level.trip.sleep_to_morning():
			return false
	garden = GARDEN.new()
	level.add_child(garden)
	return garden.bind_world_session(session) and rounds.begin(garden,level.trip) \
		and (first or (level.trip.load_result == SaveLoad.Result.SAVE and garden._record.load_result == SaveLoad.Result.SAVE))

func _close() -> void:
	if is_instance_valid(level):
		level.queue_free()
		await level.tree_exited
		await process_frame

func _reload(days := 0) -> bool:
	if not garden.flush():
		return false
	var tick := garden._world.tick
	var epoch := garden._world.start_minute
	var now: float = clock.world_minutes
	await _close()
	if days:
		# Only the adventure clock travels. No loaded Act I or forced sim tick.
		clock.advance_minutes(days*POST.DAY)
		if not clock.save():
			return false
	if clock.load_saved() != SaveLoad.Result.SAVE or not _open():
		return false
	var expected := mini(days,7)*POST.DAY
	return clock.world_minutes == now + days*POST.DAY and garden._record.caught_up == expected \
		and garden._world.tick == tick + expected and garden._world.start_minute == epoch + days*POST.DAY - expected

func _step(minutes: int) -> bool:
	clock.advance_minutes(minutes)
	return garden.sync()

func _sleep() -> bool:
	return level.trip.sleep_to_morning(true) and garden.sync()

func _settle() -> bool:
	# Start after the first invitation so settlement falls after that
	# day's post too. The first eligible breakfast is on the fifth dawn.
	if not _open(true) or not _step(63) or not garden.gather() or not garden.build() or not garden.plant(0,1) \
			or not rounds.reserve(0) or not rounds.help(&"flower",0) or not _step(1):
		return false
	home = garden._meadow
	flower = garden.flower(0).id
	care = rounds._id
	note.flower_id = flower
	note.flower_pose = 0
	note.observed_minute = floori(clock.world_minutes)
	if not level.trip.remember(note) or not _step(1):
		return false
	note.thought = 1
	note.began_minute = floori(clock.world_minutes)
	note.observed_minute = note.began_minute
	if not level.trip.remember(note):
		return false
	for night in 4:
		if not _sleep() or rounds.post().visits != 0:
			return false
	bee = garden.state().resident_id
	if bee <= 0 or not _step(107):
		return false
	before_pickup = rounds.post()
	if not _step(1) or rounds.post().visits != 1 or not rounds.post().pouch:
		return false
	pickup = rounds.post()
	pickup_tick = garden._world.tick
	settled = int(garden._world.get_field(bee,GARDEN.BEE,&"settled"))
	return settled > 0 and not garden.nursery.state().trusted \
		and garden.making.state().cord == 1 and not garden.making.state().learned

func _commission() -> bool:
	var kit := garden.making
	if not garden.gather() or not kit.learn() or kit.state().cord != 2 or kit.state().reeds != 1:
		return false
	var ticket := kit.lift(DECK,0,false)
	if not ticket or garden.nursery.begin(&"brush",bee) or not kit.deliver(ticket) or kit.deliver(ticket) \
			or not kit.place(0,true) or not kit.delegate() or kit.delegate() or kit.place(1,false):
		return false
	paid = kit._read()
	return paid.asked == garden._world.tick and paid.due == paid.asked + 30 and paid.shared == 1 \
		and paid.worked == 1 and paid.collected == 2 and paid.widened == -1 and not paid.blueprint \
		and paid.cord_paid == 2 and paid.reeds_paid == 1 and paid.lacing == 0 and paid.mask == 5

func _touch(verb: StringName, id: int, dest := -1) -> bool:
	var ticket := garden.nursery.begin(verb,id,dest)
	return ticket > 0 and garden.nursery.finish(ticket,true) and not garden.nursery.finish(ticket,true)

func _move_home() -> bool:
	var n := garden.nursery
	# Wait only for an actual caretaker to release this flower.
	for i in 12:
		if rounds.state().target != flower:
			break
		if not _step(4):
			return false
	if not _touch(&"move",flower,3) or n.begin(&"invite",bee,1) or not _touch(&"brush",bee):
		return false
	brushed = garden._world.tick
	return _touch(&"invite",bee,1) and not n.begin(&"brush",bee) and not n.active()

func _unique(key: StringName, id: int) -> bool:
	var rows := garden._world.query([key])
	return rows.size() == 1 and rows[0] == id

func _intact(visits: int) -> bool:
	var world := garden._world
	var path := level.trip.read()
	var kit := garden.making
	var span := kit.state()
	var beds := garden.nursery.state()
	var mail := rounds.post()
	var resident := world.get_component(bee,GARDEN.BEE)
	var trust := world.get_component(bee,NURSERY.TRUST)
	return path.get("stage") == "morning" and path.chibi_id == who and path.home_adventure_id == adventure \
		and path.get("journal",{}) == note and level.trip.witnessed_gift() == kept and not kept.is_empty() and level.trip.page_in_meadow() and not garden.pending \
		and _unique(GARDEN.MEADOW,home) and _unique(GARDEN.SITE,flower) and _unique(GARDEN.BEE,bee) \
		and _unique(ROUNDS.KEY,care) and _unique(ORDER.KEY,care) and _unique(NURSERY.KEY,home) \
		and _unique(NURSERY.TRUST,bee) and _unique(POST.KEY,bee) and garden.flower(0).id == flower \
		and _remembered_colour() and garden.flower(0).pose == 5.0 and garden.state().built and garden.state().resident_id == bee \
		and beds.beds == [3,1,2] and beds.reed == 1 and beds.trusted and beds.resident_id == bee \
		and resident.home == home and resident.flower == flower and resident.settled == settled \
		and trust.bee == bee and trust.brushed == brushed and trust.settled == settled \
		and mail.pouch and mail.resident_id == bee and mail.visits == visits and not WITNESS.can_commit(world,kept,mail) \
		and kit._read() == paid and span.complete and span.finished_at == paid.due and span.deck == DECK \
		and span.capacity == 2 and span.cord == 0 and span.reeds == 0 and garden.state().seeds == 5 \
		and not kit.carrying() and not kit.delegate() and not kit.place(1,true)

func _remembered_colour() -> bool:
	var notes := preload("res://features/hollow/journal/observations.gd").new()
	var read: Dictionary = level.trip.read()
	var tick: int = garden._world.tick
	var root_id: int = read.journal.flower_id
	var ink: int = notes.pigment(garden,root_id)
	notes.pages.refresh(read,false,false,ink)
	# The live plant has grown and been carried. The drawing must keep
	# the pose at the moment of looking, in the right ink.
	var picture: Dictionary = notes.pages._fields
	var kept_ink: bool = root_id == flower and ink == 1 and picture.get("petal") == 1 \
			and picture.flower_id == root_id and picture.flower_pose == read.journal.flower_pose \
			and notes.pigment(garden,bee) == 0 and notes.pigment(garden,0) == 0
	notes.pages.refresh({},false,false,ink)
	return kept_ink and not notes.pages._fields.has("petal") and tick == garden._world.tick \
			and read == level.trip.read()


func _community() -> bool:
	print("COMMUNITY seedling, letter and one paid custom commission")
	if not _settle() or not await _memory_fixture(before_pickup,pickup) or not _commission() or not _step(29) or not await _reload():
		return false
	var pending := garden.making.state()
	if pending.complete or pending.knots != 1 or pending.placed != 4 or not _step(1):
		return false
	print("COMMUNITY same flower and occupied shelter after completion")
	if not garden.making.state().complete or not _move_home() or not _intact(1) or not await _reload() or not _intact(1):
		return false
	print("COMMUNITY quiet day, familiar return and ten days away")
	if not _sleep() or not _step(108) or rounds.post().meeting or not _intact(1) or not _sleep() \
			or not _step(60) or not rounds.post().meeting or not rounds.post().familiar or not _intact(1) \
			or not _step(48) or not _intact(2):
		return false
	# At 08:48 ten days on, the seven-day load cap retains four return
	# breakfasts. The first three skipped days must award no visits.
	if not await _reload(10) or not _intact(6) or not await _reload() or not _intact(6):
		return false
	var beds := garden.nursery.state()
	print("COMMUNITY day=",clock.day," visits=",rounds.post().visits," root=",flower," resident=",bee," due=",paid.due)
	return beds.cover[0] == 1.0 and beds.cover[4] == 1.0 and rounds.post().familiar


func _check(ok: bool, detail: String) -> bool:
	if not ok:
		push_error("COMMUNITY " + detail)
	return ok


# The final draw landed at 08:48.85. The next update sees 08:49.
# Exercise the checkpoint's actual clock gate, without imitating its camera.
func _gift_window(token: Dictionary, worn: Dictionary) -> bool:
	var world := garden._world
	clock.advance_minutes(0.85)
	if not _check(garden.sync() and rounds.post().now == worn.now and world.tick == pickup_tick
			and token.tick == pickup_tick and token.minute == floori(clock.world_minutes)
			and WITNESS.can_commit(world,token,rounds.post()), "Same clock and visible transfer minute"):
		return false
	clock.advance_minutes(token.minute + 1.0 - clock.world_minutes)
	if not _check(garden.sync() and world.tick == pickup_tick + 1
			and WITNESS.can_commit(world,token,rounds.post()), "Accept the original draw one tick later"):
		return false
	for shift in [-1,1]:
		var wrong := token.duplicate()
		wrong.tick += shift
		if not _check(not WITNESS.matches(world,wrong) and not WITNESS.can_commit(world,wrong,rounds.post()),
				"Do not pair an observed minute with another tick"):
			return false
	if not _check(_step(1) and rounds.post().phase == "gift" and WITNESS.matches(world,token)
			and not WITNESS.can_commit(world,token,rounds.post()), "Two minutes later is too late to grant credit"):
		return false
	return _step(48) and rounds.post().phase == "away"


# Unit-test the rendered sequence separately. A real positive save through
# Q belongs to the isolated desktop route, never to this headless test.
func _memory_fixture(peg: Dictionary, lift: Dictionary) -> bool:
	var witness := WITNESS.new()
	var earlier := peg.duplicate()
	earlier.now -= 0.65
	var worn := lift.duplicate()
	worn.now += 0.85
	for missing in ["late", "release", "other bee", "other settlement", "familiar", "menu", "jump", "no lift", "none"]:
		witness.clear()
		var moving := lift.duplicate()
		if missing != "late":
			witness.sample(earlier,settled,0.0,pickup_tick - 2)
			witness.sample(peg,settled,0.0,pickup_tick - 1)
		match missing:
			"release": witness.clear()
			"other bee": moving.resident_id += 1
			"familiar": moving.familiar = true
			"jump": moving.now += 1.6
		if missing != "no lift":
			witness.sample(moving,settled + int(missing == "other settlement"),0.36,pickup_tick)
		if missing == "menu":
			witness.clear()
		if not _check(witness.memory.is_empty(), "Nothing written mid-flight"):
			return false
		witness.sample(worn,settled,1.0,pickup_tick)
		if not _check(witness.memory.is_empty() == (missing != "none"), "Continuity with " + missing):
			return false
	var token_note := witness.memory.duplicate()
	if not _check(token_note.bee == bee and token_note.settled == settled and token_note.minute == floori(worn.now)
			and WITNESS.matches(garden._world,token_note), "A specific minute, one real resident") \
			or not _gift_window(token_note,worn):
		return false
	var original: Dictionary = level.trip.read()
	if not _check(not original.has("witnessed_gift") and level.trip.witnessed_gift().is_empty()
			and not level.trip.remember_gift(null), "Unwatched tea never writes a memory"):
		return false
	kept = token_note.duplicate()
	var fixture := original.duplicate(true)
	for bad in [null,{}, {"bee": bee, "settled": settled, "minute": token_note.minute},
			{"tick": true, "bee": bee, "settled": settled, "minute": token_note.minute},
			{"tick": settled-1, "bee": bee, "settled": settled, "minute": token_note.minute},
			{"tick": pickup_tick, "bee": bee, "settled": settled, "minute": token_note.minute + POST.GOODBYE - POST.HANDOVER},
			{"tick": pickup_tick, "bee": 0, "settled": settled, "minute": token_note.minute},
			{"tick": pickup_tick, "bee": bee, "settled": settled, "minute": token_note.minute - 1},
			{"tick": pickup_tick, "bee": bee, "settled": settled + 0.5, "minute": token_note.minute},
			{"tick": pickup_tick, "bee": true, "settled": settled, "minute": token_note.minute},
			{"tick": pickup_tick, "bee": bee, "settled": settled, "minute": INF}]:
		fixture["witnessed_gift"] = bad
		if not _check(not level.trip._check(fixture).is_empty(),"Reject malformed gift"):
			return false
	var wrong := token_note.duplicate()
	wrong.settled += 1
	var future := token_note.duplicate()
	future.minute += 10 * POST.DAY
	if not _check(not WITNESS.matches(garden._world,wrong) and not WITNESS.matches(garden._world,future),
			"No borrowed or future memories"):
		return false
	# Only the disposable level gets this synthetic witness. The
	# observed and unwatched camera routes run independently.
	fixture["witnessed_gift"] = JSON.parse_string(JSON.stringify(token_note))
	if not _check(level.trip._check(fixture).is_empty() and level.trip._store(fixture),
			"An optional numerical field survives JSON") or not await _reload():
		return false
	var saved: Dictionary = level.trip.read()
	saved.erase("witnessed_gift")
	if not _check(saved == original and level.trip.witnessed_gift() == token_note,
			"Reload preserves all earlier data and restores integer types"):
		return false
	return true
