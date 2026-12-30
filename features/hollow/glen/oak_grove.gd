extends Node3D
## A curious squirrel, three pockets in the loam and one pattern brought home.
## All positions are in the existing walk. No extra actor at the front door.
const G := preload("res://features/hollow/glen/garden.gd")
const O := preload("res://features/hollow/glen/offers.gd")
const BOOK := G.OAK
const POCKETS := preload("res://features/hollow/glen/visitors/hazel/leaf_pockets.gd")
const VERGE := POCKETS.VERGE
const HAZEL := preload("res://features/hollow/glen/visitors/hazel/hazel.gd")
const GIFT := preload("res://features/hollow/glen/oak_gift.gd")
const SIGNS := ["oak_guest","oak_package"]
const SCENES := ["meet_hazel","find_acorn","watch_hazel","invite_hazel","untie_oak"]
const GARDEN := Vector3(40.58,2.20,-35.38)
var gift := GIFT.new()
var guest: HAZEL
var leaves: POCKETS
var play := preload("res://features/hollow/glen/oak_play.gd").new()
var glen: Node3D
var _ready_once := false
var _greeting := .0
var _nearby := false
var _garden := false
var _step := .0
var _active_scene := false
var _installed := false
var _return := .0
var _hold := Transform3D.IDENTITY
var _far := .0

func setup(host: Node3D) -> void:
	name = "LittleFeet"
	glen = host
	add_child(gift)
	gift.setup(host)
	play.setup(self)

static func in_garden(d: Dictionary) -> bool:
	return d.hazel.invite >= 0 and G.hour(d) >= 10 and G.hour(d) < 14

static func home() -> Vector3:
	return VERGE.greet_pose().origin

func _mount() -> void:
	if _installed:
		return
	guest = HAZEL.new()
	guest.name = "Hazel"
	add_child(guest)
	guest.setup()
	guest.show_cache(false)
	guest.show_acorn(false)
	guest.show_parcel(false)
	leaves = POCKETS.new()
	add_child(leaves)
	leaves.setup()
	_installed = true

func _toward(p: Vector3) -> void:
	var v := p-guest.position
	if Vector2(v.x,v.z).length_squared() > .001:
		guest.rotation.y = atan2(v.x,v.z)

func perch(facing: Vector3 = Vector3.INF) -> void:
	var pose := VERGE.greet_pose()
	if _garden:
		pose = Transform3D(Basis(Vector3.UP,-PI*.30),GARDEN)
	else:
		pose.origin.y = VERGE.MAP.turf_height(VERGE.GREET)+.006
	guest.transform = pose
	if facing.is_finite():
		_toward(facing)

func returning() -> void:
	_hold = guest.transform
	_return = .68

func _away() -> void:
	if _installed:
		leaves.hide()
		guest.hide()
	_nearby = false
	_ready_once = false

func pause() -> void:
	gift.sleep()
	_away()

