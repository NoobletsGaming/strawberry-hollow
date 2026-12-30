extends SimSystem
## Reads the three meadow roots and the silk's remaining water. At the end of
## a visit the carer either gives one flask, or brings the unused water home.
## A visit and its result are one row in the same SimRecord as the flowers.
const GARDEN := preload("res://features/hollow/meadow/meadow_sim.gd")
const BANK := preload("res://features/hollow/creek/bank.gd")
const FRIENDSHIP := preload("res://features/hollow/neighbours/friendship.gd")
const KEY := &"hollow_care"
const CAPACITY := 3
const FIRST_SIP := 18
const BETWEEN_SIPS := 360
const REST := 60
const DRY_MINUTES := 210
const NEIGHBOURS := ["pip", "sorrel"]
const PHASES := ["idle", "notice", "fetch", "share", "gift", "travel", "offer", "return"]

var definition := PlantCatalog.default().find(GARDEN.SPECIES)
var blocked := false
var active := false

# A raised watering can is a live gesture. An interruption before contact
# spends nothing, and never leaves a permanent lock on a flower.
var nursery
var held := 0
var held_until := -1

# A morning invitation can briefly postpone starting a spare refill.
# The appointment is local to this live visit. Saving a simulation never
# records it. Neither a sip nor an assigned round consults these fields.
var _breakfast_until := -1
var _breakfast_due := false
var _last_breakfast := -1


func breakfast_window(now: int) -> bool:
	# At most one short appointment in any six-hour sip interval.
	if now < 0 or (_last_breakfast >= 0 and now - _last_breakfast < BETWEEN_SIPS):
		return false
	_last_breakfast = now
	_breakfast_until = now + 36
	return true


func breakfast_done() -> void:
	_breakfast_until = -1


static func initial(now: int, beads: int) -> Dictionary:
	return {
		"schema": 1, "born": now, "phase": "idle", "started": now, "due": now,
		"actor": "", "partner": "", "kind": "", "site": -1, "target": 0,
		"backup": false, "cancelled": false, "request": 0,
		"pip_rest": 0, "sorrel_rest": 0, "water": 0, "source": "",
		"portions": mini(CAPACITY, beads), "next_sip": now + FIRST_SIP, "last_sip": -1,
		"shared": false, "familiar": false, "spring_shared": false,
		"gifts": 0, "shares": 0, "sips": 0, "refills": 0, "delivered": 0, "pours": 0,
		"last_web": -1, "web_refills": 0,
		"last_tick": -1, "last_actor": "", "last_source": "", "last_backup": false,
		"last_kind": "", "last_site": -1, "chibi_root": 0
	}


static func valid(row: Dictionary) -> bool:
	var defaults := initial(0, 0)
	for field in defaults:
		var value: Variant = row.get(field)
		if defaults[field] is int:
			if not (value is int or value is float) or not is_finite(float(value)) \
					or value != floorf(value) or value < mini(defaults[field], 0) or value > 9007199254740991.0:
				return false
		elif typeof(value) != typeof(defaults[field]):
			return false
	if row.schema != 1 or row.phase not in PHASES or row.portions > CAPACITY \
			or int(row.water) not in [0, 1] or row.refills != row.delivered + row.water \
			or row.pours < row.delivered or row.web_refills > row.delivered \
			or row.site >= GARDEN.SITES.size() or row.next_sip <= row.born \
			or row.shared != (row.shares > 0) or row.spring_shared != (row.gifts > 0) \
			or row.partner not in ["", "sorrel", "chibi"] or row.source not in ["", "pip", "sorrel", "chibi"]:
		return false
	if (row.phase in ["travel", "offer"] and row.water != 1) \
			or (row.phase in ["share", "fetch", "gift"] and row.water != 0) \
			or (row.phase == "gift" and (row.kind != "web" or row.partner != "chibi")) \
			or (row.phase == "share" and row.partner != "sorrel"):
		return false
	if row.phase == "idle":
		return row.actor == "" and row.kind == "" and row.target == 0 and row.site == -1
	return row.actor in NEIGHBOURS and row.due > row.started \
		and ((row.kind == "web" and row.target == 0 and row.site == -1) \
			or (row.kind == "flower" and row.target > 0 and row.site >= 0))


