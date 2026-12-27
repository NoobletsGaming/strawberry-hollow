extends RefCounted
## Three logical roots, four physical pockets. The vacant fourth place
## lets Chibi rearrange even a full meadow without uprooting a neighbour.
const PLOT := preload("res://features/hollow/meadow/sites.gd")
const KEY := &"hollow_nursery"
const TRUST := &"hollow_brush"
const CRADLE := Vector3(25.04,2.20,-32.80)
const EAST_REEDS := Vector3(30.10,2.20,-31.10)
const BEDS := [&"bed0",&"bed1",&"bed2"]
const GROUND := [&"soil0",&"soil1",&"soil2",&"soil3",&"soil4",&"soil5"]
const ORIGINAL := {"schema": 1, "bed0": 0, "bed1": 1, "bed2": 2, "reed": 0,
	"soil0": -1, "soil1": -1, "soil2": -1, "soil3": -1, "soil4": -1, "soil5": -1}
const HEAL := 720.0

var _garden
var _world: SimWorld
var _rounds: WeakRef
var _ticket: RefCounted
var _until := -1
var _verb := &""
var _id := 0
var _to := -1
var _before := {}


static func _integer(value: Variant, low: int, high: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) \
		and value == floorf(value) and value >= low and value <= high


func _layout() -> Dictionary:
	var home: int = _garden._meadow
	if not home or not _world.has_component(home,KEY):
		return ORIGINAL.duplicate()
	var row := _world.get_component(home,KEY)
	if row.size() != ORIGINAL.size() or row.get("schema") != 1:
		return {}
	for key in BEDS:
		if not _integer(row.get(key),0,3):
			return {}
		row[key] = int(row[key])
	if row.bed0 == row.bed1 or row.bed0 == row.bed2 or row.bed1 == row.bed2 \
			or not _integer(row.get("reed"),0,1) or (row.reed == 1 and _garden._field(&"built") < 0):
		return {}
	row.reed = int(row.reed)
	for key in GROUND:
		if not _integer(row.get(key),-1,_world.tick):
			return {}
		row[key] = int(row[key])
	return row


func _resident() -> int:
	if not _garden._meadow or not _world.has_happened(_garden.BEE):
		return 0
	var bee := int(_garden._field(&"resident"))
	if bee <= 0 or _garden._field(&"built") < 0 or _world.get_field(bee,_garden.BEE,&"home") != _garden._meadow:
		return 0
	return bee if _integer(_world.get_field(bee,_garden.BEE,&"settled"),0,_world.tick) else 0


func _trusted(bee: int) -> bool:
	if bee <= 0 or not _world.has_component(bee,TRUST):
		return false
	var mark := _world.get_component(bee,TRUST)
	var settled := int(_world.get_field(bee,_garden.BEE,&"settled"))
	return mark.size() == 4 and mark.get("schema") == 1 and mark.get("bee") == bee \
		and mark.get("settled") == settled and _integer(mark.get("brushed"),settled,_world.tick)


## Check on the ordinary meadow read path, before resubmitting any pours.
## Missing components mean the original arrangement. Loading writes nothing.
func bind(garden: Node) -> bool:
	_garden = garden
	_world = garden._world
	var rows := _world.query([KEY])
	var friends := _world.query([TRUST])
	return rows.size() <= 1 and (rows.is_empty() or rows[0] == garden._meadow) and not _layout().is_empty() \
		and (friends.is_empty() or (friends.size() == 1 and friends[0] == _resident() and _trusted(friends[0])))


func attach(rounds: RefCounted) -> void:
	_rounds = weakref(rounds)


