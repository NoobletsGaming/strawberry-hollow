extends SaveParticipant
## Registered alongside the journey. Never derive identity from a filename
## or a UI choice. An unavailable garden cannot replace an existing file.
const GARDEN := preload("res://features/hollow/glen/garden.gd")
const BOOK := GARDEN.BOOK
var state: Dictionary = {}
var trip: SaveParticipant
var enabled := false
var _writing := false
var _clock_minute := -1
var problem := ""

func _init() -> void:
	key = &"hollow_glen"
	version = 1
	host_only = true

func mount(journey: SaveParticipant) -> bool:
	if scope() != null or journey == null or not journey._owns_slot():
		return false
	trip = journey
	if not trip.scope().register(self) or not trip._safe(self):
		problem = "The glen could not be read safely."
		return false
	enabled = true
	_clock_minute = state.minute
	if not sync():
		enabled = false
		problem = "The glen and the clock belong to different mornings."
	else:
		trip._session.saving.connect(_before_level_save)
	return enabled

func owns() -> bool:
	return enabled and trip != null and scope() != null and trip.scope() == scope() and trip._owns_slot()

func sync() -> bool:
	return owns() and GARDEN.advance(state, floori(trip._clock.world_minutes))

## The adventure clock and the current level have separate SaveScopes.
## On bare scene removal WorldSession emits saving(level_exit) before
## the hub's scene change. Never publish a minute ahead of the clock.
func _before_level_save(_reason: StringName) -> void:
	if _writing or not owns() or not _has_memory():
		return
	_writing = true
	_secure_time()
	_writing = false

func _secure_time() -> bool:
	var now: float = trip._clock.world_minutes
	if not trip._clock.save() or not owns() or trip._clock.world_minutes != now:
		return false
	_clock_minute = floori(now)
	return true

func _write(next: Dictionary) -> bool:
	if _writing or not owns():
		return false
	_writing = true
	var old := state
	var ok: bool = _secure_time() and next.minute <= _clock_minute
	if ok:
		state = next
		ok = save_now()
		if not ok:
			state = old
	_writing = false
	problem = "" if ok else "I couldn’t put that in my book. I can try again."
	return ok

func _has_memory() -> bool:
	return state.get("seen",false) or state.get("outing",{}) != GARDEN.WALK.fresh()

func flush() -> bool:
	return sync() and (not _has_memory() or _write(state))

func commit(action: String, n := -1, arg: Variant = "") -> String:
	problem = ""
	if _writing or not sync():
		problem = "This visit can’t be saved."
		return ""
	var next := state.duplicate(true)
	var line := GARDEN.apply(next,action,n,arg)
	if line.is_empty() or not _write(next):
		return ""
	return line

func _save_data() -> Dictionary:
	return {"chibi_id":trip._chibi, "home_adventure_id":trip._home, "garden":state.duplicate(true)}

func _should_write() -> bool:
	return owns() and _has_memory() and state.minute <= mini(_clock_minute, floori(trip._clock.world_minutes))

func _check(data: Dictionary) -> String:
	if trip == null or data.get("chibi_id") != trip._chibi or data.get("home_adventure_id") != trip._home:
		return "This glen belongs to another adventure."
	if not data.get("garden") is Dictionary or not valid(data.garden):
		return "The seed book is incomplete."
	return ""

