extends RefCounted
## The nursery runs on the same world minutes, water and feeding amounts as
## the original meadow. Fixed units keep a whole night identical to one
## minute at a time. No random rolls or real-time state enter the save.
const B := preload("res://features/hollow/glen/seed_book.gd")
const DEF := preload("res://features/ecology/plants/defs/meadow_flower.tres")
const CREEK := preload("res://features/hollow/creek/bank.gd")
const UNITS := 960
const DAY := 1440
const TERM := 21
const YEAR := DAY*TERM*4
const SLOT := 10
const WILD := 6
const BERRY := 7
const RIPEN := 150
const FLIERS := ["bee","moth","butterfly"]
const RAIL := 8
const BREATH := 52
const FOREVER := 525600000

static func capacity() -> int:
	return roundi(DEF.nectar_capacity * UNITS)

static func per_minute() -> int:
	return roundi(DEF.nectar_per_hour * UNITS / 60.0)

static func sip() -> int:
	return roundi(CREEK.SIP * UNITS)

static func bloom_age() -> int:
	return roundi(DEF.stage_minutes[0] + DEF.stage_minutes[1])

static func water() -> int:
	return roundi(DEF.moist_minutes(DEF.start_moisture,1000000.0))

static func fresh() -> Dictionary:
	return {"shade":-1,"reed":-1,"moving":-1,"carry":"","blocked":-1,"learned":false,
		"berry":{"raised":false,"fed":-1,"picked":-1,"age":0,"drink":water(),"line":""}}

static func upgrade(d: Dictionary) -> void:
	if not d.has("habitat"):
		d.habitat = fresh()
	for p: Dictionary in d.beds:
		if p.is_empty():
			continue
		if not p.has("charge"):
			p.charge = capacity() if p.age >= bloom_age() else 0
		if not p.has("breath"):
			p.breath = -1

static func _whole(v: Variant, low: int, high: int) -> bool:
	return (v is float or v is int) and is_finite(v) and v >= low and v <= high and floorf(v) == v

static func valid(d: Dictionary) -> bool:
	# Early books had no habitat fields. Upgrade them only after validation.
	if not d.has("habitat"):
		for p: Dictionary in d.beds:
			if p.has("charge") or p.has("breath"):
				return false
		return true
	var h: Variant = d.habitat
	if not h is Dictionary or not h.get("berry") is Dictionary or not h.get("learned") is bool:
		return false
	for field in ["moving","shade","reed"]:
		if not _whole(h.get(field),-1,5):
			return false
	if h.moving != -1 and d.beds[int(h.moving)].is_empty():
		return false
	var b: Dictionary = h.berry
	if not _whole(h.get("blocked"),-1,d.minute) or not _whole(b.get("fed"),-1,d.minute) \
		or not _whole(b.get("picked"),-1,int(d.minute/DAY)) or not _whole(b.get("drink"),0,water()) \
		or not _whole(b.get("age"),0,RIPEN) or not b.get("raised") is bool:
		return false
	for line in [h.get("carry"),b.get("line")]:
		if not line is String or (line != "" and (not d.lines.has(line) or not B.feeds(line,"bee"))):
			return false
	if (b.fed < 0) != (b.line == "") or (b.fed < 0 and b.age != 0) or (b.fed >= 0 and b.age > d.minute-b.fed):
		return false
	for p: Dictionary in d.beds:
		if not p.is_empty() and (not _whole(p.get("charge"),0,capacity()) or not _whole(p.get("breath"),-1,d.minute) \
			or p.age < bloom_age() and p.charge > 0):
			return false
	return true

static func season(d: Dictionary) -> int:
	return floori(float(d.minute)/(DAY*TERM)) % 4

static func hour(d: Dictionary) -> float:
	return float(d.minute % DAY) / 60.0

static func _close(a: int, b: int) -> bool:
	return b >= 0 and b < WILD and (a == b or absi(a-b) == 3 or absi(a-b) == 1 and a/3 == b/3)

static func _opens(d: Dictionary, n: int, singer: int) -> bool:
	var p: Dictionary = d.beds[n]
	if p.is_empty() or p.age < bloom_age() or p.drink == 0:
		return false
	var h: Dictionary = d.habitat
	var trait_id := B.gene(p.code,B.HABIT)
	if trait_id == 0 and season(d) == 3 and hour(d) < 6.75:
		return false
	var shade: bool = n == h.shade or n in [3,4,5]
	var hum: bool = n == h.reed or _close(n,singer)
	var warm: bool = n in [2,5] and d.restoration == 3 or p.breath >= 0 and d.minute - p.breath < BREATH
	# The wild flower wakes when Chibi tickles it. A garden daisy responds
	# the same way. A Snow cup needs breath or the sheltered end of the row.
	if trait_id == 4 and p.warmed == int(d.minute / DAY):
		return true
	if trait_id == 4 and (n == h.shade or season(d) == 3 and hour(d) < 10.0):
		return false
	return B.opens(p.code,hour(d),hum,shade,warm)

