extends "res://tests/sandboxed_test.gd"
## Fast, scene-free checks of the maple spur and the marks that invite a look.
## The walking controller and the held-camera performance have separate tests.

const G := preload("res://features/hollow/glen/garden.gd")
const MAP := preload("res://features/hollow/glen/land/reach_map.gd")
const ROUTE := preload("res://features/hollow/glen/land/reach_signs.gd")
const WAY := preload("res://features/hollow/glen/copselane/way.gd")
const TURN := preload("res://features/hollow/glen/copselane/turn.gd")
const NOOK := preload("res://features/hollow/glen/copselane/nook.gd")
const NOSE := preload("res://features/hollow/glen/copselane/nose.gd")
const SCENT := preload("res://features/hollow/glen/copselane/scent.gd")
const MARKS := preload("res://features/hollow/glen/rain/marks.gd")

var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		push_error(detail)
	return ok

func _east() -> Dictionary:
	var d := G.new_garden(480)
	G.apply(d,"arrive")
	for action: String in ["tickle","mend","brush","mend","reach_stream"]:
		if not _check(not G.apply(d,action,6 if action=="tickle" else -1).is_empty(),"Prepare " + action):
			return {}
	for action: String in ["meet_cress","grow_crossing","reach_east"]:
		if not _check(not G.apply(d,action,-1,"1111" if action=="grow_crossing" else "").is_empty(),
				"Cross " + action):
			return {}
	return d

## The old distance field, before the small spur was added.
func _old_distance(p: Vector2) -> float:
	var d := INF
	for path: Array in [MAP.WEST,MAP.NORTH,MAP.EAST_N,MAP.EAST_0,MAP.EAST_S,MAP.VIEW_W,MAP.VIEW_E]:
		d = minf(d,p.distance_to(MAP.nearest(p,path)))
	if p.x>=96.0 and p.y>=MAP.RAIN_Z_MIN-2.0 and p.y<=MAP.RAIN_Z_MAX+2.0:
		for path: Array in [MAP.RAIN_NORTH,MAP.RAIN_SOUTH,MAP.RAIN_BYPASS]:
			d = minf(d,p.distance_to(MAP.nearest(p,path)))
	for i in MAP.BRIDGE_Z.size():
		var z := float(MAP.BRIDGE_Z[i])
		var x := MAP.stream_x(z)
		var q := Vector2(clampf(p.x,x-2.2,x+2.2),z)
		d = minf(d,p.distance_to(q))
		var west: Vector2 = MAP.WEST[-1] if i==0 else MAP.NORTH[-1]
		var east: Vector2 = MAP.EAST_N[0] if i==0 else MAP.EAST_N[1]
		d = minf(d,MAP._segment_distance(p,west,Vector2(x-2.2,z)))
		d = minf(d,MAP._segment_distance(p,Vector2(x+2.2,z),east))
	return d

## Match the floor collider's two triangles, not only the analytic terrain.
func _collision_y(p: Vector2) -> float:
	var x0 := 65.30
	var z0 := -47.45
	var dx := (MAP.RAIN_X_MAX+0.25-x0)/121.0
	var dz := (-25.55-z0)/54.0
	var ix := floorf((p.x-x0)/dx)
	var iz := floorf((p.y-z0)/dz)
	var a := Vector2(x0+ix*dx,z0+iz*dz)
	var u := (p.x-a.x)/dx
	var v := (p.y-a.y)/dz
	var h0 := MAP.floor_y(a)
	var h1 := MAP.floor_y(a+Vector2(dx,0))
	var h2 := MAP.floor_y(a+Vector2(0,dz))
	var h3 := MAP.floor_y(a+Vector2(dx,dz))
	if u+v<=1.0:
		return h0*(1.0-u-v)+h1*u+h2*v
	return h3*(u+v-1.0)+h2*(1.0-u)+h1*(1.0-v)

