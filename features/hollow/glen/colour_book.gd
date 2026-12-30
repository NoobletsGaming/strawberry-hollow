extends RefCounted
## One little sample is enough to learn a colour. The memory and the
## unfinished sprig travel with the same adventure as the rest of the garden.
const H := preload("res://features/hollow/glen/habitat.gd")
const NAMES := ["seek_sprig","gather_sprig","dye_ribbon","notice_press"]
const KINDS := ["bilberry","marigold","lilac"]
const FIRST := "bilberry"
const NICK := {"bilberry":"Bilberry","marigold":"Marigold","lilac":"Lilac"}
const INK := {"bilberry":"485a9e","marigold":"cb702f","lilac":"ab88c4"}
const HINT := {
	"bilberry":"Blue berries with tiny crowns, between the maple and the water.",
	"marigold":"A little sun near the fork on the far bank.",
	"lilac":"A tall purple plume above the bend below the press."}
const CUT := {
	"bilberry":"Blue thumbs already. Two berries should do.",
	"marigold":"A few loose petals, and a whole sun left for the bees.",
	"lilac":"My pocket is going to smell lovely."}
const STAIN := {
	"bilberry":"Even the shadows have turned blue. I can take this colour to Briar.",
	"marigold":"It’s the colour of the last bit of sunshine. Briar can weave with it now.",
	"lilac":"A little bit of dusk on a ribbon. I’ll show Briar."}

static func fresh() -> Dictionary:
	return {"picked":{},"made":{},"seek":"","found":-1}

static func learned(d: Dictionary) -> Array:
	var palette := []
	if d.has("dyes"):
		for kind: String in KINDS:
			if d.dyes.made.has(kind):
				palette.append(kind)
	return palette

static func valid(d: Dictionary) -> bool:
	if not d.has("dyes"):
		return true
	var book: Variant = d.dyes
	if not book is Dictionary or book.size() != 4 or not book.get("seek") is String \
			or not book.get("picked") is Dictionary or not book.get("made") is Dictionary \
			or book.picked.size() > 3 or book.made.size() > 3:
		return false
	if not H._whole(book.get("found"),-1,d.minute):
		return false
	if book.seek == "" and book.picked.is_empty() and book.made.is_empty() and book.found < 0:
		return true
	if not d.has("river") or d.river.arrived < 0:
		return false
	var near: int = d.river.arrived
	var far: int = d.river.east
	if book.found >= 0 and (far < 0 or book.found < far):
		return false
	if book.seek != "" and (book.seek not in KINDS or book.found < 0 or book.picked.has(book.seek)):
		return false
	for kind in book.picked:
		if kind not in KINDS or kind != FIRST and far < 0:
			return false
		if not H._whole(book.picked[kind],near if kind == FIRST else far,d.minute):
			return false
	for kind in book.made:
		if not book.picked.has(kind) or book.found < 0 or not H._whole(book.made[kind],maxi(book.picked[kind],book.found),d.minute):
			return false
	return true

static func apply(d: Dictionary, action: String, kind: Variant) -> String:
	if not kind is String or not d.seen or d.river.arrived < 0:
		return ""
	var book: Dictionary = d.dyes
	var across: bool = d.river.east >= 0
	if action == "notice_press" and kind == "" and across and book.found < 0:
		book.found = d.minute
		return "Three little ribbons under an awning."
	if kind not in KINDS:
		return ""
	match action:
		"seek_sprig":
			if book.found < 0 or book.picked.has(kind):
				return ""
			if book.seek == kind:
				book.seek = ""
				return "I’ll just see what I find."
			book.seek = kind
			return HINT[kind]
		"gather_sprig":
			if (not across and kind != FIRST) or book.picked.has(kind):
				return ""
			book.picked[kind] = d.minute
			if book.seek == kind:
				book.seek = ""
			return CUT[kind]
		"dye_ribbon":
			if book.found < 0 or not book.picked.has(kind) or book.made.has(kind):
				return ""
			book.made[kind] = d.minute
			return STAIN[kind]
	return ""