func keep(entry: Dictionary) -> String:
	var parts: Dictionary = entry.components
	if not parts.has(String(KEY)):
		return ""
	if not valid(parts[String(KEY)]):
		blocked = true
		return "This water round belongs to a different build."
	active = true
	return ""


func needs() -> Array[StringName]:
	return [KEY]


func phase() -> int:
	return SimScheduler.Phase.NEEDS


func catch_up_stride() -> int:
	# A pour can change the very next minute of plant growth. Keep the
	# existing hourly plant stride until someone has begun caring for them.
	return 1 if active else PlantRules.CATCH_UP_STRIDE


func step(world: SimWorld, _minutes: float, ids: PackedInt64Array) -> void:
	if blocked or not active or ids.size() != 1 or not world.has_happened(KEY):
		return
	BANK.flow(world)
	FRIENDSHIP.step(world)
	var id := ids[0]
	var now := world.tick
	var due := int(world.get_field(id, KEY, &"due"))
	var drinking := now >= int(world.get_field(id, KEY, &"next_sip"))
	var checking := int(world.get_field(id, KEY, &"chibi_root")) > 0
	# No per-frame saves, scans or writes during an idle interval. A dry
	# stem is visible to the crew on their next ten-minute look around.
	var released := _breakfast_due and now >= _breakfast_until
	if not drinking and not checking and not released and (now < due or (now > due and now % 10 != 0)):
		return
	var row := world.get_component(id, KEY)
	var before := row.duplicate()
	if checking:
		_observe_hands(world, row)
	if drinking:
		row.next_sip = now + BETWEEN_SIPS
		if row.portions > 0:
			row.portions -= 1
			row.last_sip = now
			row.sips += 1
	if row.phase == "idle":
		_breakfast_due = false
		_notice(world, row)
		if row.phase == "idle" and not checking and not drinking:
			return
	elif now >= due:
		_follow(world, row)
	for field in row:
		if row[field] != before[field]:
			world.set_field(id, KEY, field, row[field])


func _observe_hands(world: SimWorld, row: Dictionary) -> void:
	var root := int(row.chibi_root)
	if world.get_field(root, GARDEN.SITE, &"watering", "") == "chibi":
		return
	row.chibi_root = 0
	if world.get_field(root, GARDEN.SITE, &"watered_by", "") != "chibi":
		return
	var site := _site(world, root)
	if site >= 0:
		_remember(row, world.tick, "flower", site, "chibi", "chibi", false)
		if row.target == root and row.phase != "return":
			row.cancelled = true


func _site(world: SimWorld, root: int) -> int:
	if world.get_field(root, PlantRules.IDENTITY, &"def") != GARDEN.SPECIES:
		return -1
	return GARDEN.SITES.find(StringName(str(world.get_field(root, GARDEN.SITE, &"id", ""))))


func reserved(world: SimWorld, root: int) -> bool:
	return (held == root and world.tick < held_until) or (nursery != null and nursery.lifting(root))


func _dry(world: SimWorld, root: int) -> bool:
	if definition == null or reserved(world, root) or world.get_field(root, GARDEN.SITE, &"watering", null) != "":
		return false
	var level := float(world.get_field(root, PlantRules.MOISTURE, &"level", 1.0))
	var threshold := maxf(0.0, definition.thirsty_below - definition.dry_per_hour * DRY_MINUTES / 60.0)
	return definition.is_thirsty(level) and level <= threshold + 0.0000001


func still_needed(world: SimWorld, row: Dictionary) -> bool:
	return row.target > 0 and _site(world, row.target) == row.site and _dry(world, row.target)


