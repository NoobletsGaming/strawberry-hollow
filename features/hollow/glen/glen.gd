extends Node3D
## The continuous walk east from Sunrise. Coordinates, including all journal
## pins, are in traversal space. No scene change and no second clock.
const ARTBOOK := preload("res://features/hollow/glen/blooms/mementos.gd")
const G := preload("res://features/hollow/glen/garden.gd")
const B := G.BOOK
const RECORD := preload("res://features/hollow/glen/record.gd")
const SIGNS := preload("res://features/hollow/glen/land/trail_signs.gd")
const LAND := preload("res://features/hollow/glen/land/clearing.gd")
const BED := preload("res://features/hollow/glen/blooms/bed.gd")
const COMPANY := preload("res://features/hollow/glen/visitors/company.gd")
const PROPS := preload("res://features/hollow/glen/keepsakes.gd")
const OFFERS := preload("res://features/hollow/glen/offers.gd")
const CARD := preload("res://features/hollow/moss/choices.gd")
const TOUCH := preload("res://features/hollow/glen/touches.gd")
const REACH := preload("res://features/hollow/glen/reach.gd")
const GATE := Vector3(31.65,2.2,-35.4)
const POINTS := [Vector3(37.5,2.2,-33),Vector3(40.5,2.2,-33),Vector3(43.5,2.2,-33),
	Vector3(37.5,2.2,-37.8),Vector3(40.5,2.2,-37.8),Vector3(43.5,2.2,-37.8),Vector3(36,2.2,-39.8)]
const NAMES := {"bee":"The velvet bee","snail":"The postman","moth":"The dusk moth","butterfly":"A pair of wings"}
const HEDGE := preload("res://features/hollow/glen/hedgerow.gd")
var hedge := HEDGE.new()
const HOMES := preload("res://features/hollow/glen/cottage.gd")
var cottage := HOMES.new()
const NURSERY := preload("res://features/hollow/glen/nursery.gd")
const TWILIGHT := preload("res://features/hollow/glen/twilight.gd")
var twilight := TWILIGHT.new()
var nursery := NURSERY.new()
var record := RECORD.new()
var stitch := preload("res://features/hollow/glen/stitch.gd").new()
var breakfast := preload("res://features/hollow/glen/breakfast.gd").new()
var clearance := preload("res://features/hollow/glen/clearance.gd").new()
var land := LAND.new()
const SWATCH_INK := preload("res://features/hollow/glen/blooms/swatch_ink.gd")
const OAK_INK := preload("res://features/hollow/glen/visitors/hazel/oak_ink.gd")
var colours := preload("res://features/hollow/glen/colour_corner.gd").new()
var oak := preload("res://features/hollow/glen/oak_grove.gd").new()
var rain := preload("res://features/hollow/glen/rain/hollow.gd").new()
var ferry := preload("res://features/hollow/glen/ferry.gd").new()
var river := preload("res://features/hollow/glen/riverside.gd").new()
var hill_camera := preload("res://features/hollow/glen/trail_camera.gd").new()
var guests := COMPANY.new()
var tea := preload("res://features/hollow/glen/visitors/afternoon.gd").new()
var sunspots := preload("res://features/hollow/glen/sunspots.gd").new()
var work := preload("res://features/hollow/meadow/gardener.gd").new()
var props := PROPS.new()
var dew := preload("res://features/hollow/glen/blooms/dew_play.gd").new()
var cabinet := preload("res://features/hollow/glen/blooms/seed_case.gd").new()
var page := preload("res://features/hollow/glen/packets.gd").new()
var sound := preload("res://features/hollow/glen/blooms/garden_sound.gd").new()
var _chorus := []
var beds: Array[BED] = []
var card := CARD.new()
var pen := TOUCH.new()
var actions := preload("res://features/hollow/glen/actions.gd").new()
var day: Node
var route: Node
var _village_walk := false
var opening: Node
var mode := ""
var entries: Array = []
var which := 0
var zone := ""
var _nearby: Array = []
var _dirty := true
var _current := {}
var _visit := {}
var _brief := ""
var _until := 0.0
var _time := 0.0
var _view: Transform3D
var _near := 0.05
var _actor := ""
var _marks := {}
var _pattern := []
var _cursor := 0
var _active := false
var _target := -1
var _snack := 0.0
var _touching: REACH
var _gentle := 0
var _body_visible := true
var _strike := -1
var _success := false
var _mouse := Input.MOUSE_MODE_VISIBLE

func setup(stage: Node) -> bool:
	name = "BumblecupGlen"
	day = stage
	route = day.route
	opening = day.opening
	if not record.mount(opening.trip):
		return false
	_active = true
	clearance.open(route)
	add_child(land)
	land.setup()
	hill_camera.mount(land,opening.adaptive_actor.player.camera_arm)
	opening.adaptive_actor.player.camera_arm.add_excluded_object(land.get_node("GlenGround").get_rid())
	opening.adaptive_actor.player.camera_arm.add_excluded_object(land.get_node("FernBank/FernBankGround").get_rid())
	add_child(river)
	river.setup(self)
	add_child(oak)
	oak.setup(self)
	add_child(colours)
	colours.setup(self)
	add_child(ferry)
	ferry.setup(self)
	add_child(rain)
	rain.setup(self)
	add_child(sunspots)
	sunspots.setup(POINTS)
	add_child(work)
	work.setup(route)
	add_child(props)
	props.setup()
	opening.adaptive_actor.player.camera_arm.add_excluded_object(props.get_node("WoodAndGlaze").get_rid())
	add_child(dew)
	dew.setup()
	add_child(cabinet)
	cabinet.position = PROPS.CASE_POS
	cabinet.setup()
	cabinet.set_filled(true)
	add_child(sound)
	for n in POINTS.size():
		var bed := BED.new()
		bed.name = "StarSeam%s" % n
		bed.position = POINTS[n]
		add_child(bed)
		bed.setup(n)
		beds.append(bed)
	add_child(hedge)
	hedge.setup(self)
	add_child(cottage)
	cottage.setup(self)
	add_child(stitch)
	stitch.setup(self)
	add_child(twilight)
	twilight.setup()
	add_child(nursery)
	nursery.setup(POINTS)
	add_child(guests)
	guests.setup()
	add_child(tea)
	tea.setup(PROPS.TABLE)
	guests.bind_tea(tea)
	add_child(card)
	card.setup(opening,route.story._mode)
	card.chose.connect(_answer)
	add_child(page)
	page.setup(self,cabinet)
	card.add_child(pen)
	pen.touch.connect(_touch)
	pen.colour.connect(_colour)
	add_child(actions)
	actions.setup(self)
	add_child(breakfast)
	breakfast.setup(self)
	route.traversal.open_glen(self)
	_present(0.0)
	return true

func use_shared_sky(value: bool) -> void:
	if not _active:
		return
	var dome: Node3D = land.get_node_or_null("SkyBeyondTheGrove")
	if dome:
		dome.visible = not value

func contains(feet: Vector3) -> bool:
	return _active and feet.is_finite() and (LAND.contains(feet,record.state.restoration) or river.TRAIL.contains(record.state,feet))

