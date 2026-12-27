extends RefCounted
## An opt-in label for Act I's existing launch. No selection, load lifecycle,
## fallback recovery, scope registration, clock binding or running simulation.
const INTRO := preload("res://features/hollow/intro_load.gd").INTRO
const TRIP := preload("res://features/hollow/morning/checkpoint.gd")
const CARE := preload("res://features/hollow/rounds/care.gd")
const POST := preload("res://features/hollow/neighbours/friendship.gd")
const WARDROBE := preload("res://features/runner/appearance/runner_appearance.gd")
const FORMAT := preload("res://addons/sh_world_format/world_format.gd")


static func _primary(scope: SaveScope, record: SaveParticipant) -> Dictionary:
	if not scope or scope.is_closed() or not scope.authority or not record or record.path_override != "":
		return {}
	var path := scope.path_of(record)
	var envelope: Variant = SaveFile.parse(path)
	if not envelope is Dictionary or (OS.get_name() == "Windows" and FileAccess.get_read_only_attribute(path)):
		return {}
	return _checked(scope,record,envelope)


static func _checked(scope: SaveScope, record: SaveParticipant, envelope: Dictionary) -> Dictionary:
	# Use the same envelope and record validators as the loader, without
	# registering the participant or offering to repair an older backup.
	var checked: Variant = scope._unpack(record,envelope)
	if not checked is Dictionary or not checked.set_aside.is_empty():
		return {}
	return checked.data


static func available(card: Node) -> bool:
	if not is_instance_valid(card) or not card.is_inside_tree() or OS.get_cmdline_user_args().has("--hollow-demo"):
		return false
	var root := card.get_tree().root
	var hub := root.get_node_or_null("SaveHub")
	var identity := root.get_node_or_null("AdventureIdentity")
	var clock := root.get_node_or_null("WorldClock")
	if not hub or not hub.app or String(hub.worlds_dir).is_empty() or not identity or not clock or not root.has_node("GameSettings") \
			or clock.save_path != "" or clock._guest_bound or clock._following_host or identity._blocked:
		return false
	var trip := TRIP.new()
	trip._identity = identity
	trip._clock = clock
	trip._chibi = identity.chibi_id()
	trip._home = identity.home_adventure_id()
	if not FORMAT.is_canonical_uuid(trip._home) or not FORMAT.is_canonical_uuid(trip._chibi) \
			or trip._home == trip._chibi or not trip._selected():
		return false
	var people: SaveParticipant = identity._participant
	var timer: SaveParticipant = clock._participant
	if not people or people.scope() != hub.app or people.load_result not in [SaveLoad.Result.SAVE,SaveLoad.Result.FRESH] \
			or not timer or not timer.scope() or timer.scope().is_closed() or not timer.scope().authority:
		return false
	var book := _primary(hub.app,people)
	if book.is_empty():
		return false
	var owner: Dictionary = book.characters.get(WARDROBE.selected_preset(),{})
	if owner.get("chibi_id") != trip._chibi or owner.get("home_adventure_id") != trip._home:
		return false
	var home := SaveScope.new(String(hub.worlds_dir).path_join("adventures").path_join(trip._home))
	var level := SaveScope.new(home.dir.path_join("levels/act_i"))
	for active: SaveScope in hub.world_scopes():
		if active.dir == level.dir:
			return false
	var journey := _primary(level,trip)
	if journey.get("stage") != "morning":
		return false
	var time := _primary(home,timer)
	if time.is_empty() or time.world_minutes < journey.wake_minute:
		return false
	# bind_adventure keeps the current participant for a same-home return.
	var minute := float(time.world_minutes)
	if clock._bound_adventure == trip._home:
		if timer.scope().dir != home.dir or timer.load_result not in [SaveLoad.Result.SAVE,SaveLoad.Result.FRESH]:
			return false
		minute = minf(minute,clock.world_minutes)
	return _matches(journey,minute,_primary(level,SimRecord.new(null)))


