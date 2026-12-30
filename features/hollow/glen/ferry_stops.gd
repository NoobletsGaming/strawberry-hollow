extends RefCounted
## Only the approaches Chibi has seen can appear in her list of places.
## The crossing is entirely optional. A cutting can go home on foot.
const O := preload("res://features/hollow/glen/offers.gd")
const G := O.G
const F := G.FERRY
const NURSERY := preload("res://features/hollow/glen/blooms/cutting_nursery.gd")
const LANE := preload("res://features/hollow/glen/land/raft_lane.gd")
const INK := preload("res://features/hollow/glen/blooms/ferry_ink.gd")
const SIGNS := ["reed_east","reed_west","reed_cups"]
const SCENES := ["tend_cups","load_pots","land_pots","trim_flag","untie_boat","follow_boat","meet_blue","unfold_seed","ride_reed"]
const TITLES := ["The nursery landing","The homeward landing","A garden in a nutshell"]
const SEAT := 2

static func point(key: String) -> Vector3:
	if key == SIGNS[SEAT]:
		return NURSERY.route_frame()*Vector3(0,.08,.0)
	return LANE.shore_pose(SIGNS.find(key)).origin

static func mark(index: int) -> Vector3:
	if index == SEAT:
		var p := NURSERY.route_frame()*Vector3(0,.0,.94)
		return LANE.MAP.position_on(Vector2(p.x,p.z))
	return LANE.shore_pose(index).origin

static func nearest(d: Dictionary, feet: Vector3) -> String:
	if d.river.east < 0 or feet.x < 79.0:
		return ""
	if feet.distance_to(point(SIGNS[SEAT])) < 1.64:
		return SIGNS[SEAT]
	for side in 2:
		if feet.distance_to(mark(side)) < 1.04:
			return SIGNS[side]
	return ""

static func notice(glen: Node3D, d: Dictionary, feet: Vector3) -> void:
	if d.river.east < 0 or feet.x < 78.5:
		return
	if d.ferry.found < 0 and feet.distance_to(point(SIGNS[SEAT])) < 2.72:
		glen._commit("find_cups")
		return
	for side in 2:
		if d.ferry.posts[side] < 0 and feet.distance_to(mark(side)) < 1.98:
			glen._commit("find_post",side)
			return

static func guide_free(d: Dictionary) -> bool:
	return F.free_arms(d) and not F.carrying(d)

static func advice(d: Dictionary, emblem: int) -> String:
	var f: Dictionary = d.ferry
	if not F.waiting(d).is_empty():
		return "There’s a seed tucked under the fold at the bow."
	if f.aboard.size() < 2:
		return "Two different flowers might share a little pollen."
	var a: String = f.aboard[0].code
	var b: String = f.aboard[1].code
	var line := F.inherited([a,b],emblem)
	if line == "":
		return "They share that trait. Another stitch might give me a seed."
	if d.lines.has(line):
		return "I’ve tucked that seed in my book already."
	return "A little of the second flower. I wonder if it’ll take."

static func can_ride(d: Dictionary, side: int) -> bool:
	return side in [F.EAST,F.WEST] and d.ferry.posts[F.EAST]>=0 and d.ferry.posts[side]>=0 \
		and F.at(d,side) and F.free_arms(d) and d.ferry.tray.is_empty()

