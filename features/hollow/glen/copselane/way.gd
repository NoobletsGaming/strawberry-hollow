extends RefCounted
## The last two small prints are just beyond the worn bend. A route mark
## follows a witnessed visit, never the distance check.
const MAP := preload("res://features/hollow/glen/land/reach_map.gd")
const G := preload("res://features/hollow/glen/garden.gd")
const S := G.RAIN.SCENT
const O := preload("res://features/hollow/glen/offers.gd")
const KEY := "maple_nook"
const PEEK := "maple_peek"
const END := Vector2(96.,-37.95)
const STEP := Vector2(96.,-38.63)

static func centre() -> Vector3:
	return Vector3(END.x,MAP.turf_height(END),END.y)

static func point() -> Vector3:
	return MAP.position_on(STEP)

static func side(d: Dictionary) -> int:
	# One little home for the whole evening, across page turns and reloads.
	return S.side(d)

static func can_look(d: Dictionary) -> bool:
	return d.river.east>=0 and G.RIVER.can_cross(d) and G.RAIN.free_hands(d)

static func nearby(d: Dictionary,feet: Vector3) -> bool:
	if feet.x<94.73 or feet.x>97.27 or not can_look(d):
		return false
	var p := Vector2(feet.x,feet.z)-END
	return p.length_squared()<1.45 and absf(feet.y-centre().y)<.60

static func offer(d: Dictionary) -> Array:
	var offers := []
	if not can_look(d):
		return offers
	var waking := S.awake(d)
	var title := "Look under a leaf"
	var line := "Two little trails. One goes right under there."
	if waking:
		line = "It moved again! I wonder who’s underneath."
		if S.today(d):
			title = "Say goodnight"
			line = "You found me by the smell."
	elif S.seen(d):
		line = "I’ll come back for a peek when the leaves stir at dusk."
	O.add(offers,PEEK,title,line,side(d),[int(d.minute/S.H.DAY),waking])
	return offers

static func add_note(out: Array,glen: Node3D,d: Dictionary,pins: bool) -> void:
	if not S.seen(d):
		return
	if not pins:
		if not can_look(d) or not S.awake(d) or S.today(d) or d.rain.cast>=0 or not out.is_empty():
			return
		if glen.route.traversal.local_feet.distance_squared_to(point())>16.*16.:
			return
	var words := "I'll look under the maple leaves at dusk."
	if S.awake(d):
		words = "Those two maple leaves. One of them is twitching!"
	if S.today(d):
		words = "Goodnight, little nose."
	out.append(glen._note(KEY,"Two maple leaves",words,point(),1.02))
