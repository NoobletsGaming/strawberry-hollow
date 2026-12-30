extends Node3D
## A quiet spur off the oak walk. No extra clock, input or persistence.
## The same leaves and resident are present on the path and in the close view.
const MAP := preload("res://features/hollow/glen/land/reach_map.gd")
const SCENT := preload("res://features/hollow/glen/copselane/scent.gd")
const LEAVES := preload("res://features/hollow/glen/copselane/turn.gd")
const PRESS := preload("res://features/hollow/glen/copselane/pressed.gd")
const NOSE := preload("res://features/hollow/glen/copselane/nose.gd")
const GARDEN := preload("res://features/hollow/glen/garden.gd")
const TRAIL := preload("res://features/hollow/glen/copselane/trail.gd")
const WAY := preload("res://features/hollow/glen/copselane/way.gd")

var leaves: LEAVES
var hedgehog: NOSE
var pages: PRESS
var trail: TRAIL
var waking := false
var hiding := -1
var _next_bed := -1
var _tucking := false
var visit := false
var age := .0
var season := 0
var _last_day := -1
var _last_stamp := -2
var _pattern := ""
var _shelter := .0
var _show := .0
var _near := 1.
var _idling := false
var _withdraw := .0
var _last_lift := Vector2.ZERO
var _last_show := .0
var _last_roll := .0
var _closing_roll := .0
var _closing := Vector2.ZERO
var _crouch := .0

func _init() -> void:
	name = "TwoMapleLeaves"
	position = WAY.centre()-MAP.RAIN.ORIGIN
	hide()

func build() -> void:
	if leaves:
		return
	leaves = LEAVES.new()
	add_child(leaves)
	leaves.setup()
	trail = TRAIL.new()
	add_child(trail)
	trail.setup()

func _wake() -> void:
	if hedgehog==null:
		hedgehog = NOSE.new()
		add_child(hedgehog)
		hedgehog.setup()

func _decorate(d: Dictionary) -> void:
	# Rebuild only if the scent changed or the player came another day.
	var today := int(d.minute / SCENT.H.DAY)
	var stamp: Dictionary = d.get(SCENT.KEY,{}).get("current",{})
	var when := int(stamp.get("minute",-1))
	var code := String(stamp.get("code",""))
	if today==_last_day and when==_last_stamp and code==_pattern:
		return
	_last_day = today
	_last_stamp = when
	_pattern = code
	trail.remember(code,when>=0 and int(when/SCENT.H.DAY)<today)
	_next_bed = WAY.side(d)

func begin(d: Dictionary) -> void:
	build()
	show()
	_decorate(d)
	hiding = _next_bed
	_tucking = false
	waking = SCENT.awake(d)
	if waking:
		_wake()
	if pages==null:
		pages = PRESS.new()
		add_child(pages)
		pages.setup()
	pages.hide()
	season = GARDEN.season(d)
	_last_day = int(d.minute/SCENT.H.DAY)
	_shelter = 1. if waking else .0
	_withdraw = .0
	visit = true

func finish() -> void:
	if pages:
		pages.hide()
	if not visit:
		return
	visit = false
	_idling = false
	# Let the occupied leaf ease down over the animal after a short
	# encounter or a cancellation. release() can be called twice.
	_closing = _last_lift
	_crouch = _last_show
	_closing_roll = _last_roll
	_withdraw = 1.
	_show = .0

static func pair(lane: int,amt: float) -> Vector2:
	return Vector2(amt,.0) if lane==0 else Vector2(.0,amt)

## A double twitch, then a pause. Both the leaf edge and the stem move so
## the clue stays visible from either direction, even with sound muted.
func rustle() -> float:
	var beat := fposmod(age+.31,3.56)
	var a := smoothstep(.02,.23,beat)*(1.-smoothstep(.23,.56,beat))
	var b := smoothstep(.48,.66,beat)*(1.-smoothstep(.66,.98,beat))
	return clampf(.86*a+.57*b,.0,1.)

