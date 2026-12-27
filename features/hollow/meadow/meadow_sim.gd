extends Node
## Act I's little garden. Only three authored clearings accept a seed,
## and the reed frame has its own fixed site. No world-space edits.
## Time, progress, moisture and nectar belong to the LivingWorld session.
signal changed

const SITES := [&"cottage_meadow_01", &"cottage_meadow_02", &"cottage_meadow_03"]
const MEADOW := &"hollow_meadow"
const SITE := &"hollow_site"
const BEE := &"hollow_solitary_bee"
const SPECIES := &"meadow_flower"
const DRY_SOIL := 0.375
const REGROW := 720.0
const FIRST_SIGNS := 360.0
const RETURN := 2880.0

## The simulation command queue is transient. A small intent on the root
## survives a same-tick exit. Applying the real WaterPlant clears that intent
## in the same world update, so a second carer cannot repeat the pour.
class Pour extends WaterPlant:
	var opens_at := -1

	func _init(id: int, who: String) -> void:
		super(id, 1.0, who)

	func check(world: SimWorld) -> String:
		var refusal := super.check(world)
		if refusal != "":
			return refusal
		return "" if world.get_field(target, &"hollow_site", &"watering") == actor else "already watered"

	func apply(world: SimWorld) -> void:
		super.apply(world)
		world.set_field(target, &"hollow_site", &"watering", "")
		world.set_field(target, &"hollow_site", &"watered_by", actor)
		if opens_at >= 0:
			world.set_field(target, &"hollow_site", &"opens_at", opens_at)


var nursery := preload("res://features/hollow/nursery/pockets.gd").new()
var making := preload("res://features/hollow/making/workshop.gd").new()
var enabled := false
var problem := ""
var pending: bool:
	get:
		return _dirty or not _pours.is_empty()

var _session: WorldSession
var _clock: Node
var _trip
var _record: SimRecord
var _world: SimWorld
var _definition: PlantDef
var _meadow := 0
var _plants := [0, 0, 0]
var _pours := {}
var _dirty := false
var _saving := false
var _seen := -1


func bind_world_session(session: WorldSession) -> bool:
	if enabled:
		return session == _session and sync()
	if not is_instance_valid(session) or not session.is_running() or session.world_id != &"act_i" \
			or session.role != WorldSession.Role.LOCAL or session.get_parent() == null:
		return _fail("No local Act I meadow.")
	if session.has_meta(MEADOW):
		var other: WeakRef = session.get_meta(MEADOW)
		if other.get_ref() != null:
			return _fail("This meadow is already bound.")
	var service := WorldSaveService.of(session)
	_trip = session.get_parent().get("trip")
	if service == null or _trip == null or _trip.scope() != service.scope \
			or _trip.read().get("stage") != "morning":
		return _fail("The meadow opens on waking.")
	_session = session
	_clock = session.get_node_or_null("/root/WorldClock")
	_definition = PlantCatalog.default().find(SPECIES)
	for participant in service.scope.participants():
		if participant is SimRecord:
			_record = participant
			break
	if _definition == null or _record == null or _record.sim != SimService.of(session) \
			or _record.load_result in [SaveLoad.Result.UNREADABLE, SaveLoad.Result.NO_AUTHORITY]:
		return _fail("The living meadow is unavailable.")
	_world = _record.sim.world
	if not _read_sites():
		return false
	if not making.bind(self):
		return _fail("This bridge could not be matched to its maker.")
	if not nursery.bind(self):
		return _fail("These plants could not be matched to their beds.")
	session.set_meta(MEADOW, weakref(self))
	enabled = true
	for id: int in _plants:
		if id == 0:
			continue
		var who := String(_world.get_field(id, SITE, &"watering", ""))
		if not who.is_empty() and not _submit(id, who):
			enabled = false
			return false
	if not sync():
		enabled = false
		return false
	return true


func _read_sites() -> bool:
	var sites := _read_habitat(_world)
	if sites.has("problem"):
		return _fail(sites.problem)
	_meadow = sites.home
	_plants = sites.plants
	return true


