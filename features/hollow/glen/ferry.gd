extends Node3D
## A nursery in the reeds. The roots, tray and two little boats share the
## garden's saved tags. All motion is derived from this adventure's clock.
const G := preload("res://features/hollow/glen/garden.gd")
const F := G.FERRY
const STOPS := preload("res://features/hollow/glen/ferry_stops.gd")
const SEED := preload("res://features/hollow/glen/blooms/river_seed.gd")
const NURSERY := preload("res://features/hollow/glen/blooms/cutting_nursery.gd")
const SPROUT := preload("res://features/hollow/glen/blooms/river_sprout.gd")
const LANE := preload("res://features/hollow/glen/land/raft_lane.gd")
const SHORE := preload("res://features/hollow/glen/land/raft_landings.gd")
const BOAT := preload("res://features/hollow/glen/blooms/mobile_raft.gd")
const FLAG := preload("res://features/hollow/glen/blooms/river_flag.gd")
const YOKE := preload("res://features/hollow/glen/river_yoke.gd")
const GUIDE := preload("res://features/hollow/glen/visitors/reed/river_guide.gd")
const PATROL := preload("res://features/hollow/glen/visitors/reed/patrol.gd")
const PALM := preload("res://features/hollow/glen/guide_palm.gd")

var glen: Node3D
var reach := Node3D.new()
var dish := NURSERY.new()
var boat := BOAT.new()
var flag := FLAG.new()
var yoke := YOKE.new()
var shore := SHORE.new()
var bank_plants := preload("res://features/hollow/glen/land/shore_blossoms.gd").new()
var ferns := preload("res://features/hollow/glen/land/reed_fern.gd").new()
const REED_WEAVE := preload("res://features/hollow/glen/blooms/reed_weave.gd")
var weave: REED_WEAVE
var petals := preload("res://features/hollow/glen/land/reed_echo.gd").new()
var palm := PALM.new()
var guide := GUIDE.new()
var pod := SEED.new()
var lift := preload("res://features/hollow/glen/ferry_lift.gd").new()
var play := preload("res://features/hollow/glen/ferry_play.gd").new()
var cups: Array[SPROUT] = []
var cargo: Array[SPROUT] = []
var tray: Array[SPROUT] = []
var installed := false
var meeting := false
var opening_seed := false
var previewing := false
var t := .0
var elapsed := .0
var _was_moving := false
var _minute := -1
var _tray_minute := -1
var _patrol := .0
var _tag_a := -1
var _tag_b := -1

func setup(host: Node3D) -> void:
	glen = host
	name = "AReedAndAThread"
	reach.name = "RillNursery"
	add_child(reach)
	reach.add_child(dish)
	reach.add_child(shore)
	reach.add_child(bank_plants)
	reach.add_child(ferns)
	reach.add_child(petals)
	reach.add_child(boat)
	reach.add_child(guide)
	boat.add_child(flag)
	boat.add_child(pod)
	play.setup(self)
	lift.setup(self)
	add_child(yoke)
	palm.setup(glen)
	yoke.stow()
	reach.hide()

func _sprouts(parent: Node3D, total: int, container: Array[SPROUT]) -> void:
	for i in total:
		var cutting := SPROUT.new()
		cutting.name = "Cutting%d" % i
		parent.add_child(cutting)
		cutting.setup(i)
		container.append(cutting)

func _mount() -> void:
	dish.transform = NURSERY.route_frame()
	dish.setup()
	shore.setup()
	bank_plants.setup()
	ferns.setup()
	petals.setup()
	boat.transform = LANE.pose(0)
	boat.setup(1)
	# A western visit can end before the nursery is ever built.
	weave = REED_WEAVE.new()
	boat._hull.add_child(weave)
	weave.setup()
	weave.present(1)
	flag.setup()
	pod.setup()
	pod.hide()
	guide.setup()
	_sprouts(dish,3,cups)
	_sprouts(boat,2,cargo)
	installed = true

func _grow(d: Dictionary, p: Dictionary, model: SPROUT) -> float:
	var amount := G.growth({"age":F.age(p,d.minute)})
	var look := {} if p.is_empty() else G.BOOK.looks(p.code,p.tag,false)
	model.present(look,amount,false,G.season(d))
	return amount

func _refresh(d: Dictionary) -> void:
	var f: Dictionary = d.ferry
	shore.set_season(G.season(d))
	bank_plants.set_season(G.season(d))
	ferns.set_season(G.season(d))
	for i in F.BEDS:
		cups[i].transform = dish.plant_mount(i)
		var amount := _grow(d,f.cups[i],cups[i])
		dish.present(i,not f.cups[i].is_empty(),amount)
	var pots := maxi(lift.required_pots(),maxi(1,f.aboard.size()))
	if boat.pot_count() != pots:
		boat.setup(pots)
	weave.present(pots)
	for i in F.MAX_POTS:
		_grow(d,f.aboard[i] if i < f.aboard.size() else {},cargo[i])
	if not opening_seed:
		var child := F.waiting(d)
		pod.visible = child != ""
		if pod.visible:
			pod.present(child,.0)
	if not previewing:
		restore_flag(d)
	_minute = d.minute

func restore_flag(d: Dictionary) -> void:
	previewing = false
	var f: Dictionary = d.ferry
	flag.present(f.thread if f.thread != "" else "1111",f.emblem,f.pigment)