func state() -> Dictionary:
	if not is_instance_valid(_garden) or not _garden._owns():
		return {}
	var row := _layout()
	if row.is_empty():
		return {}
	var bee := _resident()
	var cover := []
	var marks := []
	for key in GROUND:
		var at: int = row[key]
		marks.append(at)
		cover.append(1.0 if at < 0 else clampf((_world.tick-at) * SimWorld.TICK_MINUTES / HEAL,0.0,1.0))
	return {"home_id": _garden._meadow, "beds": [row.bed0,row.bed1,row.bed2],
		"spare": 6 - row.bed0 - row.bed1 - row.bed2, "reed": row.reed,
		"marks": marks, "cover": cover, "resident_id": bee, "trusted": _trusted(bee)}


static func bed_position(physical: int) -> Vector3:
	if physical == 3:
		return CRADLE
	return PLOT.PLACES[physical] if physical >= 0 and physical < 3 else Vector3.INF


func root_position(logical: int) -> Vector3:
	if logical < 0 or logical >= BEDS.size():
		return Vector3.INF
	return bed_position(int(_world.get_field(_garden._meadow,KEY,BEDS[logical],logical)))


func reed_position(berth := -1) -> Vector3:
	if berth == -1:
		berth = int(_world.get_field(_garden._meadow,KEY,&"reed",0))
	if berth == 1:
		return EAST_REEDS
	return PLOT.SHELTER if berth == 0 else Vector3.INF


## A newly planted seed covers any mark on its physical patch. This is
## part of the normal planting save and does not charge another action.
func planted(slot: int) -> void:
	if _world.has_component(_garden._meadow,KEY):
		var bed := int(_world.get_field(_garden._meadow,KEY,BEDS[slot]))
		_world.set_field(_garden._meadow,KEY,GROUND[bed],-1)


func active() -> bool:
	return _ticket != null and is_instance_valid(_garden) and _garden.enabled and _garden._trip.enabled \
		and _world.tick < _until


func lifting(root: int) -> bool:
	return _verb == &"move" and _id == root and active()


func _vacant(beds: Array, target: int) -> bool:
	var slot := beds.find(target)
	# A set-aside plant still owns its place, even without a live visual.
	return slot < 0 or (_garden._plants[slot] == 0 and not _world.has_happened(_garden.SITES[slot]))


func _available(verb: StringName, id: int, dest: int, act := false) -> Dictionary:
	if id <= 0 or not is_instance_valid(_garden) or not _garden._owns() or _garden._world != _world \
			or _garden.making.carrying() \
			or _garden.pending or _garden._saving or _garden._trip._busy or not _garden._meadow \
			or _garden._trip.read().get("stage") != "morning" or _rounds == null:
		return {}
	var rounds = _rounds.get_ref()
	if not rounds or not rounds._bound() or rounds._garden != _garden or rounds._world != _world:
		return {}
	var now: float = _garden._clock.world_minutes
	var due := floori((now-_world.start_minute)/SimWorld.TICK_MINUTES)
	if rounds.session.time.now_minutes() != now or due < _world.tick or due > _world.tick + 1:
		return {}
	# Input can fall between the clock and physics. Only a real action
	# settles an already due tick. Keep the root reserved until it runs.
	if act and due != _world.tick and (not _garden.sync() or _world.tick != due or _garden.pending):
		return {}
	var care: Dictionary = rounds.state()
	var post: Dictionary = rounds.post()
	if care.is_empty() or care.phase == "gift" or care.chibi_root != 0 or post.is_empty() \
			or (post.meeting and verb == &"mend" and dest >= 4) \
			or (rounds._rule.held != 0 and _world.tick < rounds._rule.held_until):
		return {}
	var view := state()
	if view.is_empty() or view.resident_id != _garden._field(&"resident"):
		return {}
	match verb:
		&"move":
			var slot: int = _garden._plants.find(id)
			if slot < 0 or dest not in [0,1,2,3] or not _vacant(view.beds,dest) or care.target == id \
					or not _world.has_happened(_garden.SITES[slot]) or _world.get_field(id,_garden.SITE,&"watering") != "" \
					or _world.get_field(id,_garden.SITE,&"id") != _garden.SITES[slot] \
					or not _world.has_component(id,PlantRules.GROWTH) or not _world.has_component(id,PlantRules.MOISTURE) \
					or _world.get_field(id,PlantRules.IDENTITY,&"def") != _garden.SPECIES:
				return {}
		&"mend":
			if id != view.home_id or dest < 0 or dest >= GROUND.size() or view.cover[dest] >= 1.0:
				return {}
			if not (_vacant(view.beds,dest) if dest < 4 else dest != 4 + view.reed):
				return {}
		&"brush", &"invite", &"reeds":
			if post.phase != "away" or _garden._field(&"built") < 0:
				return {}
			if verb == &"reeds":
				if id != view.home_id or view.resident_id != 0:
					return {}
			elif id != view.resident_id or _garden._clock.time_of_day < 6.0 or _garden._clock.time_of_day >= 19.0:
				return {}
			if verb == &"brush":
				if dest != -1 or view.trusted or _world.has_component(id,TRUST):
					return {}
			elif dest not in [0,1] or dest == view.reed or (verb == &"invite" and not view.trusted):
				return {}
		_:
			return {}
	return view


