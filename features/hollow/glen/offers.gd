extends RefCounted
## Build prompts from real conditions. A player can walk away at any time.
const G := preload("res://features/hollow/glen/garden.gd")
const B := G.BOOK

static func add(actions: Array, verb: String, label: String, words: String, n := -1, value: Variant = "") -> void:
	actions.append({"verb":verb, "label":label, "words":words, "site":n, "value":value})

static func bed(d: Dictionary, n: int) -> Array:
	var choices := []
	var p: Dictionary = d.beds[n]
	var kit: Dictionary = d.habitat
	if kit.moving >= 0:
		if n == kit.moving:
			add(choices,"move","Untie the loop","I can leave it here.",n)
		elif n != G.WILD:
			var name := G.title(d,d.beds[kit.moving].code)
			add(choices,"place","Set it down" if p.is_empty() else "Swap pots","Bring my %s over here?" % name,n)
	if p.is_empty():
		if n >= 0 and n < G.WILD and G.FERRY.carrying(d):
			var pot: Dictionary = d.ferry.tray[0]
			add(choices,"plant_out","Set a cutting","My %s has roots already. It’ll like the soil here." % G.title(d,pot.code),n,pot.tag)
		var lines: Array = d.lines.keys()
		lines.erase(d.selected)
		lines.push_front(d.selected)
		# The last handful stays close. The complete family record lives at
		# the seed case, so the button to change activities stays reachable.
		for line in lines.slice(0,5):
			add(choices,"plant","Sow "+G.title(d,line),"%s   ·   %s   ·   %s" % [
				B.detail(line,1).capitalize(), B.detail(line,2),B.detail(line,3)],n,line)
		if lines.size() > 5:
			add(choices,"case","Choose a packet","I’ll look through the rest of my seeds.")
		if kit.shade == n:
			add(choices,"shade","Fold the leaf","I can use this patch of shade somewhere else.",n)
		if kit.reed == n:
			add(choices,"reed","Take the reed","I can hum to a different flower.",n)
		return choices
	var title := G.title(d,p.code)
	var ripe := G.mature(p)
	var thirsty := G.thirsty(p)
	if n == G.WILD:
		add(choices,"tickle","Tickle a petal","One little petal is sticking out." if d.tickled < 0 \
			else "I know just where it tickles.",n)
	elif thirsty:
		add(choices,"water","Give a drink","My %s has gone a little limp." % title,n)
	elif not ripe:
		var words: String = ["There’s a curl of green!","Two tiny leaves.","It’s reaching for the light.",
			"The bud is still tucked in.","A little colour is peeking out."][mini(4,int(G.growth(p)*5.0))]
		add(choices,"look","Look closer",words,n)
	for option: Dictionary in G.cross_choices(d,n):
		var code: String = option.code
		var trait_name := B.detail(code,option.locus)
		var label := "Keep "+trait_name
		if option.locus == B.SCENT:
			label = "Scent of "+trait_name
		elif option.locus == B.HABIT:
			label = ["At first light","With a hum","In the shade","At dusk","A warm rim","Warm breath"][B.gene(code,B.HABIT)]
		var note := "%s could borrow %s. I’ll call it %s." % [title,trait_name,G.title(d,code)]
		if not option.new:
			note = "I’ve already pressed %s. I can plant it again." % G.title(d,code)
		if n != G.WILD:
			add(choices,"cross",label,note,n,option.locus)
	if n != G.WILD and ripe and not thirsty and not G.awake(d,n):
		if p.code[1] == "5":
			add(choices,"breathe","Breathe softly","I could warm the rim with my breath.",n)
		elif p.code[1] == "1":
			add(choices,"reed","Try a reed","This bell likes the sound of wings.",n)
		elif p.code[1] == "2":
			add(choices,"shade","Unfold a leaf","One soft shadow on the bud…",n)
		else:
			var words: String = ["The cup opens at first light.","It’s listening for a hum.","It likes a shadow.",
				"The evening air will open it.","The rim needs a little sun.","A warm breath will do."][B.gene(p.code,B.HABIT)]
			add(choices,"look","Look closer",words,n)
	if G.awake(d,n) and d.brush != p.code:
		add(choices,"pollen","Take pollen",title+"   ·   "+B.detail(p.code,1)+"   ·   "+B.detail(p.code,2),n)
	if n != G.WILD and ripe:
		add(choices,"tickle","Tickle a petal","I wonder if my "+title+" will open.",n)
	if n != G.WILD and not thirsty and p.drink < 1180 and (n < 3 or d.restoration < 2):
		add(choices,"water","Give a drink","A little water for later.",n)
	if n != G.WILD:
		if kit.moving < 0:
			add(choices,"move","Move this pot","I’ll tie a loop, then choose another place for it.",n)
		if kit.shade == n or p.code[1] == "2" and G.awake(d,n):
			add(choices,"shade","Fold the leaf" if kit.shade == n else "Give shade","A shadow here could change the whole tune.",n)
		if kit.reed == n or p.code[1] == "1" and G.awake(d,n):
			add(choices,"reed","Take the reed" if kit.reed == n else "Try a reed","A little music for my %s." % title,n)
		add(choices,"lift","Lift and keep","Lift my %s and save a cutting for later?" % title,n)
	return choices

