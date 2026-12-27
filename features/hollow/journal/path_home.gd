extends RefCounted
## A page in this visit's book. Read only the shapes already on stage.
## Points in the mesh, landmark buttons and portrait all use the same fold.
const ART := preload("res://features/hollow/journal/waymarks.gd")
const BANK := preload("res://features/hollow/creek/bank.gd")
const WARDROBE := preload("res://features/runner/appearance/runner_appearance.gd")
const PICKER := preload("res://ui/menu/atlas/atlas_character_picker.gd")
const MAP := preload("res://ui/menu/journal/level_map_geometry.gd")
const PAGE := Rect2(0,0,1024,400)
const NAME := "Strawberry Hollow"
# Each knot is (metres along the trail, paper x, paper y).
const NORTH := [Vector3(-4,80,378),Vector3(0,83,344),Vector3(7,145,297),
	Vector3(12.5,193,249),Vector3(19,246,190),Vector3(26.75,320,132),
	Vector3(32,376,95),Vector3(36,403,64)]
const EAST := [Vector3(9.75,508,101),Vector3(15.88,565,129),
	Vector3(20.5,642,140),Vector3(23.5,700,161)]
var geometry: MAP
var facts := {}
var _day: Node
var _hud: Node
var _portrait := {}
var _marks: Array = []
var _meadow := false
var _nursery := false


static func _curve(knots: Array, metres: float) -> Vector2:
	for i in range(1,knots.size()):
		var a: Vector3 = knots[i-1]
		var b: Vector3 = knots[i]
		if metres <= b.x or i == knots.size()-1:
			var p := a.lerp(b,clampf(inverse_lerp(a.x,b.x,metres),0,1))
			return Vector2(p.y,p.z)
	return Vector2.ZERO


static func project(feet: Vector3) -> Vector2:
	var d := -feet.z
	var x := feet.x
	var path := _curve(NORTH,d)
	if x <= 4.8:
		return path + Vector2(12.0*x,0)
	if x >= 23.5:
		# Make room for the tiny beds. Keep the far side of the bedroom on paper.
		return Vector2(700.0+35.0*(x-23.5),185.0-12.0*(minf(d,40.0)-30.0)-6.0*maxf(0.0,d-40.0))
	var bend := _curve(EAST,x) + Vector2(0,(32.0-d)*lerpf(10,12,smoothstep(20.5,23.5,x)))
	return (path + Vector2(57.6,0)).lerp(bend,clampf(inverse_lerp(4.8,9.75,x),0,1))


static func _point(p: Vector2) -> Vector3:
	return Vector3(p.x,0,p.y)


static func _pin(id: StringName, label: String, p: Vector2) -> Dictionary:
	return {"id":id,"label":label,"kind":&"landmark","position":_point(p)}


# A traveller between the two landmarks belongs to neither pin.
func _briar_at() -> StringName:
	var page: Dictionary = _day.notebook.pages._fields
	if not (page.get("met_briar",false) or page.get("briar_plan",false)) or "hand" not in _day.maker:
		return &""
	var hand = _day.maker.hand
	if not hand or not hand.available() or not hand.actor.is_visible_in_tree():
		return &""
	if not hand.away:
		return &"nest"
	return &"crossing" if hand.ready or hand.testing else &""


func _pins() -> Array[Dictionary]:
	var crossing := "Woven bridge" if facts.bridge else "The vine"
	if facts.briar == &"crossing":
		crossing = "Briar · " + crossing
	var pins: Array[Dictionary] = [
		_pin(&"web","Pip’s web",project(Vector3(1.7,0,-0.48))),
		_pin(&"crossing",crossing,project(Vector3(-1.28 if facts.bridge else 0.0,0,-22.88))),
		_pin(&"tree","Tree of Life",project(Vector3(0,0,-32))),
		_pin(&"nest","Briar · Moss nest" if facts.briar == &"nest" else "Moss nest",project(Vector3(15.88,0,-32.1))),
		_pin(&"home","My cottage",project(Vector3(27,0,-40)))]
	# Offset the ink leaders from the physical sites. Even at compact
	# scale the 52 x 56 targets must clear the tree, nest, home and sling.
	if facts.hazel:
		var label := "Hazel · Where it lay" if facts.supplied or facts.hauling else "Cut hazel · By the path"
		pins.append(_pin(&"hazel",label,Vector2(470,98)))
	if facts.spring:
		var pool := "Spring · I shared water" if facts.refilled else "Spring · The little pool"
		pins.append(_pin(&"spring",pool,Vector2(724,64)))
	# One focus target per patch on the narrow spread. A spare cradle can
	# trade places with any of the three mounds, even in a full garden.
	var spare: Vector2 = facts.cradle
	if facts.nursery:
		if spare.y >= 150:
			spare.y = 166
		else:
			spare.x = maxf(916,spare.x)
		pins.append(_pin(&"nursery","Spare cradle",spare))
	if _meadow and (not facts.nursery or spare.x < 820):
		pins.append(_pin(&"meadow","Flower beds",Vector2(928,137)))
	return pins


