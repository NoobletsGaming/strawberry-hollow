extends RefCounted
## The nursery belongs to this adventure. Every change is a function of
## a settled garden and its existing WorldClock minute, including after sleep.
const RAIN := preload("res://features/hollow/glen/rain/book.gd")
const FERRY := preload("res://features/hollow/glen/ferry_book.gd")
const DYES := preload("res://features/hollow/glen/colour_book.gd")
const OAK := preload("res://features/hollow/glen/oak_book.gd")
const RIVER := preload("res://features/hollow/glen/river_book.gd")
const MAKE := preload("res://features/hollow/glen/making.gd")
const WALK := preload("res://features/hollow/glen/outing.gd")
const BOOK := preload("res://features/hollow/glen/seed_book.gd")
const NEST := preload("res://features/hollow/glen/nest.gd")
const KEPT := preload("res://features/hollow/glen/kept.gd")
const E := preload("res://features/hollow/glen/evening.gd")
const H := preload("res://features/hollow/glen/habitat.gd")
const FLOWER := H.DEF
const DAY := H.DAY
const TERM := H.TERM
const WILD := 6
const ACTORS := ["bee","butterfly","snail","moth"]
const SEASONS := ["Spring","Summer","Autumn","Winter"]
const GIFTS := {"bee":"1111", "butterfly":"4444", "snail":"2222", "moth":"3333"}
const FOREVER := H.FOREVER
const MAX_PLANTS := FERRY.BIGGEST

static func bloom_age() -> int:
	return H.bloom_age()

static func moist_life() -> int:
	return H.water()

static func _plant(code: String, tag: int, mature := false) -> Dictionary:
	return {"code":code,"tag":tag,"age":bloom_age() if mature else 0,
		"drink":moist_life(), "picked":-1, "warmed":-1, "charge":H.capacity() if mature else 0, "breath":-1}

static func new_garden(minute: int) -> Dictionary:
	return {"minute":minute,"rain":RAIN.fresh(),"ferry":FERRY.fresh(),"river":RIVER.fresh(),"dyes":DYES.fresh(),"hazel":OAK.fresh(),"house":MAKE.fresh(),"habitat":H.fresh(),"evening":E.fresh(),"memories":{},"nest":NEST.fresh(),"outing":WALK.fresh(), "seen":false, "last_tag":3, "restoration":0,
		"beds":[_plant("0000",1,true), {}, {}, _plant("1111",2,true), {}, {}, _plant("4444",3,true)],
		"lines":{"0000":{}, "1111":{}}, "labels":{}, "selected":"0000", "brush":"", "press":"",
		"paint":[0,0,0,0,0,0,0,0,0,0,0,0], "brushed":-1, "tickled":-1,
		"picnic":-1, "last_gift":"", "last_post":-1, "teatime":-1, "honey":0, "fruit":0,
		"friends":{"bee":0, "butterfly":0, "snail":0, "moth":0},
		"met":{"bee":-1, "butterfly":-1, "snail":-1, "moth":-1},
		"sighted":[], "shared":{}, "basin":-1}

static func day(data: Dictionary) -> int:
	return int(data.minute / DAY)

static func hour(data: Dictionary) -> float:
	return float(data.minute % DAY) / 60.0

static func season(data: Dictionary) -> int:
	return floori(float(day(data)) / TERM) % 4

static func advance(data: Dictionary, minute: int) -> bool:
	if minute < data.minute or minute > FOREVER:
		return false
	if minute == data.minute:
		return true
	# The borrowed pots wait for their gardener. Leaving the valley for a
	# year before first visiting should still give the same first morning.
	if data.seen:
		H.advance(data,minute)
		MAKE.advance(data)
	else:
		data.minute = minute
	return true

static func growth(p: Dictionary) -> float:
	if p.is_empty():
		return 0.0
	# Match the original meadow's poses. Stage one ends at a closed bud,
	# stage two reveals colour and unfolds the rim.
	var minutes := float(p.age)
	if minutes <= FLOWER.stage_minutes[0]:
		return .60 * minutes / FLOWER.stage_minutes[0]
	return .60 + .40 * (minutes - FLOWER.stage_minutes[0]) / FLOWER.stage_minutes[1]

static func thirsty(p: Dictionary) -> bool:
	return not p.is_empty() and p.drink == 0

static func mature(p: Dictionary) -> bool:
	return not p.is_empty() and p.age >= bloom_age()

static func ripe(data: Dictionary, n: int) -> bool:
	return n == H.BERRY and H.ripe(data)

static func awake(data: Dictionary, n: int, humming := true) -> bool:
	return H.awake(data,n,humming)

static func visits(data: Dictionary) -> Dictionary:
	return H.visits(data)

static func title(data: Dictionary, code: String) -> String:
	return data.get("labels",{}).get(code,BOOK.title(code))

static func permitted_name(label: Variant) -> bool:
	if not label is String or label.length() > 18 or label.is_empty() or label.strip_edges() != label:
		return false
	for i in label.length():
		var cp: int = label.unicode_at(i)
		if cp < 32 or cp == 127 or cp in [8232,8233] or cp >= 8234 and cp <= 8238:
			return false
	return true

