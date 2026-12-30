extends RefCounted
## The pressed things stay on the day Chibi found them. Packet names may
## change afterwards, while the four real seed traits remain in the book.
const B := preload("res://features/hollow/glen/seed_book.gd")
const H := preload("res://features/hollow/glen/habitat.gd")
const KEYS := ["flower","wing","jam","mouse","cloth","cups"]

static func keep(d: Dictionary, key: String, line: String) -> void:
	if not d.has("memories"):
		upgrade(d)
	if not d.memories.has(key):
		d.memories[key] = {"line":line,"day":int(d.minute / H.DAY)}

static func upgrade(d: Dictionary) -> void:
	if d.has("memories"):
		return
	d["memories"] = {}
	if not d.seen:
		return
	# The old book recorded the day of each cross and a witnessed pair.
	# It did not distinguish a berry bun from toast. Do not guess.
	var keys: Array = d.lines.keys()
	keys.sort()
	var first := H.FOREVER
	for code: String in keys:
		var line: Dictionary = d.lines[code]
		if line.has("day") and line.day < first:
			first = int(line.day)
			d.memories["flower"] = {"line":code,"day":first}
	var seen: int = int(d.get("evening",{}).get("pair",-1))
	if seen >= 0 and d.lines.has("3333"):
		d.memories["wing"] = {"line":"3333","day":int(seen/H.DAY)}

static func valid(d: Dictionary) -> bool:
	if not d.has("memories"):
		return true
	if not d.memories is Dictionary or d.memories.size() > KEYS.size() or not d.seen and not d.memories.is_empty():
		return false
	for key in d.memories:
		if key not in KEYS:
			return false
		var item: Variant = d.memories[key]
		if not item is Dictionary or not B.valid(item.get("line")) or not d.lines.has(item.line) \
				or not H._whole(item.get("day"),0,int(d.minute/H.DAY)):
			return false
		match key:
			"flower":
				if d.lines[item.line].get("day",-1) != item.day:
					return false
			"wing":
				var pair: int = int(d.get("evening",{}).get("pair",-1))
				if pair < 0 or item.day != int(pair/H.DAY) or not B.feeds(item.line,"moth"):
					return false
			"jam":
				if d.picnic < item.day or item.line != "5555":
					return false
			"mouse":
				if d.get("nest",{}).get("collected",-1) < item.day:
					return false
			"cups":
				if item.line != "1111":
					return false
			"cloth":
				return false # No loom is recorded by this version.
	return true
