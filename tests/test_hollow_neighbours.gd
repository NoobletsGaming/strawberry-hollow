extends "res://tests/sandboxed_test.gd"
## Use the local Act I session and real save participants without scenery.
## Only disposable copies exercise older records and changes of habitat.
const ROUNDS := preload("res://features/hollow/rounds/rounds.gd")
const CARE := preload("res://features/hollow/rounds/care.gd")
const GARDEN := preload("res://features/hollow/meadow/meadow_sim.gd")
const POST := preload("res://features/hollow/neighbours/friendship.gd")
const VISITS := preload("res://features/hollow/neighbours/visits.gd")

class Visit extends Node3D:
	var continue_story := true
	var trip := preload("res://features/hollow/morning/checkpoint.gd").new()

var level: Visit
var clock: Node
var rounds: ROUNDS
var garden: GARDEN
var bee := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, detail: String) -> bool:
	if ok:
		print("PASS: ", detail)
	else:
		push_error("FAIL: " + detail)
	return ok


func _run() -> void:
	clock = root.get_node("WorldClock")
	var hub := root.get_node("SaveHub")
	var scratch := OS.get_environment(SANDBOX_ENV)
	if not _check(DisplayServer.get_name() == "headless" and sandbox_problem(scratch,OS.get_user_data_dir()).is_empty()
			and is_inside(ProjectSettings.globalize_path(hub.app.dir),scratch)
			and is_inside(ProjectSettings.globalize_path(SaveScope.resolve(hub.worlds_dir)),scratch)
			and clock.save_path == "" and root.get_node("AdventureIdentity").is_selected("chibi"),
			"Disposable local adventure and clock"):
		quit(1)
		return
	var ticking := clock.is_processing()
	clock.set_process(false)
	var ok: bool = await _visit()
	await _close()
	clock.set_process(ticking)
	print("HOLLOW_NEIGHBOURS ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)


func _open(fresh := false) -> bool:
	level = Visit.new()
	root.add_child(level)
	var owner := root.get_node("AdventureIdentity")
	if not level.trip.can_open(level):
		return _check(false,"Open Act I: " + level.trip.problem)
	clock.bind_adventure(owner.adventure_id())
	rounds = ROUNDS.new()
	var session := LivingWorld.open(level,&"act_i",null,true,[rounds])
	if not level.trip.mount(session):
		return _check(false,"Journey: " + level.trip.problem)
	if fresh:
		var fixture := {
			"stage": "home", "chibi_id": owner.chibi_id(), "home_adventure_id": owner.home_adventure_id(),
			"took_dipper": false, "returned_with": 0, "beads": [[1.76,0.6552,0.036],[2.21,0.55,0.026]],
			"gestures": {"climbed": true, "balanced": true, "swung": true, "stood_beside": true, "heard_elders": true},
			"deferred": true, "gathered": 2, "spent": 2, "seams": 2, "helped": true, "delegated": true
		}
		if not _check(level.trip.read().is_empty() and level.trip._check(fixture).is_empty()
				and level.trip._store(fixture) and level.trip.sleep_to_morning(), "A validated first dawn"):
			return false
	elif not _check(level.trip.load_result == SaveLoad.Result.SAVE and level.trip.read().get("stage") == "morning",
			"Reload this adventure's morning"):
		return false
	garden = GARDEN.new()
	level.add_child(garden)
	return _check(garden.bind_world_session(session) and rounds.begin(garden,level.trip),
		"The meadow and the ordinary care rule share the bound session")


func _close() -> void:
	if is_instance_valid(level):
		level.queue_free()
		await level.tree_exited
		await process_frame


func _reload() -> bool:
	if not _check(garden.flush(), "Save through the actual simulation record"):
		return false
	await _close()
	clock.load_saved()
	return _open()


func _after(minutes: float, phase: String, progress: float) -> bool:
	clock.advance_minutes(minutes)
	if not garden.sync():
		return _check(false,garden.problem)
	var pose := rounds.post()
	return _check(pose.get("phase") == phase and is_equal_approx(pose.progress,progress)
		and is_equal_approx(pose.now,clock.world_minutes) and pose.resident_id == bee,
		"At %s, %s %.3f, got %s %.3f" % [clock.world_minutes,phase,progress,pose.get("phase","unbound"),pose.get("progress",-1.0)])


func _sleep() -> bool:
	var tomorrow := int(clock.day) + 1
	return _check(level.trip.sleep_to_morning(true) and garden.sync()
		and clock.day == tomorrow and is_equal_approx(clock.time_of_day,7.0), "Sleep to the next morning")


func _copy() -> SimScheduler:
	var clone := SimScheduler.new(SimWorld.new())
	var catalog := PlantCatalog.default()
	var care := CARE.new()
	if not PlantRules.install(clone,catalog) or not clone.add_system(care):
		return null
	var checks: Array[Callable] = [PlantRules.keep_check(catalog),care.keep]
	var rejected := []
	var aside := func(_entry: Variant, why: String) -> void: rejected.append(why)
	var saved := JSON.stringify(SimSave.encode(garden._world),"",true,true)
	if not SimSave.decode(clone.world,JSON.parse_string(saved),[],aside,checks) or not care.active or not rejected.is_empty():
		return null
	return clone


func _habitat() -> bool:
	# Resolve the pending exchange against the same resident after a move.
	var moved := _copy()
	var broken := _copy()
	var older := _copy()
	if not _check(moved != null and broken != null and older != null,"Rebind three isolated copies during the gesture"):
		return false
	var old := garden._meadow
	var reeds := moved.world.get_component(old,GARDEN.MEADOW)
	moved.world.remove_component(old,GARDEN.MEADOW)
	var next := moved.world.spawn({GARDEN.MEADOW: reeds})
	moved.world.set_field(bee,GARDEN.BEE,&"home",next)
	broken.world.set_field(old,GARDEN.MEADOW,&"resident",garden.flower(0).id)
	older.world.remove_component(bee,POST.KEY)
	var due := float(clock.world_minutes) + 0.5
	moved.advance_to(due)
	broken.catch_up(due)
	older.catch_up(due)
	if not _check(not older.world.has_component(bee,POST.KEY) and not POST.state(older.world,old,due).meeting,
			"An older save opened after invitation time cannot invent this meeting"):
		return false
	var warm := POST.state(moved.world,next,due)
	var lost := POST.state(broken.world,old,due)
	return _check(warm.resident_id == bee and warm.pouch and warm.visits == 1 and moved.world.query([GARDEN.BEE]).size() == 1
		and not POST.state(moved.world,old,due).pouch and not lost.pouch and not lost.meeting and lost.resident_id == 0
		and broken.world.get_field(bee,POST.KEY,&"visits") == 0 and not rounds.post().pouch,
		"One pouch travels with this bee, never with a previous site or a mismatched resident")


func _reach() -> bool:
	var near := VISITS.new()
	near.post = VISITS.POST.new()
	var sill := Vector3(28.35,2.20,-39.38)
	var hidden := near.spot(sill) == VISITS.TEA
	near.delivered = true
	var right := near.spot(sill) == VISITS.LETTER \
		and near.spot(Vector3(28.25,2.20,-38.84)) == VISITS.TEA \
		and near.spot(Vector3(29.35,2.20,-38.22),0.87) == &""
	near.reset()
	return _check(hidden and right,"One nearest object takes the look action, only after delivery")


# A saved record goes through JSON, whose numeric fields load as floats.
# Compare every numeric field exactly. Do not round a changed id or tick.
func _same_bee(left: Dictionary, right: Dictionary) -> bool:
	if left.size() != 3 or right.size() != 3:
		return false
	for key in ["home","flower","settled"]:
		if not left.has(key) or not right.has(key) or left[key] != right[key]:
			return false
	return true


func _visit() -> bool:
	if not _reach() or not _open(true) or not _after(40,"approach",0.5) \
			or not _check(rounds.post().arrival == 0.5,"Mail before planting"):
		return false
	if not _after(15,"delivery",0.5) or not _after(16,"leave",0.5):
		return false
	if not _check(rounds.post().departure == 0.5 and not rounds.post().meeting
			and garden.gather() and garden.plant(0), "He keeps going. Chibi plants a seed."):
		return false
	# Build at 01:30 after nectar, so signs and the eventual arrival
	# both fall at 07:30. No artificial tick, resident or visit.
	for i in 6:
		if not _sleep():
			return false
		if garden.flower(0).nectar > 0.0 and garden.flower(0).stage == 2:
			break
	clock.advance_minutes(1110.0)
	if not _check(garden.sync() and is_equal_approx(clock.time_of_day,1.5)
			and garden.flower(0).stage == 2 and garden.flower(0).nectar > 0.0 and garden.build() and garden.sync(),
			"An open flower and a new reed home"):
		return false
	if not _sleep() or not _sleep() or not _check(garden.state().tracks and not garden.state().resident,
			"Thirty minutes before settlement there are only tracks"):
		return false
	var asleep := _copy()
	clock.advance_minutes(30)
	if not garden.sync():
		return false
	bee = garden.state().resident_id
	if not _check(bee > 0 and not garden._world.has_component(bee,POST.KEY),
			"A real resident without a friendship record") or not await _reload():
		return false
	if not _after(30,"invite",0.0) or not _check(asleep != null and rounds.post().meeting
			and not rounds.post().familiar, "An invitation without a player nearby"):
		return false
	if not _after(26,"tea",0.5) or not _after(21.5,"gift",0.625):
		return false
	var before := rounds.post()
	if not _check(not before.pouch and before.visits == 0 and not before.familiar
			and not POST.state(garden._world,garden._meadow,before.now + 2.0).pouch, "Looking ahead cannot award the gift"):
		return false
	if not _habitat() or not await _reload() or not _check(before == rounds.post(), "Return halfway through the same gesture"):
		return false
	if not _after(0.5,"gift",2.0 / 3.0):
		return false
	var exchange := rounds.post()
	asleep.catch_up(clock.world_minutes)
	if not _check(exchange.visits == 1 and exchange.pouch and not exchange.familiar
			and asleep.world.query([GARDEN.BEE]).size() == 1
			and _same_bee(asleep.world.get_component(bee,GARDEN.BEE),garden._world.get_component(bee,GARDEN.BEE))
			and exchange == POST.state(asleep.world,garden._meadow,clock.world_minutes),
			"Watching and sleeping through settlement lead to the same bee and one gift at 08:48"):
		return false
	if not _after(9,"goodbye",0.5) or not _after(16,"leave",0.5) or not _after(12,"away",0.0):
		return false
	if not _sleep() or not _after(71,"leave",0.5) or not _check(rounds.post().visits == 1
			and rounds.post().pouch and not rounds.post().meeting, "An ordinary mail day with a visible keepsake"):
		return false
	if not _sleep() or not _sleep() or not await _reload():
		return false
	var later := rounds.post()
	if not _check(later.visits == 2 and later.pouch and later.familiar and later.resident_id == bee
			and garden._world.query([GARDEN.BEE]).size() == 1 and not level.trip.read().has("journal"),
			"A whole missed meeting survives sleep and reload without claiming Chibi saw it"):
		return false
	level.trip.disable()
	return _check(rounds.post().is_empty(), "A replay cannot inherit a live visit")
