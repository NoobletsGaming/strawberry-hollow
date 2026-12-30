extends RefCounted
## A little sheltered branch for two silver moths. They are never checked
## off on the clock alone. Chibi has to be there to see their turn together.
const H := preload("res://features/hollow/glen/habitat.gd")
const B := H.B
const DUSK := 18.0 + 40.0 / 60.0
const NAMES := ["divert","hood","slip","witness","spore","bank","plunge"]
const SPORE_MINUTES := 180

static func fresh() -> Dictionary:
	return {"found":-1,"shaded":false,"diverted":false,"line":"","pair":-1,"roost":-1,"plunge":-1}

static func valid(d: Dictionary) -> bool:
	if not d.has("evening"):
		return true
	var e: Variant = d.evening
	if not e is Dictionary or not e.get("shaded") is bool or not e.get("diverted") is bool \
			or not e.get("line") is String or (e.line != "" and not d.lines.has(e.line)):
		return false
	for item in ["found","pair","roost","plunge"]:
		if not H._whole(e.get(item),-1,d.minute):
			return false
	if e.found == -1:
		# JSON restores numbers as floats. Check the defaults individually
		# before the participant normalizes them to integer minutes.
		return not e.shaded and not e.diverted and e.line == "" and e.pair == -1 and e.roost == -1 and e.plunge == -1
	return d.seen and d.restoration >= 2 and (e.pair == -1 or e.pair >= e.found) \
		and (e.roost == -1 or e.pair >= 0 and e.roost >= e.pair) \
		and (e.plunge == -1 or e.plunge >= e.found)

static func night(d: Dictionary) -> bool:
	return H.hour(d) >= 18.6 or H.hour(d) < 5.65

static func roost(d: Dictionary) -> bool:
	return d.evening.roost >= 0 and d.minute >= d.evening.roost + SPORE_MINUTES

static func open(d: Dictionary) -> bool:
	var code: String = d.evening.line
	if code == "":
		return false
	# Water moving through the hollow stem makes the reed hum. Turning
	# down the lantern also shades the planted bank.
	return B.opens(code,H.hour(d),d.evening.diverted,d.evening.shaded,false)

static func feeds(d: Dictionary) -> bool:
	return open(d) and B.feeds(d.evening.line,"moth")

static func safe(d: Dictionary) -> bool:
	return d.evening.shaded and d.evening.diverted and night(d) and feeds(d)

static func best(d: Dictionary) -> String:
	# Offer a ready cutting first. A player can deliberately try an unusual
	# seed too. The original Hum bell needs no gift or prior harvest.
	for line in [d.selected,"3233","2222","3333","1111"]:
		if d.lines.has(line) and B.feeds(line,"moth") and line[1] in ["1","2","3"]:
			return line
	return "1111"

static func apply(d: Dictionary, action: String, arg: Variant) -> String:
	if not d.seen or d.restoration < 2:
		return ""
	var e: Dictionary = d.evening
	if action == "bank" and e.found == -1:
		e.found = d.minute
		return "The stream slips behind the fern. I can hear it twice."
	if e.found == -1:
		return ""
	match action:
		"divert":
			e.diverted = not e.diverted
			return "A second little pool! The frog can keep his own." if e.diverted \
				else "All that water back in one pool."
		"hood":
			e.shaded = not e.shaded
			return "A little hood. Just the path is bright now." if e.shaded else "There’s a light on the water again."
		"slip":
			if not arg is String or not d.lines.has(arg) or e.line == arg:
				return ""
			e.line = arg
			if B.feeds(arg,"moth"):
				return "A cutting for the bank. I wonder what will find it tonight."
			return "Let’s see who likes this one here."
		"plunge":
			if e.plunge == -1:
				e.plunge = d.minute
				return "A wave all the way over to that rock!"
		"witness":
			if e.pair == -1 and safe(d):
				e.pair = d.minute
				if not d.lines.has("3333"):
					d.lines["3333"] = {}
				return "Two silver wings! There’s a moonfern spore caught on my sleeve."
		"spore":
			if e.pair >= 0 and e.roost == -1:
				e.roost = d.minute
				return "Sleep tight, little spore. The moss will keep you damp."
	return ""