## Surface for the host's grounded footfalls in traversal coordinates.
## A geometric query only. Missing decks are water, even on a rewound page.
func floor_tag(x: float, z: float) -> StringName:
	if not _active or not is_finite(x) or not is_finite(z) or x < 31.5 or x > river.MAP.RAIN_X_MAX or z < -48.0 or z > -24.0:
		return &""
	var here := Vector3(x,2.20,z)
	if x > 34.8 and x < 36.4 and breakfast.PUDDLE.contains(here):
		return &"water"
	if x > 49.0 and x < 55.1 and ((Vector2(x,z)-Vector2(52.05,-35.35))/Vector2(2.80,3.55)).length_squared() < 1.13 \
			and LAND.GROUND.height(x,z) <= 1.98:
		return &"water"
	var d: Dictionary = record.state
	if x >= 65.4 and d.restoration >= 2:
		var p := Vector2(x,z)
		if d.river.timber >= 0 and river.MAP._bridge_contains(p,0):
			return &"timber"
		if d.river.living >= 0 and river.MAP._bridge_contains(p,1):
			return &"living"
		if absf(x-river.MAP.stream_x(z)) < river.MAP.stream_width(z)+.42 and river.MAP.terrain(p) < river.MAP.water_y(z):
			return &"water"
		if river.TRAIL.contains(d,here):
			return &"soil"
	return &"soil" if x < 68.8 and LAND.contains(here,d.restoration) else &""

func trail_points(feet: Vector3, destination: Vector3) -> PackedVector3Array:
	if not _active:
		return PackedVector3Array()
	var d := record.state
	if d.house.since < 0:
		return river.TRAIL.points(d,feet,destination,[],[])
	var point: Vector3 = HOMES.S.PLOTS[d.house.site]
	var solid := Vector2(point.x,point.z)
	var gates := []
	for axis: Vector2 in [Vector2.RIGHT,Vector2.LEFT,Vector2.UP,Vector2.DOWN]:
		gates.append(solid+axis*1.12)
	return river.TRAIL.points(d,feet,destination,[solid],gates)

func safe_point(feet: Vector3) -> Vector3:
	if not _active:
		return Vector3(26.92,2.24,-33.60)
	if record.state.restoration >= 2 and feet.is_finite() and feet.x >= river.MAP.ENTRY.x \
			and (not LAND.contains(feet,record.state.restoration) or river.TRAIL.contains(record.state,feet)):
		return river.TRAIL.safe(record.state,feet)
	var p := LAND.safe_point(feet,record.state.restoration)
	for item: Vector3 in [PROPS.MILL,PROPS.TABLE,PROPS.CASE_POS]:
		if p.distance_to(item) < 0.79:
			p = item + Vector3(0,0.04,-1.0)
	return cottage.safe_point(record.state,p)

func busy() -> bool:
	return mode != "" or record._writing

## The host passes false before taking the hands for a doorway, a
## wardrobe change, an item or a story performance. Optional for older hosts.
func set_wearable_window(free_walk: bool) -> void:
	_village_walk = free_walk
	if _active:
		oak.gift.village(free_walk)
	if not free_walk and _active and route.traversal.local_feet.x < 31.10:
		cottage.withdraw()

## Read-only cues for the shared world. No local weather machine, extra
## clock or save key. A normal jump should not interrupt a distant call.
func season_index() -> int:
	return G.season(record.state) if _active else 0

func ambient_pool() -> Dictionary:
	return twilight.water.ambient_pool()

func ambient_status() -> Dictionary:
	var result := {"season":season_index(),"quiet":true,"outdoor":false,"dominant":&"meadow"}
	if not _active or not day.awake or day.away or day.beat != &"morning":
		return result
	var feet: Vector3 = route.traversal.local_feet
	if feet.x >= 66.50:
		result.dominant = &"stream" if absf(feet.x-river.MAP.stream_x(feet.z)) < 5.8 else &"woodland"
	elif feet.x >= 49.0:
		result.dominant = &"pool" if feet.distance_to(TWILIGHT.POOLS.MAIN) < 4.2 \
			or feet.distance_to(TWILIGHT.POOLS.STILL) < 3.5 else &"fern"
	elif feet.x >= 31.10:
		result.dominant = &"garden"
	result.outdoor = feet.is_finite() and day.cutaway < .2 and opening.gameplay_camera.current
	result.quiet = not result.outdoor or busy() or breakfast_active() or opening._is_paused() \
		or route.traversal._busy() or day.garden.hands.active or day.garden.watching \
		or not opening.adaptive_actor.player._controls_enabled or day.maker.phase != &""
	return result

func breakfast_active() -> bool:
	return _active and breakfast.active()

func flush() -> bool:
	return _active and not busy() and record.flush()

func after_sleep() -> void:
	if _active:
		_leave()
		breakfast.sleep()
		oak.pause()
		tea.reset_visit()
		record.flush()
		_dirty = true
		_until = 0.0
		_present(0.0)

func reset() -> void:
	if not _active:
		return
	_leave()
	breakfast.release()
	cottage.release()
	river.release()
	ferry.release()
	rain.release()
	card.clear()
	opening.adaptive_actor.player.camera_arm.remove_excluded_object(land.get_node("GlenGround").get_rid())
	opening.adaptive_actor.player.camera_arm.remove_excluded_object(land.get_node("FernBank/FernBankGround").get_rid())
	opening.adaptive_actor.player.camera_arm.remove_excluded_object(props.get_node("WoodAndGlaze").get_rid())
	hill_camera.release()
	clearance.close()
	route.traversal.close_glen()
	record.enabled = false
	_active = false
	queue_free()

func _exit_tree() -> void:
	if _active:
		river.release()
		ferry.release()
		rain.release()
		hill_camera.release()

func _notification(event: int) -> void:
	if _active and event in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_APPLICATION_FOCUS_OUT,
			NOTIFICATION_WM_WINDOW_FOCUS_OUT,NOTIFICATION_WM_GO_BACK_REQUEST]:
		if is_instance_valid(breakfast) and breakfast.is_inside_tree():
			breakfast.pause()
		_leave()

func _input(event: InputEvent) -> void:
	if mode in rain.STOPS.SCENES:
		rain.play.input(event)
	if mode == "dye_ribbon":
		colours.play.input(event)
	if mode == "find_acorn":
		oak.play.input(event)
	if mode != "" and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_leave()