func _ground_checks() -> void:
	var path: Array = MAP.MAPLE_SPUR.duplicate()
	path.append(WAY.END)
	for i in path.size()-1:
		var a: Vector2 = path[i]
		var b: Vector2 = path[i+1]
		for j in 17:
			var p := a.lerp(b,float(j)/16.0)
			var turf := MAP.turf_height(p)
			# This part of the eastern floor lies outside the stream, plots and rain shelf.
			var original := MAP.GROUND.render_height(p.x,p.y) \
				+ 0.15*sin(p.x*0.68)*cos(p.y*0.51) + 0.09*cos(p.y*0.83+p.x*0.23)+0.025
			_check(absf(turf-original)<0.0001,"The old terrain shape is unchanged")
			_check(absf(MAP.turf_height(p,_old_distance(p))-turf)<0.0001,"Wear does not change height")
			var point := MAP.position_on(p)
			_check(absf(point.y-turf-0.033)<0.0001,"Spur waypoint meets the floor")
			_check(absf(_collision_y(p)-MAP.floor_y(p))<0.006,"Floor triangles follow the spur")
			_check(MAP.contains(point,true,false,false) and ROUTE._endpoint_clear(p,false,false),
				"The spur stays on the clear eastern bank")
			var next := a.lerp(b,minf(1.0,float(j+1)/16.0))
			_check(absf(MAP.floor_y(next)-MAP.floor_y(p)) <= maxf(0.001,0.15*p.distance_to(next)),
				"The spur has a gentle grade")
			_check(MAP.trail_distance(p)<=_old_distance(p)+0.0001,"Old trail wear is preserved")
	for p: Vector2 in [Vector2(92,-42),Vector2(100,-40),Vector2(96,-44),Vector2(96,-35)]:
		_check(absf(MAP.trail_distance(p)-_old_distance(p))<0.0001,"Unrelated trails are unchanged")
	var bend: Vector2 = MAP.MAPLE_SPUR[2]
	_check(_old_distance(bend)>0.65 and MAP.trail_distance(bend)<=0.181,
		"The new bend is visibly worn while the old route stays intact")

func _walk(a: Vector3, b: Vector3, timber: bool, living: bool) -> void:
	var route := ROUTE.points(a,b,true,timber,living)
	if not _check(not route.is_empty() and route[-1].distance_to(b)<0.001,"Route reaches the requested end"):
		return
	var prev := a
	for point: Vector3 in route:
		var axz := Vector2(prev.x,prev.z)
		var bxz := Vector2(point.x,point.z)
		var count := maxi(1,ceili(axz.distance_to(bxz)/0.12))
		for j in count+1:
			var q := axz.lerp(bxz,float(j)/count)
			var foot := MAP.position_on(q,timber,living)
			_check(MAP.contains(foot,true,timber,living) and ROUTE._endpoint_clear(q,timber,living),
				"Walking and returning stay on the clear floor")
		prev = point

func _visible_faces() -> void:
	for side in 2:
		var sign_x := 1.0 if side==0 else -1.0
		var eye := Vector3(sign_x*1.13,0.61,-0.808)
		var visible := 0
		for j in 24:
			var a := TAU*float(j)/24.0
			var p := TURN._blade(side,a,0.62)
			if TURN._normal(side,a,0.62).dot(eye-p)>0.0:
				visible += 1
		_check(visible>=16,"The near view can see the leaf's upper face")
		var bed := TURN._cx(side)
		var cheek_angle := 0.38 if side==0 else PI-0.38
		var cheek: Vector3 = NOSE._cheek(0.375,cheek_angle) + Vector3(bed,0,0)
		_check(NOSE._cheek_normal(0.375,cheek_angle).dot((eye-cheek).normalized())>0.25,
			"The matching cheek and eye face the close view")

