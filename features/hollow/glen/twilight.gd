extends Node3D
## Both pools are in the walking scene. The waterline used for the end of
## the leap and the centre of the resulting wave are the same position.
const POOLS := preload("res://features/hollow/glen/land/bank_water.gd")
const FROG := preload("res://features/hollow/glen/visitors/pond/frog.gd")
const MOON := preload("res://features/hollow/glen/visitors/pond/moonwings.gd")
const G := preload("res://features/hollow/glen/garden.gd")
const E := G.E
const BED := preload("res://features/hollow/glen/blooms/bed.gd")
const OFFERS := preload("res://features/hollow/glen/offers.gd")
const STOPS := ["pond","sluice","lantern","fern","still"]
var water := POOLS.new()
var flower := BED.new()
var _code := ""
var _season := -1
var _observing := 0.0
var _known_splash := 0
var frog := FROG.new()
var wings := MOON.new()
var _next := 3.85
var _entered := false
var splashes := 0
var _built := false

func setup() -> void:
	add_child(water)
	add_child(frog)
	add_child(wings)
	add_child(flower)
	hide()

func _build() -> void:
	_built = true
	water.setup()
	flower.name = "APlantOnTheBank"
	flower.position = POOLS.still() + Vector3(.78,.044,-.32)
	flower.scale = Vector3.ONE*.82
	flower.setup(8)
	flower._soil.hide()
	flower.hide()
	var dir := POOLS.splash_point()-POOLS.frog()
	dir.y = 0
	frog.transform = Transform3D(Basis.looking_at(-dir,Vector3.UP),POOLS.frog())
	frog.setup(frog.transform.affine_inverse()*POOLS.splash_point())
	wings.setup(POOLS.main_pool(),POOLS.still(),POOLS.LAMP,POOLS.moonfern()+Vector3(-.13,.51,.28))

func wait_here() -> void:
	_known_splash = splashes
	_next = 1.45

func invite() -> bool:
	if frog.busy():
		return false
	_next = 7.7
	return frog.jump()

func advance(delta: float, d: Dictionary, feet: Vector3, watching: bool) -> void:
	visible = d.restoration >= 2 and feet.x >= 42.5
	if not visible:
		return
	if not _built:
		_build()
	var h := G.hour(d)
	var e: Dictionary = d.evening
	var year := G.season(d)
	water.set_diverted(e.diverted)
	water.shade(e.shaded)
	water.show_roost(E.roost(d))
	water.advance(delta,h,year)
	if _code != e.line or _season != year:
		_code = e.line
		_season = year
		flower.visible = _code != ""
		if flower.visible:
			flower.present(G.BOOK.looks(_code,822,false),1.0,false,year,false)
			flower.respond("plant")
	if flower.visible:
		flower.open_amount(1.0 if E.open(d) else 0.0)
		flower.advance(delta,h)
	wings.advance(delta,h,e.shaded,e.diverted,E.feeds(d),E.roost(d))
	_observing = _observing+delta if watching and wings.paired() else 0.0
	if feet.x > 59.0 and not _entered:
		_entered = true
		_next = 2.73
	if feet.x < 57.0:
		_entered = false
	_next -= delta
	if _next <= 0 and (not watching or not frog.busy()):
		invite()
	frog.watch(frog.transform.affine_inverse()*(feet+Vector3.UP*.81))
	frog.advance(delta,h,true)
	if frog.take_splash():
		splashes += 1
		water.splash()
		wings.splash()

func shot() -> Dictionary:
	var perch := POOLS.frog()
	var centre := perch.lerp(POOLS.main_pool(),.5)
	return {"aim":centre+Vector3.UP*.31, "eye":centre+Vector3(-1.78,1.92,1.50),"fov":43.5}


func witness(d: Dictionary, mode: String) -> String:
	if mode == "quiet" and d.evening.pair < 0 and _observing >= 1.10 and E.safe(d):
		return "witness"
	if mode == "pond" and splashes > _known_splash:
		_known_splash = splashes
		if d.evening.plunge < 0:
			return "plunge"
	return ""

static func mark(key: String) -> Vector3:
	match key:
		"pond": return POOLS.view()
		"still": return POOLS.still_view()
		"sluice": return POOLS.diverter()
		"lantern": return POOLS.lantern()
		"fern": return POOLS.moonfern()
	return Vector3.INF

