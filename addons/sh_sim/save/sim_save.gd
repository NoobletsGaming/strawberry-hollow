class_name SimSave
extends RefCounted

## A `SimWorld` as a saved record, as plain data. It knows nothing about files:
## the game hands `encode`, `problem` and `decode` to whatever stores the
## record (in Chibi, an `sh_save` participant in `features/living_world/`).
##
## Keep-checks decide which entities this build can run. Each is a Callable
## taking an entity entry (`{id, updated, components}`) and returning a reason
## to set it aside, or an empty string. An entity that fails one is handed to
## `set_aside` verbatim instead of being loaded, and the world's `next_id`
## stays above it, so its ID is never reused. Entries set aside by an earlier
## load are offered again, so a build that has the definition takes them back.
##
## Exact floats: Godot reads about one float64 in ten back from its own
## full-precision text one unit off in the last place (JSON, `to_float` and
## `str_to_var` alike), which would make a loaded world drift from one that
## never stopped. `encode` writes each such float as `"f64:<16 hex digits>"`,
## its exact bytes, and `decode` reads it back; the rest stay plain numbers.
## Row strings starting with `f64:` are therefore reserved.

const EXACT_PREFIX := "f64:"


## The world as plain data: `SimWorld.to_data()`, with every float that text
## would not bring back exactly written as its exact bytes.
static func encode(world: SimWorld) -> Dictionary:
	var data := world.to_data()
	data["start_minute"] = exact(data["start_minute"])
	for entry: Dictionary in data["entities"]:
		var parts: Dictionary = entry["components"]
		for name: Variant in parts:
			var row: Dictionary = parts[name]
			for field: Variant in row:
				if row[field] is float:
					row[field] = exact(row[field])
	return data


## A float as JSON-safe data that reads back bit for bit: the float itself when
## its full-precision text does, otherwise `"f64:<hex>"`.
static func exact(value: float) -> Variant:
	if not is_finite(value) or JSON.stringify(value, "", false, true).to_float() != value:
		return EXACT_PREFIX + PackedFloat64Array([value]).to_byte_array().hex_encode()
	return value


## The float `exact` wrote, or `value` unchanged when it is not one.
static func number(value: Variant) -> Variant:
	if value is String and (value as String).begins_with(EXACT_PREFIX) \
			and (value as String).length() == EXACT_PREFIX.length() + 16:
		var bytes := (value as String).substr(EXACT_PREFIX.length()).hex_decode()
		if bytes.size() == 8:
			return bytes.to_float64_array()[0]
	return value


## Why `data` cannot be a world, or an empty string. Checks the shape
## `SimWorld.load_data` needs without building the world, so it is cheap
## enough to run on every file the store reads or writes.
static func problem(data: Variant) -> String:
	if not data is Dictionary:
		return "not a dictionary"
	if not _whole(data.get("version")) or int(data["version"]) != SimWorld.SAVE_VERSION:
		return "version %s is not %d" % [data.get("version"), SimWorld.SAVE_VERSION]
	for key in ["tick", "next_id", "revision"]:
		if not _whole(data.get(key, 0)):
			return "%s is not a whole number" % key
	if not _number(number(data.get("start_minute", 0.0))):
		return "start_minute is not a number"
	for key in ["seed", "rng_state"]:
		var value: Variant = data.get(key, "0")
		if not (value is String and (value as String).is_valid_int()) and not _whole(value):
			return "%s is not an integer" % key
	if not data.get("once", []) is Array:
		return "once is not a list"
	if not data.get("entities") is Array:
		return "no entities"
	var seen := {}
	for entry: Variant in data["entities"]:
		var why := entry_problem(entry)
		if why != "":
			return why
		var id := int(entry["id"])
		if seen.has(id):
			return "entity %d appears twice" % id
		seen[id] = true
	return ""


## Why one entity entry cannot be loaded, or an empty string.
static func entry_problem(entry: Variant) -> String:
	if not entry is Dictionary:
		return "an entity is not a dictionary"
	if not _whole(entry.get("id")) or int(entry["id"]) <= 0:
		return "an entity has no valid id"
	if not entry.get("components") is Dictionary:
		return "entity %d has no components" % int(entry["id"])
	for name: Variant in entry["components"]:
		if not entry["components"][name] is Dictionary:
			return "entity %d component %s is not a row" % [int(entry["id"]), name]
	return ""


## Load `data` into `world`, setting aside every entity a keep-check refuses
## (`set_aside.call(entry, why)`) and offering `previously_set_aside` entries
## again. Returns false, changing nothing, if the data is not a world.
static func decode(world: SimWorld, data: Dictionary, previously_set_aside: Array,
		set_aside: Callable, checks: Array[Callable]) -> bool:
	if problem(data) != "":
		return false
	# Entries are checked as read back, but set aside exactly as they were
	# written, so a record that stays aside never drifts.
	var raw: Array = (data["entities"] as Array).duplicate()
	raw.append_array(previously_set_aside)
	var kept := []
	var ids := {}
	var highest := 0
	for original: Variant in raw:
		var entry: Variant = _exact_entry(original) if original is Dictionary else original
		var why := entry_problem(entry)
		if why == "" and ids.has(int(entry["id"])):
			why = "entity %d already exists" % int(entry["id"])
		if why == "":
			for check in checks:
				why = check.call(entry)
				if why != "":
					break
		if entry is Dictionary and _whole(entry.get("id")):
			highest = maxi(highest, int(entry["id"]))
		if why != "":
			set_aside.call(original, why)
			continue
		ids[int(entry["id"])] = true
		kept.append(entry)
	var loading := data.duplicate()
	loading["start_minute"] = number(data.get("start_minute", 0.0))
	loading["entities"] = kept
	loading["next_id"] = maxi(int(data.get("next_id", 1)), highest + 1)
	return world.load_data(loading)


## A deep copy of an entity entry with every exact float read back.
static func _exact_entry(entry: Dictionary) -> Dictionary:
	var copy := entry.duplicate(true)
	var parts: Variant = copy.get("components")
	if parts is Dictionary:
		for name: Variant in parts:
			var row: Variant = parts[name]
			if row is Dictionary:
				for field: Variant in row:
					row[field] = number(row[field])
	return copy


static func _whole(value: Variant) -> bool:
	return value is int or (value is float and is_finite(value) and value == floorf(value))


static func _number(value: Variant) -> bool:
	return value is int or (value is float and is_finite(value))