func _present(delta: float) -> void:
	var d := record.state
	var h := G.hour(d)
	var season := G.season(d)
	land.advance(delta,h,season,d.restoration)
	hill_camera.advance(route.traversal.local_feet,d.restoration)
	hedge.advance(delta,d,route.traversal.local_feet)
	var needed_rim := not twilight._built
	twilight.advance(delta,d,route.traversal.local_feet,mode in ["pond","quiet"])
	if needed_rim and twilight._built:
		for rock: String in ["MossBanks","WaterWornStone","SpringMoss","RillBed","SpringCleft"]:
			hill_camera.surface(twilight.water.get_node_or_null(rock) as MeshInstance3D)
	props.advance(delta,d.restoration,d.picnic == G.day(d))
	dew.advance(delta)
	cabinet.advance(delta)
	var lens := get_viewport().get_camera_3d()
	var eye := to_local(lens.global_position) if lens else Vector3.INF
	cottage.advance(delta,d,route.traversal.local_feet,eye,_dirty)
	river.advance(delta,d,route.traversal.local_feet,eye,_dirty)
	oak.advance(delta,d,route.traversal.local_feet,eye)
	colours.advance(d,route.traversal.local_feet,eye,_dirty)
	ferry.advance(delta,d,route.traversal.local_feet,_dirty)
	rain.advance(delta,d,route.traversal.local_feet)
	if _dirty:
		if nursery._known and nursery._last < 0 and d.habitat.berry.fed >= 0:
			guests.respond("bee","pollinate")
			sound.cue("pollen","cup",3,NURSERY.BERRY)
		nursery.show_state(d)
		_visit = G.visits(d)
		cabinet.show_brush(d.brush == "" and mode not in ["pollen","cross"])
		if mode != "case":
			cabinet.select_line(d.selected)
			cabinet.preview_packets([d.selected])
	nursery.advance(delta,h,eye,beds)
	var post: Node3D = day.rounds.visits.post
	_visit.snail = -2 if post.visible and post.snail.visible else -1
	var crowns := []
	if _dirty:
		_chorus.clear()
	for n in POINTS.size():
		var bed: BED = beds[n]
		var p: Dictionary = d.beds[n]
		if _dirty:
			var flower := {} if p.is_empty() else B.looks(p.code,p.tag,G.ripe(d,n))
			bed.present(flower,G.growth(p),G.thirsty(p),season,n == _target)
			var opened := G.awake(d,n,_visit.bee >= 0)
			bed.open_amount(1.0 if opened else 0.0)
			if not flower.is_empty():
				flower["growth"] = G.growth(p)
				flower["open"] = 1.0 if opened else 0.0
				flower["point"] = bed.position + bed.bloom_point()
				_chorus.append(flower)
		bed.advance(delta,h)
		crowns.append(bed.position + bed.bloom_point() if not p.is_empty() else Vector3.INF)
	nursery.visits(crowns)
	sound.advance(delta,_chorus,route.traversal.local_feet)
	_snack = maxf(0.0,_snack-delta)
	var step: Vector3 = to_local(day.garden.hands._pivot.global_position)
	tea.gather(self,d,delta,eye,step,crowns)
	guests.advance(delta,h,season,{"visits":_visit,"paint":_pattern if mode == "paint" else d.paint,
		"between":HEDGE.PLACE+Vector3.UP*.26 if mode == "mouse" else step+Vector3.UP*.72,"eye":eye,
		"close_mouse":HEDGE.PLACE if mode == "mouse" else Vector3.INF,
		"working":_target if mode in ["pollen","cross","tickle","breathe"] else -1,
		"carrying":d.habitat.carry != "",
		"friends":d.friends,"focus":_actor,"brushed":d.brushed == G.day(d),"restoration":d.restoration,
		"snack":{"actor":"snail" if _snack > 0.0 else "","amount":1.0-_snack/5.0}},crowns)
	tea.settle_visit(self)
	if lens:
		props.clear_view(delta,to_local(lens.global_position),step,mode == "two_cups" or tea.active())
		tea.screen(props._show_tea)
	sunspots.advance(smoothstep(5.0,7.5,h)*(1.0-smoothstep(16.5,19.5,h)),step,guests)
	_dirty = false

func _free() -> bool:
	return day.beat == &"morning" and not day.away and not opening._is_paused() and nursery._from < 0 \
		and day.maker.phase == &"" and not day.garden.watching and day.garden.tending.phase == &"" \
		and not day.garden.hands.active and route.traversal.grounded and not route.traversal._busy()

func _at(feet: Vector3) -> Dictionary:
	var mark := oak.stop_at(feet)
	if mark != "":
		return {"place":mark,"site":-1,"visitors":[]}
	if feet.x >= 68.4 and record.state.river.arrived >= 0:
		mark = rain.STOPS.nearest(record.state,feet)
		if mark != "":
			return {"place":mark,"site":-1,"visitors":[]}
		mark = ferry.STOPS.nearest(record.state,feet)
		if mark != "":
			return {"place":mark,"site":-1,"visitors":[]}
		mark = colours.stop_at(feet)
		if mark != "":
			return {"place":mark,"site":-1,"visitors":[]}
		return river.hit(feet)
	var best := 1.59
	var site := -1
	var place := ""
	for n in POINTS.size():
		var span := feet.distance_to(POINTS[n])
		if span < best:
			best = span
			place = "bed"+str(n)
			site = n
	for key: String in ["table","wheel","view","case","berry"]:
		if key == "view" and record.state.restoration < 2:
			continue
		var pos: Vector3 = PROPS.TABLE if key == "table" else PROPS.MILL if key == "wheel" \
			else PROPS.CASE_POS if key == "case" else NURSERY.BERRY if key == "berry" else LAND.field_seat().origin
		var dist := feet.distance_to(pos)
		if dist < best:
			best = dist
			place = key
			site = -1
	if hedge.visible and feet.distance_to(HEDGE.PLACE) < minf(best,1.55):
		place = "mouse"
		site = -1
		best = feet.distance_to(HEDGE.PLACE)
	if record.state.restoration >= 2 and feet.x >= 58.5:
		var shelf := TWILIGHT.nearest(feet)
		if shelf != "":
			place = shelf
			site = -1
	var stake := HOMES.S.here(feet,best)
	if stake != "":
		place = stake
		best = feet.distance_to(HOMES.S.point(stake))
		site = -1
	if tea.can_watch(feet) and (place == "table" or place == ""):
		place = "table"
		best = .22
	var neighbours := []
	for who: String in G.ACTORS:
		var point := guests.point(who)
		if not point.is_finite():
			continue
		point.y = feet.y
		var gap := feet.distance_to(point)
		if gap < (1.87 if who in _nearby else 1.65):
			if gap + .30 < best and place != "berry":
				best = gap
				place = who
				site = -1
			neighbours.append(who)
	return {"place":place,"site":site,"visitors":neighbours}

func _offer(hit: Dictionary) -> Array:
	var d := record.state
	var offers := []
	if hit.site >= 0:
		offers = OFFERS.bed(d,hit.site)
	elif hit.place in oak.SIGNS:
		offers = oak.entries(d,hit.place)
	elif hit.place in rain.STOPS.SIGNS:
		offers = rain.STOPS.entries(d,hit.place)
	elif hit.place in ferry.STOPS.SIGNS:
		offers = ferry.STOPS.entries(d,hit.place)
	elif hit.place in colours.SIGNS:
		offers = colours.entries(d,hit.place)
	elif hit.place in river.STOPS.SIGNS:
		offers = river.actions(hit.place)
	elif hit.place in HOMES.S.SIGNS:
		offers = HOMES.S.available(d,hit.place)
	elif hit.place == "berry":
		offers = OFFERS.berry(d)
	elif hit.place == "table":
		if tea.can_watch(route.traversal.local_feet):
			OFFERS.add(offers,"two_cups","Sit nearby","There’s room in the grass beside the table.")
		offers.append_array(OFFERS.table(d))
	elif hit.place == "wheel":
		offers = OFFERS.mill(d)
	elif hit.place == "case":
		OFFERS.add(offers,"case","My seeds","I tucked every new flower’s story inside.")
		if d.brush != "":
			OFFERS.add(offers,"put_away","Clean the brush","Put my %s pollen away." % G.title(d,d.brush))
	elif hit.place == "mouse":
		offers = hedge.entries(d)
	elif hit.place in TWILIGHT.STOPS:
		offers = TWILIGHT.offers(d,hit.place)
	elif hit.place == "view":
		OFFERS.add(offers,"rest","Watch the pool","The two banks look close enough to touch.")
	if hit.place in ["view","pond","sluice","still"] and _can_wait():
		OFFERS.add(offers,"dusk","Stay till dusk","Sit by the water until the evening visitors come?")
	for who: String in hit.visitors:
		offers.append_array(OFFERS.actor(d,who))
	return offers

