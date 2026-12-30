extends RefCounted
## Ideas occur when the player has been close enough to see the place.
## The three map points are permanent on that adventure. Thoughts pass.
const O := preload("res://features/hollow/glen/offers.gd")
const INK := preload("res://features/hollow/glen/rain/ink.gd")
const G := O.G
const W := G.RAIN
const SILL := W.SILL
const S := preload("res://features/hollow/glen/rain/shape.gd")
const WAY := preload("res://features/hollow/glen/copselane/way.gd")
const SIGNS := ["rain_leaf","rain_pool","rain_flow","rain_stone","rain_cup","rain_east","rain_hill","rain_end",WAY.KEY]
const STEPS := [S.LEAF,S.WATCH,S.LOOK,S.STONE,S.LAUNCH,Vector2(1.18,-1.88),Vector2(2.03,-3.40),S.TURN,WAY.STEP-S.PLACE]
const TITLES := ["The rain leaf","The still pool","The nursery run"]
const SCENES := ["lean_leaf","fill_leaf","turn_pebble","lay_wick","small_bath","fold_skiff",
	"read_wake","welcome_skiff","help_shape","play_splash","tend_sill",WAY.PEEK]
const ACTION := ["Give it a little push.","I can follow a drop to the still pool.","The narrow branch runs down to the nursery."]

static func point(key: String) -> Vector3:
	if key==WAY.KEY:
		return WAY.point()
	var k := SIGNS.find(key)
	return S.point(STEPS[k]) if k>=0 else Vector3.INF

static func seen(r: Dictionary,k: int) -> bool:
	return (int(r.sight) & (1<<k)) != 0

static func discover(d: Dictionary,feet: Vector3) -> int:
	if feet.x < 103.5 or d.river.east < 0:
		return -1
	for index in 3:
		if not seen(d.rain,index) and feet.distance_to(point(SIGNS[index])) < (2.93 if index==0 else 2.08):
			return index
	if not seen(d.rain,0) and feet.distance_to(S.point(S.STONE)) < 1.91:
		return 0
	return -1

static func nearest(d: Dictionary,feet: Vector3) -> String:
	if WAY.nearby(d,feet):
		return WAY.KEY
	if feet.x < 104.0 or d.river.east < 0 or d.rain.found < 0:
		return ""
	var best := INF
	var result := ""
	var p := Vector2(feet.x,feet.z)-S.PLACE
	for index in SIGNS.size()-1:
		var mark: Vector2 = STEPS[index]
		var dist := p.distance_to(mark)
		if dist > (1.52 if index in [1,2,7] else 1.42) or dist >= best:
			continue
		if index in [3,4] and p.x > -.28 or index in [5,6] and p.x < .28:
			continue
		best = dist
		result = SIGNS[index]
	return result

static func first_lane(r: Dictionary,position: int) -> int:
	if position in [1,4]:
		return 0
	if position in [2,6]:
		return 1
	if r.lift[0] < 0 or r.bank[0]>=0 and r.bank[1]<0 and r.lift[1]>=0:
		return 1
	return 0

static func entries(d: Dictionary,key: String) -> Array:
	if key==WAY.KEY:
		return WAY.offer(d)
	var offers := []
	var r: Dictionary = d.rain
	var place := SIGNS.find(key)
	if place < 0 or r.found < 0:
		return offers
	var open_hands := W.free_hands(d)
	var side := first_lane(r,place)
	if place == 0 and open_hands:
		if r.full:
			var plan := W.split(r.turn,r.moss>=0)
			var hint := "Half for each little pool." if r.turn==0 else \
				("Over to the still pool." if r.turn<0 else "Down the nursery run.")
			if r.moss>=0 and plan[0]!=plan[1]:
				hint += " The moss can carry a little over."
			O.add(offers,"lean_leaf","Lean on the leaf",hint,r.turn)
		else:
			O.add(offers,"fill_leaf","Dip the bowl","A Wellspring bowl. Just the right size for a leaf.")
	if place in [3,5] and open_hands:
		O.add(offers,"turn_pebble","Turn the stone","I could send the rain down either side.",place)
		if r.moss < 0:
			O.add(offers,"lay_wick","Lay some moss","A little bridge to carry water up and over.",place)
	if place in [1,2,4,6,7]:
		if r.cast >= 0:
			var route: int = r.mark[0]
			if W.waiting(d) and open_hands and (route==side or place==7):
				O.add(offers,"welcome_skiff","Come to the edge","There’s something in my boat!",route,r.cast)
			else:
				var clue := "Across the pool, in the other branch." if W.waiting(d) else "Where will that paper go?"
				O.add(offers,"read_wake","Follow the wake",clue,route)
		elif open_hands:
			if r.visits[side] >= 0 and r.bank[side] < 0:
				O.add(offers,"help_shape","Ask for a hand","A little beach for climbing out." if side==0 \
					else "A cool path for the water to reach my cuttings.",side)
			if r.lift[side] >= 0:
				O.add(offers,"fold_skiff","Fold a boat","I could race it under the root.",side)
			if r.bank[0] >= 0 and side==0:
				O.add(offers,"play_splash","Dip a finger","I can see two little eyes just above the water.",0)
	if open_hands and r.cast<0 and place in [1,2,7]:
		var invite := -1
		var importance := 0
		for n in 2:
			# The back step can reach both pockets, the two water marks
			# each have one. An undiscovered bank remains completely quiet.
			if (place!=7 and n!=place-1) or r.bank[n]<0 or not seen(r,n+1):
				continue
			var sprout := SILL.at(d,n)
			var words := "Some of my seeds might like it here."
			var title := "Plant in shade" if n==0 else "Plant in sun"
			if not sprout.is_empty():
				title = "My shady patch" if n==0 else "My sunny patch"
				words = SILL.hint(d,n)
			O.add(offers,"tend_sill",title,words,n,SILL.revision(d,n))
			# At the back step both pockets are within reach. First show
			# an open unprinted flower, then a bare patch. The landings
			# retain their familiar boat actions and the helpers go first.
			if place==7:
				var ready := SILL.print_at(d,n).is_empty() and SILL.ready(d,n)
				var score := 2 if ready else (1 if sprout.is_empty() else 0)
				if score>importance:
					importance = score
					invite = offers.size()-1
		if invite>0 and offers[0].verb!="help_shape":
			var seed_offer: Dictionary = offers.pop_at(invite)
			offers.push_front(seed_offer)
	if r.cast < 0 and r.sketch.is_empty() and place != 0:
		O.add(offers,"small_bath","Look in the cup","Something’s wiggling about.",place)
	if offers.is_empty():
		O.add(offers,"read_wake","Look closer","I’ll need both hands free." if not open_hands else "I could bring more rain from the big leaf.",side)
	return offers

