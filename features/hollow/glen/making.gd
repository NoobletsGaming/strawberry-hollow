extends RefCounted
## A home can be planned before gathering. The same design and materials
## work whether Chibi builds it herself, shares the job or leaves it to
## her neighbours. Dates are in game minutes and never reset on scene load.
const H := preload("res://features/hollow/glen/habitat.gd")
const WREN := preload("res://features/hollow/homemaking/wren_ledger.gd")
const KINDS := ["moss","bark","leaves"]
const NAMES := ["gather_patch","carry_again","put_down","design","start_home","fit_home","finish_home","invite_home","move_home","sew_pocket","set_bark_wren"]
const GROW := [630,960,480]
const HOME_COUNT := 2
const STAGES := 3
const STEP := 42
const CAP := 3

static func fresh() -> Dictionary:
	return {"pockets":0,"stock":[0,0,0],"heaps":[0,0],"cut":[-1,-1,-1],"carry":false,"site":-1,
		"roof":0,"window":true,"line":"0000","turn":0,"moss":1,
		"built":0,"method":"","since":-1,"help":-1,"from":0,"finished":-1,
		"resident":-1,"moved":-1}

static func grown(d: Dictionary, patch: int) -> float:
	var when: int = d.house.cut[patch]
	return 1.0 if when < 0 else clampf(float(d.minute-when)/GROW[patch],0.0,1.0)

static func max_pockets(d: Dictionary) -> int:
	# New seams are learned through different friendships, in any order.
	var n := 0
	if d.get("memories",{}).has("flower"):
		n += 1
	if d.get("nest",{}).get("visits",0) > 0:
		n += 1
	if d.house.built == STAGES:
		n += 1
	return n

static func capacity(d: Dictionary, kind: int) -> int:
	return CAP if kind == 2 else 1+int(d.house.pockets)

static func worn(d: Dictionary) -> bool:
	return d.house.cut.max() >= 0 or d.house.pockets > 0 or d.house.site >= 0 or max_pockets(d) > 0

static func available(d: Dictionary, patch: int) -> bool:
	return d.seen and patch >= 0 and patch < 3 and int(d.house.stock[patch]) < capacity(d,patch) \
		and (patch != 2 or not d.house.carry) and grown(d,patch) >= 1.0

static func supplied(d: Dictionary) -> bool:
	return d.house.stock.min() >= 1

static func choice(d: Dictionary) -> Dictionary:
	var h: Dictionary = d.house
	return {"roof":h.roof,"window":h.window,"line":h.line,"turn":h.turn,"moss":h.moss}

static func _valid_design(d: Dictionary, plan: Variant) -> bool:
	return plan is Dictionary and H._whole(plan.get("roof"),0,2) and plan.get("window") is bool \
		and plan.get("line") is String and d.lines.has(plan.line) \
		and H._whole(plan.get("turn"),-2,2) and H._whole(plan.get("moss"),0,2)

static func valid(d: Dictionary) -> bool:
	if not d.has("house"):
		return true
	var h: Variant = d.house
	if not _valid_design(d,h) or not h.get("stock") is Array or h.stock.size() != 3 or not h.get("cut") is Array \
			or h.cut.size() != 3 or not h.get("carry") is bool or not H._whole(h.get("site"),-1,HOME_COUNT-1):
		return false
	if not H._whole(h.get("pockets"),0,3) or not WREN.valid(h):
		return false
	for i in 3:
		if not H._whole(h.stock[i],0,capacity(d,i)) or not H._whole(h.cut[i],-1,d.minute):
			return false
		if h.cut[i] < 0 and (h.stock[i] > 0 or (i == 2 and h.carry)):
			return false
	if not h.get("heaps") is Array or h.heaps.size() != HOME_COUNT or not H._whole(h.heaps[0],0,CAP) \
			or not H._whole(h.heaps[1],0,CAP) or h.heaps[0]+h.heaps[1] != h.stock[2]:
		return false
	if h.carry and h.stock[2] >= CAP:
		return false
	if not H._whole(h.get("built"),0,STAGES) or not H._whole(h.get("from"),0,STAGES-1) \
			or h.get("method") not in ["","own","together","friends"]:
		return false
	for field in ["since","help","finished","resident","moved"]:
		if not H._whole(h.get(field),-1,d.minute):
			return false
	if h.pockets > max_pockets(d):
		return false
	if not d.seen and worn(d):
		return false
	if h.since < 0:
		return h.method == "" and h.built == 0 and h.help == -1 and h.from == 0 and h.finished == -1 and h.resident == -1 and h.moved == -1
	if h.site < 0 or h.method == "" or h.cut.min() < 0:
		return false
	if h.help >= 0:
		if h.help < h.since or h.method == "own" or h.built != mini(STAGES,int(h.from)+floori(float(d.minute-h.help)/STEP)) \
				or (h.method == "friends") != (h.from == 0):
			return false
	elif h.from != 0 or h.method != "own" or h.built == 0:
		return false
	if h.built < STAGES:
		return h.finished < 0 and h.resident < 0 and h.moved < 0
	if h.help >= 0 and h.finished != h.help+(STAGES-h.from)*STEP:
		return false
	if h.finished < h.since or (h.moved >= 0 and h.moved < h.finished):
		return false
	if h.resident >= 0:
		return h.resident >= h.finished and d.get("nest",{}).get("visits",0) > 0
	return true