static func valid(d: Dictionary) -> bool:
	if not GARDEN.whole(d.get("minute"),0,GARDEN.FOREVER) or not d.get("seen") is bool \
			or not GARDEN.whole(d.get("last_tag"),3,GARDEN.MAX_PLANTS) or not GARDEN.whole(d.get("restoration"),0,3):
		return false
	var today := floori(float(d.minute) / GARDEN.DAY)
	if d.has("outing") and not GARDEN.WALK.valid(d.outing,today):
		return false
	for field in ["brushed","tickled","picnic","last_post","teatime","basin"]:
		if not GARDEN.whole(d.get(field),-1,today):
			return false
	for field in ["honey","fruit"]:
		if not GARDEN.whole(d.get(field),0,99):
			return false
	if not d.get("beds") is Array or d.beds.size() != 7 or not d.get("lines") is Dictionary \
			or d.lines.size() > BOOK.LIMIT or not d.lines.has_all(["0000","1111"]) \
			or not GARDEN._valid_palette(d.get("paint")) or not d.get("sighted") is Array \
			or d.sighted.size() > 4 or not d.get("shared") is Dictionary:
		return false
	for field in ["friends","met"]:
		if not d.get(field) is Dictionary or d[field].size() != GARDEN.ACTORS.size():
			return false
	for who in GARDEN.ACTORS:
		if not GARDEN.whole(d.friends.get(who),0,3) or not GARDEN.whole(d.met.get(who),-1,today):
			return false
	for who in d.sighted:
		if who not in GARDEN.ACTORS or d.sighted.count(who) > 1:
			return false
	for field in ["selected","brush","press","last_gift"]:
		if not d.get(field) is String or not (d.lines.has(d[field]) or (field != "selected" and d[field] == "")):
			return false
	for code in d.lines:
		if not BOOK.valid(code) or not d.lines[code] is Dictionary:
			return false
		var line: Dictionary = d.lines[code]
		if line.is_empty():
			if code not in BOOK.ROOTS:
				return false
		elif not GARDEN.whole(line.get("day"),0,today) or not GARDEN.whole(line.get("locus"),1,3) \
				or not BOOK.valid(line.get("mother")) or not BOOK.valid(line.get("donor")) \
				or not d.lines.has_all([line.mother,line.donor]) or code in [line.mother,line.donor] \
				or BOOK.cross(line.mother,line.donor,int(line.locus)) != code:
			return false
	var labels: Variant = d.get("labels",{})
	if not labels is Dictionary or labels.size() > d.lines.size():
		return false
	for code in labels:
		if not d.lines.has(code) or not GARDEN.permitted_name(labels[code]):
			return false
	for code in d.shared:
		if not d.lines.has(code) or not GARDEN.whole(d.shared[code],0,today):
			return false
	var tags := {}
	for n in 7:
		var p: Variant = d.beds[n]
		if not p is Dictionary or (p.is_empty() and n == 6):
			return false
		if p.is_empty():
			continue
		if not BOOK.valid(p.get("code")) or (n == 6 and (p.code != "4444" or p.get("tag") != 3)) \
				or (n != 6 and not d.lines.has(p.code)) or not GARDEN.whole(p.get("tag"),1,d.last_tag) \
				or tags.has(p.tag) or not GARDEN.whole(p.get("age"),0,GARDEN.bloom_age()) \
				or not GARDEN.whole(p.get("drink"),0,GARDEN.moist_life()) \
				or not GARDEN.whole(p.get("picked"),-1,today) or not GARDEN.whole(p.get("warmed"),-1,today):
			return false
		tags[p.tag] = true
	return GARDEN.H.valid(d) and GARDEN.E.valid(d) and GARDEN.NEST.valid(d) and GARDEN.KEPT.valid(d) \
		and GARDEN.MAKE.valid(d) and GARDEN.RIVER.valid(d) and GARDEN.OAK.valid(d) and GARDEN.DYES.valid(d) \
		and GARDEN.RAIN.valid(d) and GARDEN.FERRY.valid(d)

static func normalize(item: Variant) -> Variant:
	# All numbers in this participant are bounded integers. Reject fractional
	# values in _check before converting the JSON reader's numeric type.
	if item is Array or item is Dictionary:
		var result: Variant = item.duplicate()
		for k in (item.keys() if item is Dictionary else range(item.size())):
			result[k] = normalize(item[k])
		return result
	return int(item) if item is float else item

func _load_data(data: Variant, loaded: SaveLoad) -> void:
	state = normalize(data.garden) if loaded.has_data() else GARDEN.new_garden(floori(trip._clock.world_minutes))
	GARDEN.H.upgrade(state)
	GARDEN.KEPT.upgrade(state)
	if not state.has("river"):
		state["river"] = GARDEN.RIVER.fresh()
	if not state.has("rain"):
		state["rain"] = GARDEN.RAIN.fresh()
	if not state.has("ferry"):
		state["ferry"] = GARDEN.FERRY.fresh()
	if not state.has("dyes"):
		state["dyes"] = GARDEN.DYES.fresh()
	if not state.has("hazel"):
		state["hazel"] = GARDEN.OAK.fresh()
	if not state.has("house"):
		state["house"] = GARDEN.MAKE.fresh()
	if not state.has("nest"):
		state["nest"] = GARDEN.NEST.fresh()
	if not state.has("evening"):
		state["evening"] = GARDEN.E.fresh()
	if not state.has("outing"):
		state["outing"] = GARDEN.WALK.fresh()
	if not state.has("labels"):
		state["labels"] = {}
