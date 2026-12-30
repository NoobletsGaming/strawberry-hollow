extends RefCounted
## A single leafful is six measures. Once lifted, a landing stays afloat.
## A choice commits at contact and a cancelled gesture leaves no half-pour.
const SONG := preload("res://features/hollow/glen/rain/song.gd")
const SCENT := preload("res://features/hollow/glen/copselane/scent.gd")
const SILL := preload("res://features/hollow/glen/rain/sill_book.gd")
const H := preload("res://features/hollow/glen/habitat.gd")
const RIVER := preload("res://features/hollow/glen/river_book.gd")
const DYES := preload("res://features/hollow/glen/colour_book.gd")
const NAMES := ["rain_find","rain_look","rain_turn","rain_moss","rain_tip","rain_bowl",
	"rain_launch","rain_greet","rain_bank"] + SILL.ACTIONS + SCENT.NAMES + [SONG.ACTION]
const DEEP := 6
const LIFT := 4
const QUIET := 0
const NURSERY := 1
const FORK := [[6,0],[5,1],[3,3],[1,5],[0,6]]
const TOW := 10
const MAX_TURN := 2

static func fresh() -> Dictionary:
	return {"found":-1,"sight":0,"look":-1,"turn":0,"moss":-1,"full":true,"pour":-1,
		"wet":[0,0],"lift":[-1,-1],"cast":-1,"mark":[],"visits":[-1,-1],
		"sketch":[],"bank":[-1,-1]}

static func free_hands(d: Dictionary) -> bool:
	return d.has("house") and not d.house.carry and not RIVER.board_held(d) \
		and d.has("ferry") and d.ferry.tray.is_empty()

## Preview the exact split. Moss carries one measure across the ridge from
## the stronger stream. It never pulls water back out of an existing pool.
static func split(turn: int, moss: bool) -> Array:
	var flow: Array = FORK[clampi(turn,-MAX_TURN,MAX_TURN)+MAX_TURN].duplicate()
	if moss and turn != 0:
		var source := QUIET if turn < 0 else NURSERY
		flow[source] -= 1
		flow[1-source] += 1
	return flow

static func preview(r: Dictionary) -> Array:
	var flow := split(r.turn,r.moss >= 0)
	return [mini(DEEP,r.wet[0]+flow[0]),mini(DEEP,r.wet[1]+flow[1])]

static func level(r: Dictionary, side: int) -> float:
	return float(r.wet[side])/DEEP

static func phase(d: Dictionary, minute: float = -1.0) -> float:
	var r: Dictionary = d.rain
	if r.cast < 0:
		return 0.0
	var now: float = d.minute if minute < 0.0 else minute
	return clampf((now-r.cast-1.0)/float(TOW-1),0.0,1.0)

static func under_way(d: Dictionary) -> bool:
	return d.rain.cast >= 0 and d.minute < d.rain.cast + TOW

static func waiting(d: Dictionary) -> bool:
	return d.rain.cast >= 0 and not under_way(d)

## This benefit belongs to a newly placed cutting only. The original tags
## survive the crossing and never receive a second head start.
static func rooted(d: Dictionary) -> bool:
	return d.has("rain") and d.rain.bank[NURSERY] >= 0

static func head_start() -> int:
	return roundi(H.DEF.stage_minutes[0])

static func _stamp(d: Dictionary, value: Variant) -> bool:
	return value is Array and value.size() == 4 and H._whole(value[0],0,1) and value[1] is String \
		and d.lines.has(value[1]) and H._whole(value[2],0,2) and value[3] is String \
		and (value[3] == "" or value[3] in DYES.learned(d))

static func valid(d: Dictionary) -> bool:
	if not SCENT.valid(d) or not SONG.valid(d):
		return false
	if not d.has("rain"):
		return not d.has(SILL.KEY)
	var r: Variant = d.rain
	if not r is Dictionary or r.size() != 14 or not H._whole(r.get("sight"),0,7) or not r.get("full") is bool or not H._whole(r.get("turn"),-2,2):
		return false
	for key: String in ["wet","lift","visits","bank"]:
		if not r.get(key) is Array or r[key].size() != 2:
			return false
	for key: String in ["found","look","moss","pour","cast"]:
		if not H._whole(r.get(key),-1,d.minute):
			return false
	if not r.get("mark") is Array or not r.get("sketch") is Array:
		return false
	if r.found == -1:
		# The JSON reader represents whole numbers as floats. A direct
		# dictionary comparison would reject an untouched, valid morning.
		for i in 2:
			if not H._whole(r.wet[i],0,0) or not H._whole(r.lift[i],-1,-1) \
					or not H._whole(r.visits[i],-1,-1) or not H._whole(r.bank[i],-1,-1):
				return false
		return not d.has(SILL.KEY) and r.sight == 0 and r.look == -1 and r.turn == 0 and r.moss == -1 \
			and r.full and r.pour == -1 and r.cast == -1 and r.mark.is_empty() and r.sketch.is_empty()
	if r.sight == 0 or not d.seen or not d.has("river") or d.river.east < 0 or d.river.east > r.found:
		return false
	for time in [r.look,r.moss,r.pour,r.cast]:
		if time != -1 and time < r.found:
			return false
	var first := H.FOREVER+1
	for side in 2:
		var wet: Variant = r.wet[side]
		var lifted: Variant = r.lift[side]
		var visit: Variant = r.visits[side]
		var bank: Variant = r.bank[side]
		if not H._whole(wet,0,DEEP) or not H._whole(lifted,-1,d.minute) \
				or not H._whole(visit,-1,d.minute) or not H._whole(bank,-1,d.minute):
			return false
		if (wet >= LIFT) != (lifted >= 0) or lifted >= 0 and (lifted < r.found or lifted > r.pour):
			return false
		if visit >= 0:
			if lifted < 0 or visit < lifted+TOW:
				return false
			first = mini(first,visit)
		if bank >= 0 and (visit < 0 or bank < visit):
			return false
	var water: int = r.wet[0]+r.wet[1]
	if r.pour < 0 and (water != 0 or not r.full) or r.pour >= 0 and water < DEEP:
		return false
	if r.cast >= 0:
		if not _stamp(d,r.mark):
			return false
		var launch: int = r.lift[int(r.mark[0])]
		if launch < 0 or r.cast < launch:
			return false
	elif not r.mark.is_empty():
		return false
	if first <= H.FOREVER:
		if not _stamp(d,r.sketch) or r.visits[int(r.sketch[0])] != first:
			return false
	else:
		if not r.sketch.is_empty():
			return false
	return SILL.valid(d,DEEP)