func advance(delta: float, d: Dictionary, feet: Vector3, eye: Vector3) -> void:
	if _active_scene:
		return
	gift.advance(delta,d,feet)
	if not BOOK.seen(d):
		_away()
		return
	var garden := in_garden(d)
	if garden and feet.x > 56 or not garden and (feet.x < 55 or feet.x > 94):
		_away()
		return
	_mount()
	var change := not _ready_once or _garden != garden
	_garden = garden
	_ready_once = true
	guest.show()
	leaves.visible = not garden
	if change:
		perch()
		_return = .0
		_far = .0
		_nearby = false
		_greeting = .0
	if _return > 0:
		_return = maxf(.0,_return-delta)
		perch(feet)
		guest.transform = _hold.interpolate_with(guest.transform,smoothstep(.0,.68,.68-_return))
		guest.act("idle",.0)
		guest.advance(delta,G.hour(d),.63*sin(PI*_return/.68))
		return
	if feet.distance_squared_to(guest.position) > 100 and eye.distance_squared_to(guest.position) > 100:
		_far += delta
		if _far < .20 and not change:
			return
		delta = _far
	_far = .0
	_step = fmod(_step+delta,360.0)
	var gap := feet.distance_to(guest.position)
	var close := gap < 3.2
	if close and not _nearby:
		_nearby = true
		_greeting = 1.45
	if gap > 4.0:
		_nearby = false
	_greeting = maxf(.0,_greeting-delta)
	var look := feet+Vector3.UP*.52
	if close:
		var v := feet-guest.position
		guest.rotation.y = lerp_angle(guest.rotation.y,atan2(v.x,v.z),minf(delta*3.2,1.0))
	elif not garden:
		guest.rotation.y = lerp_angle(guest.rotation.y,VERGE.greet_pose().basis.get_euler().y,minf(delta*2.1,1.0))
	var local := guest.transform.affine_inverse()*look if close else Vector3.INF
	guest.watch(local)
	if _greeting > 0.0:
		guest.act("sniff" if d.hazel.first < 0 else "greet",1.0-_greeting/1.45,local)
	elif not garden and close and d.hazel.met >= 0 and fmod(_step,7.0) < 2.1:
		guest.act("lead",fmod(_step,7.0)/2.1,guest.transform.affine_inverse()*VERGE.cache_pose().origin)
	else:
		guest.act("idle",.0)
	guest.advance(delta,G.hour(d))
	if not garden:
		leaves.rustle(delta,_step,-1,{})

func stop_at(feet: Vector3) -> String:
	if gift.offered(feet):
		return "oak_package"
	if _installed and guest.visible and feet.distance_to(guest.position) < 1.38:
		return "oak_guest"
	return ""

func mark(place: String) -> Vector3:
	if place == "oak_package":
		return GIFT.PORCH
	return GARDEN if _garden else home()

func entries(d: Dictionary, place: String) -> Array:
	var offers := []
	var a: Dictionary = d.hazel
	if place == "oak_package":
		O.add(offers,"untie_oak","Untie the ribbon","A little parcel. Who left it on my step?")
	elif a.met < 0:
		O.add(offers,"meet_hazel","Hold still","She’s just close enough to hear me breathe.")
	else:
		if not _garden and (a.last < 0 or int(a.last/G.DAY) < G.day(d)):
			O.add(offers,"find_acorn","Find the acorn","She keeps glancing at the leaves.")
		if a.opened >= 0 and a.invite < 0:
			O.add(offers,"invite_hazel","Invite her over","My garden has a sunny spot for two.")
		O.add(offers,"watch_hazel","Sit with Hazel","She came for a bit of sun." if _garden else "I can be very still, too.")
	return offers

func notes(d: Dictionary, pins: bool) -> Array:
	var found := []
	if BOOK.parcel(d) and not pins:
		found.append(glen._note("oak_post","On my doorstep","Is that a ribbon by my door? It’s tucked under the eaves.",GIFT.APPROACH,.36))
	if not BOOK.seen(d):
		return found
	if d.hazel.met < 0:
		if not pins:
			found.append(glen._note("oak_foot","A soft scuffle","There’s a rustle by the old maple.",home(),1.13))
		return found
	if pins or d.hazel.first < 0:
		var p := GARDEN if in_garden(d) else home()
		found.append(glen._note("oak_friend","Hazel","She’s in my garden until two." if in_garden(d) else "She’s saved an acorn for a game.",p,1.13))
	elif d.hazel.opened >= 0 and d.hazel.invite < 0:
		found.append(glen._note("oak_lunch","The way to my garden","I could show Hazel the sunny patch between the beds.",home(),1.13))
	return found

func pages(d: Dictionary) -> Array:
	if d.hazel.opened < 0:
		return []
	return [{"id":"glen_kept_oak","day":int(d.hazel.opened/G.DAY),"code":"hazel:"+d.hazel.line,
		"title":"Three tiny loops","words":"I know who left it. There are two little paws woven into the cloth.",
		"point":home()}]