func advance(delta: float) -> void:
	if not _active or delta <= 0.0:
		return
	if actions.visible:
		actions.refresh(delta)
	if opening._is_paused() or day.away or day.beat != &"morning":
		if not opening._is_paused():
			cottage.withdraw()
			river.carry.stow()
			ferry.yoke.stow()
			oak.pause()
		breakfast.pause()
		if busy():
			_leave()
		card.clear()
		return
	var tick := floori(day._clock.world_minutes)
	if tick != record.state.minute:
		if not record.sync():
			_leave()
			return
		_dirty = true
	var feet: Vector3 = route.traversal.local_feet
	if feet.x < 31.10:
		if ferry.yoke.visible:
			ferry.yoke.stow()
		var village: bool = _village_walk and not busy() and opening.gameplay_camera.current \
			and opening.adaptive_actor.player._controls_enabled and not day.garden.hands.active \
			and not route.traversal._busy()
		cottage.village(delta,record.state,feet,village)
	if breakfast.step(delta,feet):
		oak.gift.sleep()
		if mode == "meal":
			cottage.withdraw()
		zone = ""
		return
	var nearby := feet.x >= 25.0 or (feet.x > 24.0 and oak.BOOK.parcel(record.state))
	if not nearby and not busy():
		oak.pause()
		card.clear()
		return
	_present(delta)
	_until = maxf(0.0,_until-delta)
	if mode == "tend":
		var contact := work.act(delta)
		if _current.verb == "plant_out":
			ferry.lift.plant(delta,work,record.state)
		if contact:
			_commit(_current.verb,_current.site,_current.value)
		if work.active:
			if _current.verb == "lift_board":
				card.ask(delta,&"lift_board","","Step back","")
				river.carry.lift(work,river.storm)
			elif _current.verb == "plant_out":
				card.ask(delta,&"plant_out","","Step back","")
			else:
				cottage.handful(work,_current)
		if not work.active:
			_leave()
		return
	if busy():
		_close_up(delta)
		return
	if not _free() or (not contains(feet) and not oak.gift.offered(feet)):
		card.clear()
		zone = ""
		_until = 0.0
		return
	if not record.state.seen and feet.x >= 33.4:
		_commit("arrive")
	if not record.state.seen:
		return
	if feet.x >= 69.3 and record.state.river.arrived < 0 and (record.problem == "" or _until <= 0):
		_commit("reach_stream")
	elif feet.x >= 69.3 and G.RIVER.new_view(record.state) and (record.problem == "" or _until <= 0):
		_commit("look_again")
	if feet.x >= 85.65 and record.state.river.east < 0 and record.state.river.arrived >= 0 and (record.problem == "" or _until <= 0):
		_commit("reach_east")
	if record.state.river.east >= 0 and record.state.dyes.found < 0 and colours.can_see_press(feet) \
			and (record.problem == "" or _until <= 0):
		_commit("notice_press")
	if ferry.installed and feet.x >= 78.5 and (record.problem == "" or _until <= 0):
		ferry.STOPS.notice(self,record.state,feet)
	if rain.installed and feet.x>=103.5 and (record.problem == "" or _until<=0):
		var seen := rain.STOPS.discover(record.state,feet)
		if seen >= 0:
			_commit("rain_find",seen)
	var hit := _at(feet)
	if hit.place in TWILIGHT.STOPS and record.state.evening.found < 0:
		_commit("bank")
	# A visitor can settle beside the plant while a choice is being
	# read. Keep the chosen flower action and avoid threshold flicker.
	_nearby = hit.visitors
	var id := str(hit.place) + "-" + (",".join(hit.visitors) if hit.place == "" else "")
	if zone != id or _target != hit.site:
		actions.fold()
		zone = id
		_target = hit.site
		which = 0
		_dirty = true
		card.clear()
	if _target >= 0:
		route.traversal.plant_mark = POINTS[_target]
	elif hit.place in oak.SIGNS:
		route.traversal.plant_mark = oak.mark(hit.place)
	elif hit.place in rain.STOPS.SIGNS:
		route.traversal.plant_mark = rain.STOPS.point(hit.place)
	elif hit.place in ferry.STOPS.SIGNS:
		route.traversal.plant_mark = ferry.STOPS.point(hit.place)
	elif hit.place in colours.SIGNS:
		route.traversal.plant_mark = colours.point(hit.place)
	elif hit.place in river.STOPS.SIGNS:
		route.traversal.plant_mark = river.STOPS.point(hit.place,river.cress.position)
	elif hit.place in HOMES.S.SIGNS:
		route.traversal.plant_mark = HOMES.S.point(hit.place)
	elif hit.place == "mouse":
		route.traversal.plant_mark = HEDGE.PLACE
	elif hit.place in TWILIGHT.STOPS:
		route.traversal.plant_mark = TWILIGHT.mark(hit.place)
	elif hit.place == "berry":
		route.traversal.plant_mark = NURSERY.BERRY
		if not record.state.habitat.learned:
			_commit("notice",G.H.BERRY)
	elif hit.place == "case":
		route.traversal.plant_mark = PROPS.CASE_POS
	elif hit.place in ["wheel","table"]:
		route.traversal.plant_mark = PROPS.MILL if hit.place == "wheel" else PROPS.TABLE
	elif not hit.visitors.is_empty():
		route.traversal.plant_mark = guests.point(hit.visitors[0])
	var updated := _offer(hit)
	if actions.visible and _current in updated:
		which = updated.find(_current)
	entries = updated
	if entries.is_empty():
		actions.fold()
		if breakfast._quiet > 0:
			card.ask(delta,&"glen_friend","","",breakfast._notice)
		elif _until > 0:
			card.ask(delta,&"glen_breath","","",_brief)
		else:
			card.clear()
		return
	which = posmod(which,entries.size())
	_current = entries[which]
	if actions.visible:
		actions.refresh(0)
	var more := "Next  %d/%d" % [which+1,entries.size()] if entries.size() > 1 else ""
	if entries.size() >= 3 and not actions.visible:
		more = "Choices  ·  %d" % entries.size()
	var words: String = _brief if _until > 0 else _current.words
	if breakfast._quiet > 0 and _until <= 0:
		words = breakfast._notice
	if _target == 6 and breakfast.company.near_flower and record.state.tickled < 0 and breakfast.company.lesson < 2.5:
		card.ask(delta,&"glen_hello","","",breakfast._notice if breakfast._quiet > 0 else "Pip   ·   Look who’s still asleep.")
		return
	card.ask(delta,StringName(zone+str(which)),_current.label,more,words)

