extends "res://tests/sandboxed_test.gd"
## A real first morning in the throwaway headless profile. Deliberately
## mismatched receipts are checked as copies only, never put in the save.
const CARD := preload("res://ui/menu/atlas/atlas_postcard.tscn")
const ATLAS := preload("res://ui/menu/atlas/atlas_catalog.gd")
const BEDSIDE := preload("res://features/hollow/morning/bedside_postcard.gd")
const SERVICE := preload("res://features/hollow/rounds/rounds.gd")
const MEADOW := preload("res://features/hollow/meadow/meadow_sim.gd")
const POCKETS := preload("res://features/hollow/nursery/pockets.gd")
const ORDER := preload("res://features/hollow/making/receipt.gd")
const WARDROBE := preload("res://features/runner/appearance/runner_appearance.gd")

class Visit extends Node3D:
	var continue_story := true
	var trip := preload("res://features/hollow/morning/checkpoint.gd").new()

var card
var clock
var identity
var hub
var intro: Dictionary
var writes := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, detail: String) -> bool:
	if ok:
		print("PASS: ",detail)
	else:
		push_error("FAIL: " + detail)
	return ok


func _label(action: String) -> bool:
	var curtain := card.get_node_or_null("HeroFrame/KnottedCurtain") as Control
	var button := card.get_node("LaunchButton") as BaseButton
	var returning := action in ["Continue","Loading…"]
	if not curtain or (curtain.visible != returning or curtain.mouse_filter != Control.MOUSE_FILTER_IGNORE \
			or curtain.focus_mode != Control.FOCUS_NONE):
		return false
	if card.get_node("LaunchButton/LaunchLabel").text != action \
			or button.accessibility_name != action.trim_suffix("…")+" "+card.get_node("TitleLabel").text \
			or button.tooltip_text != button.accessibility_description:
		return false
	var desc := card.get_node("DescriptionLabel") as Label
	return desc.text == ("Return to your cottage in Strawberry Hollow." if returning else intro.description) \
		and (action != "Loading…" or button.disabled) \
		and (action != "Continue" or (not button.disabled and button.focus_mode == Control.FOCUS_ALL \
			and button.tooltip_text == desc.text and card.launch_available))


func _sleep(level: Visit) -> bool:
	var trip = level.trip
	if not trip.can_open(level):
		return false
	var service := SERVICE.new()
	var session := LivingWorld.open(level,&"act_i",null,true,[service])
	if not trip.mount(session):
		return false
	var prior := {
		"stage":"home", "chibi_id":identity.chibi_id(), "home_adventure_id":identity.home_adventure_id(),
		"took_dipper":false, "returned_with":0, "beads":[[1.76,0.6552,0.036],[2.21,0.55,0.026]],
		"gestures":{"climbed":true,"balanced":true,"swung":true,"stood_beside":true,"heard_elders":true},
		"deferred":true, "gathered":2, "spent":2, "seams":2, "helped":true, "delegated":true
	}
	var meadow := MEADOW.new()
	level.add_child(meadow)
	if not (trip.read().is_empty() and trip._store(prior) and trip.sleep_to_morning()
			and meadow.bind_world_session(session) and service.begin(meadow,trip)
			and meadow.gather() and meadow.plant(0) and meadow.flush()):
		return false
	var page := BEDSIDE.TRIP.RECORD.blank_journal()
	page.flower_id = meadow.flower(0).id
	page.flower_pose = 0
	page.observed_minute = floori(clock.world_minutes)
	if not trip.remember(page):
		return false
	var world: SaveScope = trip.scope()
	var good: Dictionary = SaveFile.parse(world.path_of(trip))
	for changed in [{"key":"sim"},{"version":trip.version+1},{"sh_save":0},{"set_aside":[{}]},
			{"data":good.data.merged({"chibi_id":identity.home_adventure_id()},true)},
			{"data":good.data.merged({"home_adventure_id":identity.chibi_id()},true)},
			{"data":good.data.merged({"beads":[]},true)}]:
		if not BEDSIDE._checked(world,trip,good.merged(changed,true)).is_empty():
			return false
	var data := BEDSIDE._primary(world,SimRecord.new(null))
	if not _roots(good.data,clock.world_minutes,data) or not _expansions(good.data,clock.world_minutes,data):
		return false
	var incompatible: Dictionary = good.data.duplicate(true)
	incompatible.journal.flower_pose = 5
	return BEDSIDE._matches(good.data,clock.world_minutes,data) \
		and not BEDSIDE._matches(incompatible,clock.world_minutes,data) \
		and not BEDSIDE._matches(good.data,clock.world_minutes-1,data) \
		and not BEDSIDE.available(card)