func _marks(d: Dictionary) -> void:
	var foot := WAY.point()
	var original := d.duplicate(true)
	_check(not SCENT.seen(d) and not SCENT.awake(d),"The daytime approach starts unseen")
	for i in 9:
		var p := Vector2(97.1,-41.4).lerp(Vector2(96,-38.63),float(i)/8.0)
		var feet := MAP.position_on(p)
		_check(MARKS.discover(d,feet)==-1,"Walking does not discover the leaf hollow")
		MARKS.nearest(d,feet)
	_check(WAY.nearby(d,foot) and MARKS.nearest(d,foot)==WAY.KEY,"A real look is offered at the step")
	var offers := WAY.offer(d)
	_check(offers.size()==1 and offers[0].verb==WAY.PEEK and offers[0].value[1]==false,"Daytime look is available")
	_check(not WAY.nearby(d,foot+Vector3.UP*0.8) and not WAY.nearby(d,foot+Vector3.RIGHT*2.0),
		"The look cannot be offered from a distant or elevated mark")
	_check(d==original and not SCENT.seen(d),"Walking and listing offers do not create a memory")
	var occupied := d.duplicate(true)
	occupied.house.carry = true
	_check(not WAY.nearby(occupied,foot) and WAY.offer(occupied).is_empty(),"Hands must be free")
	_check(not G.apply(d,"maple_look").is_empty() and SCENT.seen(d),"The committed examination records the look")
	_check(G.apply(d,"maple_look").is_empty() and SCENT.first(d).is_empty(),"A repeat look cannot grant a scent")
	_check(G.advance(d,1080) and SCENT.awake(d),"The visitor wakes at dusk")
	offers = WAY.offer(d)
	_check(offers.size()==1 and offers[0].value[1]==true,"Dusk offers a real examination")
	_check(not G.apply(d,"maple_scent",WAY.side(d),"0000").is_empty() and SCENT.today(d),"A completed sniff records the scent")
	_night_to_day(d.duplicate(true))
	_check(G.advance(d,1440+480) and not SCENT.awake(d) and not SCENT.today(d),"The morning return is quiet")
	_check(WAY.nearby(d,foot) and MARKS.discover(d,foot)==-1 and SCENT.seen(d),"The return walk retains the look")

func _night_to_day(d: Dictionary) -> void:
	var foot := WAY.point()
	var room := NOOK.new()
	root.add_child(room)
	_check(G.advance(d,1439),"Late walk on the first evening")
	for i in 52:
		room.advance(.04,d,foot)
	var bed := room.hiding
	_check(room.hedgehog.visible and room._shelter>.98 and room._last_show>.1,"The nose is up just before midnight")
	_check(G.advance(d,1440) and not SCENT.awake(d),"Midnight closes the evening")
	for i in 9:
		room.advance(.04,d,foot)
		_check(room.hiding==bed and room.hedgehog.visible and not room.waking,
			"The same leaf settles over the little one before hiding")
	for i in 22:
		room.advance(.04,d,foot)
	_check(not room.hedgehog.visible and room._shelter==.0 and room.hiding==WAY.side(d)
		and room._last_show==.0 and not room.visit,"Soft ground again on the new day")
	room.free()

func _run() -> void:
	var start := Time.get_ticks_usec()
	_ground_checks()
	var a := MAP.position_on(Vector2(100,-41.6))
	var b := WAY.point()
	_check(ROUTE.points(a,b,false,true,true).is_empty(),"A closed lip remains closed")
	_walk(a,b,false,false)
	_walk(b,a,false,false)
	_walk(a,b,true,false)
	_walk(b,a,false,true)
	var spur: Array = MAP.MAPLE_SPUR.duplicate()
	spur.append(WAY.END)
	for i in spur.size()-1:
		var u := MAP.position_on(spur[i])
		var v := MAP.position_on(spur[i+1])
		_walk(u,v,false,false)
		_walk(v,u,false,false)
	_visible_faces()
	var d := _east()
	if not d.is_empty():
		_marks(d)
	print("Maple track ",checks," checks, ",failures," failures, ",(Time.get_ticks_usec()-start)*0.001," ms")
	quit(1 if failures else 0)