# The scheduled invitation can fall inside a sleep interval, with no
# loaded garden. Resolve the same unique home and roots in both cases.
static func _read_habitat(world: SimWorld) -> Dictionary:
	var home := 0
	var plants := [0, 0, 0]
	var rows := world.query([MEADOW])
	var visitors := world.query([BEE])
	if visitors.size() > 1 or (rows.is_empty() and not visitors.is_empty()):
		return {"problem": "There are conflicting residents."}
	if rows.size() > 1 or (rows.is_empty() and world.has_happened(MEADOW)):
		return {"problem": "The meadow's gathering place is missing or duplicated."}
	if not rows.is_empty():
		home = rows[0]
		var row := world.get_component(home, MEADOW)
		if row.get("schema") != 1 or not world.has_happened(MEADOW):
			return {"problem": "This meadow needs a different build."}
		for key in ["seeds", "material", "cut", "built", "tracks", "resident"]:
			var value: Variant = row.get(key)
			if not (value is int or value is float) or not is_finite(float(value)) \
					or value != floorf(value) or value < (-1 if key in ["cut", "built", "tracks"] else 0):
				return {"problem": "The meadow record is incomplete."}
		var resident := int(row.resident)
		if (resident > 0) != world.has_happened(BEE) or (resident == 0 and not visitors.is_empty()) \
				or (resident > 0 and world.get_field(resident, BEE, &"home") != home):
			return {"problem": "The inhabitant could not be found."}
	for id in world.query([SITE]):
		var site := SITES.find(StringName(str(world.get_field(id, SITE, &"id", ""))))
		if site < 0:
			continue
		var petal: Variant = world.get_field(id, SITE, &"petal", 0)
		if not (petal is int or petal is float) or not is_finite(float(petal)) \
				or petal < 0 or petal > 2 or petal != floorf(petal):
			return {"problem": "The markings on a meadow plant do not match the seed."}
		if home == 0 or plants[site] != 0 or not world.has_happened(SITES[site]) \
				or world.get_field(id, PlantRules.IDENTITY, &"def") != SPECIES \
				or not world.has_component(id, PlantRules.GROWTH) or not world.has_component(id, PlantRules.MOISTURE):
			return {"problem": "A flower could not be matched to its roots."}
		plants[site] = id
	return {"home": home, "plants": plants}


func _owns() -> bool:
	return enabled and is_instance_valid(_session) and _session.is_running() and is_instance_valid(_clock) \
		and _record.scope() != null and _record.scope() == _trip.scope() and _trip._owns_slot()


func _fail(why: String) -> bool:
	problem = why
	return false


func _field(field: StringName) -> Variant:
	return _world.get_field(_meadow, MEADOW, field)


func state() -> Dictionary:
	var cut := int(_field(&"cut")) if _meadow else -1
	var fraction := 1.0 if cut < 0 else clampf((_world.tick - cut) * SimWorld.TICK_MINUTES / REGROW, 0.0, 1.0)
	var bee := int(_field(&"resident")) if _meadow else 0
	return {
		"seeds": int(_field(&"seeds")) if _meadow else 0,
		"material": int(_field(&"material")) if _meadow else 0,
		"patch": fraction, "ready": enabled and fraction >= 1.0,
		"built": _meadow != 0 and int(_field(&"built")) >= 0,
		"tracks": _meadow != 0 and int(_field(&"tracks")) >= 0,
		"resident": bee != 0, "resident_id": bee,
	}


func flower(site: int) -> Dictionary:
	if not enabled or site < 0 or site >= SITES.size():
		return {}
	var id := int(_plants[site])
	if id == 0 or not _world.is_alive(id):
		return {}
	var stage := int(_world.get_field(id, PlantRules.GROWTH, &"stage"))
	var progress := clampf(float(_world.get_field(id, PlantRules.GROWTH, &"progress")), 0.0, 1.0)
	var level := float(_world.get_field(id, PlantRules.MOISTURE, &"level"))
	var pose := 3.0 * progress if stage == 0 else (3.0 + 2.0 * progress if stage == 1 else 5.0)
	return {
		"id": id, "stage": stage, "progress": progress, "pose": pose, "moisture": level,
		"petal": int(_world.get_field(id, SITE, &"petal", 0)),
		"thirsty": _definition.is_thirsty(level), "watering": _pours.has(id),
		"watered_by": _world.get_field(id, SITE, &"watered_by", ""),
		"nectar": float(_world.get_field(id, PlantRules.NECTAR, &"amount", 0.0)),
	}