static func nearest(feet: Vector3) -> String:
	if feet.x < 57.8:
		return ""
	var best := 1.48
	var result := ""
	for key: String in STOPS:
		var span := feet.distance_to(mark(key))
		if span < best:
			result = key
			best = span
	return result

static func hint(d: Dictionary) -> String:
	var e: Dictionary = d.evening
	if not e.shaded:
		return "That light on the water. She turns back just there."
	if not e.diverted:
		return "Every time he splashes, the other one loses sight of her."
	if e.line == "":
		return "A little evening flower beside the quiet pool, perhaps?"
	if not G.BOOK.notices(e.line,"moth"):
		return "They follow the scent of honey and vanilla."
	if not G.BOOK.reaches(e.line,"moth"):
		return "She keeps looking for a flower shaped like a bell."
	if not E.open(d):
		return "My cutting likes "+G.BOOK.detail(e.line,1)+"."
	if not E.night(d):
		return "I’ll see who comes out when the sun goes down."
	if e.pair == -1:
		return "A flicker of silver. There’s another one!"
	if e.roost == -1:
		return "The moss uphill looks soft enough for my spore."
	return "Two little silver wings, side by side."

static func offers(d: Dictionary, key: String) -> Array:
	var result := []
	var e: Dictionary = d.evening
	match key:
		"pond":
			OFFERS.add(result,"pond","Watch the pool","Two little eyes peeping over that leaf.")
		"still":
			OFFERS.add(result,"quiet","Look for wings",hint(d))
		"sluice":
			var code := E.best(d)
			if not e.diverted:
				OFFERS.add(result,"divert","Turn the leaf","If I lift this leaf, some of the stream could go round the stone.")
			if e.line != code:
				OFFERS.add(result,"slip","Set a cutting","A %s for the little pool?" % G.title(d,code),-1,code)
			OFFERS.add(result,"quiet","Look for wings",hint(d))
			if d.selected not in [e.line,code]:
				OFFERS.add(result,"slip","Try my packet","I could try %s here." % G.title(d,d.selected),-1,d.selected)
			if e.diverted:
				OFFERS.add(result,"divert","Lower the leaf","Let the trickle take its old way home?")
		"lantern":
			OFFERS.add(result,"hood","Lift the hood" if e.shaded else "Shade the lamp",
				"Let the glow reach the water?" if e.shaded else "What if I leave just enough light for the path?")
			OFFERS.add(result,"lamp","Look up","I can hear wings round the light.")
			OFFERS.add(result,"quiet","Watch the water",hint(d))
		"fern":
			if e.pair >= 0 and e.roost < 0:
				OFFERS.add(result,"spore","Nestle the spore","A damp little hollow beside the water.")
			if E.roost(d):
				OFFERS.add(result,"roost","Look under a frond","I wonder who’s sleeping here.")
			OFFERS.add(result,"quiet","Watch the water","I can see the smaller pool from here.")
			OFFERS.add(result,"pond","Watch the frog","I can hear him getting ready.")
	return result

func framing(mode: String) -> Dictionary:
	var focus := POOLS.still()+Vector3.UP*.39
	var eye := focus+Vector3(1.68,1.48,1.24)
	var fov := 42.0
	if mode == "lamp":
		focus = POOLS.LAMP + Vector3.DOWN*.08
		eye = focus + Vector3(1.41,1.42,-1.16)
	elif mode == "roost":
		focus = POOLS.moonfern()+Vector3(.02,.577,.405)
		eye = focus+Vector3(-.52,1.03,1.39)
	return {"eye":eye,"aim":focus,"fov":fov}

static func notes(view: Node3D, d: Dictionary) -> Array:
	var e: Dictionary = d.evening
	if e.found < 0:
		return [view._note("bend","Beyond the arch","The path forks just past the bend. I can climb up under the arch.",Vector3(56.1,2.24,-37.2))]
	if e.pair >= 0:
		if e.roost < 0:
			return [view._note("spore","Something on my sleeve","A little moonfern spore. I’ll look for damp moss uphill.",POOLS.moonfern())]
		return []
	if not e.shaded:
		return [view._note("lamp","The lantern","The light spills all the way across the water.",POOLS.lantern())]
	var words := "There’s a second way under the stone." if not e.diverted else hint(d)
	return [view._note("still","A quiet pool",words,POOLS.diverter())]
