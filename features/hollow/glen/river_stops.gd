extends RefCounted
## Offers come from the shore Chibi is standing on. Both crossings are
## optional, and a familiar flower can always take root with Cress's help.
const O := preload("res://features/hollow/glen/offers.gd")
const G := O.G
const M := preload("res://features/hollow/glen/land/reach_map.gd")
const FIX := preload("res://features/hollow/glen/land/bridge_repair.gd")
const DRIFT := preload("res://features/hollow/glen/land/stormfall.gd")
const SIGNS := ["rill_cress","rill_board","rill_timber","rill_leaf","rill_west","rill_east"]
const SCENES := ["meet_cress","river_chat","build_crossing","lash_together","grow_crossing","rill_look"]
const FRIEND := Vector2(78.34,-33.23)
const INLET := Vector2(70.44,-35.43)

static func point(key: String, cress: Vector3) -> Vector3:
	match key:
		"rill_cress":
			return cress if cress.is_finite() else M.position_on(FRIEND)
		"rill_board":
			return DRIFT.stance().origin
		"rill_timber":
			return FIX.near_shore(0).origin
		"rill_leaf":
			return FIX.near_shore(1).origin
		"rill_west":
			return M.overlook_pose(0).origin
		"rill_east":
			return M.overlook_pose(1).origin
	return M.position_on(INLET)

static func nearest(d: Dictionary, feet: Vector3, cress: Vector3) -> String:
	var key := ""
	var best := 1.75
	for stop: String in SIGNS:
		if stop == "rill_board" and (d.river.board >= 0 or d.river.timber >= 0):
			continue
		var gap := feet.distance_to(point(stop,cress))
		if gap < best and (stop == "rill_cress" or gap < 1.44):
			key = stop
			best = gap
	return key

static func entries(d: Dictionary, place: String) -> Array:
	var r: Dictionary = d.river
	var offers := []
	match place:
		"rill_cress":
			if r.met < 0:
				O.add(offers,"meet_cress","Say hello","She’s measuring the water with a little fork.")
			else:
				O.add(offers,"river_chat","Talk to Cress",chat_words(d),-1,topic(d))
				if G.RIVER.board_held(d):
					O.add(offers,"rack_board","Leave the board","Cress can keep it by the timber crossing.")
				if r.living < 0:
					O.add(offers,"rill_look","Where to plant?","She pointed out two little hollows downstream.",-1,"seed")
		"rill_board":
			if not d.house.carry and not G.FERRY.carrying(d):
				O.add(offers,"lift_board","Lift the plank","It’s dry underneath. The bridge could use this.")
			else:
				O.add(offers,"rill_look","A lost plank","I can come back for it with empty hands.",-1,"drift")
		"rill_timber":
			if r.timber >= 0:
				O.add(offers,"rill_look","Sit by the planks","Listen to the little knocks under the boards.",-1,"wood")
			elif r.board >= 0:
				O.add(offers,"build_crossing","Fit the plank","My piece fits the gap. I can lash it in place.",-1,"drift")
				if r.met >= 0:
					O.add(offers,"lash_together","Ask Cress","She can float the planks across if I hold the rail.",-1,"drift")
				if r.rack < 0:
					O.add(offers,"rack_board","Set it down","Leave the board here for later.")
			else:
				if d.house.stock[1] > 0:
					O.add(offers,"build_crossing","Use my bark","Use one curl of bark to mend the crossing.",-1,"bark")
					if r.met >= 0:
						O.add(offers,"lash_together","Ask Cress","One curl of bark. Cress can help me set the planks.",-1,"bark")
				O.add(offers,"rill_look","Look for a plank","I think the stream left a board under the clover.",-1,"drift")
		"rill_leaf":
			if r.living >= 0:
				O.add(offers,"rill_look","See the bloom","My %s grows over the stream." % G.title(d,r.line),-1,"seed")
			elif r.met < 0:
				O.add(offers,"meet_cress","Call to her","The fairy with the leaf hat knows these roots.")
			else:
				# Always offer the carried packet, then a small selection of
				# familiar alternatives. The seed case can select any line.
				var lines := [d.selected]
				var known: Array = d.lines.keys()
				known.reverse()
				for code in known:
					if code != d.selected:
						lines.append(code)
					if lines.size() >= 4:
						break
				for code: String in lines:
					O.add(offers,"grow_crossing","Grow together" if code == d.selected else G.title(d,code),
						"Plant my %s with Cress. I’ll keep the packet." % G.title(d,code),-1,code)
		"rill_west","rill_east":
			O.add(offers,"rill_look","Watch the stream","Two little ripples went past together.",-1,"west" if place == "rill_west" else "east")
	return offers