# Validate only an existing friendship, at its own saved tick. Never run
# a delivery while looking at a postcard. Older gardens may lack mail.
static func _post_matches(world: SimWorld, home: int) -> bool:
	var recipients := world.query([POST.KEY])
	if home > 0 and world.get_field(home,TRIP.GARDEN.MEADOW,&"resident") != 0 and POST._resident(world,home) == 0:
		return false
	if recipients.is_empty():
		return true
	if recipients.size() != 1 or recipients[0] != POST._resident(world,home):
		return false
	var now := floori(world.minute_of(world.tick))
	return POST._valid(world,recipients[0],world.get_component(recipients[0],POST.KEY),
		floori(now / float(POST.DAY)),now % POST.DAY)


# SimSave checks row shape. A real mount also sets aside unknown plants,
# consumes packed fields and resubmits a saved pour on any of the three roots.
static func _fraction(value: Variant) -> bool:
	return (value is int or value is float) and value >= 0.0 and value <= 1.0


static func _roots_match(world: SimWorld, plants: Array) -> bool:
	# A set-aside flower can leave a valid claim on its soil. Loading owns
	# recovery. Don't advertise a verified garden until that root is here.
	if plants.size() != TRIP.GARDEN.SITES.size():
		return false
	for slot in TRIP.GARDEN.SITES.size():
		if world.has_happened(TRIP.GARDEN.SITES[slot]) != (plants[slot] != 0):
			return false
	var catalog := PlantCatalog.default()
	var definition := catalog.find(TRIP.GARDEN.SPECIES)
	if not definition:
		return false
	for id in world.query([PlantRules.IDENTITY]):
		if not catalog.find(StringName(str(world.get_field(id,PlantRules.IDENTITY,&"def","")))):
			return false
	for id: int in plants:
		if id == 0:
			continue
		var stage: Variant = world.get_field(id,PlantRules.GROWTH,&"stage")
		var pour: Variant = world.get_field(id,TRIP.GARDEN.SITE,&"watering","")
		if not SaveScope._is_whole_number(stage) or stage < 0 or stage > definition.last_stage() \
				or not _fraction(world.get_field(id,PlantRules.GROWTH,&"progress")) \
				or not _fraction(world.get_field(id,PlantRules.MOISTURE,&"level")) \
				or not (pour is String and pour.length() <= 128):
			return false
	return true


## Inspect a detached copy only. Even a legitimate recovery or an old clock
## should go through the normal Play path without a promise on the postcard.
static func _matches(journey: Dictionary, minute: float, data: Dictionary) -> bool:
	if journey.get("stage") != "morning" or not is_finite(minute) or minute < journey.get("wake_minute",INF):
		return false
	if not data.has_all(["tick","start_minute","next_id","once","entities"]) or not data.entities is Array \
			or not SaveScope._is_whole_number(data.tick) or data.tick < 0 \
			or not SaveScope._is_whole_number(data.next_id) or data.next_id < 1:
		return false
	for row in data.entities:
		if not row is Dictionary or not SaveScope._is_whole_number(row.get("updated")):
			return false
	var world := SimWorld.new()
	if not SimSave.decode(world,data,[],Callable(),[]) or world.start_minute < 0.0 \
			or world.tick > floori((minute-world.start_minute) / SimWorld.TICK_MINUTES):
		return false
	var ids := world.query([CARE.KEY])
	if ids.size() > 1 or (ids.size() == 1) != world.has_happened(CARE.KEY) \
			or (ids.size() == 1 and not CARE.valid(world.get_component(ids[0],CARE.KEY))):
		return false
	var garden := TRIP.GARDEN.new()
	garden._world = world
	# Same preflight as bind_world_session. These binds only inspect the
	# detached data. No live services, resumed pours or participant links.
	var ok := garden._read_sites() and garden.making.bind(garden) and garden.nursery.bind(garden) \
		and _post_matches(world,garden._meadow) and _roots_match(world,garden._plants)
	if ok and journey.has("journal"):
		var page: Dictionary = journey.journal
		ok = page.observed_minute <= minute
		if ok and page.flower_id > 0:
			var id := int(page.flower_id)
			var stage: Variant = world.get_field(id,PlantRules.GROWTH,&"stage")
			var progress: Variant = world.get_field(id,PlantRules.GROWTH,&"progress")
			ok = garden._plants.has(id) and page.flower_pose <= \
					(3.0*progress if stage == 0 else 3.0+2.0*progress if stage == 1 else 5.0)
	if ok and journey.has("reply"):
		ok = TRIP.REPLY.matches(world,journey.reply)
	garden.free()
	return ok