static func apply(d: Dictionary, verb: String, index: int, arg: Variant) -> String:
	if verb in SCENT.NAMES:
		return SCENT.apply(d,verb,index,arg)
	if not d.seen or not d.has("river") or d.river.east < 0 or not d.has("rain"):
		return ""
	var r: Dictionary = d.rain
	if verb == "rain_find":
		if index < -1 or index > 2:
			return ""
		var which := maxi(0,index)
		var flag := 1 << which
		if int(r.sight) & flag:
			return ""
		r.sight = int(r.sight) | flag
		if r.found < 0:
			r.found = d.minute
		return ["Plonk. There it goes again.","A little raft. It’s caught between two pegs.","A channel all the way down to the moss cups."][which]
	if r.found < 0:
		return ""
	if verb == "rain_look":
		if r.look >= 0 or r.cast >= 0 or not r.sketch.is_empty():
			return ""
		r.look = d.minute
		return "One foot out. The other foot in. That’s a very small bath."
	if not free_hands(d):
		return ""
	if verb == SONG.ACTION:
		return SONG.answer(d,index,arg)
	if verb in SILL.ACTIONS:
		return SILL.apply(d,verb,index,arg)
	match verb:
		"rain_turn":
			if index < -MAX_TURN or index > MAX_TURN or r.turn == index:
				return ""
			r.turn = index
			if index == 0:
				return "Two little paths. Half for each."
			return "Most of it to the still pool." if index < 0 else "A quicker way down to the nursery."
		"rain_moss":
			if r.moss >= 0:
				return ""
			r.moss = d.minute
			return "The moss will carry a trickle over the ridge."
		"rain_tip":
			if not r.full or index != r.turn:
				return ""
			r.full = false
			r.pour = d.minute
			var filled := SILL.water(d,split(r.turn,r.moss>=0),DEEP) if d.has(SILL.KEY) else 0
			r.wet = preview(r)
			var raised := -1
			for side in 2:
				if r.wet[side] >= LIFT and r.lift[side] < 0:
					r.lift[side] = d.minute
					raised = side if raised == -1 else 2
			if raised == 2:
				return "Both little rafts floated clear!"
			if raised >= 0:
				return "That raft floats! Just enough room for a paper boat."
			if filled!=0:
				return "A drink for both banks!" if filled==3 else "It’s trickling into the roots!"
			if r.lift == [-1,-1]:
				return "The rafts wobbled! One more bowlful?"
			return "There’s a way back to the stream for every last drop."
		"rain_bowl":
			if r.full:
				return ""
			r.full = true
			return "All the way to the brim."
		"rain_launch":
			if r.cast >= 0 or not _stamp(d,arg) or not arg[0] is int or not arg[2] is int or arg[0] != index or r.lift[index] < 0:
				return ""
			r.mark = arg.duplicate()
			r.cast = d.minute
			return "Look at it scoot under the root!"
		"rain_greet":
			if not waiting(d) or index != r.mark[0] or arg != r.cast:
				return ""
			if r.sketch.is_empty():
				r.sketch = r.mark.duplicate()
			if r.visits[index] < 0:
				r.visits[index] = d.minute
			r.cast = -1
			r.mark = []
			return "I know that acorn cup. I think I’m wearing half the pool." if r.look >= 0 else "Somebody mended my fold. And made a seat!"
		"rain_bank":
			if index not in [QUIET,NURSERY] or r.visits[index] < 0 or r.bank[index] >= 0 or r.cast >= 0:
				return ""
			r.bank[index] = d.minute
			return "A soft little beach for climbing out." if index == QUIET \
				else "They’ve opened a way to the moss cups. My next cuttings can start with roots."
	return ""