func _owns() -> bool:
	return is_instance_valid(_day) and is_instance_valid(_hud) and _day.notebook != null \
		and _day.notebook._active and _hud.journal_level_progress_provider == _day.notebook.pages \
		and _day.garden.sim._owns()


func marker() -> Dictionary:
	if not _owns() or _day.beat != &"morning":
		return {}
	var at := project(_day.route.traversal.local_feet)
	return {"id":&"local_player","display_name":_portrait.name,"appearance":_portrait.look,"position":_point(at)}


func open(day: Node) -> void:
	if _day != null:
		reset()
	if day.beat != &"morning" or not day._solo or day._garden_problem or not day.notebook:
		return
	_day = day
	_hud = day.opening.adaptive_actor.hud
	if not _owns() or _hud._level_map_geometry != null:
		reset()
		return
	var who := WARDROBE.selected_preset()
	_portrait = appearance(who, WARDROBE.saved_character(who))
	_marks = day.notebook.pages._fields.get("beads",[]).duplicate(true)
	refresh()


# Reuse the painted Atlas portrait for its three presets. A customised
# character still uses the wardrobe from their own save, without a new render
# request for a default outfit each time the journal opens.
static func appearance(who: String, saved: Dictionary) -> Dictionary:
	var base := str(saved.get("base",who))
	if base not in ["chibi", "jade", "shaun"]:
		base = "chibi"
	var look := {"base":base,"styles":saved.get("styles",{}),"colors":saved.get("colors",{})}
	if saved.is_empty():
		look["portrait"] = PICKER.portrait(base)
	return {"name":saved.get("name",base.capitalize()),"look":look}


# Read the already validated receipt just once on a fresh mount. A loose
# cord from the pods is not proof that Chibi has seen the hazel stack.
func _cut_before() -> bool:
	if not ("workshop" in _day.maker):
		return false
	var shop = _day.maker.workshop
	if shop == null or not shop._bound():
		return false
	var receipt: Dictionary = shop._read()
	return int(receipt.get("cut",-1)) >= 0


static func stream_mark(root: Dictionary) -> Dictionary:
	if root.get("id",0)<1:
		return {}
	# No clue to the hidden colour until the real bud appears. A sipping
	# visitor changes the world, but cannot give Chibi a memory from afar.
	var stage := int(root.stage)+1
	return {"spot":project(BANK.BED),"stage":stage,"petal":int(root.petal) if stage>=2 else 0,
		"held":bool(root.get("held",false)) and stage==3}


