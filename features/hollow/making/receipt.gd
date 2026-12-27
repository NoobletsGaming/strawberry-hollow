extends RefCounted
## A paid order, never a second inventory. The delivery, the last hand
## contact and Briar's promise are world ticks. They survive missed days.
const KEY := &"hollow_making"
const BLUEPRINT := [0,0,0,0]
const MINUTES := 6
const PIECES := 6
const EMPTY := {"schema":1, "learned":-1, "widened":-1, "collected":0, "cut":-1,
	"supplied":-1, "mask":0, "lacing":0, "blueprint":false, "cord_paid":0, "reeds_paid":0,
	"worked":0, "shared":0, "last":-1, "asked":-1, "due":-1}


static func pattern(deck: Array, lacing: int, blueprint: bool) -> int:
	if deck.size() != 4 or lacing not in [0,1]:
		return -1
	var bits := 0
	for i in 4:
		if not deck[i] is int or deck[i] not in [0,1]:
			return -1
		bits |= int(deck[i]) << i
	return -1 if blueprint and (bits != 0 or lacing != 0) else bits


static func capacity(row: Dictionary) -> int:
	return 4 if row.widened >= 0 else 2


static func cord(row: Dictionary) -> int:
	return int(row.collected) - int(row.cord_paid) - int(row.widened >= 0)


## Accept whole JSON numbers. A future deadline is legal only for exactly
## the work explicitly entrusted to Briar. Refuse unknown or partial rows.
static func decode(row: Dictionary, tick: int) -> Dictionary:
	if row.size() != EMPTY.size() or not row.get("blueprint") is bool:
		return {}
	for key in EMPTY:
		if key == "blueprint":
			continue
		var value: Variant = row.get(key)
		if not (value is int or value is float) or not is_finite(float(value)) \
				or value != floorf(value) or value < mini(0,EMPTY[key]) or value > 9007199254740991.0:
			return {}
		row[key] = int(value)
	if row.schema != 1 or row.collected > 8 or row.mask > 15 or row.lacing > 1 or row.worked > PIECES \
			or row.shared >= (1 << int(row.worked)) or row.cord_paid > 3 or row.reeds_paid > 1:
		return {}
	for key in ["learned","widened","cut","supplied","last","asked"]:
		if row[key] > tick:
			return {}
	if cord(row) < 0 or cord(row) > capacity(row) or (row.cut >= 0 and row.collected == 0) \
			or (row.widened >= 0 and (row.learned < 0 or row.widened < row.learned)):
		return {}
	if row.supplied < 0:
		for key in ["mask","lacing","blueprint","cord_paid","reeds_paid","worked","shared","last","asked","due"]:
			if row[key] != EMPTY[key]:
				return {}
		return row
	if row.learned < 0 or row.supplied < row.learned or row.cord_paid != 2 + row.lacing \
			or row.reeds_paid != int(row.mask != 0) or (row.blueprint and (row.mask != 0 or row.lacing != 0)) \
			or (row.lacing == 1 and (row.widened < 0 or row.widened > row.supplied)):
		return {}
	if (row.worked == 0 and row.last != -1) or (row.worked > 0 and row.last < row.supplied):
		return {}
	if row.asked >= 0:
		if row.worked == PIECES or row.asked < maxi(row.supplied,row.last) \
				or row.due != row.asked + (PIECES-row.worked)*MINUTES:
			return {}
	elif row.due != (row.last if row.worked == PIECES else -1):
		return {}
	return row


## Only finished ticks count. Never advance a clock, mutate a record, or
## credit an unfinished bay because the screen was reopened mid-stroke.
static func view(row: Dictionary, tick: int, fraction: float, reeds: int) -> Dictionary:
	var deck := []
	for i in 4:
		deck.append((int(row.mask) >> i) & 1)
	var done: int = row.worked
	var progress := 0.0
	if row.asked >= 0:
		var elapsed: int = tick - row.asked
		done = mini(PIECES,done + floori(float(elapsed) / MINUTES))
		if done < PIECES:
			progress = (elapsed % MINUTES + fraction) / MINUTES
	var complete := done == PIECES
	return {"learned":row.learned >= 0, "capacity":capacity(row), "cord":cord(row), "reeds":reeds,
		"ready":row.cut < 0 or tick >= row.cut + MINUTES, "supplied":row.supplied >= 0,
		"deck":deck, "lacing":row.lacing, "blueprint":row.blueprint,
		"placed":mini(4,done), "knots":maxi(0,done-4), "complete":complete,
		"next_piece":done if row.supplied >= 0 and not complete else -1, "progress":progress,
		"delegated":row.asked >= 0, "shared":row.shared, "worked":row.worked,
		"hazel_paid":int(row.supplied >= 0), "cord_paid":row.cord_paid, "reeds_paid":row.reeds_paid,
		"finished_at":row.due if complete else -1}
