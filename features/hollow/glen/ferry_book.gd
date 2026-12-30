extends RefCounted
## A cutting has one tag and one place, from a finger of wet clay to its
## final garden bed. The clock belongs to the same adventure as the garden.
const RAIN := preload("res://features/hollow/glen/rain/book.gd")
const H := preload("res://features/hollow/glen/habitat.gd")
const R := preload("res://features/hollow/glen/river_book.gd")
const D := preload("res://features/hollow/glen/colour_book.gd")
const B := H.B
const NAMES := ["find_cups","find_post","pinch_shoot","lift_shoot","return_shoot","put_aboard",
	"take_ashore","mark_bow","cast_off","touch_guide","river_seed","plant_out"]
const EMBLEMS := ["wave","acorn","flower"]
const DRIFT := 9
const EAST := 0
const WEST := 1
const BEDS := 3
const MAX_POTS := 2
const BIGGEST := 10000000

static func fresh() -> Dictionary:
	return {"found":-1,"posts":[-1,-1],"cups":[{},{},{}],"tray":[],"aboard":[],
		"side":EAST,"cast":-1,"first":-1,"thread":"","emblem":0,"pigment":"",
		"flight":-1,"gift":"","pair":[],"home":-1,"sketch":[]}

static func carrying(d: Dictionary) -> bool:
	return d.has("ferry") and not d.ferry.tray.is_empty()

static func moving(d: Dictionary) -> bool:
	return d.ferry.cast >= 0 and d.minute < d.ferry.cast+DRIFT

## The first minute is for an unfurling wake. At launch, the fractional
## part of the current minute must not advance a boat off the dock.
static func position(d: Dictionary, now: float) -> float:
	var f: Dictionary = d.ferry
	if f.cast < 0:
		return float(f.side)
	var progress := smoothstep(1.0,float(DRIFT),now-float(f.cast))
	return progress if f.side == WEST else 1.0-progress

static func at(d: Dictionary, side: int) -> bool:
	return not moving(d) and d.ferry.side == side

static func age(p: Dictionary, minute: int) -> int:
	if p.is_empty():
		return 0
	return clampi(minute - p.born + p.start,0,H.bloom_age())

static func inherited(pair: Array, emblem: int) -> String:
	if pair.size() < 2 or emblem < 0 or emblem > 2:
		return ""
	var line := B.cross(pair[0],pair[1],emblem+1)
	return "" if line in pair else line

static func waiting(d: Dictionary) -> String:
	if moving(d) or d.ferry.pair.is_empty():
		return ""
	var line := inherited(d.ferry.pair,int(d.ferry.pair[2]))
	return "" if d.lines.has(line) else line

static func free_arms(d: Dictionary) -> bool:
	return not d.house.carry and not R.board_held(d) and d.ferry.tray.size() < MAX_POTS

static func _start(d: Dictionary, code: String, grown: int) -> Dictionary:
	d.last_tag += 1
	return {"code":code,"tag":d.last_tag,"born":d.minute,"start":grown}

static func _plant(p: Dictionary, minute: int) -> Dictionary:
	var size := age(p,minute)
	return {"code":p.code,"tag":p.tag,"age":size,"drink":H.water(),
		"picked":-1,"warmed":-1,"charge":H.capacity() if size == H.bloom_age() else 0,"breath":-1}

static func _valid_shoot(d: Dictionary, p: Variant, tags: Dictionary) -> bool:
	if not p is Dictionary or p.size() != 4 or not B.valid(p.get("code")) or not d.lines.has(p.code):
		return false
	if not H._whole(p.get("tag"),4,d.last_tag) or tags.has(p.tag) or not H._whole(p.get("born"),d.ferry.found,d.minute):
		return false
	if not H._whole(p.get("start"),0,H.bloom_age()):
		return false
	if p.start == RAIN.head_start():
		if not RAIN.rooted(d) or p.born < d.rain.bank[RAIN.NURSERY]:
			return false
	elif p.start != 0 and not (p.born == d.ferry.found and p.code == "1111" and p.start == H.bloom_age()):
		return false
	tags[p.tag] = true
	return true