static func _learn(data: Dictionary, code: String) -> bool:
	if data.lines.has(code):
		return false
	data.lines[code] = {}
	return true

static func _greet(data: Dictionary, actor: String) -> bool:
	if data.met[actor] == day(data):
		return false
	data.met[actor] = day(data)
	data.friends[actor] = mini(3, data.friends[actor]+1)
	if actor not in data.sighted:
		data.sighted.append(actor)
	return true

static func cross_choices(data: Dictionary, n: int) -> Array:
	var choices := []
	var p: Dictionary = data.beds[n]
	if data.brush == "" or not awake(data,n):
		return choices
	for locus in range(1,4):
		var line := BOOK.cross(p.code,data.brush,locus)
		if line != p.code:
			choices.append({"code":line,"locus":locus,"new":not data.lines.has(line)})
	return choices

static func _valid_palette(value: Variant) -> bool:
	if not value is Array or value.size() != 12:
		return false
	for item in value:
		if not whole(item,0,7):
			return false
	return true

## A refused action leaves every field alone. View effects only start after
## the candidate has been accepted and stored by the owning participant.
static func apply(data: Dictionary, action: String, n := -1, arg: Variant = "") -> String:
	var today := day(data)
	if action in ["skip","invite","eat","ramble","part","find"]:
		return WALK.apply(data,action,arg)
	if action == "arrive":
		if data.seen:
			return ""
		data.seen = true
		return "A whole glen of my own to tend."
	if not data.seen:
		return ""
	if action == "share_view" and not data.memories.has("cups") and hour(data) >= 9.0 and hour(data) < 18.0:
		KEPT.keep(data,"cups","1111")
		return "Two little tea rings. One on top of the other."
	if action in RAIN.NAMES:
		return RAIN.apply(data,action,n,arg)
	if action in FERRY.NAMES:
		return FERRY.apply(data,action,n,arg)
	if FERRY.carrying(data) and (action in ["lift_board","carry_again"] or action == "gather_patch" and n == 2):
		return ""
	if action in DYES.NAMES:
		return DYES.apply(data,action,arg)
	if action in OAK.NAMES:
		return OAK.apply(data,action,arg)
	if action in RIVER.NAMES:
		return RIVER.apply(data,action,arg)
	if action in MAKE.NAMES:
		return MAKE.apply(data,action,n,arg)
	if action in NEST.NAMES:
		return NEST.apply(data,action,arg)
	if action in E.NAMES:
		var result := E.apply(data,action,arg)
		if action == "witness" and not result.is_empty():
			KEPT.keep(data,"wing",data.evening.line)
		return result
	if action == "choose" and arg is String and data.lines.has(arg):
		data.selected = arg
		return "A packet of %s in my pocket." % title(data,arg)
	if action == "name" and arg is Dictionary and arg.get("code") is String and data.lines.has(arg.code) \
			and arg.get("label") is String:
		var word: String = arg.label.strip_edges()
		if word == "" or word == BOOK.title(arg.code):
			data.labels.erase(arg.code)
			return "I left room on the packet."
		if not permitted_name(word):
			return ""
		data.labels[arg.code] = word
		return "I think %s suits you." % word
	if action == "put_away" and data.brush != "":
		data.brush = ""
		return "The brush is clean again."
	if action in ["greet","sight","brush","paint","tea","deliver"]:
		var who: String = "bee" if action == "brush" else "butterfly" if action == "paint" \
			else "snail" if action in ["tea","deliver"] else str(arg)
		if who not in ACTORS or visits(data)[who] == -2:
			return ""
		match action:
			"sight":
				if who in data.sighted:
					return ""
				data.sighted.append(who)
				return "There you are."
			"brush":
				if data.brushed == today:
					return ""
				data.brushed = today
				_greet(data,who)
				data.honey = mini(99,data.honey + 1)
				return "A puff of gold for the kettle. She’s humming again."
			"paint":
				if not _valid_palette(arg) or data.paint == arg:
					return ""
				_greet(data,who)
				data.paint = arg.duplicate()
				_learn(data,"4444")
				return "My colours flew away on two little wings."
			"tea":
				if data.teatime == today or data.honey < 1:
					return ""
				data.honey -= 1
				data.teatime = today
				_greet(data,who)
				_learn(data,"2222")
				return "The postman left a Creek bell under his saucer."
			"deliver":
				if data.last_post == today or not data.lines.has(arg):
					return ""
				data.last_post = today
				data.last_gift = arg
				data.shared[arg] = today
				_greet(data,who)
				return "He’ll show them how to grow my %s." % title(data,arg)
			"greet":
				if not _greet(data,who):
					return ""
				if _learn(data,GIFTS[who]):
					return "Oh. You brought a %s seed!" % BOOK.title(GIFTS[who])
				return {"bee":"She knows the tune I hum.","butterfly":"A tiny foot on my thumb.",
					"snail":"He saved me the sunny seat.","moth":"A soft wing against my wrist."}[who]
	if action == "picnic":
		if data.picnic == today:
			return ""
		data.picnic = today
		if data.fruit > 0:
			data.fruit -= 1
			_learn(data,"5555")
			KEPT.keep(data,"jam","5555")
			return "A warm berry bun. There’s a Snow cup seed in the paper."
		return "I can hear the whole glen over my toast."
	if action == "mend":
		match data.restoration:
			0:
				if data.tickled < 0:
					return ""
				data.restoration = 1
				return "The curled leaf fits! Now the water has a way in."
			1:
				if data.brushed < 0 and data.last_post < 0:
					return ""
				data.restoration = 2
				data.habitat.berry.drink = moist_life()
				for i in range(3,6):
					if not data.beds[i].is_empty():
						data.beds[i].drink = moist_life()
				return "It’s running. The shady row can drink on its own."
			2:
				for item: Dictionary in data.lines.values():
					if not item.is_empty():
						data.restoration = 3
						_learn(data,"5555")
						return "There’s warm air under the moss. Even a Snow cup could open."
		return ""
	if n == H.BERRY:
		return _strawberry(data,action)
	if n < 0 or n > WILD:
		return ""
	var p: Dictionary = data.beds[n]
	if action == "tickle" and mature(p):
		p.warmed = today
		if n == WILD:
			data.tickled = today
			if _learn(data,"4444"):
				data.selected = "4444"
				return "It giggled! A Wing daisy seed and a curled leaf."
			return "Another little shiver all the way down to the roots."
		return "The petals wriggle against my hand."
	if action == "pollen" and awake(data,n):
		_learn(data,p.code)
		data.brush = p.code
		return "I’ll try this %s pollen on another flower." % title(data,p.code)
	if n == WILD:
		return ""
	var h: Dictionary = data.habitat
	match action:
		"shade","reed":
			if h[action] == n:
				h[action] = -1
				return "The sun’s back." if action == "shade" else "I’ll keep the reed in my basket."
			h[action] = n
			return "The leaf makes a little patch of shade." if action == "shade" else "It hums just like a bee."
		"breathe":
			if not mature(p) or thirsty(p) or p.code[1] != "5":
				return ""
			p.breath = data.minute
			return "My breath is warm enough. Look inside!"
		"move":
			if h.moving == n:
				h.moving = -1
				return "I like you here, after all."
			if p.is_empty() or h.moving >= 0:
				return ""
			h.moving = n
			return "A little loop of string. Now where shall I put this pot?"
		"place":
			if h.moving < 0 or h.moving == n:
				return ""
			var previous: Dictionary = data.beds[h.moving]
			data.beds[h.moving] = p
			data.beds[n] = previous
			if data.restoration >= 2:
				if h.moving >= 3 and not p.is_empty():
					p.drink = moist_life()
				if n >= 3:
					previous.drink = moist_life()
			h.moving = -1
			return "There. The roots came too." if p.is_empty() else "I wonder how they’ll like each other’s places."
		"plant":
			if not p.is_empty() or not data.lines.has(arg) or data.last_tag >= MAX_PLANTS:
				return ""
			data.last_tag += 1
			data.beds[n] = _plant(arg,data.last_tag)
			data.selected = arg
			return "A tiny %s. The first leaves should be out by tomorrow." % title(data,arg)
		"water":
			if p.is_empty() or p.drink == moist_life():
				return ""
			p.drink = moist_life()
			return "There. A drink right down to the roots."
		"lift":
			if p.is_empty() or not data.lines.has(p.code):
				return ""
			data.selected = p.code
			if h.moving == n:
				h.moving = -1
			data.beds[n] = {}
			return "I saved a cutting. I can plant it again."
		"cross":
			if not whole(arg,1,3):
				return ""
			for option: Dictionary in cross_choices(data,n):
				if option.locus != arg:
					continue
				if option.new:
					data.lines[option.code] = {"mother":p.code,"donor":data.brush,"locus":int(arg),"day":today}
					KEPT.keep(data,"flower",option.code)
				data.selected = option.code
				data.brush = ""
				return "%s! I’ll keep a seed in my book." % title(data,option.code)
	return ""

static func whole(value: Variant, low: int, high: int) -> bool:
	return (value is int or value is float) and is_finite(value) and value >= low \
		and value <= high and floorf(value) == value

static func _strawberry(data: Dictionary, action: String) -> String:
	var h: Dictionary = data.habitat
	var b: Dictionary = h.berry
	match action:
		"notice":
			if not h.learned:
				h.learned = true
				return "A strawberry tucked in behind the rail."
		"prop":
			b.raised = not b.raised
			return "An empty seed tin. Can she get over the rail now?" if b.raised else "Back on the moss for now."
		"water":
			if b.drink < moist_life():
				b.drink = moist_life()
				return "A drink for the strawberry."
		"gather":
			if H.ripe(data) and data.fruit < 99:
				b.picked = day(data)
				b.fed = -1
				b.line = ""
				b.age = 0
				data.fruit += 1
				return "Sweet enough for a berry bun. I’ll take it to the table."
	return ""