func _notice(world: SimWorld, row: Dictionary) -> void:
	var now := world.tick
	if now < row.pip_rest and now < row.sorrel_rest:
		return
	var root := 0
	var site := -1
	var refill: bool = row.last_sip >= 0 and row.portions < CAPACITY
	var later: bool = refill and row.portions > 0 and now < _breakfast_until
	if not refill or later:
		var lowest := 2.0
		for candidate in world.query([GARDEN.SITE, PlantRules.MOISTURE, PlantRules.GROWTH]):
			var index := _site(world, candidate)
			if index < 0 or not _dry(world, candidate):
				continue
			var moisture := float(world.get_field(candidate, PlantRules.MOISTURE, &"level"))
			if moisture < lowest:
				lowest = moisture
				root = candidate
				site = index
		if root == 0:
			_breakfast_due = later
			return
	var favourite := "pip" if root == 0 else "sorrel"
	row.backup = now < row[favourite + "_rest"]
	row.actor = ("sorrel" if root == 0 else "pip") if row.backup else favourite
	row.kind = "web" if root == 0 else "flower"
	row.partner = "sorrel" if row.actor == "pip" and now >= row.sorrel_rest and row.water == 0 else ""
	row.target = root
	row.site = site
	row.request += 1
	row.familiar = row.shared
	row.cancelled = false
	_phase(row, now, "notice", 5)


static func _phase(row: Dictionary, now: int, next: String, duration: int) -> void:
	row.phase = next
	row.started = now
	row.due = now + duration


static func _home(row: Dictionary, now: int) -> void:
	row.actor = ""
	row.partner = ""
	row.kind = ""
	row.site = -1
	row.target = 0
	row.backup = false
	row.cancelled = false
	_phase(row, now, "idle", 0)


func _follow(world: SimWorld, row: Dictionary) -> void:
	var now := world.tick
	var flight := 20 if row.kind == "web" else 6
	if row.phase == "return":
		row[row.actor + "_rest"] = now + REST
		_home(row, now)
		return
	if row.kind == "flower" and not still_needed(world, row):
		row.cancelled = true
	if row.cancelled and row.phase in ["notice", "fetch", "share"]:
		_home(row, now)
		return
	match row.phase:
		"notice":
			if row.water == 0:
				_phase(row, now, "fetch", 6)
			else:
				_phase(row, now, "travel", flight)
		"fetch", "share", "gift":
			if row.phase == "fetch" and row.partner == "sorrel":
				_phase(row, now, "share", 7)
				return
			if row.phase == "share":
				row.shares += 1
				row.shared = true
			row.source = row.partner if row.partner != "" else row.actor
			row.water = 1
			row.refills += 1
			_phase(row, now, "travel", flight)
		"travel":
			_phase(row, now, "offer", 4)
		"offer":
			if not row.cancelled and row.water == 1 and _serve(world, row):
				row.delivered += 1
				_remember(row, now, row.kind, row.site, row.actor, row.source, row.backup)
				row.water = 0
				row.source = ""
			else:
				row.cancelled = true
			_phase(row, now, "return", flight)


func _serve(world: SimWorld, row: Dictionary) -> bool:
	if row.kind == "web":
		if row.portions >= CAPACITY:
			return false
		row.portions = CAPACITY
		row.web_refills += 1
		row.last_web = world.tick
		return true
	# NPC contact already occurs inside the authoritative tick, after the
	# player's queued pour has run. Use the garden's identical checks and
	# nectar prediction here, without leaving an unsaved command in transit.
	var pour := GARDEN.prepare_pour(world, definition, row.target, row.actor)
	world.set_field(row.target, GARDEN.SITE, &"watering", row.actor)
	if not pour.check(world).is_empty():
		world.set_field(row.target, GARDEN.SITE, &"watering", "")
		return false
	pour.apply(world)
	return true


static func _remember(row: Dictionary, now: int, kind: String, site: int,
		actor: String, source: String, backup: bool) -> void:
	row.pours += 1
	row.last_tick = now
	row.last_actor = actor
	row.last_source = source
	row.last_kind = kind
	row.last_site = site
	row.last_backup = backup