static func _perch(d: Dictionary, who: String, singer := -1) -> int:
	var turn := int(d.minute / SLOT)
	var start := (turn + int(d.minute / DAY)) % 7
	var best := -1
	var amount := -1
	for step in 7:
		var n := (start+step) % 7
		var p: Dictionary = d.beds[n]
		if p.is_empty() or p.charge < sip() or not B.feeds(p.code,who) or not _opens(d,n,singer):
			continue
		if p.charge > amount:
			best = n
			amount = p.charge
	return best

static func _singer(d: Dictionary) -> int:
	if hour(d) < 5.0 or hour(d) >= 19.0:
		return -1
	return _perch(d,"bee")

static func awake(d: Dictionary, n: int, nearby_bee := true) -> bool:
	return _opens(d,n,_singer(d) if nearby_bee else -1)

static func ready_for_dust(d: Dictionary) -> bool:
	var b: Dictionary = d.habitat.berry
	return b.drink > 0 and b.fed < 0 and b.picked < int(d.minute / DAY)

static func ripe(d: Dictionary) -> bool:
	var b: Dictionary = d.habitat.berry
	return b.fed >= 0 and b.age == RIPEN

static func rail_taken(d: Dictionary) -> bool:
	return season(d) == 1 and hour(d) >= 7.0 and hour(d) < 11.0 and int(d.minute / SLOT)%3 != 2 \
		and _perch(d,"butterfly") == -1

static func _inspect(d: Dictionary, who: String) -> int:
	for i in WILD:
		var p: Dictionary = d.beds[i]
		if not p.is_empty() and p.age >= bloom_age() and p.drink > 0 and B.notices(p.code,who) and not B.reaches(p.code,who):
			return i
	return -1

static func visits(d: Dictionary) -> Dictionary:
	var h := hour(d)
	var sunlight := h >= 5.0 and h < 19.0
	var singer := _singer(d)
	var result := {"bee":-1 if sunlight else -2,"butterfly":-1 if sunlight else -2,
		"snail":-1, "moth":-1 if h >= 16.0 or h < 8.0 or d.restoration >= 2 else -2}
	if h < 5.0:
		return result
	for who: String in FLIERS:
		if result[who] == -2:
			continue
		if who == "bee" and d.habitat.carry != "" and ready_for_dust(d):
			result.bee = BERRY if d.habitat.berry.raised and not rail_taken(d) else RAIL
			continue
		if who == "butterfly" and rail_taken(d):
			result.butterfly = RAIL
			continue
		var n := _perch(d,who,singer)
		# The wrong shape can smell inviting. Sometimes have a closer
		# look, then leave every drop for a visitor who fits.
		if int(d.minute / SLOT) % 7 == 3:
			var peek := _inspect(d,who)
			if peek >= 0 and peek not in result.values():
				n = peek
		result[who] = n
	return result

static func _grow(d: Dictionary, count: int) -> void:
	if count <= 0:
		return
	var age := bloom_age()
	var cap := capacity()
	var rate := per_minute()
	for n in 7:
		var p: Dictionary = d.beds[n]
		if p.is_empty():
			continue
		var fed: bool = n == WILD or n >= 3 and d.restoration >= 2
		var wet := count if fed else mini(count,p.drink)
		var open_time := maxi(0,wet-(age-p.age))
		p.charge = mini(cap,p.charge + open_time*rate)
		p.age = mini(age,p.age+wet)
		p.drink = water() if fed else p.drink-wet
	var b: Dictionary = d.habitat.berry
	var wet_berry := count if d.restoration >= 2 else mini(count,b.drink)
	if b.fed >= 0:
		b.age = mini(RIPEN,b.age+wet_berry)
	b.drink = water() if d.restoration >= 2 else b.drink-wet_berry
	d.minute += count

static func _supper(d: Dictionary) -> void:
	var h: Dictionary = d.habitat
	if hour(d) < 5.0:
		h.carry = ""
		return
	var route := visits(d)
	# A carrier rests if the rail is in the way. She will try again on
	# another flight. Dry roots and nightfall never take fruit away.
	if route.bee == BERRY:
		h.berry.fed = d.minute
		h.berry.line = h.carry
	elif route.bee == RAIL and not h.berry.raised and h.blocked < 0:
		h.blocked = d.minute
	h.carry = ""
	for who: String in FLIERS:
		var n: int = route[who]
		if n < 0 or n > WILD:
			continue
		var p: Dictionary = d.beds[n]
		if not B.feeds(p.code,who):
			continue
		p.charge -= mini(p.charge, sip()*(2 if d.friends[who] > 0 else 1))
		if who == "bee" and ready_for_dust(d):
			h.carry = p.code

static func advance(d: Dictionary, to_minute: int) -> void:
	# Resolve the end of each flight once. At the nightly rest all tended
	# plants refill, untended ones stay safe, and no pollen is in flight.
	# After a whole growing year there are no untried seasonal conditions.
	var limit: int = d.minute + 3*DAY + YEAR
	while d.minute < to_minute:
		if d.minute > limit and d.minute % DAY == 280 and to_minute - d.minute >= YEAR:
			d.minute += int((to_minute-d.minute)/YEAR)*YEAR
			continue
		var end := mini(to_minute,d.minute+SLOT-(d.minute % SLOT))
		if end % SLOT == 0:
			_grow(d,end-1-d.minute)
			_supper(d)
			_grow(d,1)
		else:
			_grow(d,end-d.minute)
