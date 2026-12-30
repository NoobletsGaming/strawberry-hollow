extends RefCounted
## A mouse gathers spare seeds, then comes back with one of her own.
## No packet is consumed. A missed visit keeps the parcel for later.
const H := preload("res://features/hollow/glen/habitat.gd")
const B := H.B
const KEPT := preload("res://features/hollow/glen/kept.gd")
const WAIT := 92
const NAMES := ["met_mouse","share_seed","take_seed"]

static func fresh() -> Dictionary:
	return {"met":-1,"offered":-1,"line":"","gift":"","partner":"","trait":0,
		"collected":-1,"last":"","visits":0}

static func eligible(d: Dictionary) -> bool:
	if not d.seen:
		return false
	if d.nest.met >= 0 or d.restoration > 0 or d.last_tag > 3 or d.habitat.berry.fed >= 0:
		return true
	return d.get("memories",{}).has("flower")

static func pending(d: Dictionary) -> bool:
	return d.nest.gift != ""

static func ready(d: Dictionary) -> bool:
	return pending(d) and d.minute-d.nest.offered >= WAIT

static func shareable(d: Dictionary) -> bool:
	return eligible(d) and not pending(d) and (d.nest.offered < 0 or int(d.nest.offered/H.DAY) < int(d.minute/H.DAY))

static func valid(d: Dictionary) -> bool:
	if not d.has("nest"):
		return true
	var n: Variant = d.nest
	if not n is Dictionary:
		return false
	for key in ["met","offered"]:
		if not H._whole(n.get(key),-1,d.minute):
			return false
	if not H._whole(n.get("collected"),-1,int(d.minute/H.DAY)) or not H._whole(n.get("visits"),0,int(d.minute/H.DAY)+1) \
			or not H._whole(n.get("trait"),0,3):
		return false
	for key in ["line","partner","last"]:
		if not n.get(key) is String or (n[key] != "" and not d.lines.has(n[key])):
			return false
	if not n.get("gift") is String:
		return false
	if (n.visits > 0) != (n.last != "") or (n.visits > 0) != (n.collected >= 0):
		return false
	if n.met >= 0 and not d.seen:
		return false
	if n.offered < 0:
		return n.line == "" and n.partner == "" and n.trait == 0 and n.gift == "" and n.visits == 0
	if n.met < 0 or n.offered < n.met or n.line == "" or n.collected > int(d.minute/H.DAY):
		return false
	if n.gift == "":
		return n.trait == 0 and n.partner == "" and n.visits > 0 and n.collected*H.DAY+H.DAY-1 >= n.offered+WAIT
	if not B.valid(n.gift) or n.collected > int(n.offered/H.DAY):
		return false
	if n.trait == 0:
		return n.partner == "" and n.gift in B.ROOTS
	return n.partner != "" and n.gift not in [n.line,n.partner] and B.cross(n.line,n.partner,int(n.trait)) == n.gift

static func _choice(d: Dictionary, seed: String) -> Dictionary:
	# The flower a player offers supplies the shape. The mouse knows which
	# other plants have seeds in the case. In each season she favours a
	# different detail, and avoids making duplicates while she can.
	var today := int(d.minute/H.DAY)
	var shift := int(today/H.TERM)%4
	var lines: Array = d.lines.keys()
	lines.sort()
	for step in 3:
		var trait_index := 1+posmod(int([1,2,0,1][shift])+step,3)
		for i in lines.size():
			var donor: String = lines[posmod(i+today,lines.size())]
			var child := B.cross(seed,donor,trait_index)
			if not d.lines.has(child):
				return {"gift":child,"partner":donor,"trait":trait_index}
	for i in 6:
		var root: String = B.ROOTS[(2+shift+i)%6]
		if not d.lines.has(root):
			return {"gift":root,"partner":"","trait":0}
	return {"gift":B.ROOTS[(2+today)%6],"partner":"","trait":0}

static func apply(d: Dictionary, action: String, arg: Variant) -> String:
	if not eligible(d):
		return ""
	var n: Dictionary = d.nest
	match action:
		"met_mouse":
			if n.met >= 0:
				return ""
			n.met = d.minute
			return "She’s found the seeds I dropped."
		"share_seed":
			if not shareable(d) or not arg is String or not d.lines.has(arg):
				return ""
			if n.met == -1:
				n.met = d.minute
			n.offered = d.minute
			n.line = arg
			n.merge(_choice(d,arg),true)
			return "Just one seed. She’s turning it over in her paws."
		"take_seed":
			if not ready(d):
				return ""
			var code: String = n.gift
			if not d.lines.has(code):
				d.lines[code] = {} if n.trait == 0 else {"mother":n.line,"donor":n.partner,"locus":n.trait,"day":int(d.minute/H.DAY)}
			d.selected = code
			n.gift = ""
			n.partner = ""
			n.trait = 0
			n.last = code
			n.collected = int(d.minute/H.DAY)
			n.visits += 1
			KEPT.keep(d,"mouse",code)
			return "A %s seed, wrapped in a leaf! For me?" % d.labels.get(code,B.title(code))
	return ""
