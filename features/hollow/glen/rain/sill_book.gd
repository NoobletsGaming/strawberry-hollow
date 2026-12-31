extends RefCounted
## Two permanent pockets at the shaped ends of the existing watercourse.
## A pocket propagates an already known line. No stock, tags or ferry
## cuttings are minted. Replanting never erases a witnessed first print.
const B := preload("res://features/hollow/glen/seed_book.gd")
const H := preload("res://features/hollow/glen/habitat.gd")
const KEPT := preload("res://features/hollow/glen/kept.gd")
const ACTIONS := ["sill_sow","sill_print","sill_pollen","sill_cross"]
const UNFURL := 8
const LIMIT := 1000000
const KEY := "rain_garden"
const WAYS := ["shade","sun"]

static func _new() -> Dictionary:
	return {"beds":[{},{}],"prints":[{},{}]}

static func at(d: Dictionary, side: int) -> Dictionary:
	return d[KEY].beds[side] if d.has(KEY) and side in [0,1] else {}

static func print_at(d: Dictionary, side: int) -> Dictionary:
	return d[KEY].prints[side] if d.has(KEY) and side in [0,1] else {}

static func revision(d: Dictionary, side: int) -> int:
	return int(at(d,side).get("rev",0))

static func both(d: Dictionary) -> bool:
	return not print_at(d,0).is_empty() and not print_at(d,1).is_empty()

static func growth(bed: Dictionary, minute: float) -> float:
	if bed.is_empty() or bed.wet<0:
		return .0
	return clampf((minute-float(bed.wet))/UNFURL,0.0,1.0)

## The two familiar gesture habits can be answered in person. Only a
## completed gesture authorizes the touch. Other lines follow their
## ordinary hours, with the quiet bank in shade all day.
static func touch_for(code: String) -> String:
	match B.gene(code,B.HABIT):
		1: return "hum"
		5: return "breath"
	return "look"

static func opens(code: String, side: int, minute: int, gesture := "") -> bool:
	var hour := float(minute%H.DAY)/60.0
	return B.opens(code,hour,gesture=="hum",side==0,gesture=="breath")

static func ready(d: Dictionary,side: int) -> bool:
	var bud := at(d,side)
	return not bud.is_empty() and growth(bud,d.minute)>=1.0 and \
		opens(bud.line,side,d.minute,touch_for(bud.line))

static func _line_at(d: Dictionary,code: Variant,t: int) -> bool:
	return B.valid(code) and d.lines.has(code) and int(d.lines[code].get("day",0))<=floori(t/float(H.DAY))

## Called after validating the original 14-field rain record and line book.
## A print is a receipt for its original planting. A different later
## planting may replace the living flower without rewriting that receipt.
static func _bed_ok(d: Dictionary,side: int,p: Dictionary,deep: int) -> bool:
	var r: Dictionary = d.rain
	if r.bank[side]<0 or (int(r.sight)&(2<<side))==0:
		return false
	if not H._whole(p.get("rev"),1,LIMIT) or not H._whole(p.get("set"),r.bank[side],d.minute):
		return false
	if not _line_at(d,p.get("line"),p["set"]) or not H._whole(p.get("wet"),-1,d.minute):
		return false
	return p.wet==-1 or (p.wet>=p["set"] and p.wet<=r.pour and r.wet[side]==deep)

static func valid(d: Dictionary, deep: int) -> bool:
	if not d.has(KEY):
		return true
	var pair: Variant = d[KEY]
	if not pair is Dictionary or pair.size()!=2 or not d.has("rain"):
		return false
	for k: String in ["beds","prints"]:
		if not pair.get(k) is Array or pair[k].size()!=2:
			return false
	var planted := false
	for side in 2:
		var bed: Variant = pair.beds[side]
		var stamp: Variant = pair.prints[side]
		if not bed is Dictionary or not stamp is Dictionary:
			return false
		if bed.is_empty():
			if not stamp.is_empty():
				return false
			continue
		planted = true
		if bed.size()!=4 or not _bed_ok(d,side,bed,deep):
			return false
		if stamp.is_empty():
			continue
		if stamp.size()!=5 or not _bed_ok(d,side,stamp,deep) or stamp.wet<0 or stamp.rev>bed.rev:
			return false
		if not H._whole(stamp.get("at"),stamp.wet+UNFURL,d.minute) or \
				not opens(stamp.line,side,stamp.at,touch_for(stamp.line)):
			return false
		if stamp.rev==bed.rev:
			if stamp.line!=bed.line or stamp["set"]!=bed["set"] or stamp.wet!=bed.wet:
				return false
		elif stamp.at>bed["set"]:
			return false
	return planted

static func spills(d: Dictionary, flow: Array, deep: int) -> Array:
	var amount := [0,0]
	for side in 2:
		var bed := at(d,side)
		if not bed.is_empty() and bed.wet<0:
			amount[side] = maxi(0,d.rain.wet[side]+flow[side]-deep)
	return amount

## Run only on an acknowledged tip and only before replacing the pool
## levels. No new charge, timer, inventory or repeated growth awards.
static func water(d: Dictionary,flow: Array,deep: int) -> int:
	var into := spills(d,flow,deep)
	var mask := 0
	for side in 2:
		if into[side]>0:
			d[KEY].beds[side].wet = d.minute
			mask |= 1<<side
	return mask

