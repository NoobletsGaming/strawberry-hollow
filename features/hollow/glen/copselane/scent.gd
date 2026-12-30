extends RefCounted
## The little leaf hollow belongs to this garden's adventure and world clock.
## Looking and a completed nose contact are the only ways to make a record.
const H := preload("res://features/hollow/glen/habitat.gd")
const B := preload("res://features/hollow/glen/seed_book.gd")
const R := preload("res://features/hollow/glen/river_book.gd")
const KEY := "maple_walk"
const NAMES := ["maple_look", "maple_scent"]
const DUSK := 18 * 60

static func _time(d: Dictionary) -> bool:
	return H._whole(d.get("minute"), 0, H.FOREVER)

## The animal's waking hours are derived from the same clock as the garden.
## This says nothing about discovery or whether an interaction can be committed.
static func awake(d: Dictionary) -> bool:
	return _time(d) and int(d.minute) % H.DAY >= DUSK

## The same leaf is occupied for the whole day, including after reload.
## Return -1 when the eastern arrival cannot establish a valid side.
static func side(d: Dictionary) -> int:
	if not _time(d) or not d.get("river") is Dictionary or not H._whole(d.river.get("east"), 0, int(d.minute)):
		return -1
	var n := int(d.minute / H.DAY)
	return posmod(n + int(n / 3) + floori(float(d.river.east) / 31.0), 2)

## Root packets have no historical date in the old seed book. As in
## sill_book, a root present in this adventure is accepted. Commands still
## require it to be present at contact. Crossed lines retain their day.
static func _line_at(d: Dictionary, code: Variant, minute: int) -> bool:
	if not B.valid(code) or not d.get("lines") is Dictionary:
		return false
	var lines: Dictionary = d.lines
	if not lines.has(code) or lines.size() > B.LIMIT:
		return false
	# Check the ancestry and its dates, including cycles in a damaged book.
	var todo := [[code, int(minute / H.DAY), false]]
	var visiting := {}
	var checked := {}
	while not todo.is_empty():
		var entry: Array = todo.pop_back()
		var key: String = entry[0]
		var latest: int = entry[1]
		if entry[2]:
			visiting.erase(key)
			checked[key] = true
			continue
		if not B.valid(key) or not lines.has(key) or not lines[key] is Dictionary:
			return false
		var line: Dictionary = lines[key]
		if line.is_empty():
			if key not in B.ROOTS:
				return false
			checked[key] = true
			continue
		if not H._whole(line.get("day"), 0, latest) or not H._whole(line.get("locus"), 1, 3) \
				or not B.valid(line.get("mother")) or not B.valid(line.get("donor")):
			return false
		if key in [line.mother, line.donor] or B.cross(line.mother, line.donor, int(line.locus)) != key:
			return false
		if visiting.has(key):
			return false
		if checked.has(key):
			continue
		visiting[key] = true
		todo.append([key, latest, true])
		todo.append([line.mother, int(line.day), false])
		todo.append([line.donor, int(line.day), false])
	return true

## The river book proves both the crossing and the arrival. No rain, boat or
## nursery activation is required. Check the proof before reading its fields.
static func _route_at(d: Dictionary, minute: int) -> bool:
	if not _time(d) or not d.get("seen") is bool or not d.seen \
			or not H._whole(d.get("restoration"), 2, 3) \
			or not d.get("river") is Dictionary or not d.get("lines") is Dictionary:
		return false
	var r: Dictionary = d.river
	if not H._whole(r.get("arrived"), 0, minute) or not H._whole(r.get("east"), int(r.arrived), minute):
		return false
	# River.valid checks the board or rooted bridge. A bark cut records the
	# latest harvest, which can be later than the bridge or this memory.
	if r.get("source") == "bark":
		if not d.get("house") is Dictionary or not d.house.get("cut") is Array or d.house.cut.size() != 3 \
				or not H._whole(d.house.cut[1], 0, int(d.minute)):
			return false
	if not R.valid(d) or not R.can_cross(d):
		return false
	var timber: bool = r.timber >= r.arrived and r.timber <= r.east
	var living: bool = r.living >= r.arrived and r.living <= r.east \
		and _line_at(d, r.line, int(r.living))
	return timber or living

