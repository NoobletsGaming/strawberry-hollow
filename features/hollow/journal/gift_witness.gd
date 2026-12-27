extends RefCounted
## Short-lived evidence from the tea close-up. A post route, a letter,
## pollen or a bee already wearing a pouch cannot reconstruct these frames.
const POST := preload("res://features/hollow/neighbours/friendship.gd")
const FIELDS := ["bee","settled","minute","tick"]

var memory := {}
var _bee := 0
var _settled := -1
var _first := -1.0
var _last := -1.0
var _lift := 0.0


func clear() -> void:
	memory = {}
	_bee = 0
	_settled = -1
	_first = -1.0
	_last = -1.0
	_lift = 0.0


## Sample once per presented frame, after the camera has reached the table.
## No sequence is carried across a missed draw interval or a change of bee.
func sample(state: Dictionary, settled: int, worn: float, tick: int) -> void:
	if state.get("phase") != "gift" or not state.meeting or state.familiar \
			or state.resident_id <= 0 or settled < 0 or tick < settled or not is_finite(worn) or worn < 0.0 or worn > 1.0:
		clear()
		return
	var now: float = state.now
	var at := fposmod(now,POST.DAY)
	var lifted := at >= POST.HANDOVER
	if not is_finite(now) or at < POST.GIFT or at >= POST.GOODBYE \
			or state.visits != int(lifted) or state.pouch != lifted or (worn > 0.0) != lifted:
		clear()
		return
	if _bee != state.resident_id or _settled != settled or now < _last or now - _last > 1.0 or worn < _lift:
		clear()
	if _bee == 0:
		if lifted:
			return
		_bee = state.resident_id
		_settled = settled
		_first = now
	if lifted and _lift == 0.0 and (_last - _first < 0.45 or worn == 1.0):
		clear()
		return
	_last = now
	_lift = worn
	if worn == 1.0 and memory.is_empty():
		memory = {"bee": _bee, "settled": _settled, "minute": floori(now), "tick": tick}


# Only while saving the first transfer. A draw can finish immediately
# before the next simulated minute. Keep its original tick and minute.
static func can_commit(world: SimWorld, note: Dictionary, state: Dictionary) -> bool:
	if state.get("phase") != "gift" or not state.meeting or state.familiar or state.visits != 1 \
			or not state.pouch or not matches(world,note) or state.resident_id != note.bee:
		return false
	var now: float = state.now
	return is_finite(now) and floori(now) == floori(world.minute_of(world.tick)) \
		and floori(world.minute_of(int(note.tick))) == note.minute \
		and now >= note.minute and now - note.minute < 2.0


static func valid(note: Variant) -> bool:
	if not note is Dictionary or note.size() != FIELDS.size():
		return false
	for key in FIELDS:
		if not POST._whole(note.get(key)):
			return false
	var at := int(note.minute) % POST.DAY
	return note.bee > 0 and note.minute >= POST.DAY and at >= POST.HANDOVER and at < POST.GOODBYE \
		and note.tick >= note.settled and note.tick <= note.minute


## A recovered simulation can be older than the journey. Never transfer a
## keepsake to another resident, even when the site itself has stayed put.
static func matches(world: SimWorld, note: Dictionary) -> bool:
	if world == null or not valid(note) or note.minute > world.minute_of(world.tick):
		return false
	var bee := int(note.bee)
	if not world.is_alive(bee) or not world.has_component(bee,POST.GARDEN.BEE):
		return false
	var home: Variant = world.get_field(bee,POST.GARDEN.BEE,&"home")
	if not POST._whole(home,1) or POST._resident(world,int(home)) != bee or not world.has_component(bee,POST.KEY):
		return false
	var row := world.get_component(bee,POST.KEY)
	var now := floori(world.minute_of(world.tick))
	var day := floori(note.minute / float(POST.DAY))
	# Catch-up advances the simulation epoch when an absence exceeds
	# seven days. Reconstruct the first settlement from the two clocks
	# recorded when she saw it. The current origin can only be later.
	var origin := int(note.minute) - int(note.tick) * SimWorld.TICK_MINUTES
	# A shifted epoch requires at least one full capped catch-up since the draw.
	if origin < floori(world.start_minute) and (world.tick - int(note.tick)) * SimWorld.TICK_MINUTES < SimRecord.CATCH_UP_CAP_MINUTES:
		return false
	return POST._valid(world,bee,row,floori(now / float(POST.DAY)),now % POST.DAY) \
		and note.tick <= world.tick and origin <= world.start_minute and row.settled == note.settled \
		and origin + note.settled * SimWorld.TICK_MINUTES <= day * POST.DAY + POST.INVITE \
		and row.visits > 0 and row.last >= day + (row.visits - 1) * 2 and (row.visits > 1 or row.last == day)