func _roots(journey: Dictionary, minute: float, data: Dictionary) -> bool:
	var old := data.duplicate(true)
	var world := SimWorld.new()
	if not SimSave.decode(world,data,[],Callable(),[]) or not BEDSIDE._matches(journey,minute,data):
		return false
	var plant := int(journey.journal.flower_id)
	if world.get_component(plant,MEADOW.SITE).has("petal"):
		return false # Existing unmarked seed.
	# Add a second root that the open page does not mention.
	var parts := PlantSpawn.components(PlantCatalog.default().find(MEADOW.SPECIES))
	parts[MEADOW.SITE] = {"id":String(MEADOW.SITES[1]),"watering":"chibi","watered_by":"","opens_at":-1}
	if not world.once(MEADOW.SITES[1]):
		return false
	# A claim uses one of the three seeds even if its root was set aside.
	var bed := int(world.query([MEADOW.MEADOW])[0])
	world.set_field(bed,MEADOW.MEADOW,&"seeds",int(world.get_field(bed,MEADOW.MEADOW,&"seeds"))-1)
	var claimed := SimSave.encode(world)
	var before := claimed.duplicate(true)
	if BEDSIDE._matches(journey,minute,claimed) or claimed != before:
		return _check(false,"A set-aside root cannot put a verified curtain on the postcard")
	var other := world.spawn(parts)
	for mark in [0,1.0,2]:
		world.set_field(other,MEADOW.SITE,&"petal",mark)
		var stored: Dictionary = JSON.parse_string(JSON.stringify(SimSave.encode(world),"",false,true))
		var copy := stored.duplicate(true)
		if not BEDSIDE._matches(journey,minute,stored) or stored != copy:
			return false
	for mark in [-1,3,1.5,"1",true,null,INF,NAN]:
		world.set_field(other,MEADOW.SITE,&"petal",mark)
		if BEDSIDE._matches(journey,minute,SimSave.encode(world)):
			return false
	world.set_field(other,MEADOW.SITE,&"petal",2)
	for fault: Array in [[MEADOW.SITE,&"watering",1],[PlantRules.GROWTH,&"progress","0.4"],
			[PlantRules.GROWTH,&"stage",1.25],[PlantRules.MOISTURE,&"level",-0.1]]:
		var prior: Variant = world.get_field(other,fault[0],fault[1])
		world.set_field(other,fault[0],fault[1],fault[2])
		if BEDSIDE._matches(journey,minute,SimSave.encode(world)):
			return false
		world.set_field(other,fault[0],fault[1],prior)
	# A tick just ahead of the actual clock cannot back the page on restore.
	world.tick += 1
	var exact := world.minute_of(world.tick)
	var valid := SimSave.encode(world)
	return _check(BEDSIDE._matches(journey,exact,valid) and not BEDSIDE._matches(journey,exact-0.0005,valid)
			and data == old,"Legacy, marked, unobserved and pending roots checked without mutation")