func _read() -> Dictionary:
	var g = _day.garden
	var feet: Vector3 = _day.route.traversal.local_feet
	var basket: Node3D = g.tending.sling.cradle
	var spare := project(basket.position)
	var held: int = g._layout.carried_id
	var pots := PackedVector2Array()
	var blooms := PackedInt32Array()
	var petals := PackedInt32Array()
	for i in 3:
		var plant: Dictionary = g._plants[i]
		var shown: bool = not plant.is_empty() and int(plant.id) != held and g.flowers.has(i)
		var shape: int = 1+int(plant.stage) if shown else 0
		pots.append(project(g.terrain.pots[i].position))
		blooms.append(shape)
		petals.append(int(plant.petal) if shape >= 2 else 0)
	# A return to the cottage alone does not reveal a new interaction.
	var built: bool = g.terrain.roof.visible
	_meadow = _meadow or built or not g.flowers.is_empty() or (feet.x >= 24.0 and -feet.z < 38.1)
	_nursery = _nursery or held != 0 or spare.x > 820 or feet.distance_to(basket.position) <= 1.4
	var span = _day.maker.bridge
	var done: bool = span.walkable and _day.route.traversal.bridge_ready
	var deck: Array[int] = []
	if done:
		for panel in span._deck:
			deck.append(int(panel))
	var caught: bool = done and "windfall" in span and is_instance_valid(span.windfall) and span.windfall.phase == &"caught"
	# RoundView reads and validates the care record before the chart
	# opens and samples it before refresh. A full close look is for this
	# visit only. Only Chibi's own refill survives a new game session.
	var visit = _day.rounds
	var refilled: bool = visit != null and visit._then.get("spring_shared",false) and int(visit._then.get("gifts",0)) > 0
	var inspected: bool = visit != null and visit.watching and visit._spot == &"spring" and visit._view >= 0.46
	var spring: bool = refilled or inspected or facts.get("spring",false)
	# A real reached heap, a lesson that gives directions, or supplies at
	# the bank can identify the site. Never imply a second bundle awaits.
	var supplied: bool = "_supplied" in span and span._supplied
	var hauling: bool = "phase" in _day.maker and _day.maker.phase in [&"lift",&"carry",&"set"]
	var hazel: bool = supplied or hauling or _day.notebook.pages._fields.get("briar_plan",false) \
		or ("_found_hazel" in _day.maker and _day.maker._found_hazel) or facts.get("hazel",false) \
		or (facts.is_empty() and _cut_before())
	var stream := {}
	if "creek" in g and is_instance_valid(g.creek) and is_instance_valid(g.creek.flower):
		stream = stream_mark(g.creek.state)
	return {"creek":stream,"spring":spring,"refilled":refilled,"hazel":hazel,"supplied":supplied,"hauling":hauling,
		"briar":_briar_at(),"bridge":done,"deck":deck,"lacing":int(span._lacing) if done else 0,"caught":caught,
		"pots":pots,"blooms":blooms,"petals":petals,"reed":project(g.terrain.reed_bank.position) if built else Vector2.ZERO,
		"meadow":_meadow,"nursery":_nursery and basket.visible,"cradle":spare,"carrying":held != 0,"beads":_marks}


# These ink marks are not buttons. Leave their silhouettes clear when
# the HUD can tuck a portrait nearby. The leader still ends at Chibi.
func _drawings() -> Array[Rect2]:
	var marks: Array[Rect2] = [
		Rect2(803,2,124,95), Rect2(501,66,124,70), Rect2(300,5,145,93)]
	if facts.spring:
		marks.append(Rect2(769,89,71,61))
	if not facts.get("creek",{}).is_empty():
		var patch: Vector2 = facts.creek.spot
		marks.append(Rect2(patch-Vector2(27,43),Vector2(63 if facts.creek.held else 48,55)))
	if facts.hazel:
		marks.append(Rect2(453,126,68,57))
	if facts.meadow:
		for i in 3:
			var centre: Vector2 = facts.pots[i]
			var ink := Rect2(centre-Vector2(19,11), Vector2(38,22))
			if facts.blooms[i] > 0:
				ink = Rect2(centre-Vector2(21,21),Vector2(42,32))
			if facts.blooms[i] > 1:
				var head := Vector2(21,-21) if centre.x > 918 else Vector2(-9,-21)
				if centre.y < 120:
					head = Vector2(-26,-4)
				ink = ink.merge(Rect2(centre+head-Vector2(16,16),Vector2(32,32)))
			marks.append(ink)
	if facts.nursery:
		marks.append(Rect2(facts.cradle-Vector2(24,34),Vector2(48,46)))
	if facts.reed != Vector2.ZERO:
		marks.append(Rect2(facts.reed-Vector2(22,29),Vector2(49,44)))
	for i in marks.size():
		marks[i] = Rect2(marks[i].position/PAGE.size,marks[i].size/PAGE.size)
	return marks


func refresh() -> void:
	if _day == null:
		return
	if not _owns() or _hud._level_map_geometry != geometry:
		reset()
		return
	if _day.beat != &"morning" or _day.away or _hud.menu_open or _day.garden.sim._dirty:
		return
	var next := _read()
	if facts == next:
		return
	# The existing HUD caches geometry by identity and renders once per change.
	facts = next
	geometry = MAP.new()
	geometry.bounds_xz = PAGE
	geometry.area_name = NAME
	geometry.landmarks = _pins()
	geometry.set_meta(&"marker_clearance", _drawings())
	geometry.mesh = ART.draw(facts)
	_hud.bind_level_map(geometry,NAME,geometry.landmarks,Callable(),marker,false)


func reset() -> void:
	if geometry != null and is_instance_valid(_hud) and _hud._level_map_geometry == geometry:
		var empty: Array[Dictionary] = []
		_hud.bind_level_map(null,"",empty)
	geometry = null
	facts = {}
	_marks = []
	_portrait = {}
	_meadow = false
	_nursery = false
	_day = null
	_hud = null
