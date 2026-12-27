extends WorldService
## A local Act I service. The session owns the clock, ecology and save.
## The story calls begin only after the first confirmed morning.
const CARE := preload("res://features/hollow/rounds/care.gd")
const RECOVER := preload("res://features/hollow/rounds/recover_pour.gd")
const GARDEN := preload("res://features/hollow/meadow/meadow_sim.gd")
const KEY := CARE.KEY
const GIFT := 6

var enabled := false
var problem := ""
var _rule: CARE
var _garden: GARDEN
var _world: SimWorld
var _id := 0


func _attach(owner: WorldSession) -> void:
	if owner.role != WorldSession.Role.LOCAL or owner.world_id != &"act_i":
		return
	var sim := SimService.of(owner)
	if sim == null:
		return
	for system in sim.scheduler.systems():
		if system is CARE:
			return
	_rule = CARE.new()
	_world = sim.world
	# Installed before SimRecord loads, so a saved trip continues during
	# sleep and catch-up, even when its actors have no view yet.
	var recovery := RECOVER.new()
	sim.add_keep_check(_rule.keep)
	sim.add_keep_check(recovery.keep)
	sim.scheduler.add_system(recovery)
	sim.scheduler.add_system(_rule)


func _close() -> void:
	enabled = false
	_garden = null
	_rule = null
	_world = null
	_id = 0


func _fail(reason: String) -> bool:
	problem = reason
	return false


func begin(garden: GARDEN, trip) -> bool:
	if _rule == null or _rule.blocked or not is_instance_valid(garden) or garden._session != session \
			or not garden._owns() or trip != garden._trip or trip.read().get("stage") != "morning":
		return _fail("The water rounds aren’t available on this visit.")
	if not garden.sync():
		return _fail(garden.problem)
	var ids := _world.query([KEY])
	if ids.size() > 1 or (ids.size() == 1) != _world.has_happened(KEY):
		return _fail("The neighbours’ round could not be matched to this meadow.")
	var fresh := ids.is_empty()
	if fresh:
		var beads: Array = trip.read().beads
		if beads.is_empty() or not _world.once(KEY):
			return _fail("The silk could not be found.")
		_id = _world.spawn({KEY: CARE.initial(_world.tick, beads.size())})
	else:
		_id = ids[0]
		if not CARE.valid(_world.get_component(_id, KEY)):
			return _fail("The neighbours’ round needs a different build.")
	_garden = garden
	_rule.active = true
	if fresh and not _garden._save_change():
		return _fail(_garden.problem)
	problem = ""
	_rule.nursery = garden.nursery
	garden.making.attach(self)
	garden.nursery.attach(self)
	enabled = true
	return true


func _bound() -> bool:
	return enabled and is_instance_valid(_garden) and _garden.enabled and _garden._trip.enabled \
		and is_instance_valid(session) and session.is_running() and session.role == WorldSession.Role.LOCAL


## Read-only. The fractional part is for acting only. No clocks or
## progress are advanced by looking around, opening a menu or reloading.
func post() -> Dictionary:
	if not _bound() or not _garden._owns():
		return {}
	return CARE.FRIENDSHIP.state(_world, _garden._meadow, session.time.now_minutes())


func state() -> Dictionary:
	if not _bound():
		return {}
	var row := _world.get_component(_id, KEY)
	for key in row:
		if row[key] is float:
			row[key] = int(row[key])
	row["tick"] = _world.tick
	row["now"] = _world.tick + clampf((session.time.now_minutes() - _world.minute_of(_world.tick)) \
		/ SimWorld.TICK_MINUTES, 0.0, 1.0)
	row["progress"] = 0.0
	if row.phase != "idle":
		row.progress = clampf((row.now - row.started) / (row.due - row.started), 0.0, 1.0)
		if row.kind == "flower" and row.phase != "return" and not _rule.still_needed(_world, row):
			row.cancelled = true
	return row


# Don't offer a second can when the neighbour's first drops are already
# in the air. A prior reservation gives Chibi the space to finish instead.
func _committed(site: int, root: int) -> bool:
	if _rule.held == root and _world.tick < _rule.held_until:
		return false
	if _world.get_field(_id, KEY, &"phase") != "offer":
		return false
	var trip := state()
	return trip.kind == "flower" and trip.site == site and trip.water == 1 \
		and not trip.cancelled and trip.progress >= 0.62

func can_help(kind: StringName, site := -1) -> bool:
	if not _bound() or _garden._dirty or _garden.nursery.active() or _garden.making.carrying():
		return false
	match kind:
		&"spring":
			return _world.get_field(_id, KEY, &"kind") == "web" \
				and _world.get_field(_id, KEY, &"phase") in ["fetch", "share"] \
				and _world.get_field(_id, KEY, &"water") == 0
		&"flower":
			var flower := _garden.flower(site)
			return not flower.is_empty() and not flower.watering and flower.moisture < 0.99 \
				and _world.get_field(_id, KEY, &"chibi_root") == 0 and not _committed(site,flower.id)
	return false


## At the start of the existing gesture. Recheck again at hand contact.
func reserve(site: int) -> bool:
	if not _bound() or not _garden.sync() or not can_help(&"flower", site):
		return false
	if _rule.held != 0 and _world.tick < _rule.held_until:
		return false
	_rule.held = int(_garden.flower(site).id)
	var minutes_per_second := float(_garden._clock.hours_per_second()) * 60.0
	_rule.held_until = _world.tick + maxi(6, ceili(3.0 * minutes_per_second) + 2)
	return true


func help(kind: StringName, site := -1) -> bool:
	if not _bound() or not _garden.sync() or not can_help(kind, site):
		return false
	problem = ""
	if kind == &"spring":
		# Chibi fills it here. The carer still has to reach the silk.
		_world.set_field(_id, KEY, &"phase", "gift")
		_world.set_field(_id, KEY, &"partner", "chibi")
		_world.set_field(_id, KEY, &"source", "chibi")
		_world.set_field(_id, KEY, &"started", _world.tick)
		_world.set_field(_id, KEY, &"due", _world.tick + GIFT)
		_world.set_field(_id, KEY, &"spring_shared", true)
		_world.set_field(_id, KEY, &"gifts", int(_world.get_field(_id, KEY, &"gifts")) + 1)
		return _garden._save_change() or _fail(_garden.problem)
	var root := int(_garden.flower(site).id)
	if _rule.held != 0 and _world.tick < _rule.held_until and _rule.held != root:
		return false
	# Put the receipt next to the garden's intent in its existing save.
	# Count it only after the queued WaterPlant has actually taken effect.
	_world.set_field(_id, KEY, &"chibi_root", root)
	if not _garden.water(site):
		if _world.get_field(root, GARDEN.SITE, &"watering", "") != "chibi":
			_world.set_field(_id, KEY, &"chibi_root", 0)
		return _fail(_garden.problem)
	_rule.held = 0
	return true