func _commit(verb: String, site := -1, value: Variant = "") -> bool:
	var source: int = record.state.habitat.moving
	var result := record.commit(verb,site,value)
	if not result.is_empty():
		_brief = result
		_until = 2.9
		_dirty = true
		if verb in G.RIVER.NAMES:
			if verb in ["build_crossing","lash_together","grow_crossing"]:
				river._sync(record.state)
		elif verb in G.MAKE.NAMES:
			cottage.touched(verb,site)
		elif site == G.H.BERRY:
			nursery.bush.respond(verb)
			if verb in ["gather","prop","water"]:
				sound.cue("plant" if verb == "prop" else verb,"cup",7,NURSERY.BERRY)
		elif verb == "plant_out":
			var pot: Dictionary = record.state.beds[site]
			var bed: BED = beds[site]
			bed.present(B.looks(pot.code,pot.tag,false),G.growth(pot),false,G.season(record.state),true)
			bed.unfold_cutting()
			sound.cue("plant",B.MODELS[B.gene(pot.code,0)],pot.tag,bed.position)
		elif site >= 0 and verb not in G.FERRY.NAMES and verb not in G.RAIN.NAMES:
			if verb == "place" and source >= 0:
				nursery.move_pots(source,site)
			if verb == "breathe":
				beds[site].breathe()
			beds[site].respond(verb)
			var plant: Dictionary = record.state.beds[site]
			if not plant.is_empty():
				sound.cue(verb,B.MODELS[B.gene(plant.code,0)],plant.tag,beds[site].position + beds[site].bloom_point())
		if G.WALK.together(record.state) and breakfast.company.leading_pip:
			var find := "daisy" if verb == "tickle" and site == 6 else "bee" if verb == "brush" else "butterfly" if verb == "paint" else "pond" if verb == "plunge" else ""
			if find != "" and find not in record.state.outing.stops:
				record.commit("find",-1,find)
		if verb in ["brush","paint","greet","deliver","tea"]:
			var who := "bee" if verb == "brush" else "butterfly" if verb == "paint" \
				else "snail" if verb in ["deliver","tea"] else str(value)
			guests.respond(who,verb)
		if verb == "tea":
			_snack = 5.0
			guests.respond("bee","tea")
		return true
	_brief = record.problem if not record.problem.is_empty() else "I’ll try that again in a little while."
	_until = 2.7
	return false

func _answer(primary: bool) -> void:
	if not _active or opening._is_paused() or day.away:
		return
	if breakfast.answer(primary):
		return
	if mode != "":
		if not primary:
			_leave()
		elif mode in oak.SCENES:
			oak.play.press()
		elif mode in rain.STOPS.SCENES:
			rain.play.press()
		elif mode in ferry.STOPS.SCENES:
			ferry.play.press()
		elif mode in colours.SCENES:
			colours.play.press()
		elif mode in river.STOPS.SCENES:
			river.scene.press()
		elif mode in HOMES.MODES:
			cottage.accept(mode,_current.site)
		elif mode == "case":
			if not page.edit and _commit("choose",-1,page.code):
				_leave()
		elif mode == "paint" and _marks.size() >= 3:
			if _commit("paint",-1,_pattern):
				_leave()
		elif mode in ["paint","brush"]:
			_touch(_cursor)
		elif mode == "tickle":
			_touch(_cursor)
		elif mode == "lift":
			_commit("lift",_target)
			_leave()
		elif mode == "mouse":
			hedge.press(record.state)
		elif mode == "pond":
			twilight.invite()
		elif mode == "dusk":
			_wait_for_dusk()
		elif mode in ["two_cups","look","rest","watch","berry","quiet","lamp","roost"]:
			_leave()
		return
	if not _free() or entries.is_empty() or not record.owns():
		return
	var feet: Vector3 = route.traversal.local_feet
	var hit := _at(feet)
	if (not contains(feet) and not oak.gift.offered(feet)) or _current not in _offer(hit):
		return
	if not primary:
		which = (which + 1) % entries.size()
		_current = entries[which]
		_until = 0.0
		actions.unfold()
		return
	actions.fold()
	var verb: String = _current.verb
	if verb in river.STOPS.SCENES or verb in oak.SCENES or verb in colours.SCENES or verb in ferry.STOPS.SCENES or verb in rain.STOPS.SCENES:
		_examine(verb)
	elif verb == "lift_board":
		mode = "tend"
		card.clear()
		var at := river.DRIFT.item_pose()
		work.begin(&"plant",at*Vector3(.0,.05,.43))
		var pose := river.DRIFT.stance()
		work._mark = Transform3D(pose.basis*Basis(Vector3.UP,PI),pose.origin-Vector3.UP*.04)
	elif verb in HOMES.MODES:
		_examine(verb)
	elif verb == "sew_pocket":
		if stitch.begin(cottage.bag):
			opening._disable_runner()
			_examine("sew_pocket")
	elif verb in ["gather_patch","fit_home","carry_again","put_down"] or verb == "start_home" and _current.value != "friends":
		mode = "tend"
		card.clear()
		var n: int = _current.site
		if verb == "gather_patch":
			work.begin(&"plant" if n == 2 else &"gather",HOMES.S.PATCH[n])
		elif verb in ["carry_again","put_down"]:
			work.begin(&"plant",cottage.pile(n))
		else:
			work.begin(&"build",HOMES.S.PLOTS[n])
	elif verb in ["plant","plant_out","gather","water","mend","prop"]:
		mode = "tend"
		card.clear()
		if _current.site == G.H.BERRY:
			work.begin(&"build" if verb == "prop" else StringName(verb),NURSERY.BERRY)
		elif verb == "mend":
			work.begin(&"build",PROPS.MILL)
		else:
			if verb == "plant_out":
				ferry.lift.begin_field(record.state,POINTS[_current.site])
				ferry.yoke.stow()
			work.begin(&"plant" if verb == "plant_out" else StringName(verb),POINTS[_current.site])
	elif verb in ["two_cups","tickle","pollen","cross","look","berry","pond","quiet","lamp","roost","dusk","brush","paint","rest","watch","case","mouse"]:
		_examine(verb)
	elif verb == "lift":
		# A second, distinct press protects an established bed.
		_examine("lift")
	else:
		_commit(verb,_current.site,_current.value)
		which = 0

func _examine(verb: String) -> void:
	mode = verb
	_actor = _current.value if verb in ["brush","paint","watch"] else ""
	_time = 0.0
	_marks.clear()
	_cursor = 0
	_pattern = record.state.paint.duplicate()
	if verb in HOMES.MODES:
		cottage.enter(verb,_current.site)
	if verb == "mouse":
		hedge.begin(record.state)
	if verb == "pond":
		twilight.wait_here()
	_view = opening.gameplay_camera.global_transform
	_near = opening.sequence_camera.near
	_mouse = Input.mouse_mode
	route.moss._lock(true)
	if verb in oak.SCENES:
		oak.play.begin(verb)
	if verb in rain.STOPS.SCENES:
		rain.play.begin(verb,_current.site,_current.value)
	if verb in ferry.STOPS.SCENES:
		ferry.play.begin(verb,_current.site,_current.value)
	if verb in colours.SCENES:
		colours.play.begin(verb,_current.value)
	if verb in river.STOPS.SCENES:
		river.scene.begin(river,verb,_current.value)
	if verb in ["draft","wren"]:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if verb in ["paint","brush","tickle"]:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		pen.start(verb)
	if verb == "case":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		page.browse()
	if verb in ["paint","brush","case","berry","quiet","lamp","roost","dusk","mouse","two_cups","resource","draft","relocate","welcome","visit_home","satchel","wren"]:
		_body_visible = day.garden.hands._pivot.visible
		day.garden.hands._pivot.hide()
	if verb in ["tickle","pollen","cross"]:
		_gentle = 0
		_success = false
		_touching = REACH.new()
		_touching.active = false
		opening.player_skeleton().add_child(_touching)
		_touching.begin(self,beds[_target],verb != "tickle")
	_dirty = true
	_until = 0.0
	card.clear()
	card.show()