static func entries(d: Dictionary, key: String) -> Array:
	var options := []
	var side := SIGNS.find(key)
	var f: Dictionary = d.ferry
	if side == SEAT:
		if f.found >= 0:
			O.add(options,"tend_cups","Tend the nursery","I can start a cutting here or take one home.")
		return options
	if side < 0 or f.posts[side] < 0:
		return options
	var full: bool = not f.aboard.is_empty()
	var cargo: int = f.aboard.size()
	var tray: int = f.tray.size()
	if F.moving(d):
		O.add(options,"follow_boat","Follow the wake","I can watch from here.",side)
	elif f.side != side:
		if not full and f.posts[F.EAST] >= 0:
			O.add(options,"untie_boat","Call the boat","One tug on the line should bring it back.",side)
		else:
			O.add(options,"follow_boat","Look across","I can see the reed on the other side.",side)
	else:
		var line := F.waiting(d)
		if line != "":
			O.add(options,"unfold_seed","Unfold the leaf","There’s something shining at the bow.",side,line)
		var can_visit: bool = f.first >= 0 and d.minute >= f.first+F.DRIFT and guide_free(d)
		if can_visit and f.flight < 0:
			O.add(options,"meet_blue","Offer a hand","Those blue wings! I’ll hold still.",side)
		if tray > 0 and tray+cargo <= F.MAX_POTS:
			O.add(options,"load_pots","Nest the pots" if tray > 1 else "Nest the pot",
				"There’s room for two. I can tie them to the reeds.",side)
		var arrived: bool = f.cast >= 0 and f.first >= 0
		var can_lift := full and F.free_arms(d) and tray+cargo <= F.MAX_POTS
		if can_lift and arrived:
			O.add(options,"land_pots","Lift the flowers","I can carry them back to my garden.",side)
		if full:
			O.add(options,"untie_boat","Cast off",advice(d,f.emblem),side)
		O.add(options,"trim_flag","Stitch a flag","A wave, an acorn or a flower. Each tells the wind what to carry.",side)
		if can_lift and not arrived:
			O.add(options,"land_pots","Lift the flowers","I could just carry them the whole way.",side)
		if not full:
			O.add(options,"untie_boat","Send it across","There’s a little line to call it back.",side)
		if can_ride(d,side):
			O.add(options,"ride_reed","Ride together" if full else "Ride across",
				"I can sit by the pots." if full else "There’s room for me on the folded reed.",side)
		if can_visit and f.flight >= 0:
			O.add(options,"meet_blue","Say hello","She knows my hand.",side)
		if full and not can_lift:
			O.add(options,"follow_boat","Check the cargo","I’ll set my armful down before I lift another.",side)
	return options

static func _memory(glen: Node3D, side: int, words: String) -> Dictionary:
	return glen._note(SIGNS[side],TITLES[side],words,mark(side),1.08 if side == SEAT else .72)

static func notes(glen: Node3D, d: Dictionary, pins: bool) -> Array:
	var found := []
	if d.river.east < 0:
		return found
	var f: Dictionary = d.ferry
	if pins:
		for i in 2:
			if f.posts[i] >= 0:
				found.append(_memory(glen,i,["Little clay pots, all in a row.","The reed curves over the water here."][i]))
		if f.found >= 0:
			found.append(_memory(glen,SEAT,"The roots like it in the shallows."))
		return found
	var east: bool = glen.route.traversal.local_feet.x > LANE.MAP.stream_x(glen.route.traversal.local_feet.z)
	if F.carrying(d):
		var bed := -1
		for i in G.WILD:
			if d.beds[i].is_empty():
				bed = i
				break
		if east:
			found.append(_memory(glen,F.EAST,"I could let my pots sail home. Or I could carry them."))
		if bed >= 0:
			found.append(glen._note("pots_home","A cutting for the Glen",
				"My %s has roots. I’ll find a little patch of earth." % G.title(d,f.tray[0].code),glen.POINTS[bed],1.1))
		elif f.found >= 0:
			found.append(_memory(glen,SEAT,"Every bed is full. I can make room or bring my cutting back."))
	if not f.aboard.is_empty() or not F.waiting(d).is_empty():
		var clue := "I left the little pots with the reed boat."
		if F.moving(d):
			clue = "My pots are heading across. I’ll meet them by the reed."
		elif F.waiting(d) != "":
			clue = "Something’s tucked itself into the fold of the leaf."
		elif f.first < 0:
			clue = "They’re tied in snug. I can sit beside them or send them on their own."
		if not F.carrying(d) or f.side != F.EAST or not east:
			found.append(_memory(glen,f.side,clue))
	elif f.found < 0 and (east or f.posts[0] >= 0):
		found.append(_memory(glen,SEAT,"I saw a curl of green by the water."))
	elif f.found >= 0 and f.first < 0 and not F.carrying(d):
		found.append(_memory(glen,SEAT,"I could take a cutting down to the boat."))
	elif f.first >= 0 and f.flight < 0 and not F.moving(d) and guide_free(d):
		found.append(_memory(glen,f.side,"A blue damselfly keeps looking at my fingers."))
	return found

static func pages(d: Dictionary) -> Array:
	var f: Dictionary = d.ferry
	if f.flight < 0:
		return []
	var colour: String = "none" if f.sketch[2] == "" else f.sketch[2]
	return [{"id":"glen_kept_ferry","day":int(f.flight/G.DAY),"code":"ferry:%s:%d:%s" % [f.gift,f.sketch[1],colour],
		"title":"Six little feet","words":"She followed the boat all the way across. When she came to rest I could feel each foot on my finger.",
		"point":mark(f.sketch[0])}]
