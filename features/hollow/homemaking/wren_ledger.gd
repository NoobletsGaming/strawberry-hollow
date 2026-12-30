extends RefCounted
## One optional decoration belongs to the cottage, including while packed.
## The caller checks reach and actual ground support before submitting a choice.

const FERRY := preload("res://features/hollow/glen/ferry_book.gd")
const RIVER := preload("res://features/hollow/glen/river_book.gd")
const PERCHES := ["left", "right", "packed"]
# JSON readers can return floats. Keep revisions exactly representable in JSON.
const MAX_REV := 9007199254740991


static func _whole(value: Variant, low: int, high: int) -> bool:
	if value is int:
		return value >= low and value <= high
	if value is float:
		return is_finite(value) and value >= float(low) and value <= float(high) and floorf(value) == value
	return false


static func _entry_valid(entry: Variant) -> bool:
	if not entry is Dictionary or entry.size() != 2 or not entry.get("perch") is String:
		return false
	if entry.perch not in PERCHES or not _whole(entry.get("revision"),1,MAX_REV):
		return false
	return entry.perch != "packed" or entry.revision >= 2


## An absent entry is the original, unmade state, including in older saves.
static func valid(h: Dictionary) -> bool:
	if not h.has("bark_wren"):
		return true
	return _whole(h.get("built"),3,3) and _whole(h.get("site"),0,1) and _entry_valid(h.bark_wren)


static func perch(h: Dictionary) -> String:
	return h.bark_wren.perch if h.has("bark_wren") and _entry_valid(h.bark_wren) else ""


static func revision(h: Dictionary) -> int:
	return int(h.bark_wren.revision) if h.has("bark_wren") and _entry_valid(h.bark_wren) else 0


## Only the first placement needs one moss and one bark. Leaves are untouched.
static func supplied(h: Dictionary) -> bool:
	var stock: Variant = h.get("stock")
	return stock is Array and stock.size() == 3 and _whole(stock[0],1,MAX_REV) and _whole(stock[1],1,MAX_REV)


## Pollen is not a carried object. The pot, board, leaf bundle and ferry tray
## occupy the player's hands. Older saves may lack the optional ledgers.
static func hands_free(d: Dictionary) -> bool:
	var h: Variant = d.get("house")
	if not h is Dictionary or not h.get("carry") is bool or h.carry:
		return false
	if d.has("habitat"):
		var habitat: Variant = d.habitat
		if not habitat is Dictionary or not _whole(habitat.get("moving"),-1,5) or habitat.moving >= 0:
			return false
	if d.has("ferry"):
		var ferry: Variant = d.ferry
		if not ferry is Dictionary or not ferry.get("tray") is Array or FERRY.carrying(d):
			return false
	if d.has("river"):
		var river: Variant = d.river
		if not river is Dictionary:
			return false
		for key: String in ["board","rack","timber"]:
			if not _whole(river.get(key),-1,MAX_REV):
				return false
		if RIVER.board_held(d):
			return false
	return true


## Apply to the candidate garden only. The record owner saves or discards that
## candidate as one transaction, so a refused write cannot spend the bill.
static func apply(d: Dictionary, site: int, arg: Variant) -> String:
	if not d.get("seen") is bool or not d.seen or not d.get("house") is Dictionary:
		return ""
	var h: Dictionary = d.house
	if site < 0 or site > 1 or not _whole(h.get("site"),site,site) or not _whole(h.get("built"),3,3) \
			or not valid(h) or not hands_free(d):
		return ""
	if not arg is Dictionary or arg.size() != 2 or not arg.get("perch") is String \
			or arg.perch not in PERCHES or not _whole(arg.get("revision"),0,MAX_REV):
		return ""
	var current := revision(h)
	var next: String = arg.perch
	if int(arg.revision) != current or current >= MAX_REV or next == perch(h):
		return ""
	if current == 0:
		if next == "packed" or not supplied(h):
			return ""
		h.stock[0] -= 1
		h.stock[1] -= 1
	h.bark_wren = {"perch":next,"revision":current+1}
	match next:
		"left":
			return "A wren by the flower."
		"right":
			return "A wren by the window."
	return "I’ll keep the little wren tucked away."
