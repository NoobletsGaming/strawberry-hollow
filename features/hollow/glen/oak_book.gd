extends RefCounted
## A friend remembers a scent, not a score. The first game of hide-and-seek
## leaves one parcel at home. It waits as many mornings as the player needs.
const H := preload("res://features/hollow/glen/habitat.gd")
const NAMES := ["meet_hazel","find_acorn","untie_oak","invite_hazel"]
const ALLOWED := ["dew","frond","cap"]

static func fresh() -> Dictionary:
	return {"met":-1,"first":-1,"last":-1,"line":"","opened":-1,"invite":-1,"leaf":"","visits":{}}

static func seen(d: Dictionary) -> bool:
	# A friend can point out the little shelter early. Otherwise follow
	# the fresh trail after the third visit. Neither choice expires.
	return d.river.arrived >= 0 and (d.river.tracks >= 0 or d.river.chat >= 0)

static func parcel(d: Dictionary) -> bool:
	return d.hazel.first >= 0 and d.hazel.opened < 0 and int(d.minute/H.DAY) > int(d.hazel.first/H.DAY)

static func season(minute: int) -> String:
	return str(int(minute/(H.DAY*H.TERM))%4)

static func hiding(d: Dictionary) -> String:
	# Hazel picks the next hiding place when she puts her acorn away.
	# Staying to watch past midnight cannot move it under another leaf.
	var last: int = d.hazel.last
	if last < 0:
		var first: int = d.hazel.met if d.hazel.met >= 0 else d.river.arrived
		return ALLOWED[posmod(int(first/H.DAY)+int(first/47)+int(first/(H.DAY*H.TERM)),3)]
	var turn := 1+posmod(int(last/23)+int(last/H.DAY),2)
	return ALLOWED[(ALLOWED.find(d.hazel.leaf)+turn)%3]

static func valid(d: Dictionary) -> bool:
	if not d.has("hazel"):
		return true
	var a: Variant = d.hazel
	if not a is Dictionary or a.size() != 8 or not a.get("line") is String or not a.get("visits") is Dictionary \
			or not a.get("leaf") is String or a.visits.size() > 4:
		return false
	for key: String in ["met","first","last","opened","invite"]:
		if not H._whole(a.get(key),-1,d.minute):
			return false
	if a.met < 0:
		return a.first == -1 and a.last == -1 and a.opened == -1 and a.invite == -1 and \
				a.line == "" and a.leaf == "" and a.visits.is_empty()
	if not d.has("river") or not seen(d) or a.met < d.river.arrived or not ( \
			(d.river.tracks >= 0 and d.river.tracks <= a.met) or \
			(d.river.chat >= 0 and d.river.met >= 0 and d.river.met <= a.met)):
		return false
	if a.first < 0:
		return a.last == -1 and a.line == "" and a.leaf == "" and a.opened == -1 and \
				a.invite == -1 and a.visits.is_empty()
	if a.first < a.met or a.last < a.first or a.leaf not in ALLOWED or not d.lines.has(a.line):
		return false
	if a.opened >= 0 and int(a.opened/H.DAY) <= int(a.first/H.DAY):
		return false
	if a.invite >= 0 and (a.opened < 0 or a.invite < a.opened):
		return false
	if a.visits.get(season(a.first),-1) != a.first or not a.visits.has(season(a.last)):
		return false
	for index in a.visits:
		var instant: Variant = a.visits[index]
		if not H._whole(instant,a.first,a.last) or season(instant) != index:
			return false
	return true

static func apply(d: Dictionary, verb: String, value: Variant) -> String:
	if not d.seen or not seen(d):
		return ""
	var a: Dictionary = d.hazel
	var now: int = d.minute
	if verb == "meet_hazel" and a.met < 0:
		a.met = now
		return "Hazel. It was her footprints all along." if d.river.tracks >= 0 else "She waved back. Hello, Hazel."
	if a.met < 0:
		return ""
	match verb:
		"find_acorn":
			if value != hiding(d) or (a.last >= 0 and int(now/H.DAY) == int(a.last/H.DAY)):
				return ""
			if a.first < 0:
				a.first = now
				a.line = d.selected
			a.last = now
			a.leaf = value
			if not a.visits.has(season(now)):
				a.visits[season(now)] = now
			if a.first == now:
				return "She tucked it away again. I think she wanted me to play."
			return ["Hazel’s left two little muddy dots on my cuff.","She picked a good hiding place this time.",
				"The cap came off. She put it on my thumb.","I felt her warm paws through my mittens."][int(season(now))]
		"untie_oak":
			if not parcel(d):
				return ""
			a.opened = now
			return "It’s a pattern of little paws. I’ll keep it for the loom."
		"invite_hazel":
			if a.opened >= 0 and a.invite < 0:
				a.invite = now
				return "She knows the way to my garden now."
	return ""