# Construct earlier and later worlds entirely in memory. No writes to
# the mounted adventure and no advancement of the player's clock.
func _expansions(journey: Dictionary, minute: float, data: Dictionary) -> bool:
	var legacy := data.duplicate(true)
	if not legacy.has_all(["once","entities"]):
		return false
	legacy.once.erase(String(ORDER.KEY))
	for row in legacy.entities:
		row.components.erase(String(ORDER.KEY))
	if not _check(BEDSIDE._matches(journey,minute,legacy),"Earlier morning without any expansion receipts"):
		return false
	var world := SimWorld.new()
	if not SimSave.decode(world,legacy,[],Callable(),[]):
		return false
	var homes := world.query([MEADOW.MEADOW])
	var services := world.query([SERVICE.KEY])
	if homes.size() != 1 or services.size() != 1:
		return false
	var home := homes[0]
	var care := services[0]
	var start := world.tick
	var day := BEDSIDE.POST.DAY
	# Build the historical copy on the fifth morning, after the handover.
	world.tick += 4*day + 132
	var later := world.minute_of(world.tick)
	var invited := floori(later / float(day))
	var settled := start + 3*day
	var plant := int(journey.journal.flower_id)
	world.set_field(plant,PlantRules.GROWTH,&"stage",2)
	world.set_field(plant,MEADOW.SITE,&"opens_at",start+1080)
	world.set_field(home,MEADOW.MEADOW,&"built",start)
	world.set_field(home,MEADOW.MEADOW,&"material",0)
	world.set_field(home,MEADOW.MEADOW,&"tracks",start+1440)
	var bee := world.spawn({MEADOW.BEE:{"home":home,"flower":plant,"settled":settled}})
	world.set_field(home,MEADOW.MEADOW,&"resident",bee)
	var paid := ORDER.EMPTY.merged({"learned":start,"collected":2,"cut":start+1,
		"supplied":start+2,"cord_paid":2,"blueprint":true,"worked":6,"last":start+23,"due":start+23},true)
	var beds := POCKETS.ORIGINAL.merged({"bed0":3,"reed":1,"soil0":start+2,"soil4":start+3},true)
	if not (world.once(MEADOW.BEE)
			and world.add_component(home,POCKETS.KEY,beds)
			and world.add_component(bee,POCKETS.TRUST,{"schema":1,"bee":bee,"brushed":settled+1,"settled":settled})
			and world.add_component(bee,BEDSIDE.POST.KEY,{"schema":1,"resident_id":bee,"settled":settled,
				"invited":invited,"last":invited,"visits":1})):
		return false
	# Detached Atlas preflight only. Before making there was no receipt or event.
	if world.has_happened(ORDER.KEY) or not world.query([ORDER.KEY]).is_empty() or invited != 5:
		return false
	for era: int in [0,1,2]: # Post, Honey after the move, Honey the next morning.
		var prior: Dictionary = JSON.parse_string(JSON.stringify(SimSave.encode(world),"",false,true))
		var story := journey.duplicate(true)
		var elapsed := day if era == 2 else 0
		prior.tick += elapsed
		story.wake_minute += 4*day + elapsed
		story.journal.merge({"knot":true,"thought":2 if era == 2 else 1,
			"began_minute":int(journey.wake_minute)+30,"flower_pose":5 if era == 2 else 1,
			"observed_minute":int(story.wake_minute)+60 if era == 2 else int(journey.wake_minute)+30},true)
		for row in prior.entities:
			if era == 0:
				row.components.erase(String(POCKETS.KEY))
				row.components.erase(String(POCKETS.TRUST))
			elif row.id == plant:
				row.components[String(MEADOW.SITE)].petal = 1
		var snapshot := prior.duplicate(true)
		if not _check(BEDSIDE.TRIP.RECORD.check(story).is_empty() and SimSave.problem(prior).is_empty()
				and BEDSIDE._matches(story,later+elapsed,prior) and snapshot == prior,
				"Continue before making, post or nursery history " + str(era)):
			return false
		prior.once.append(String(ORDER.KEY))
		if BEDSIDE._matches(story,later+elapsed,prior):
			return false
	world.tick = start + 6*day
	later = world.minute_of(world.tick)
	if not world.once(ORDER.KEY) or not world.add_component(care,ORDER.KEY,paid):
		return false
	var intact: Dictionary = JSON.parse_string(JSON.stringify(SimSave.encode(world),"",false,true))
	var old := intact.duplicate(true)
	var partial := paid.merged({"worked":2,"asked":world.tick-1,"due":world.tick-1+4*ORDER.MINUTES},true)
	var part := intact.duplicate(true)
	for row in part.entities:
		if row.id == care:
			row.components[String(ORDER.KEY)] = partial
	if not _check(BEDSIDE._matches(journey,later,part),"Briar can still be working when Chibi returns"):
		return false
	partial.due += 1
	if BEDSIDE._matches(journey,later,part):
		return false
	if not _check(BEDSIDE._matches(journey,later,intact) and intact == old,
			"Moved root, trusted guest, post and paid bridge still belong to this morning"):
		return false
	for fault: Array in [[care,ORDER.KEY,"cord_paid",1],[home,POCKETS.KEY,"bed1",3],
			[bee,POCKETS.TRUST,"bee",plant],[bee,BEDSIDE.POST.KEY,"resident_id",plant],
			[bee,BEDSIDE.POST.KEY,"invited",invited+2]]:
		var mixed := intact.duplicate(true)
		for row in mixed.entities:
			if row.id == fault[0]:
				row.components[String(fault[1])][fault[2]] = fault[3]
		if not _check(SimSave.problem(mixed).is_empty() and not BEDSIDE._matches(journey,later,mixed),
				"Withhold Continue on incompatible "+str(fault[1])+" "+str(fault[2])):
			return false
	return intact == old