func mood(raised: Vector2,emerge: float,sniff: float,achoo: float,look: Vector3,cue := -1,roll := .0) -> void:
	_last_lift = raised
	_last_show = emerge
	var tent := pair(hiding,_shelter) if _shelter>0.0 else Vector2.ZERO
	_last_roll = roll
	leaves.pose(age,raised,tent,season,cue,pair(hiding,roll))
	if not hedgehog:
		return
	hedgehog.visible = (waking or _tucking) and _shelter>.80 and (visit or _near>.97 or (_withdraw>.0 and _near>.55))
	if not hedgehog.visible:
		return
	var home: Vector3 = leaves.bed(hiding)
	var emerge_here := clampf(emerge,.0,1.)
	var step := smoothstep(.13,.94,emerge_here)
	var walk := Vector3(-home.x*.21,0,-.116)*step
	var foot := Vector2(home.x+walk.x,walk.z)
	walk.y = (MAP.turf_height(LEAVES.ORIGIN+foot)-MAP.turf_height(LEAVES.ORIGIN))-home.y+.004
	walk.y += .008*sin(PI*step)*sin(PI*step)
	hedgehog.position = home+walk
	hedgehog.rotation.y = home.x*.51*step
	hedgehog.pose(age,emerge_here,sniff,achoo,hedgehog.transform.affine_inverse()*look)

func nose() -> Vector3:
	return hedgehog.transform*hedgehog.nose_local()

func advance(delta: float,d: Dictionary,feet: Vector3) -> void:
	var here := Vector2(feet.x,feet.z)-LEAVES.ORIGIN
	age = fposmod(age+delta,1780.)
	if visit:
		return
	if d.river.east<0 or here.length_squared()>17.*17.:
		if visible:
			hide()
		_idling = false
		_tucking = false
		_shelter = .0
		_withdraw = .0
		return
	build()
	show()
	_decorate(d)
	season = GARDEN.season(d)
	# If the clock changes while Chibi is watching, keep the old bed
	# occupied until that leaf has gone still. The daylight interaction
	# is available immediately. A full reset still starts at today's bed.
	var night := SCENT.awake(d)
	if waking and not night and is_instance_valid(hedgehog) and hedgehog.visible:
		_tucking = true
		_closing = _last_lift
		_closing_roll = _last_roll
		_crouch = _last_show
		_withdraw = 1.
		_show = .0
	if night or _withdraw<=.0:
		_tucking = false
	waking = night
	if waking or _shelter<=.001 or hiding==-1:
		hiding = _next_bed
	var close := here.length_squared()<7.*7.
	if waking and close:
		_wake()
	# Let a foot pass over the leaves freely. The little one goes back
	# under the soft mound, never through the walker.
	var clear_of: Vector3 = leaves.bed(hiding)
	var gap := here.distance_to(Vector2(clear_of.x,clear_of.z))
	_near = smoothstep(.31,.64,gap)
	var shelter := _near if waking or _tucking else .0
	_shelter = move_toward(_shelter,shelter,delta*2.4)
	if not _idling:
		_shelter = shelter
	_idling = true
	var rustling := rustle() if close and waking else .0
	var known := _pattern!="" and waking and close
	var greeting := smoothstep(1.28,2.02,fposmod(age,6.8))*(1.-smoothstep(2.62,3.2,fposmod(age,6.8)))
	_show = move_toward(_show,greeting*_near if known and gap<2.72 else .0,delta*2.)
	var flap := (_shelter*(.022+.145*rustling)+_show*.51)
	_withdraw = move_toward(_withdraw,.0,delta/.43)
	var hush := smoothstep(.0,1.,_withdraw)
	var lifted := pair(hiding,flap).lerp(_closing,hush)
	var peek := lerpf(_show*.53,_crouch,hush)
	mood(lifted,peek,rustling,.0,Vector3(here.x,.68,here.y),-1,_closing_roll*hush)