func can_begin(verb: StringName, id: int, destination := -1) -> bool:
	return not active() and not _available(verb,id,destination).is_empty()


## Reserve only the short physical gesture. Selection and preview need no
## reservation. No carried state is serialized or restored on another visit.
func begin(verb: StringName, id: int, destination := -1) -> int:
	if active():
		return 0
	_before = _available(verb,id,destination,true)
	if _before.is_empty():
		return 0
	_verb = verb
	_id = id
	_to = destination
	_until = _world.tick + 30
	_ticket = RefCounted.new()
	return _ticket.get_instance_id() & 0x7fffffffffffffff


func _matches(ticket: int) -> bool:
	return _ticket != null and (_ticket.get_instance_id() & 0x7fffffffffffffff) == ticket


# Choosing another unoccupied mound cannot extend an outing, free the
# root for somebody else, or turn a brush into a transplant.
func aim(ticket: int, dest: int) -> bool:
	if not _matches(ticket) or _verb != &"move" or not active():
		return false
	var view := _available(_verb,_id,dest)
	if view.is_empty() or view.home_id != _before.home_id or view.beds != _before.beds:
		return false
	_to = dest
	return true


func cancel(ticket: int) -> bool:
	if not _matches(ticket):
		return false
	_ticket = null
	return true


## The player view supplies contact, including the bee's response. Check
## identity and competing visits again before the one durable change.
func finish(ticket: int, witnessed: bool) -> bool:
	if not _matches(ticket):
		return false
	var view := _available(_verb,_id,_to,true) if active() and witnessed else {}
	var live := active()
	if not cancel(ticket) or not live or view.is_empty() or view.home_id != _before.home_id or view.beds != _before.beds \
			or view.reed != _before.reed or view.marks != _before.marks:
		return false
	if _verb == &"brush":
		if not _world.add_component(_id,TRUST,{"schema": 1, "bee": _id, "brushed": _world.tick,
				"settled": int(_world.get_field(_id,_garden.BEE,&"settled"))}):
			return false
	else:
		var row := _layout()
		var from := -1
		var target := _to
		if _verb == &"move":
			var slot: int = _garden._plants.find(_id)
			var empty: int = view.beds.find(target)
			from = view.beds[slot]
			if empty >= 0:
				row[BEDS[empty]] = from
			row[BEDS[slot]] = target
		elif _verb != &"mend":
			from = 4 + view.reed
			row.reed = _to
			target += 4
		if from >= 0:
			row[GROUND[from]] = _world.tick
		row[GROUND[target]] = -1
		if _world.has_component(view.home_id,KEY):
			for field in row:
				if _world.get_field(view.home_id,KEY,field) != row[field]:
					_world.set_field(view.home_id,KEY,field,row[field])
		elif not _world.add_component(view.home_id,KEY,row):
			return false
	# On failure the existing meadow retains the dirty result. Retry via
	# flush(), never by repeating the gesture or deducting materials.
	return _garden._save_change()
