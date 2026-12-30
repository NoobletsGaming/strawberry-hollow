extends RefCounted
## Read-only account of the outfit and the things Chibi is actually holding.
## The story owns these facts. Opening the book never grants or equips items.

static func _entry(id: StringName, title: String, words: String, group: StringName, count := 1) -> Dictionary:
	return {"id": id, "title": title, "words": words, "group": group, "count": count}

## Build a page from a settled snapshot. This also makes the page useful in
## tests without manufacturing an opening scene or changing the world.
static func build(state: Dictionary) -> Dictionary:
	var wear := {
		"trainers": bool(state.get("trainers", false)),
		"scarf": bool(state.get("scarf", false)),
		"goggles": bool(state.get("goggles", false)),
		"travel_shoes": bool(state.get("travel_shoes", false)),
	}
	var entries: Array[Dictionary] = [
		_entry(&"hoodie", "Mint hoodie", "A soft pullover with a big pocket and little openings for her thumbs.", &"wearing"),
		_entry(&"shorts", "Rolled shorts", "The lavender hems turn up just above her knees.", &"wearing"),
		_entry(&"socks", "Cream socks", "One cuff has slipped a little lower than the other.", &"wearing"),
	]
	if wear.trainers:
		entries.append(_entry(&"trainers", "Peach trainers", "Two lavender stripes curve around the sides. The rounded toes leave room to bend.", &"wearing"))
	elif wear.travel_shoes:
		entries.append(_entry(&"travel_shoes", "Travel shoes", "The shoes she wore on the way to the new house.", &"wearing"))
	if wear.scarf:
		entries.append(_entry(&"scarf", "Peach scarf", "Two soft tails and a little embroidered strawberry. It feels familiar in her hands.", &"wearing"))
	if wear.goggles:
		entries.append(_entry(&"goggles", "Swimming goggles", "Cream frames, clear aqua lenses and a single lavender strap.", &"wearing"))
	if bool(state.get("map", false)):
		entries.append(_entry(&"map", "Mum’s folded map", "Mum circled the pink tree in pencil. The paper folds small enough to tuck away.", &"carrying"))
	var seeds := maxi(0, int(state.get("seeds", 0)))
	if seeds > 0:
		entries.append(_entry(&"seeds", "Meadow seeds", "Seeds gathered from the wild pods. Plant one in an empty patch of soft earth.", &"carrying", seeds))
	var reeds := maxi(0, int(state.get("reeds", 0)))
	if reeds > 0:
		entries.append(_entry(&"reeds", "Reed bundle", "A bundle of cut reeds that can cover the little rooms in the stump.", &"carrying", reeds))
	var held := StringName(str(state.get("held", "")))
	match held:
		&"dipper": entries.append(_entry(held, "Pip’s dipper", "A small dipper borrowed from Pip to carry a drop to the web.", &"hand"))
		&"can": entries.append(_entry(held, "Watering can", "A little rain for the roots. The drops run down to the soil.", &"hand"))
		&"seed": entries.append(_entry(held, "A seed", "One seed held carefully over its new patch of earth.", &"hand"))
		&"pods": entries.append(_entry(held, "Wild pods", "The ripe pods rustle when Chibi gathers them.", &"hand"))
		&"reeds_hand": entries.append(_entry(held, "Cut reeds", "A handful of reeds for the little rooms in the stump.", &"hand"))
		&"twig": entries.append(_entry(held, "Forked twig", "One end of the twig fits against the other branch.", &"hand"))
		&"moss": entries.append(_entry(held, "Loose moss", "The soft layer lifts by its curled edge and settles over the roof.", &"hand"))
	return {"wear": wear, "entries": entries}

## Called by the story’s book wrapper on opening. The regular equipment and
## inventory used by other levels are deliberately left alone.
static func capture(opening: Node) -> Dictionary:
	if not is_instance_valid(opening):
		return build({})
	var state := {"map": bool(opening.get("map_taken"))}
	var gear: Variant = opening.get("gear")
	if is_instance_valid(gear):
		state["trainers"] = gear.has_item(&"trainers")
		state["scarf"] = gear.has_item(&"scarf")
		state["goggles"] = bool(gear.goggles_worn)
		for shoe in gear._travel_shoes:
			if is_instance_valid(shoe) and shoe.visible:
				state["travel_shoes"] = true
	var story: Variant = opening.get("hollow")
	if not is_instance_valid(story):
		return build(state)
	if story.phase in [&"take", &"placing", &"return"]:
		state["held"] = &"dipper"
	var route: Variant = story.route
	if not is_instance_valid(route):
		return build(state)
	var day: Variant = route.day
	if not is_instance_valid(day):
		return build(state)
	if is_instance_valid(day.bed) and day.bed._goggles_removed:
		state["goggles"] = false
	if is_instance_valid(day.garden):
		var garden: Variant = day.garden
		if is_instance_valid(garden.sim) and garden.sim.enabled:
			var stock: Dictionary = garden.sim.state()
			state["seeds"] = stock.get("seeds", 0)
			state["reeds"] = stock.get("material", 0)
		if is_instance_valid(garden.hands) and garden.hands.active:
			var tools := {&"water": &"can", &"plant": &"seed", &"gather": &"pods", &"build": &"reeds_hand"}
			state["held"] = tools.get(garden.hands.mode, &"")
	var work: Variant = route.moss
	if is_instance_valid(work):
		match work.beat:
			&"moss", &"pluck": state["held"] = &"twig"
			&"lift", &"carry", &"place": state["held"] = &"moss"
	return build(state)