func _leave() -> void:
	if mode == "":
		return
	if mode == "meal":
		breakfast._finish("")
		return
	if mode == "tend":
		ferry.lift.finish()
		work.finish()
		cottage.hands_free()
		if _current.verb == "lift_board":
			river.carry.stow()
			river.storm.item_node().visible = record.state.river.board < 0
		mode = ""
		card.clear()
		_dirty = true
		which = 0
		return
	if mode in oak.SCENES:
		oak.play.finish()
	if mode in rain.STOPS.SCENES:
		rain.play.finish()
	if mode in ferry.STOPS.SCENES:
		ferry.play.finish()
	if mode in colours.SCENES:
		colours.play.finish()
	if mode in river.STOPS.SCENES:
		river.scene.finish()
	if mode == "sew_pocket":
		stitch.finish()
		opening._enable_runner()
	if mode in HOMES.MODES:
		cottage.leave()
	if mode == "case":
		page.close()
	if mode == "mouse":
		hedge.leave(record.state)
	if mode in ["paint","brush","case","berry","quiet","lamp","roost","dusk","mouse","two_cups","resource","draft","relocate","welcome","visit_home","satchel","wren"]:
		day.garden.hands._pivot.visible = _body_visible
	if is_instance_valid(_touching):
		_touching.finish()
		_touching = null
	mode = ""
	_actor = ""
	pen.stop()
	card.clear()
	Input.mouse_mode = _mouse
	opening.sequence_camera.near = _near
	route.moss._lock(false)
	_dirty = true
	which = 0

func _colour(value: int) -> void:
	if mode == "paint":
		pen.ink = value

func _touch(index: int) -> void:
	if mode in rain.STOPS.SCENES and not opening._is_paused() and not day.away:
		rain.play.touch(index)
		return
	if mode in ferry.STOPS.SCENES and not opening._is_paused() and not day.away:
		ferry.play.touch(index)
		return
	if mode in colours.SCENES and not opening._is_paused() and not day.away:
		colours.play.touch(index)
		return
	if mode == "find_acorn" and not opening._is_paused() and not day.away:
		oak.play.choose(index)
		return
	if _time < .37 or mode not in ["brush","paint","tickle"] or opening._is_paused() or day.away:
		return
	if mode == "tickle":
		if index in [0,1,2] and _touching.poke(index):
			_strike = index
		return
	var total := 12 if mode == "paint" else 5
	if index < 0 or index >= total:
		return
	_marks[index] = true
	_cursor = (index+1) % total
	for i in total:
		if not _marks.has(_cursor):
			break
		_cursor = (_cursor+1) % total
	if mode == "paint":
		_pattern[index] = pen.ink
		guests.respond("butterfly","paint")
	else:
		guests.respond("bee","brush")
		var places := guests.brush_sites()
		if index < places.size():
			dew.puff(to_local(places[index]),Color("f8c452"),.65)
		sound.cue("brush","cup",index,guests.point("bee"))
		if _marks.size() == 5:
			_commit("brush")
			_leave()

func _tickled_spot() -> void:
	var bed := beds[_target]
	var plant: Dictionary = record.state.beds[_target]
	var spot := _strike
	_strike = -1
	if spot < 0:
		return
	_gentle += 1
	_cursor = mini(2,spot+1)
	# A stroke under the leaf is enough. Repeated petal touches work too.
	if spot == 2 or _gentle >= 3 or _success:
		if not _success:
			_success = _commit("tickle",_target)
		else:
			bed.respond_at("tickle",spot)
			sound.cue("tickle",B.MODELS[B.gene(plant.code,0)],plant.tag,bed.position+bed.bloom_point())
		if _success:
			dew.shower(bed.position + bed.bloom_point(),_touching._rest.origin + Vector3.UP*.785)
			_touching.delight()
			_marks = {0:true,1:true,2:true}
			_cursor = 0
	else:
		bed.respond_at("brush",spot)
		sound.cue("rustle",B.MODELS[B.gene(plant.code,0)],plant.tag,bed.position+bed.bloom_point())
		_brief = "That little leaf moved." if spot == 0 else "What about underneath?"
		_until = 2.4

