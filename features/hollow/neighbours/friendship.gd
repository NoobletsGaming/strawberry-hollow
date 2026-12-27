extends RefCounted
## The postmaster carries the morning mail whether anyone is home or not.
## Only invitations and an actual exchange change the resident's SimRecord.
const GARDEN := preload("res://features/hollow/meadow/meadow_sim.gd")
const KEY := &"hollow_friendship"
const DAY := 1440
const START := 450     # 07:30, game minutes from midnight
const DELIVERY := 470
const INVITE := 480    # 08:00, eight real seconds of flight at normal speed
const TEA := 492
const GIFT := 520
const HANDOVER := 528  # 08:48, two thirds of the way through the gesture
const GOODBYE := 532
const DEPART := 542
const JOURNEY := 22


static func _whole(value: Variant, low := 0) -> bool:
	return (value is int or value is float) and is_finite(float(value)) \
		and value >= low and value <= 9007199254740991.0 and value == floorf(value)


## The reed shelter can move. Resolve the two live links afresh and never
## assign a resident from a position, the flower it sought or a cached ID.
static func _resident(world: SimWorld, home: int) -> int:
	if home <= 0 or not world.has_happened(GARDEN.BEE) or not world.has_happened(GARDEN.MEADOW) \
			or world.get_field(home,GARDEN.MEADOW,&"schema") != 1 \
			or not _whole(world.get_field(home,GARDEN.MEADOW,&"built")):
		return 0
	var bee: Variant = world.get_field(home,GARDEN.MEADOW,&"resident")
	if not _whole(bee,1) or world.get_field(int(bee),GARDEN.BEE,&"home") != home:
		return 0
	var settled: Variant = world.get_field(int(bee),GARDEN.BEE,&"settled")
	return int(bee) if _whole(settled) and settled <= world.tick else 0


## The optional component goes on this bee, so the pouch travels with her.
## Invalid or unfamiliar records are left intact, with no speculative repair.
static func _valid(world: SimWorld, bee: int, row: Dictionary, today: int, minute: int) -> bool:
	if row.size() != 6 or row.get("schema") != 1 or row.get("resident_id") != bee \
			or row.get("settled") != world.get_field(bee,GARDEN.BEE,&"settled") \
			or not _whole(row.get("invited")) or not _whole(row.get("last"),-1) or not _whole(row.get("visits")):
		return false
	if row.invited > today or (row.invited == today and minute < INVITE) \
			or row.last > row.invited or (row.last == today and minute < HANDOVER):
		return false
	if row.visits == 0:
		return row.last == -1
	return row.last >= (row.visits - 1) * 2 and (row.last == row.invited or row.invited >= row.last + 2)


## Called from care.step after its ownership/uniqueness guard, before
## the early return for quiet minutes. The same rule runs during sleep.
static func step(world: SimWorld) -> void:
	var now := floori(world.minute_of(world.tick))
	var minute := now % DAY
	if minute != INVITE and minute != HANDOVER:
		return
	if minute == INVITE:
		GARDEN.settle_before_invitation(world)
	var homes := world.query([GARDEN.MEADOW])
	if homes.size() != 1 or world.query([GARDEN.BEE]).size() != 1:
		return
	var bee := _resident(world,homes[0])
	if not bee:
		return
	var today := floori(now / float(DAY))
	if not world.has_component(bee,KEY):
		# Old saves start with the next real invitation, even if the bee
		# lived here for years. Loading during tea cannot invent an invite.
		if minute == INVITE:
			world.add_component(bee,KEY,{"schema": 1, "resident_id": bee,
				"settled": int(world.get_field(bee,GARDEN.BEE,&"settled")),
				"invited": today, "last": -1, "visits": 0})
		return
	var row := world.get_component(bee,KEY)
	if not _valid(world,bee,row,today,minute):
		return
	if minute == INVITE:
		if row.invited != today and (row.last < 0 or today >= row.last + 2):
			world.set_field(bee,KEY,&"invited",today)
	elif row.invited == today and row.last != today:
		world.set_field(bee,KEY,&"last",today)
		world.set_field(bee,KEY,&"visits",int(row.visits) + 1)


## Read-only. Sub-minute motion may move up to, but never through, an
## unprocessed tick. A late observer joins the gesture already under way.
static func state(world: SimWorld, home: int, clock_minutes: float) -> Dictionary:
	var tick_minute := world.minute_of(world.tick)
	var now := clampf(clock_minutes,tick_minute,maxf(tick_minute,floorf(tick_minute) + 0.99999))
	var today := floori(now / DAY)
	var at := now - today * DAY
	var bee := _resident(world,home)
	var visits := 0
	var familiar := false
	var invited := false
	if bee and world.has_component(bee,KEY):
		var row := world.get_component(bee,KEY)
		if _valid(world,bee,row,today,floori(at)):
			invited = row.invited == today
			visits = int(row.visits)
			familiar = visits > (1 if row.last == today else 0)
	var departure := DEPART if invited else INVITE
	var phase := "away"
	var progress := 0.0
	if at >= START and at < DELIVERY:
		phase = "approach"
		progress = inverse_lerp(START,DELIVERY,at)
	elif at >= DELIVERY and at < INVITE:
		phase = "delivery"
		progress = inverse_lerp(DELIVERY,INVITE,at)
	elif at >= departure and at < departure + JOURNEY:
		phase = "leave"
		progress = inverse_lerp(departure,departure + JOURNEY,at)
	elif invited and at >= INVITE and at < DEPART:
		if at < TEA:
			phase = "invite"
			progress = inverse_lerp(INVITE,TEA,at)
		elif at < GIFT:
			phase = "tea"
			progress = inverse_lerp(TEA,GIFT,at)
		elif at < GOODBYE:
			phase = "gift"
			progress = inverse_lerp(GIFT,GOODBYE,at)
		else:
			phase = "goodbye"
			progress = inverse_lerp(GOODBYE,DEPART,at)
	return {
		"phase": phase, "progress": progress, "now": now, "resident_id": bee,
		"arrival": clampf(inverse_lerp(START,DELIVERY,at),0.0,1.0),
		"departure": clampf(inverse_lerp(departure,departure + JOURNEY,at),0.0,1.0),
		"meeting": invited and at >= INVITE and at < DEPART,
		"visits": visits, "pouch": visits > 0, "familiar": familiar,
	}