func _written(_participant: SaveParticipant, _ok: bool) -> void:
	writes += 1


func _actions() -> bool:
	card.present(intro)
	if not _check(_label("Continue"),"Verified home, owner, clock and planted root"):
		return false
	var image := card.get_node("HeroFrame/HeroArt") as TextureRect
	var original := image.texture
	var button := card.get_node("LaunchButton") as BaseButton
	button.grab_focus()
	for bottom in [true,false]:
		card.set_bottom_layout(bottom,Vector2(800,268))
		var curtain := image.get_parent().get_node("KnottedCurtain") as Control
		if not _check(_label("Continue") and original != null and image.texture == original
				and original.resource_path == intro.sticker and image.get_rect() == curtain.get_rect()
				and button.has_focus() and button.get_node("FocusBerry").visible,
				"Original art and launch focus survive a layout change"):
			return false
	card.set_region_transfer_mode(true)
	if not _label("Travel"):
		return false
	card.set_region_transfer_mode(false)
	if not _label("Continue"):
		return false
	var prior := WARDROBE.session_preset
	WARDROBE.session_preset = "jade"
	card.refresh_character_portrait()
	var switched := _label("Play")
	WARDROBE.session_preset = prior
	card.refresh_character_portrait()
	if not _check(switched and _label("Continue"),"Changing portrait clears another character's return"):
		return false
	hub.app.authority = false
	var refused := not BEDSIDE.available(card)
	hub.app.authority = true
	identity.set_practice(true)
	var practice := not BEDSIDE.available(card)
	identity.set_practice(false)
	card.set_join_connection_state(&"connected",&"",true)
	if not _check(refused and practice and _label("Play"),"Read-only scope, practice and guest"):
		return false
	card.set_join_connection_state(&"disconnected")
	if not _label("Continue"):
		return false
	card.set_launch_pending(true)
	if not _label("Loading…"):
		return false
	card.show_launch_error("Try again.")
	if not _label("Retry"):
		return false
	card.present(intro.merged({"id":"alternate"},true))
	if not _label("Play"):
		return false
	card.present(intro)
	return _label("Continue")


func _run() -> void:
	clock = root.get_node("WorldClock")
	hub = root.get_node("SaveHub")
	identity = root.get_node("AdventureIdentity")
	var scratch := OS.get_environment(SANDBOX_ENV)
	if not _check(DisplayServer.get_name() == "headless" and sandbox_problem(scratch,OS.get_user_data_dir()).is_empty()
			and is_inside(ProjectSettings.globalize_path(hub.app.dir),scratch)
			and is_inside(ProjectSettings.globalize_path(SaveScope.resolve(hub.worlds_dir)),scratch)
			and root.get_node("GameSettings").settings_path_override == "" and clock.save_path == ""
			and identity.is_selected("chibi"),"Disposable character and world"):
		quit(1)
		return
	var catalog := ATLAS.new()
	catalog.read_catalog()
	intro = catalog.destinations[&"intro"]
	card = CARD.instantiate()
	root.add_child(card)
	card.present(intro)
	var ok := _check(_label("Play"),"A fresh adventure keeps Play")
	var level := Visit.new()
	root.add_child(level)
	ok = ok and _check(_sleep(level),"Valid morning, damaged copies refused, active world withheld")
	level.queue_free()
	await level.tree_exited
	await process_frame
	var timer: SaveParticipant = clock._participant
	var live := SaveScope.live_participants()
	var minute: float = clock.world_minutes
	var who: String = identity.chibi_id()
	hub.app.written.connect(_written)
	timer.scope().written.connect(_written)
	ok = ok and _actions()
	hub.app.written.disconnect(_written)
	timer.scope().written.disconnect(_written)
	ok = ok and _check(writes == 0 and minute == clock.world_minutes and who == identity.chibi_id()
			and SaveScope.live_participants() == live and hub.world_scopes().is_empty(),
			"Presentation changes no owner, clock, save or world binding")
	card.queue_free()
	await card.tree_exited
	await process_frame
	print("HOLLOW_CONTINUE ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)
