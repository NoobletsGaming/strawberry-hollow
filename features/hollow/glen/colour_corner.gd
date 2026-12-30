extends Node3D
## One woodland press and three perennial sources of colour. A few berries
## are enough. Following the trail never requires uprooting a plant.
const G := preload("res://features/hollow/glen/garden.gd")
const O := preload("res://features/hollow/glen/offers.gd")
const M := preload("res://features/hollow/glen/land/reach_map.gd")
const BANK := preload("res://features/hollow/glen/land/workbank.gd")
const PRESS := preload("res://features/hollow/glen/blooms/dye_press.gd")
const PLANT := preload("res://features/hollow/glen/blooms/dye_plants.gd")
const BOOK := G.DYES
const PATH := preload("res://features/hollow/glen/land/dye_path.gd")
const ROOTS := {"bilberry":Vector2(74.52,-37.72),"marigold":Vector2(86.40,-35.35),"lilac":Vector2(88.68,-41.94)}
const SIGNS := ["bilberry","marigold","lilac","dye_press"]
const SCENES := ["gather_sprig","smell_sprig","dye_ribbon","see_ribbons"]
const OBSERVE := {
	"bilberry":"A tiny crown on every berry. Even the littlest one.",
	"marigold":"A bee could lose herself in all those folds.",
	"lilac":"The scent goes all the way down to my toes."}
var glen: Node3D
var bank := BANK.new()
var press := PRESS.new()
var plants := {}
var litter := PATH.new()
var play := preload("res://features/hollow/glen/colour_play.gd").new()
var installed := false
var _loaded := false
var _nday := -1

func setup(host: Node3D) -> void:
	glen = host
	name = "ColoursInTheWood"
	add_child(litter)
	add_child(bank)
	add_child(press) # The unused node belongs to the scene even before the workshop appears.
	play.setup(self)
	hide()

static func bearing(kind: String) -> Vector2:
	var mid: Vector2 = ROOTS[kind]
	return (PATH.nearest_dirt(mid)-mid).normalized()

static func mark(kind: String) -> Vector3:
	if kind == "dye_press":
		return M.position_on(BANK.to_route(Vector2(0,1.04)))
	return M.position_on(ROOTS[kind]+bearing(kind)*.79)

static func point(kind: String) -> Vector3:
	if kind == "dye_press":
		return BANK.press_mount().origin
	var q: Vector2 = ROOTS[kind]
	return Vector3(q.x,M.turf_height(q),q.y)

func _mount() -> void:
	if installed:
		return
	litter.setup(ROOTS)
	for kind: String in BOOK.KINDS:
		var plant := PLANT.new()
		add_child(plant)
		var facing := bearing(kind)
		plant.name = BOOK.NICK[kind]
		plant.position = point(kind)-Vector3.UP*.011
		plant.rotation.y = atan2(facing.x,facing.y)
		plant.setup(kind)
		plants[kind] = plant
	installed = true

func _bench() -> void:
	if _loaded:
		return
	bank.setup()
	press.setup()
	remove_child(press)
	bank.mount_press(press)
	_loaded = true

func advance(d: Dictionary, feet: Vector3, eye: Vector3, dirty: bool) -> void:
	if play.mode != "":
		return
	if d.restoration < 2 or feet.x < 50.0 or not glen.river._ready_to_play:
		hide()
		return
	var refresh := dirty or not visible or not installed or _nday != G.day(d)
	if not installed:
		_mount()
	if not _loaded and feet.x > 57.5:
		_bench()
		refresh = true
	show()
	if _loaded:
		var close := eye.is_finite() and eye.distance_to(BANK.site_frame().origin) < 2.62
		var above := feet.distance_to(BANK.player_mount().origin) < 2.0
		if bank._rolled != (close or above):
			bank.set_awning_rolled(close or above)
	if not refresh:
		return
	_nday = G.day(d)
	if _loaded:
		bank.set_season(G.season(d))
		bank.samples.show_samples(BOOK.learned(d))
	for kind: String in BOOK.KINDS:
		restore_plant(d,kind)

func restore_plant(d: Dictionary, kind: String) -> void:
	if not plants.has(kind):
		return
	# The remaining plant is always there. A new tuft returns next day.
	var picked_today: bool = d.dyes.picked.has(kind) and int(d.dyes.picked[kind]/G.DAY) == G.day(d)
	plants[kind].present(1.0 if picked_today else .0,G.hour(d),G.season(d))

func can_see_press(feet: Vector3) -> bool:
	return _loaded and visible and feet.distance_squared_to(BANK.press_mount().origin) < 4.4 * 4.4

func stop_at(feet: Vector3) -> String:
	if not installed or not visible or feet.x < 70.0:
		return ""
	if _loaded:
		var loc := BANK.SHAPE.local(Vector2(feet.x,feet.z))
		if loc.y > .28 and loc.y < 1.72 and absf(loc.x) < .91:
			return "dye_press"
	for kind: String in BOOK.KINDS:
		if feet.distance_to(point(kind)) < 1.31:
			return kind
	return ""

func entries(d: Dictionary, key: String) -> Array:
	var offers := []
	var book: Dictionary = d.dyes
	if key == "dye_press":
		for kind: String in BOOK.KINDS:
			if book.picked.has(kind) and not book.made.has(kind):
				O.add(offers,"dye_ribbon","Press "+kind,"I can draw the colour into a little strip of cloth.",-1,kind)
		for kind: String in BOOK.KINDS:
			if not book.picked.has(kind):
				O.add(offers,"seek_sprig","Put clue away" if book.seek == kind else "Find "+kind,BOOK.HINT[kind],-1,kind)
		O.add(offers,"see_ribbons","See the ribbons","There’s a little picture sewn into each one.")
	elif key in BOOK.KINDS:
		if not book.picked.has(key):
			var title := {"bilberry":"Pick berries","marigold":"Gather petals","lilac":"Snip a sprig"}
			O.add(offers,"gather_sprig",title[key],str(BOOK.NICK[key])+"   ·   "+OBSERVE[key],-1,key)
		else:
			O.add(offers,"smell_sprig","Lean closer",OBSERVE[key],-1,key)
	return offers

func notes(d: Dictionary, pins: bool) -> Array:
	var found := []
	if d.river.arrived < 0:
		return found
	var book: Dictionary = d.dyes
	if pins:
		for kind: String in BOOK.KINDS:
			if book.picked.has(kind):
				found.append(glen._note(kind,BOOK.NICK[kind],OBSERVE[kind],mark(kind),.96))
	elif book.seek != "":
		found.append(glen._note("follow_dye","A trail of colour",BOOK.HINT[book.seek],mark(book.seek),.94))
	if book.found >= 0 and (pins or book.picked.size() > book.made.size() or book.made.is_empty() and book.seek == ""):
		var clue := "I saw three ribbons hanging beneath an awning."
		if book.picked.size() > book.made.size():
			clue = "That little press could squeeze the colour out of my handful."
		found.append(glen._note("dye_press","The ribbon press",clue,mark("dye_press"),.58))
	return found

func pages(d: Dictionary) -> Array:
	var known := BOOK.learned(d)
	if known.is_empty():
		return []
	var minute: int = d.minute
	for key in known:
		minute = mini(minute,d.dyes.made[key])
	return [{"id":"glen_kept_swatch","day":int(minute/G.DAY),"code":"swatch:"+",".join(known),
		"title":"A ribbon in the sun","words":"The cloth took the colour all the way to the hem. I can use it at Briar’s loom.",
		"point":mark("dye_press")}]