static func _free(d: Dictionary) -> bool:
	if not d.get("house") is Dictionary or not d.house.get("carry") is bool \
			or not d.get("ferry") is Dictionary or not d.ferry.get("tray") is Array:
		return false
	return not d.house.carry and d.ferry.tray.is_empty() and not R.board_held(d)

static func _stamp(d: Dictionary, value: Variant) -> bool:
	if not value is Dictionary or value.size() != 2 or not value.get("code") is String \
			or not H._whole(value.get("minute"), 0, int(d.minute)):
		return false
	var at := int(value.minute)
	return at % H.DAY >= DUSK and _route_at(d, at) and _line_at(d, value.code, at)

static func valid(d: Dictionary) -> bool:
	# An older adventure has no maple field. Do not bootstrap it on load.
	if not d.has(KEY):
		return true
	if not _time(d):
		return false
	var walk: Variant = d[KEY]
	if not walk is Dictionary or walk.size() != 3 or not walk.has_all(["look", "first", "current"]) \
			or not H._whole(walk.get("look"), -1, int(d.minute)) \
			or not walk.get("first") is Dictionary or not walk.get("current") is Dictionary:
		return false
	var look := int(walk.look)
	if look >= 0 and (look % H.DAY >= DUSK or not _route_at(d, look)):
		return false
	if walk.first.is_empty():
		return look >= 0 and walk.current.is_empty()
	if not _stamp(d, walk.first) or not _stamp(d, walk.current):
		return false
	var a := int(walk.first.minute)
	var b := int(walk.current.minute)
	if look > a or b < a:
		return false
	# A second contact cannot be recorded on the first contact's day.
	return int(a / H.DAY) != int(b / H.DAY) or (a == b and walk.first.code == walk.current.code)

static func seen(d: Dictionary) -> bool:
	return d.has(KEY) and valid(d)

static func _copy_stamp(d: Dictionary, field: String) -> Dictionary:
	if not seen(d) or d[KEY][field].is_empty():
		return {}
	var stamp: Dictionary = d[KEY][field]
	return {"code": stamp.code, "minute": int(stamp.minute)}

static func first(d: Dictionary) -> Dictionary:
	return _copy_stamp(d, "first")

static func current(d: Dictionary) -> Dictionary:
	return _copy_stamp(d, "current")

static func today(d: Dictionary) -> bool:
	var stamp := current(d)
	return not stamp.is_empty() and int(stamp.minute / H.DAY) == int(d.minute / H.DAY)

static func eligible(d: Dictionary, code: String) -> bool:
	return valid(d) and _time(d) and awake(d) and _route_at(d, int(d.minute)) \
		and _free(d) and _line_at(d, code, int(d.minute)) and not today(d)

static func apply(d: Dictionary, verb: String, lane: int, arg: Variant) -> String:
	if verb not in NAMES or not _time(d) or not valid(d) or not _route_at(d, int(d.minute)) or not _free(d):
		return ""
	if verb == "maple_look":
		if awake(d) or lane != -1 or not arg is String or arg != "" or seen(d):
			return ""
		d[KEY] = {"look": int(d.minute), "first": {}, "current": {}}
		return "Little feet pressed these leaves. I could come back when it’s dusk."
	if lane not in [0, 1] or lane != side(d) or not arg is String or not eligible(d, arg):
		return ""
	var stamp := {"code": arg, "minute": int(d.minute)}
	var walk: Dictionary = d[KEY].duplicate(true) if d.has(KEY) else {"look": -1, "first": {}, "current": {}}
	if walk.first.is_empty():
		walk.first = stamp.duplicate()
	walk.current = stamp
	d[KEY] = walk
	var label := B.title(arg)
	var labels: Variant = d.get("labels")
	if labels is Dictionary and labels.get(arg) is String and not labels[arg].is_empty():
		label = labels[arg]
	return "The little nose knows my %s." % label