static func actor(d: Dictionary, who: String) -> Array:
	var choices := []
	var today := G.day(d)
	if who == "bee" and d.brushed != today:
		add(choices,"brush","Brush her coat","A little pollen on your shoulder there.",-1,who)
	if who == "butterfly":
		add(choices,"paint","Paint her wings","She’s holding very still for me.",-1,who)
	if who == "snail":
		if d.teatime != today and d.honey > 0:
			add(choices,"tea","Pour gold tea","He’s brought two cups.",-1,who)
		if d.last_post != today:
			add(choices,"deliver","Send a cutting","A %s for a neighbour?" % G.title(d,d.selected),-1,d.selected)
	if d.met[who] != today:
		add(choices,"greet",["Hum together","Say hello","Greet the postman","Hold out a hand"][G.ACTORS.find(who)],
			["I can almost hum that low.","She’s following the sunlight.","His letters smell of mint.",
				"She was hiding on the shady side."][G.ACTORS.find(who)],-1,who)
	else:
		add(choices,"watch","Sit together",["She hums when she sees me.","Oh, I know those spots.",
			"He’s reading his own mail.","She folds her wings like a letter."][G.ACTORS.find(who)],-1,who)
	return choices

static func table(d: Dictionary) -> Array:
	var choices := []
	if d.picnic != G.day(d):
		add(choices,"picnic","Share a bun" if d.fruit else "Have toast",
			"A table for two. I’ll leave the other seat free.")
	else:
		add(choices,"rest","Sit for a while","The teapot’s still warm.")
	return choices

static func mill(d: Dictionary) -> Array:
	var choices := []
	var stage: int = d.restoration
	if (stage == 0 and d.tickled < 0) or (stage == 1 and d.brushed < 0 and d.last_post < 0) \
			or (stage == 2 and not has_cross(d)) or stage == 3:
		add(choices,"rest","Look closer",mill_words(d))
	else:
		add(choices,"mend",["Fit the leaf","Turn the wheel","Open the vent"][stage],mill_words(d))
	return choices

static func has_cross(d: Dictionary) -> bool:
	for line: Dictionary in d.lines.values():
		if not line.is_empty():
			return true
	return false

static func mill_words(d: Dictionary) -> String:
	match d.restoration:
		0:
			return "I need a curled leaf. The wild daisy might have one." if d.tickled < 0 \
				else "This little leaf fits along the broken spout."
		1:
			return "Maybe the postman or the bee could help me turn it." if d.brushed < 0 and d.last_post < 0 \
				else "One good push together should do it."
		2:
			return "A flower of my own might like the warm air below." if not has_cross(d) \
				else "The roots under my new flower are warm."
	return "The shady beds get a drink. Warm air rises through the moss."

static func berry(d: Dictionary) -> Array:
	var choices := []
	var h: Dictionary = d.habitat
	var b: Dictionary = h.berry
	var words := "A clear run from the cups, all the way to the strawberry."
	if G.H.ripe(d) and d.fruit < 99:
		add(choices,"gather","Pick a berry","It’s red all the way to the tip.",G.H.BERRY)
	if b.drink == 0:
		add(choices,"water","Give a drink","The little strawberry is waiting for me.",G.H.BERRY)
	if not b.raised:
		add(choices,"prop","Prop it up","She turns back at the rail. That seed tin might help." if h.blocked >= 0 else "I could stand the strawberry on a seed tin.",G.H.BERRY)
	if b.fed >= 0:
		words = "A yellow print on the petal! She came from my %s." % G.title(d,b.line)
		if G.H.ripe(d):
			words = "It’s red all the way to the tip."
		elif b.age > G.H.RIPEN*.35:
			words = "A green strawberry. Look, the very tip is turning pink."
	elif b.picked == G.day(d):
		words = "I can see a new bud tucked under the leaves."
	elif G.H.rail_taken(d):
		words = "Someone’s warming her wings on the rail. She might like a sunny daisy."
	elif not b.raised:
		words = "The top rail is just as high as the flower."
	elif G.H._singer(d) < 0:
		words = "A bee needs an open cup to start her rounds."
	add(choices,"berry","Watch the rail",words,G.H.BERRY)
	if b.raised:
		add(choices,"prop","Lower the pot","I can slip the seed tin out again.",G.H.BERRY)
	if b.drink > 0 and b.drink < G.moist_life()-240 and d.restoration < 2:
		add(choices,"water","Give a drink","It might like a little more water.",G.H.BERRY)
	return choices