static func valid(d: Dictionary) -> bool:
	if not d.has("ferry"):
		return true
	var f: Variant = d.ferry
	if not f is Dictionary or f.size() != 16 or not f.get("sketch") is Array or not f.get("posts") is Array or f.posts.size() != 2 \
			or not f.get("cups") is Array or f.cups.size() != BEDS or not f.get("tray") is Array \
			or not f.get("aboard") is Array or not f.get("pair") is Array or f.tray.size() > MAX_POTS \
			or f.aboard.size() > MAX_POTS or f.pair.size() not in [0,3]:
		return false
	if not H._whole(f.get("side"),0,1) or not H._whole(f.get("emblem"),0,2) \
			or not f.get("pigment") is String or not f.get("thread") is String or not f.get("gift") is String:
		return false
	var river: int = d.river.east if d.has("river") else -1
	for k: String in ["found","first","cast","flight","home"]:
		if not H._whole(f.get(k),-1,d.minute) or f[k] >= 0 and (river < 0 or f[k] < river):
			return false
	for day in f.posts:
		if not H._whole(day,-1,d.minute) or day >= 0 and (river < 0 or day < river):
			return false
	var tags := {}
	for bed in d.beds:
		if not bed.is_empty():
			tags[bed.tag] = true
	for shoot in f.cups:
		if shoot is Dictionary and shoot.is_empty():
			continue
		if f.found < 0 or not _valid_shoot(d,shoot,tags):
			return false
	for cargo: Array in [f.tray,f.aboard]:
		for shoot in cargo:
			if f.found < 0 or not _valid_shoot(d,shoot,tags):
				return false
	if f.home >= 0 and (f.found < 0 or f.home < f.found):
		return false
	if not f.tray.is_empty() and (not d.has("house") or d.house.carry or R.board_held(d)):
		return false
	if f.thread != "" and not d.lines.has(f.thread):
		return false
	if f.pigment != "" and f.pigment not in D.learned(d):
		return false
	if f.thread == "" and (f.emblem != 0 or f.pigment != "" or f.first >= 0 or not f.aboard.is_empty()):
		return false
	var docked: int = f.posts[EAST]
	if docked < 0 and (not f.aboard.is_empty() or f.thread != "" or f.cast >= 0):
		return false
	if f.cast < 0:
		if f.side != EAST or f.flight >= 0 or f.first >= 0 or not f.pair.is_empty():
			return false
	elif f.cast < docked:
		return false
	if f.first < 0:
		if f.gift != "" or f.flight >= 0 or not f.pair.is_empty():
			return false
	elif f.found < 0 or f.first < maxi(f.found,docked) or f.first > f.cast or not d.lines.has(f.gift):
		return false
	if f.flight >= 0:
		if f.flight < f.first + DRIFT or f.sketch.size() != 3 or not H._whole(f.sketch[0],0,1) \
				or not H._whole(f.sketch[1],0,2) or not f.sketch[2] is String \
				or f.sketch[2] != "" and f.sketch[2] not in D.learned(d):
			return false
	elif not f.sketch.is_empty():
		return false
	if not f.pair.is_empty():
		for code in f.pair.slice(0,2):
			if not code is String or not d.lines.has(code):
				return false
		if not H._whole(f.pair[2],0,2) or inherited(f.pair,int(f.pair[2])).is_empty():
			return false
	return true