func _close_up(delta: float) -> void:
	_time += delta
	var lens: Camera3D = opening.sequence_camera
	var fov := 41.0
	var point := PROPS.MILL + Vector3.UP*.69
	var eye := point + Vector3(-1.22,.63,2.45)
	if mode in river.STOPS.SCENES:
		var shot := river.scene.pose(delta)
		if river.scene.done:
			_leave()
			return
		eye = shot.eye
		point = shot.aim
		fov = shot.fov
	elif mode in rain.STOPS.SCENES:
		var shot := rain.play.shot(delta)
		if rain.play.done:
			_leave()
			return
		eye = shot.eye
		point = shot.aim
		fov = shot.fov
	elif mode in ferry.STOPS.SCENES:
		var shot := ferry.play.shot(delta)
		if ferry.play.done:
			_leave()
			return
		eye = shot.eye
		point = shot.aim
		fov = shot.fov
	elif mode in colours.SCENES:
		var shot := colours.play.shot(delta)
		if colours.play.done:
			_leave()
			return
		eye = shot.eye
		point = shot.aim
		fov = shot.fov
	elif mode in oak.SCENES:
		var shot := oak.play.shot(delta)
		if oak.play.done:
			_leave()
			return
		eye = shot.eye
		point = shot.aim
		fov = shot.fov
	elif mode in ["tickle","pollen","cross"]:
		if _touching.play(delta):
			if mode == "tickle":
				_tickled_spot()
			else:
				_success = _commit(mode,_target,_current.value)
		if mode != "tickle" and _time > 1.19:
			_leave()
			return
		var shot := _touching.camera()
		point = shot.aim
		eye = shot.eye
		fov = shot.fov
	elif mode == "sew_pocket":
		opening.adaptive_actor.stage_walk(.0,delta)
		if stitch.advance(delta):
			_commit(mode,_current.site)
		if stitch.done():
			_leave()
			return
		var frame := stitch.shot()
		eye = frame.eye
		point = frame.aim
		fov = frame.fov
	elif mode in HOMES.MODES:
		var frame := cottage.shot(mode,_current.site)
		eye = frame.eye
		point = frame.aim
		fov = frame.fov
	elif mode == "case":
		var frame := cabinet.camera_anchor()
		eye = PROPS.CASE_POS + frame.origin + frame.basis.x*.58 + frame.basis.z*.16
		point = eye - frame.basis.z*1.72 + Vector3.UP*.086
		fov = 42.0
	elif mode == "two_cups":
		if not tea.active():
			_leave()
			return
		var frame := tea.shot()
		eye = frame.eye
		point = frame.aim
		fov = frame.fov
	elif mode == "mouse":
		hedge.tick(record.state)
		var frame := hedge.shot()
		eye = frame.eye
		point = frame.aim
		fov = frame.fov
	elif mode == "pond":
		var frame := twilight.shot()
		eye = frame.eye
		point = frame.aim
		fov = frame.fov
	elif mode in ["quiet","lamp","roost"]:
		var frame := twilight.framing(mode)
		eye = frame.eye
		point = frame.aim
		fov = frame.fov
	elif mode == "berry":
		var frame := nursery.frame(record.state)
		eye = frame.eye
		point = frame.aim
		fov = frame.fov
	elif _actor != "":
		point = guests.point(_actor)
		if not point.is_finite():
			_leave()
			return
		match _actor:
			"bee":
				eye = point+Vector3(.32,1.15,1.87)
				point += Vector3(0,.32,.03)
				fov = 36.0
			"butterfly","moth":
				eye = point+Vector3(0,.22,2.8)
				point += Vector3(0,-.09,0)
				fov = 39.0
			"snail":
				eye = point+Vector3(.82,.88,1.94)
				point += Vector3(0,.25,0)
	elif _target >= 0:
		var bud := beds[_target]
		point = bud.position + bud.bloom_point()
		var side: Vector3 = route.traversal.local_feet - bud.position
		side.y = 0
		if side.length_squared() < 0.04:
			side = Vector3.FORWARD
		eye = point + side.normalized().rotated(Vector3.UP,1.62) * 1.72 + Vector3.UP*.73
		point.y -= .18
	elif zone.begins_with("table"):
		point = PROPS.TABLE + Vector3.UP*.54
		eye = point+Vector3(1.21,1.13,1.56)
	elif zone.begins_with("view"):
		point = LAND.field_view()
		eye = LAND.field_seat().origin + Vector3(.4,1.24,.48)
	if mode in ["pond","quiet"] and _time > .45:
		var memory := twilight.witness(record.state,mode)
		if memory != "":
			_commit(memory)
	if mode == "dusk" and zone.begins_with("pond"):
		var scene := twilight.shot()
		eye = scene.eye
		point = scene.aim
		fov = scene.fov
	elif mode == "dusk" and (zone.begins_with("sluice") or zone.begins_with("still")):
		var scene := twilight.framing("quiet")
		eye = scene.eye
		point = scene.aim
		fov = scene.fov
	var t := smoothstep(0.0,.42,_time)
	var close := Transform3D(Basis.looking_at(point-eye,Vector3.UP),to_global(eye))
	lens.global_transform = _view.interpolate_with(close,t)
	lens.near = .035
	lens.fov = lerpf(opening.gameplay_camera.fov,fov,t)
	if not lens.current:
		lens.make_current()
	if mode == "draft":
		cottage.plans.step(delta)
		return
	if mode == "case":
		page.step(delta)
		return
	var title := ""
	var text: String = _current.words
	if mode in river.STOPS.SCENES:
		var words := river.scene.words()
		title = words.label
		text = words.text
	elif mode in oak.SCENES:
		var words := oak.play.words(delta,lens)
		title = words.label
		text = words.text
	elif mode in rain.STOPS.SCENES:
		var words := rain.play.words(delta,lens)
		title = words.label
		text = words.text
	elif mode in ferry.STOPS.SCENES:
		var words := ferry.play.words(delta,lens)
		title = words.label
		text = words.text
	elif mode in colours.SCENES:
		var words := colours.play.words(delta,lens)
		title = words.label
		text = words.text
	elif mode in ["brush","paint"]:
		var sites: Array = guests.brush_sites() if mode == "brush" else guests.paint_sites()
		pen.project(delta,lens,sites,_cursor,_marks)
		if mode == "paint":
			title = "Fly free" if _marks.size() >= 3 else "Dab a spot"
			text = "Three little spots. I can keep painting or let her fly." if _marks.size() >= 3 \
				else "Pick a colour above. Touch her wings or dab the next spot."
		else:
			title = "Soft stroke"
			text = "A gentle sweep through the gold.  %d / 5" % _marks.size()
	elif mode == "tickle":
		var marks: Array = []
		var bud := beds[_target]
		for local: Vector3 in bud.tickle_sites():
			marks.append(bud.to_global(local))
		# Present the lower face only once the top has lifted.
		if _cursor < 2 and marks.size() > 2:
			marks.resize(2)
		var hidden := _marks.duplicate()
		if _cursor == 2:
			hidden[1] = true
		pen.project(delta,lens,marks,_cursor,hidden)
		title = ["Brush a petal","Lift a leaf","Tickle below"][_cursor] if not _success else "Tickle again"
		text = _brief if _until > 0 else "" if _success else "Just the lightest touch…"
	elif mode == "sew_pocket":
		text = _brief if _until > 0 else "In… and out. One more."
	elif mode in HOMES.MODES:
		var about := cottage.words(mode,record.state)
		title = about.label
		text = about.text
	elif mode == "two_cups":
		text = _brief if _until > 0 else tea.line()
	elif mode == "mouse":
		title = hedge.prompt(record.state)
		text = _brief if _until > 0 else hedge.tip(record.state)
	elif mode == "pond":
		title = "" if twilight.frog.busy() else "Tap the leaf"
		text = "All those little rings." if twilight.frog.phase() in [3,4] else "He’s watching me, too."
		if _until > 0:
			text = _brief
	elif mode == "dusk":
		title = "Stay till dusk" if _can_wait() else ""
		text = "Time will pass here, all the way to evening. Stay?" if title != "" else "I can come back when everyone’s ready."
	elif mode == "quiet":
		text = _brief if _until > 0 else TWILIGHT.hint(record.state)
	elif mode == "lamp":
		text = "Just the path is bright now." if record.state.evening.shaded else "She turns back at the light."
	elif mode == "roost":
		text = "They’ve gone out for the evening." if G.E.night(record.state) else "Two folded wings among the ferns."
	elif mode == "berry":
		for entry: Dictionary in OFFERS.berry(record.state):
			if entry.verb == "berry":
				text = entry.words
	elif mode in ["pollen","cross"]:
		if _success or _until > 0:
			text = _brief
	elif mode == "lift":
		title = "Lift it"
	var back := "Step back"
	if mode == "ride_reed":
		back = "Back to my bank" if ferry.play.saved else "Stay here"
		if ferry.play.ride.docked():
			back = "Step ashore"
	if mode in rain.STOPS.SCENES and rain.play.saved and rain.play.stage==2 and mode in rain.play.NEAR:
		back = "Back to the path"
	if mode in river.STOPS.SCENES:
		if river.scene.settled:
			back = "Back to the path"
		elif mode == "rill_look":
			back = "Back to the path"
	card.ask(delta,StringName(mode+"_near"),title,back,text)

func _note(id: String, title: String, words: String, point: Vector3, radius := 1.42) -> Dictionary:
	return {"id":"glen_"+id,"title":title,"words":words,"point":point,"radius":radius,"urgent":false}