func gather() -> bool:
	if making.carrying() or nursery.active() or not sync() or not state().ready or not making._harvest():
		return false
	if not _meadow:
		if not _world.once(MEADOW):
			return _fail("The patch has already been gathered.")
		_meadow = _world.spawn({MEADOW: {"schema": 1, "cut": -1, "seeds": 0, "material": 0,
			"built": -1, "tracks": -1, "resident": 0}})
	_world.set_field(_meadow, MEADOW, &"cut", _world.tick)
	_world.set_field(_meadow, MEADOW, &"seeds", int(_field(&"seeds")) + 3)
	_world.set_field(_meadow, MEADOW, &"material", int(_field(&"material")) + 1)
	return _save_change()


func can_plant(site: int) -> bool:
	# A missing definition may have set the whole plant aside. Its saved
	# site is still occupied. Never spawn another copy in an absent view.
	return enabled and not nursery.active() and not making.carrying() and _meadow != 0 and site >= 0 and site < SITES.size() \
		and _plants[site] == 0 and not _world.has_happened(SITES[site]) and int(_field(&"seeds")) > 0


func plant(site: int, petal := 0) -> bool:
	# One species and the same growth rules. Only the markings differ.
	# A plant from an older meadow keeps its original freckled lip.
	if petal < 0 or petal > 2 or not sync() or not can_plant(site) or not _world.once(SITES[site]):
		return false
	var parts := PlantSpawn.components(_definition)
	# This dry, sunlit bank starts with four moist hours. The shared species
	# and its growth, drying, watering and nectar rules are untouched.
	parts[PlantRules.MOISTURE][&"level"] = DRY_SOIL
	parts[SITE] = {"id": String(SITES[site]), "watering": "", "watered_by": "", "opens_at": -1}
	if petal != 0:
		parts[SITE]["petal"] = petal
	_plants[site] = _world.spawn(parts)
	nursery.planted(site)
	_world.set_field(_meadow, MEADOW, &"seeds", int(_field(&"seeds")) - 1)
	return _save_change()


func build() -> bool:
	if making.carrying() or nursery.active() or not sync() or _meadow == 0 \
			or int(_field(&"built")) >= 0 or int(_field(&"material")) < 1:
		return false
	_world.set_field(_meadow, MEADOW, &"built", _world.tick)
	_world.set_field(_meadow, MEADOW, &"material", int(_field(&"material")) - 1)
	return _save_change()


func water(site: int, actor: String = "chibi") -> bool:
	if nursery.active() or making.carrying() or not sync() or actor.is_empty() or actor.length() > 128:
		return false
	var plant_state := flower(site)
	if plant_state.is_empty() or plant_state.watering or plant_state.moisture >= 1.0:
		return false
	var id := int(plant_state.id)
	_world.set_field(id, SITE, &"watering", actor)
	if not _submit(id, actor):
		_world.set_field(id, SITE, &"watering", "")
		return false
	return _save_change()


static func prepare_pour(world: SimWorld, definition: PlantDef, id: int, actor: String) -> Pour:
	var pour := Pour.new(id, actor)
	# Record when a full soak could first yield pollen. An actual bloom
	# and real nectar are still required. The forecast avoids dating a
	# flower from the frame the player happened to revisit it.
	var stage := int(world.get_field(id, PlantRules.GROWTH, &"stage"))
	if stage >= 0 and stage < definition.last_stage():
		var progress := float(world.get_field(id, PlantRules.GROWTH, &"progress"))
		var left := definition.stage_minutes[stage] * (1.0 - progress)
		for i in range(stage + 1, definition.last_stage()):
			left += definition.stage_minutes[i]
		pour.opens_at = world.tick + ceili(left / SimWorld.TICK_MINUTES - 0.000001)
	return pour