## Check all preconditions before moving anything. A failed transfer leaves
## every tag in place, including selected packets and both passengers.
static func apply(d: Dictionary, verb: String, index: int, arg: Variant) -> String:
	if not d.seen or not d.has("river") or d.river.east < 0 or not d.has("ferry"):
		return ""
	var f: Dictionary = d.ferry
	match verb:
		"find_cups":
			if f.found >= 0:
				return ""
			f.found = d.minute
			if d.last_tag < BIGGEST:
				f.cups[1] = _start(d,"1111",H.bloom_age())
				return "A bell in a thimble of water. I can see all its roots."
			return "There’s room to grow a flower in every little hollow."
		"find_post":
			if index not in [EAST,WEST] or f.posts[index] >= 0:
				return ""
			f.posts[index] = d.minute
			return "There’s a boat tied to a reed." if f.side == index and not moving(d) else "A little loop for tying up a boat."
		"pinch_shoot":
			if f.found < 0 or index < 0 or index >= BEDS or not f.cups[index].is_empty() \
					or not arg is String or not d.lines.has(arg) or d.last_tag >= BIGGEST:
				return ""
			if RAIN.rooted(d):
				f.cups[index] = _start(d,arg,RAIN.head_start())
				return "A little bud already! A cool trickle all the way from the big leaf."
			f.cups[index] = _start(d,arg,0)
			return "The curl’s already reaching down for a drink."
		"lift_shoot":
			if index < 0 or index >= BEDS or f.cups[index].is_empty() or not free_arms(d):
				return ""
			f.tray.append(f.cups[index])
			f.cups[index] = {}
			return "There’s room for one more." if f.tray.size() == 1 else "Two on a twig. They balance each other."
		"return_shoot":
			if f.found < 0 or index < 0 or index >= BEDS or not f.cups[index].is_empty() or f.tray.is_empty():
				return ""
			f.cups[index] = f.tray.pop_back()
			return "Back in the shallow water. Look how the roots spread out."
		"plant_out":
			if index < 0 or index >= H.WILD or not d.beds[index].is_empty() or f.tray.is_empty():
				return ""
			if not (arg is String and arg.is_empty()) and (not arg is int or arg != f.tray[0].tag):
				return ""
			var plant := _plant(f.tray.pop_front(),d.minute)
			d.beds[index] = plant
			if f.home < 0:
				f.home = d.minute
			return "All that way, and the same little curl at the tip."
	if index not in [EAST,WEST] or f.posts[index] < 0 or moving(d):
		return ""
	if verb == "cast_off":
		# Call back an empty boat from across the water. A loaded boat
		# moves only when someone is there to send the pots.
		if f.side != index and not f.aboard.is_empty():
			return ""
		if f.posts[EAST] < 0:
			return ""
		if f.first < 0 and not f.aboard.is_empty():
			f.first = d.minute
			f.gift = f.aboard[0].code
		if f.aboard.size() == 2 and waiting(d).is_empty():
			var pair := [f.aboard[0].code,f.aboard[1].code,f.emblem]
			var child := inherited(pair,f.emblem)
			if child != "" and not d.lines.has(child):
				f.pair = pair
		f.cast = d.minute
		f.side = 1 - f.side
		return "Look at that little wake!" if f.aboard.is_empty() else "They’re off! The pots are bobbing in time."
	if f.side != index:
		return ""
	match verb:
		"put_aboard":
			if f.tray.is_empty() or f.tray.size()+f.aboard.size() > MAX_POTS:
				return ""
			if f.thread == "":
				f.thread = f.tray[0].code
			f.aboard.append_array(f.tray)
			f.tray.clear()
			return "Both tied snug." if f.aboard.size() == 2 else "It dips a little under the weight."
		"take_ashore":
			if f.aboard.is_empty() or not free_arms(d) or f.tray.size()+f.aboard.size() > MAX_POTS:
				return ""
			f.tray.append_array(f.aboard)
			f.aboard.clear()
			return "Not a petal lost." if f.cast >= 0 else "I’ll take them myself."
		"mark_bow":
			if not arg is Dictionary or arg.size() != 2 or not H._whole(arg.get("emblem"),0,2) \
					or not arg.get("pigment") is String or arg.pigment != "" and arg.pigment not in D.learned(d):
				return ""
			var line: String = f.aboard[0].code if not f.aboard.is_empty() else d.selected
			if f.thread == line and f.emblem == arg.emblem and f.pigment == arg.pigment:
				return ""
			f.thread = line
			f.emblem = int(arg.emblem)
			f.pigment = arg.pigment
			return "I’ll know my little "+EMBLEMS[f.emblem]+" from the other bank."
		"touch_guide":
			if f.first < 0 or f.flight >= 0 or d.minute < f.first+DRIFT or carrying(d) or not free_arms(d):
				return ""
			f.flight = d.minute
			f.sketch = [index,f.emblem,f.pigment]
			return "Six feet. I felt every one of them."
		"river_seed":
			var line := waiting(d)
			if line == "" or not arg is String or arg != line:
				return ""
			d.lines[line] = {"mother":f.pair[0],"donor":f.pair[1],"locus":int(f.pair[2])+1,"day":int(d.minute/H.DAY)}
			d.selected = line
			f.pair.clear()
			return "A new seed in the fold of the leaf. I’ll tuck it in my book."
	return ""