func _carry(delta: float, d: Dictionary, feet: Vector3, dirty: bool) -> void:
	if not F.carrying(d) or feet.x < 31.10 or glen.busy() or not glen._free() \
			or not glen.opening.adaptive_actor.player._controls_enabled:
		if yoke.visible:
			yoke.stow()
		return
	var pots: Array = d.ferry.tray
	var second := int(pots[1].tag) if pots.size() > 1 else -1
	if not yoke.visible or yoke.pot_count() != pots.size():
		if not yoke.begin(glen.opening.player_skeleton(),glen.opening.meeting,pots.size()):
			return
		if tray.is_empty():
			_sprouts(yoke,2,tray)
		dirty = true
	if dirty or _tray_minute != d.minute or _tag_a != pots[0].tag or _tag_b != second:
		for i in F.MAX_POTS:
			tray[i].transform = yoke.plant_mount(i)
			_grow(d,pots[i] if i < pots.size() else {},tray[i])
		_tag_a = pots[0].tag
		_tag_b = second
		_tray_minute = d.minute
	yoke.held(delta)
	for i in pots.size():
		tray[i].advance(delta,G.hour(d))

func _on_rail(delta: float, d: Dictionary, speed: float) -> void:
	var f: Dictionary = d.ferry
	guide.visible = f.first >= 0 or not f.aboard.is_empty()
	if not guide.visible:
		return
	var friend: Vector3 = boat.to_local(glen.to_global(glen.route.traversal.local_feet+Vector3.UP*.95))
	var visiting: bool = friend.length_squared() < 64.0 and not F.moving(d) and not glen.busy()
	_patrol = move_toward(_patrol,1.0 if visiting else .0,delta*(.7 if visiting else 2.7))
	var phase := clampf(fmod(elapsed+float(G.day(d)%11)*1.77,27.73)/8.8,.0,1.0)
	if _patrol > .0 and phase < 1.0 and speed < .001:
		var tip := Vector3.INF
		for i in f.aboard.size():
			if F.age(f.aboard[i],d.minute) >= int(G.bloom_age()*.70):
				tip = cargo[i].transform * cargo[i].bloom_contact()
				break
		var visit := PATROL.sample(boat.rider_perch(),tip,friend,phase,1.0 if f.flight >= 0 else .0,_patrol)
		guide.transform = boat.transform * visit.frame
		guide.act(visit.mode,visit.amount,visit.look)
		guide.advance(delta,G.hour(d))
		return
	var perch := boat.transform * boat.rider_perch()
	var bob := sin(elapsed*4.8)
	perch.origin += Vector3(.075*sin(elapsed*2.7),.21+.042*bob,-.08) * speed
	if play.ride.active and play.ride.seated > .0:
		friend = boat.transform.affine_inverse()*(play.ride.hip.origin+Vector3.UP*.434)
		var nod := play.ride.wave
		# In flight give the passenger a little room. Once the raft
		# stops, all six feet come back to the actual leaf.
		perch.origin -= boat.basis.z * (.19 * speed * play.ride.seated)
		perch.origin.y += .095 * speed * play.ride.seated + .107*nod
		perch.basis *= Basis(Vector3.BACK, nod*.46*sin(elapsed*9.0))
	guide.transform = perch
	var gaze := guide.to_local(boat.to_global(friend))
	guide.act("fly" if speed > .03 else ("greet" if f.flight >= 0 else "rest"),
		speed if speed > .03 else .7,gaze)
	guide.advance(delta,G.hour(d))

func _sail(delta: float, d: Dictionary) -> void:
	var f: Dictionary = d.ferry
	var now: float = clampf(glen.day._clock.world_minutes,float(d.minute),d.minute+.999999)
	t = F.position(d,now)
	var moving := F.moving(d)
	var speed := 4.0*t*(1.0-t) if moving else 0.0
	var current := LANE.tangent(t) * speed * (1.0 if f.side == F.WEST else -1.0)
	boat.transform = LANE.pose(t)
	boat.present(glen.global_transform*LANE.water_plane(),glen.global_basis*current,elapsed,Vector3.BACK,Vector3.BACK)
	if not moving and _was_moving:
		boat.respond("land")
	_was_moving = moving
	boat.advance(delta)
	if petals.visible:
		petals.advance(delta,t,speed,play.ride.wave,G.season(d))
	var wet := boat.basis.z * (.45 if boat.pot_count() == 2 else .36)
	glen.river.wood.shadow_on_water(Vector4(boat.position.x,boat.position.z,wet.x,wet.z))
	for i in f.aboard.size():
		cargo[i].transform = boat.plant_mount(i)
		cargo[i].advance(delta,G.hour(d))
	flag.transform = boat._hull.transform * FLAG.mount(boat.pot_count())
	flag.advance(delta,speed)
	if pod.visible:
		pod.transform = boat._hull.transform * SEED.mount(boat.pot_count())
		pod.advance(delta,G.hour(d))
	if not meeting:
		_on_rail(delta,d,speed)

func advance(delta: float, d: Dictionary, feet: Vector3, dirty: bool) -> void:
	_carry(delta,d,feet,dirty)
	if feet.x < 56.0 or d.restoration < 2 or not glen.river._ready_to_play:
		if reach.visible:
			glen.river.wood.shadow_on_water(Vector4.ZERO)
			reach.hide()
		return
	if not installed:
		_mount()
	if dirty or not reach.visible or _minute != d.minute:
		_refresh(d)
	reach.show()
	petals.visible = play.ride.active or feet.distance_squared_to(boat.position)<14.0*14.0
	if feet.x < 64.0:
		return
	elapsed = fposmod(elapsed+delta,4096.0)
	_sail(delta,d)
	dish.advance(delta,G.hour(d))
	for i in F.BEDS:
		if not d.ferry.cups[i].is_empty():
			cups[i].advance(delta,G.hour(d))

func release() -> void:
	play.ride.finish(false)
	if is_instance_valid(glen) and is_instance_valid(glen.river.wood):
		glen.river.wood.shadow_on_water(Vector4.ZERO)
	palm.finish()
	yoke.release()
