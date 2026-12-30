extends RefCounted
## Pip's invitations are gentle and last only for this morning. A shared
## memory outlasts the outing. No choices, food or flowers expire.
const STOPS := ["puddle","daisy","butterfly","bee","pond"]
const DATES := ["passed","invited","meal","joined","parted"]
const TERM := 1440

static func fresh() -> Dictionary:
	return {"passed":-1,"invited":-1,"meal":-1,"joined":-1,"parted":-1,"stops":[]}

static func valid(data: Variant, today: int) -> bool:
	if not data is Dictionary:
		return false
	for name in DATES:
		var stamp: Variant = data.get(name)
		if not (stamp is int or stamp is float) or not is_finite(stamp) or floorf(stamp) != stamp or stamp < -1 or stamp > today:
			return false
	if data.meal > data.invited or data.joined > data.meal or data.parted > data.invited:
		return false
	if data.passed >= 0 and data.passed == data.invited:
		return false
	if not data.get("stops") is Array or data.stops.size() > STOPS.size():
		return false
	for where in data.stops:
		if not where is String or where not in STOPS or data.stops.count(where) != 1:
			return false
	return data.stops.is_empty() or data.joined >= 0

static func time_for_food(garden: Dictionary) -> bool:
	var minute: int = garden.minute % TERM
	return minute >= 360 and minute < 660

static func calling(garden: Dictionary) -> bool:
	var d: Dictionary = garden.outing
	var today := int(garden.minute / TERM)
	return time_for_food(garden) and d.passed < today and d.invited < today

static func gathering(garden: Dictionary) -> bool:
	var d: Dictionary = garden.outing
	var today := int(garden.minute / TERM)
	return time_for_food(garden) and d.invited == today and d.meal < today and d.parted < today

static func together(garden: Dictionary) -> bool:
	var d: Dictionary = garden.outing
	var today := int(garden.minute / TERM)
	var minute: int = garden.minute % TERM
	return d.joined == today and d.parted < today and minute >= 360 and minute < 1140

static func apply(garden: Dictionary, verb: String, value: Variant) -> String:
	var d: Dictionary = garden.outing
	var today := int(garden.minute / TERM)
	match verb:
		"skip":
			if calling(garden):
				d.passed = today
				return "Pip   ·   I’ll save you a seat tomorrow."
		"invite":
			if calling(garden):
				d.invited = today
				return "Pip   ·   This way! We’ve set a place for you."
		"eat":
			if gathering(garden):
				d.meal = today
				return "Sorrel put a berry in my bun."
		"ramble":
			if d.meal == today and d.joined < today and d.parted < today and time_for_food(garden):
				d.joined = today
				return "Pip   ·   Let’s go east. Mind the dew!"
		"part":
			if d.invited == today and d.parted < today:
				d.parted = today
				return "Pip   ·   I’ll see you by the spring."
		"find":
			if together(garden) and value is String and value in STOPS and value not in d.stops:
				d.stops.append(value)
				return "I want to remember this morning."
	return ""