static func label(d: Dictionary,code: String) -> String:
	return d.get("labels",{}).get(code,B.title(code))

## Use the live flower as the mother, even after a later replant. Both
## original impressions remain untouched. Only genuinely new lines are offered.
## The caller also checks free hands through the ordinary rain command path.
static func crosses(d: Dictionary, side: int) -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	if side not in [0,1] or not H._whole(d.get("minute"),0,H.FOREVER) \
			or not d.get("seen") is bool or not d.seen \
			or not d.get("rain") is Dictionary or not d.get("lines") is Dictionary \
			or not B.valid(d.get("brush")) or not d.has(KEY):
		return options
	var r: Dictionary = d.rain
	if not H._whole(r.get("cast"),-1,-1) or not H._whole(r.get("sight"),0,7) \
			or not H._whole(r.get("pour"),-1,d.minute):
		return options
	for field in ["bank","wet"]:
		if not r.get(field) is Array or r[field].size()!=2:
			return options
	for i in 2:
		if not H._whole(r.bank[i],-1,d.minute) or not H._whole(r.wet[i],0,6):
			return options
	for code in d.lines:
		if not B.valid(code) or not d.lines[code] is Dictionary:
			return options
	if d.lines.size()>=B.LIMIT or not _line_at(d,d.brush,d.minute) or not valid(d,6) \
			or not both(d) or r.bank[side]<0 or r.wet[side]!=6 or not ready(d,side):
		return options
	var mother: String = at(d,side).line
	if mother==d.brush:
		return options
	for locus in range(1,4):
		var child := B.cross(mother,d.brush,locus)
		if child!="" and child!=mother and not d.lines.has(child):
			options.append({"code":child,"locus":locus})
	return options

static func apply(d: Dictionary, verb: String, side: int, arg: Variant) -> String:
	# book.gd already rejects a closed crossing, a missing leaf or full hands.
	if side not in [0,1] or d.rain.bank[side]<0 or d.rain.cast>=0 or (int(d.rain.sight)&(2<<side))==0:
		return ""
	var rev := revision(d,side)
	if not arg is Array or arg.is_empty() or not arg[0] is int or arg[0]!=rev:
		return ""
	var current := at(d,side)
	if verb=="sill_cross":
		if arg.size()!=5 or not arg[1] is String or not arg[2] is String or not arg[3] is int \
				or not arg[4] is String or arg[2]!=d.brush:
			return ""
		# Recompute the available children at contact. Never trust a preview
		# or overwrite an existing line's parents and first-cross memory.
		for option: Dictionary in crosses(d,side):
			if arg[1]!=touch_for(current.line) or arg[3]!=option.locus or arg[4]!=option.code:
				continue
			var child: String = option.code
			d.lines[child] = {"mother":current.line,"donor":d.brush,"locus":arg[3],"day":int(d.minute/H.DAY)}
			KEPT.keep(d,"flower",child)
			d.selected = child
			d.brush = ""
			return "%s! I’ll keep a seed in my book." % label(d,child)
		return ""
	if verb=="sill_sow":
		if arg.size()!=2 or rev>=LIMIT or not _line_at(d,arg[1],d.minute) or current.get("line","")==arg[1]:
			return ""
		if not d.has(KEY):
			d[KEY] = _new()
		d[KEY].beds[side] = {"rev":rev+1,"line":arg[1],"set":d.minute,"wet":-1}
		return "I’ll send some rain over the brim."
	if current.is_empty() or arg.size()<2 or not arg[1] is String or not ready(d,side) or arg[1]!=touch_for(current.line):
		return ""
	if verb=="sill_print":
		if arg.size()!=2 or not print_at(d,side).is_empty():
			return ""
		var imprint := current.duplicate()
		imprint.at = d.minute
		d[KEY].prints[side] = imprint
		if not both(d):
			return "A petal print. I’ll save room for the other bank."
		return "Both prints! I could take some pollen home too." if d.brush=="" else "Two flowers, one stream. I’ll keep this."
	if verb=="sill_pollen":
		if arg.size()!=3 or not arg[2] is String or d.brush!=arg[2] or d.brush==current.line:
			return ""
		d.brush = current.line
		return "A little pollen to try back home."
	return ""

static func hint(d: Dictionary, side: int) -> String:
	var flower := at(d,side)
	if flower.is_empty():
		return "A little place for a seed."
	if flower.wet<0:
		return "A little rain over the brim should reach those roots."
	if growth(flower,d.minute)<1.0:
		return "The leaves are uncurling. I can come back in a few minutes."
	if not ready(d,side):
		match B.gene(flower.line,B.HABIT):
			0: return "This one wakes in the morning."
			2: return "It’ll open in shade. The sun dips here after four."
			3: return "It likes the cool of evening."
			4: return "It likes the warmth of the day."
	if not print_at(d,side).is_empty():
		if d.brush==flower.line:
			return "The brush is all dusty. I could try it on a flower back home."
		return "I could carry some of its pollen home."
	return "Could the petals make a print on a leaf?"