static func advance(d: Dictionary) -> void:
	if not d.has("house"):
		return
	var h: Dictionary = d.house
	if h.help < 0 or h.built == STAGES:
		return
	h.built = mini(STAGES,h.from+floori(float(d.minute-h.help)/STEP))
	if h.built == STAGES:
		h.finished = h.help+(STAGES-h.from)*STEP

static func _part(d: Dictionary) -> String:
	var h: Dictionary = d.house
	h.built += 1
	if h.built == STAGES:
		h.finished = d.minute
	return ["","That bit of bark fits between the pegs.","Just enough moss for someone to curl up in.",
		"Even the smallest window has a view."][h.built]

static func apply(d: Dictionary, action: String, site: int, arg: Variant) -> String:
	var h: Dictionary = d.house
	if not d.seen:
		return ""
	if action == "gather_patch":
		if not available(d,site):
			return ""
		h.cut[site] = d.minute
		if site == 2:
			h.carry = true
			return "I can see my boots if I lean right over."
		h.stock[site] += 1
		return "Soft enough for a bed." if site == 0 else "A piece of bark, just the right shape."
	if site < 0 or site >= HOME_COUNT:
		return ""
	if action == "set_bark_wren":
		return WREN.apply(d,site,arg)
	if action == "sew_pocket":
		if h.pockets >= max_pockets(d):
			return ""
		h.pockets += 1
		return ["","An extra pocket. It feels lighter already.","Even the flap has a little pocket now.","There’s a roll on top for my favourite things."][h.pockets]
	if action == "carry_again":
		if h.carry or h.heaps[site] <= 0:
			return ""
		h.heaps[site] -= 1
		h.stock[2] -= 1
		h.carry = true
		return "I’ll bring this one with me."
	if action == "put_down":
		if not h.carry or h.stock[2] >= CAP:
			return ""
		h.heaps[site] += 1
		h.stock[2] += 1
		h.carry = false
		return "Oof. There’s a whole roof in that little heap."
	if action == "design":
		if not _valid_design(d,arg) or (h.since >= 0 and site != h.site):
			return ""
		for key in ["window","line","turn","roof","moss"]:
			h[key] = arg[key]
		h.site = site
		return "I’ll mark this spot." if h.since < 0 else "The same little home with a new look."
	if action == "move_home":
		if h.built != STAGES or h.site == site:
			return ""
		h.site = site
		h.moved = d.minute
		return "We brought the whole bed, even the little dip in the middle."
	if h.site != site:
		return ""
	match action:
		"start_home":
			if h.since >= 0 or not supplied(d) or arg not in ["friends","together","own"]:
				return ""
			for i in 3:
				h.stock[i] -= 1
			h.heaps[site if h.heaps[site] > 0 else 1-site] -= 1
			h.since = d.minute
			h.method = arg
			if arg == "own":
				return _part(d)
			if arg == "together":
				_part(d)
				h.from = h.built
			h.help = d.minute
			return "I’ll come back and see how they’re getting on." if arg == "friends" \
				else "The floor is in. We can take turns with the rest."
		"fit_home":
			if h.since < 0 or h.built >= STAGES or (arg is int and arg != h.built):
				return ""
			if h.help >= 0:
				h.help = -1
				h.method = "own"
				h.from = 0
			return _part(d)
		"finish_home":
			if h.since < 0 or h.help >= 0 or h.built >= STAGES:
				return ""
			h.help = d.minute
			h.from = h.built
			h.method = "together"
			return "They’ll tuck in the last few ends."
		"invite_home":
			if h.built == STAGES and h.resident < 0 and d.nest.visits > 0:
				h.resident = d.minute
				return "She knows just where the door is."
	return ""