func thoughts() -> Array:
	if not _active:
		return []
	var d := record.state
	var thoughts_here := breakfast.thoughts()
	if not d.seen:
		thoughts_here.append(_note("path","East of Sunrise","I can hear a bee beyond the eastern path.",GATE))
		return thoughts_here
	thoughts_here.append_array(oak.notes(d,false))
	thoughts_here.append_array(rain.STOPS.notes(self,d,false))
	thoughts_here.append_array(ferry.STOPS.notes(self,d,false))
	thoughts_here.append_array(colours.notes(d,false))
	if route.traversal.local_feet.x >= 65.1:
		thoughts_here.append_array(river.notes(d,false))
	thoughts_here.append_array(cottage.notes(d,route.traversal.local_feet,false))
	if d.nest.met >= 0 and G.NEST.ready(d):
		thoughts_here.append(_note("mouse","A folded leaf","I wonder if she’s been back to the seed case.",HEDGE.PLACE))
	if d.tickled < 0:
		thoughts_here.append(_note("daisy","A sleepy petal","I might tickle the wild daisy by the roots.",POINTS[6]))
	if d.brush != "":
		for i in G.WILD:
			if not G.cross_choices(d,i).is_empty():
				thoughts_here.append(_note("cross","A flower of my own","I’ll try my %s pollen here." % G.title(d,d.brush),POINTS[i]))
				break
	for i in G.WILD:
		if G.thirsty(d.beds[i]):
			thoughts_here.append(_note("drop","A small drink","My %s can wait for a sip." % G.title(d,d.beds[i].code),POINTS[i]))
			break
	if d.habitat.learned:
		if G.H.ripe(d):
			thoughts_here.append(_note("berry","A ripe strawberry","I could make a warm bun for a friend.",NURSERY.BERRY))
		elif d.habitat.blocked >= 0 and not d.habitat.berry.raised and d.habitat.berry.fed < 0:
			thoughts_here.append(_note("berry","At the rail","Why does she turn round at the very last flower?",NURSERY.BERRY))
	if d.restoration >= 2:
		thoughts_here.append_array(TWILIGHT.notes(self,d))
		if route.traversal.local_feet.x < 65.1:
			thoughts_here.append_array(river.notes(d,false))
	if d.restoration < 3:
		thoughts_here.append(_note("wheel","The little wheel",OFFERS.mill_words(d),PROPS.MILL))
	else:
		thoughts_here.append(_note("pool","Across the pool","I can go round the far bank and listen.",LAND.field_seat().origin))
	return thoughts_here

func pins() -> Array:
	if not _active or not record.state.seen:
		return []
	var d := record.state
	var known := [_note("path","Bumblecup Glen","East of Sunrise, under the clover.",GATE),
		_note("seeds","My seeds","The seed case is under the far bank.",PROPS.CASE_POS),
		_note("table","The tea table","There’s a second cup for a friend.",PROPS.TABLE),
		_note("wheel","The little wheel",OFFERS.mill_words(d),PROPS.MILL)]
	known.append_array(cottage.notes(d,route.traversal.local_feet,true))
	known.append_array(river.notes(d,true))
	known.append_array(oak.notes(d,true))
	known.append_array(colours.notes(d,true))
	known.append_array(ferry.STOPS.notes(self,d,true))
	known.append_array(rain.STOPS.notes(self,d,true))
	if d.habitat.learned:
		known.append(_note("berry","Strawberry","There’s a little rail beside the blossom.",NURSERY.BERRY))
	if d.tickled >= 0:
		known.append(_note("daisy","The wild daisy","I know where it tickles.",POINTS[6]))
	if d.restoration >= 2:
		known.append(_note("pool","Across the pool","I can walk along the north bank.",LAND.field_seat().origin))
	if d.nest.met >= 0 and hedge.visible:
		known.append(_note("mouse","The cinnamon mouse","Little husks beside a folded leaf.",HEDGE.PLACE))
	if d.evening.found >= 0:
		known.append(_note("still","Two evening pools","A small stream comes down under the lamp.",TWILIGHT.POOLS.diverter()))
		known.append(_note("frog","A leaf above the pool","A little frog lives up the hill.",TWILIGHT.POOLS.view()))
	if d.evening.roost >= 0:
		known.append(_note("spore","My moonfern","I planted a spore beside the stream.",TWILIGHT.POOLS.moonfern()))
	for who: String in d.sighted:
		var point := guests.point(who)
		if point.is_finite():
			point.y = 2.2
			known.append(_note(who,NAMES[who],"We’ve met here before.",point))
	return known

func pigments() -> Array:
	return G.DYES.learned(record.state) if _active else []

func has_oak_stitch() -> bool:
	return _active and record.state.hazel.opened >= 0

func keepsakes() -> Array:
	var found := []
	if not _active or not record.state.seen:
		return found
	var d := record.state
	for key: String in G.KEPT.KEYS:
		if not d.memories.has(key):
			continue
		var memory: Dictionary = d.memories[key]
		var line: String = memory.line
		var slip := {"id":"glen_kept_"+key,"day":int(memory.day),"code":key+":"+line}
		match key:
			"flower":
				slip.code = line
				slip.title = G.title(d,line)
				slip.words = "I held my breath all the way from one flower to the next."
				slip.point = PROPS.CASE_POS
			"wing":
				slip.title = "Two at dusk"
				slip.words = "I thought it was her reflection. Then they turned different ways."
				slip.point = TWILIGHT.POOLS.still_view()
			"jam":
				slip.title = "Strawberry crumbs"
				slip.words = "The whole glen smells like warm buns. I kept the little paper."
				slip.point = PROPS.TABLE
			"cups":
				slip.title = "Two little rings"
				slip.words = "The postman’s cup is smaller. They always finish together."
				slip.point = PROPS.TABLE
			"mouse":
				slip.title = "A fold in a leaf"
				slip.words = "It took me ages to untie that blade of grass. How did she do it?"
				slip.point = HEDGE.PLACE
			_:
				continue
		found.append(slip)
	found.append_array(river.STOPS.pages(d))
	found.append_array(oak.pages(d))
	found.append_array(colours.pages(d))
	found.append_array(ferry.STOPS.pages(d))
	found.append_array(rain.STOPS.pages(d))
	found.sort_custom(func(a: Dictionary,b: Dictionary):return a.day < b.day if a.day != b.day else a.id < b.id)
	return found

func draw_keepsake(paper: Control, code: String, box: Rect2) -> void:
	if code.begins_with("rain:"):
		rain.STOPS.INK.draw_keepsake(paper,code,box)
		return
	if code.begins_with("ferry:"):
		ferry.STOPS.INK.draw_keepsake(paper,code,box)
		return
	if code.begins_with("swatch:"):
		SWATCH_INK.draw_keepsake(paper,code,box)
		return
	if code.begins_with("hazel:"):
		OAK_INK.draw_keepsake(paper,code,box)
		return
	ARTBOOK.draw_keepsake(paper,code,box)

func _can_wait() -> bool:
	var trip: Object = opening.trip
	return trip.has_method("can_rest_today") and trip.has_method("rest_today") and trip.can_rest_today(day,G.E.DUSK)

func _wait_for_dusk() -> void:
	# End the camera interaction before asking the adventure for the
	# time change. It alone owns care, pending commands and clock saves.
	_leave()
	var prior: int = record.state.minute
	if not _can_wait() or not flush() or not opening.trip.rest_today(day,G.E.DUSK):
		_brief = "I can try again once the rounds are done."
		_until = 2.8
		return
	var target := int(prior / G.DAY)*G.DAY+roundi(G.E.DUSK*60.0)
	if not flush() or record.state.minute != target:
		_brief = "I need to check my book before I go any further."
	else:
		_brief = "There’s the first evening star."
	_until = 3.2
	_dirty = true
