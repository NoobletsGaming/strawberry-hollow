extends RefCounted
## Two sunny spots, one set of materials. Chibi can change her mind about
## design, placement and how much to do herself without paying twice.
const G := preload("res://features/hollow/glen/garden.gd")
const O := preload("res://features/hollow/glen/offers.gd")
const M := G.MAKE
const PATCH := [Vector3(47.45,2.20,-33.28),Vector3(35.45,2.20,-37.72),Vector3(39.12,2.20,-30.29)]
const PLOTS := [Vector3(46.43,2.20,-30.78),Vector3(37.86,2.2,-41.74)]
const MATERIAL := ["soft moss","loose bark","fallen leaves"]
const PICK := ["Tease out moss","Lift loose bark","Scoop up leaves"]
const SIGNS := ["patch0","patch1","patch2","site0","site1"]
const TITLES := ["The sunny verge","Under the roots"]
const PLACE := ["beside the wheel","by the seed case"]
const FIT := ["Lay the floor","Line the bed","Fit the roof"]

static func point(key: String) -> Vector3:
	var id := SIGNS.find(key)
	if id < 0:
		return Vector3.INF
	return PATCH[id] if id < 3 else PLOTS[id-3]

static func here(feet: Vector3, best: float) -> String:
	var place := ""
	for key: String in SIGNS:
		var gap := feet.distance_to(point(key))
		if gap < minf(best,1.32 if key.begins_with("patch") else 1.66):
			place = key
			best = gap
	return place

static func design_frame(site: int, turn: int) -> Transform3D:
	var facing := -2.88 if site == 0 else .24
	return Transform3D(Basis(Vector3.UP,facing+.32*turn),PLOTS[site])

static func spot(d: Dictionary, feet: Vector3) -> int:
	var index: int = d.house.site
	if index < 0:
		index = 1 if feet.distance_to(PLOTS[1]) < feet.distance_to(PLOTS[0]) else 0
	return index

static func unused(d: Dictionary) -> int:
	for i in [1,0,2]:
		if d.house.stock[i] <= 0 and (i != 2 or not d.house.carry):
			return i
	return -1

static func supply(d: Dictionary, i: int) -> Array:
	var items := []
	if M.available(d,i) and (i != 2 or not G.FERRY.carrying(d)):
		O.add(items,"gather_patch",PICK[i],["I can take an edge and leave the roots.",
			"This piece has fallen off all by itself.","I’ll need both hands for those."][i],i)
	var name: String = MATERIAL[i].capitalize()
	var tip: String
	if i == 2 and G.FERRY.carrying(d):
		tip = "I’ll leave those here till I’ve set my flowers down."
	elif M.grown(d,i) < 1.0:
		tip = ["The little green tips will fill in again.","I’ll leave this patch of lichen undisturbed.",
			"More leaves will come down in the breeze."][i]
	elif d.house.stock[i] >= M.capacity(d,i):
		tip = "I have all the %s I can keep for now." % MATERIAL[i]
	else:
		tip = "I’ll take the bundle to one of the two little stakes."
	if items.is_empty():
		O.add(items,"resource",name,tip,i)
	return items

static func missing(d: Dictionary) -> String:
	var items := PackedStringArray()
	for i in 3:
		if d.house.stock[i] == 0:
			items.append(MATERIAL[i])
	if items.size() == 3:
		return "I need some moss, a curl of bark and an armful of leaves."
	if items.is_empty():
		return "Moss, bark and a whole armful of leaves. Ready!"
	return "I still need %s." % " and ".join(items)

static func at_home(d: Dictionary, n: int) -> Array:
	var h: Dictionary = d.house
	var items := []
	var same: bool = n == h.site
	if h.carry:
		O.add(items,"put_down","Set down leaves","The pile can stay here while I work.",n)
	if same and h.since < 0 and M.supplied(d):
		O.add(items,"start_home","Build together","I’ll start. The fairies can work with me.",n,"together")
		O.add(items,"start_home","Build by hand","I’ll fit the floor, the bed and the roof myself.",n,"own")
		O.add(items,"start_home","Ask for help","The fairies could make it while I’m away.",n,"friends")
	elif same and h.since >= 0 and h.built < M.STAGES:
		O.add(items,"fit_home",FIT[h.built],"I can take the next piece and see how it fits.",n,int(h.built))
		if h.help < 0:
			O.add(items,"finish_home","Share the work","I can let the others do the rest.",n)
		else:
			O.add(items,"visit_home","Watch them","They know just where to place each twig.",n)
	elif same and h.built == M.STAGES:
		if h.resident < 0 and d.nest.visits > 0:
			O.add(items,"welcome","Invite her","Would the cinnamon mouse like a home here?",n)
		O.add(items,"visit_home","Lift the roof","Just a peek. I won’t disturb anyone.",n)
	elif not same and h.built == M.STAGES:
		O.add(items,"relocate","Try this spot","How would our little house look here?",n)
	if same or h.since < 0:
		var label := "Plan a home" if h.site < 0 else "Change plan" if h.since < 0 else "Remodel"
		O.add(items,"draft",label,missing(d) if h.since < 0 else "A new colour, perhaps?",n)
	if not h.carry and h.heaps[n] > 0 and not G.FERRY.carrying(d):
		O.add(items,"carry_again","Pick up leaves","I could take this bundle to the other stake.",n)
	if h.pockets < M.max_pockets(d):
		O.add(items,"sew_pocket","Add a pocket","The satchel will hold another pinch of moss and curl of bark.",n)
	if M.worn(d):
		O.add(items,"satchel","My satchel",missing(d) if h.since < 0 else "I wonder what’s in here.",n)
	if same and h.built == M.STAGES and M.WREN.hands_free(d):
		var perch := M.WREN.perch(h)
		var hint := "A curl of bark and a pinch of moss. I could make a little bird."
		if perch == "packed":
			hint = "I wonder where I should put my little wren."
		elif perch != "":
			hint = "I can move my wren or tuck it away."
		O.add(items,"wren","Bark Wren",hint,n)
	if items.is_empty():
		O.add(items,"draft","Try this spot","I can see the whole garden from here.",n)
	return items

static func available(d: Dictionary, key: String) -> Array:
	var id := SIGNS.find(key)
	return supply(d,id) if id < 3 else at_home(d,id-3)