func _submit(id: int, actor: String) -> bool:
	var pour := prepare_pour(_world, _definition, id, actor)
	var refusal := _world.submit(pour)
	if not refusal.is_empty():
		return _fail(refusal)
	_pours[id] = true
	return true


func _visit() -> bool:
	return _settle(_world,_meadow,_plants,_definition)


# Only on the actual invitation tick. Do not save, advance time or
# infer a missed invitation from an older resident's settlement date.
static func settle_before_invitation(world: SimWorld) -> void:
	if world.has_happened(BEE) or not world.has_happened(MEADOW):
		return
	var sites := _read_habitat(world)
	if sites.has("problem") or not sites.home:
		return
	var definition := PlantCatalog.default().find(SPECIES)
	if definition != null:
		_settle(world,sites.home,sites.plants,definition)


static func _settle(world: SimWorld, home: int, plants: Array, definition: PlantDef) -> bool:
	if not home or int(world.get_field(home, MEADOW, &"built")) < 0 or int(world.get_field(home, MEADOW, &"resident")) > 0:
		return false
	var first := -1
	var source := 0
	for id: int in plants:
		if not id or world.get_field(id, PlantRules.GROWTH, &"stage") != definition.last_stage() \
				or float(world.get_field(id, PlantRules.NECTAR, &"amount", 0.0)) <= 0.0:
			continue
		var at := int(world.get_field(id, SITE, &"opens_at", -1))
		if at < 0:
			at = world.tick
			world.set_field(id, SITE, &"opens_at", at)
		if first < 0 or at < first:
			first = at
			source = id
	if first < 0:
		return false
	var signs := maxi(first, int(world.get_field(home, MEADOW, &"built"))) + ceili(FIRST_SIGNS / SimWorld.TICK_MINUTES)
	if world.tick < signs:
		return false
	var changed_here := false
	if int(world.get_field(home, MEADOW, &"tracks")) < 0:
		world.set_field(home, MEADOW, &"tracks", signs)
		changed_here = true
	var arrival := signs + ceili(RETURN / SimWorld.TICK_MINUTES)
	if world.tick >= arrival and world.once(BEE):
		var bee := world.spawn({BEE: {"home": home, "flower": source, "settled": arrival}})
		world.set_field(home, MEADOW, &"resident", bee)
		changed_here = true
	return changed_here


## Cheap enough to call on each frame. The SimService has already stepped.
func advance(_delta: float = 0.0) -> void:
	if enabled and not _dirty and _world.tick != _seen:
		_observe()


## For an action, a return from sleep or a test which moved the real clock.
## Never award a synthetic tick to make an interaction complete.
func sync() -> bool:
	if _saving or not _owns():
		return _fail("The garden belongs to another visit.")
	var now := float(_clock.world_minutes)
	var due := floori((now - _world.start_minute) / SimWorld.TICK_MINUTES)
	if due > _world.tick:
		var scheduler := _record.sim.scheduler
		if due - _world.tick > _record.sim.max_ticks_per_frame:
			scheduler.catch_up(now, floori(SimRecord.CATCH_UP_CAP_MINUTES / SimWorld.TICK_MINUTES))
		else:
			scheduler.advance_to(now)
	return _observe()


func _observe() -> bool:
	if _saving or not _owns():
		return false
	var stepped := _seen != _world.tick
	_seen = _world.tick
	for id in _pours.keys():
		if _world.get_field(id, SITE, &"watering", "") == "":
			_pours.erase(id)
			_dirty = true
	if _visit() or _dirty:
		return _save_change()
	if stepped:
		changed.emit()
	return true


func _save_change(announce := true) -> bool:
	# One SimRecord contains both inventory and results. On a write failure
	# keep the in-memory operation for flush(), never charge it again.
	_dirty = true
	_saving = true
	var saved: bool = _owns() and _clock.save() and _owns() and _record.save_now()
	_saving = false
	if not saved:
		return _fail("Please try saving the garden again.")
	_dirty = false
	problem = ""
	if announce:
		changed.emit()
	return true


func flush() -> bool:
	if not sync() or pending:
		return false
	return _save_change(false)