static func topic(d: Dictionary) -> String:
	var topics := ["whistle","umbrella","lost"]
	if d.river.chat < 0:
		return topics[G.season(d)%topics.size()]
	return topics[(topics.find(d.river.topic)+1)%topics.size()]

static func chat_words(d: Dictionary) -> String:
	if d.river.living >= 0 and d.river.timber >= 0:
		return "She’s saved me a place in the shade."
	if d.river.living >= 0:
		return "She’s counting the leaves we grew."
	if d.river.timber >= 0:
		return "Cress has a handful of curls from my bridge."
	return "We can talk a little longer."

static func thoughts(glen: Node3D, d: Dictionary, cress: Vector3, pins: bool) -> Array:
	var out := []
	if d.restoration < 2:
		return out
	var r: Dictionary = d.river
	if r.arrived < 0:
		if not pins and d.evening.found >= 0:
			out.append(glen._note("high_stream","Beyond Fern Bank","I hear running water past the two tree roots.",M.position_on(INLET)))
		return out
	if pins:
		out.append(glen._note("high_stream","Clover Reach","I found the stream above Fern Bank.",M.position_on(INLET)))
		if r.met >= 0:
			out.append(glen._note("cress","Cress","She likes this bank of the stream.",point("rill_cress",cress)))
		if r.timber >= 0:
			out.append(glen._note("planks","Timber bridge","The last board is a little lighter.",point("rill_timber",cress)))
		if r.living >= 0:
			out.append(glen._note("leaves","The living bridge","My %s keeps both banks together." % G.title(d,r.line),point("rill_leaf",cress)))
		if r.east >= 0:
			out.append(glen._note("farshore","Across the stream","I can hear this side of the water.",point("rill_east",cress)))
		return out
	if r.timber < 0 and r.board >= 0:
		out.append(glen._note("planks","One more plank","The lost board fits the old bridge.",point("rill_timber",cress)))
	if r.met < 0:
		out.append(glen._note("cress","A little leaf hat","Someone’s been measuring the water. I could say hello.",point("rill_cress",cress)))
	elif r.living < 0:
		out.append(glen._note("leaves","Roots that reach","Cress and I could grow a bridge with one of my seeds.",point("rill_leaf",cress)))
	if r.timber < 0 and r.board < 0:
		if d.house.stock[1] > 0:
			out.append(glen._note("planks","A curl of bark","My bark might hold the planks together.",point("rill_timber",cress)))
		else:
			out.append(glen._note("storm","A piece of the bridge","I saw a plank caught under the clover.",point("rill_board",cress)))
	if G.RIVER.can_cross(d) and r.east < 0:
		out.push_front(glen._note("farshore","The far bank","My bridge reaches all the way across.",point("rill_east",cress)))
	return out

## A page belongs to the day of the encounter. Derive it from the original
## event so a reloaded album needs no second set of unlocks.
static func pages(d: Dictionary) -> Array:
	var out := []
	var r: Dictionary = d.river
	if r.met >= 0:
		out.append({"id":"glen_kept_cress","day":int(r.met/G.DAY),"code":"cress:5555",
			"title":"Under the leaf hat","words":"The hat looked up. There was a whole fairy under it, and her name was Cress.",
			"point":point("rill_cress",Vector3.INF)})
	if r.timber >= 0:
		out.append({"id":"glen_kept_timber","day":int(r.timber/G.DAY),"code":"timber:0000",
			"title":"A good knot","words":"Cress counted to two. We never did get to three." if r.together else
				"I know which plank is mine. It creaks a little when I stand on it.",
			"point":point("rill_timber",Vector3.INF)})
	if r.living >= 0:
		out.append({"id":"glen_kept_living","day":int(r.living/G.DAY),"code":"living:"+r.line,
			"title":"Roots over water","words":"My %s found the other bank before I did." % G.title(d,r.line) if r.east < 0 or r.east >= r.living else "My %s leaned over the stream and held on with both feet." % G.title(d,r.line),
			"point":point("rill_leaf",Vector3.INF)})
	return out