static func _entry(glen: Node3D,index: int,hint: String) -> Dictionary:
	return glen._note(SIGNS[index],TITLES[index],hint,point(SIGNS[index]),1.04)

static func notes(glen: Node3D, d: Dictionary,pins: bool) -> Array:
	var out := _rain_notes(glen,d,pins)
	WAY.add_note(out,glen,d,pins)
	return out

static func _rain_notes(glen: Node3D, d: Dictionary,pins: bool) -> Array:
	var r: Dictionary = d.rain
	if r.found < 0:
		return []
	var entries_here := []
	if pins:
		for i in 3:
			if seen(r,i):
				entries_here.append(_entry(glen,i,ACTION[i]))
		return entries_here
	if not W.free_hands(d):
		return []
	if r.cast >= 0:
		var side: int = r.mark[0]+1
		if seen(r,side):
			entries_here.append(_entry(glen,side,"My little fold is coming back!" if W.waiting(d) else "A whole race to watch."))
		return entries_here
	for side in 2:
		if seen(r,side+1) and r.bank[side]<0 and r.lift[side]>=0:
			var words := "My boat could float here." if r.visits[side] < 0 else "There’s room for us to work together."
			entries_here.append(_entry(glen,side+1,words))
	if seen(r,0) and entries_here.is_empty() and r.lift.has(-1):
		var message := "What if I lean on the stem?" if r.pour < 0 else "The stone by the leaf can turn."
		if not r.full:
			message = "That little bowl could fill the leaf again."
		entries_here.append(_entry(glen,0,message))
	if entries_here.is_empty():
		_margin_note(entries_here,glen,d)
	return entries_here

static func _margin_note(out: Array,glen: Node3D,d: Dictionary) -> void:
	# One suggestion at a time. Prioritise a willing, open flower.
	var first := -1
	var dry := -1
	for n in 2:
		if not seen(d.rain,n+1) or d.rain.bank[n]<0:
			continue
		var bed := SILL.at(d,n)
		if bed.is_empty():
			if first<0:
				first = n
		elif bed.wet<0:
			dry = n
		elif SILL.print_at(d,n).is_empty() and SILL.ready(d,n):
			out.append(_entry(glen,n+1,"I could keep a print of those petals."))
			return
	if dry>=0 and seen(d.rain,0):
		var runs := SILL.spills(d,W.split(d.rain.turn,d.rain.moss>=0),W.DEEP)
		if runs[dry]>0:
			out.append(_entry(glen,0,"I could let a little water spill over the side."))
		else:
			out.append(glen._note("rain_stone","The little fork",
				"The middle notch sends a drink to both banks.",point("rain_stone"),1.05))
	elif first>=0:
		out.append(_entry(glen,first+1,"There’s a little pocket for a seed in the moss."))

static func pages(d: Dictionary) -> Array:
	var r: Dictionary = d.rain
	if r.sketch.is_empty():
		return []
	var side: int = r.sketch[0]
	var dye: String = r.sketch[3] if r.sketch[3] != "" else "none"
	var known: bool = r.look >= 0
	var code := "rain:%d:%s:%d:%s:%d" % [side,r.sketch[1],r.sketch[2],dye,int(known)]
	var words := "Two little paddlers brought my fold home. Somebody put a seat in it."
	if known:
		words = "I knew that little cup! One foot out, one foot in. Then a splash all over my nose."
	var result := [{"id":"glen_kept_rain","day":int(r.visits[side]/G.DAY),"code":code,
		"title":"A boat for three","words":words,"point":point(SIGNS[side+1])}]
	if SILL.both(d):
		var left := SILL.print_at(d,0)
		var right := SILL.print_at(d,1)
		var printed := maxi(left.at,right.at)
		result.append({"id":"glen_kept_rain_garden","day":floori(float(printed)/G.DAY),
			"code":"rain:garden:%s:%s"%[left.line,right.line],"title":"A stream between us",
			"words":"Two little prints, one on each side. I left a stripe of blue between them.",
			"point":point("rain_pool" if left.at>right.at else "rain_flow")})
	return result
