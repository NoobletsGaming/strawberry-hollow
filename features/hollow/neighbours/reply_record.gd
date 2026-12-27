extends RefCounted
## One sealed drawing per friend and only one on the round. No claims
## or delivery writes. The same outgoing round is visible from either side
## of a save, even if Chibi slept through the postman's whole walk.
const POST := preload("res://features/hollow/neighbours/friendship.gd")
const WITNESS := preload("res://features/hollow/journal/gift_witness.gd")
const GARDEN := preload("res://features/hollow/meadow/meadow_sim.gd")
const FORMAT := preload("res://addons/sh_world_format/world_format.gd")
const TO := ["briar","snail","bee"]
const MOTIFS := ["sun","sprig","cups","flower"]
const FIRST_MORNING := POST.DAY + 7 * 60
const PICKUP := POST.INVITE - 2
# Keep the same route even on mornings when he stops for tea.
const ARRIVAL := POST.DEPART + POST.JOURNEY + 12
const FIELDS := ["owner","home","recipient","motif","sent","source"]
const BLOOM := ["root","observed","pigment"]
const EAVES := ["bee","settled","visits","day"]


static func _needs_tea(recipient: String, motif: String) -> bool:
	return recipient != "briar" or motif == "cups"


## Structural validation, also used before any world has been mounted.
## A later page can have a newer observation of the same flower.
# Two used cups can be seen under the eave after a return visit. Chibi
# can write to their owners, even if she missed the very first exchange.
# This is always a different fact from her own illustrated memory.
static func _eaves(world: SimWorld) -> Dictionary:
	var homes := world.query([GARDEN.MEADOW])
	if homes.size()!=1 or world.query([GARDEN.BEE]).size()!=1:
		return {}
	var bee := POST._resident(world,homes[0])
	if bee<=0 or not world.has_component(bee,POST.KEY):
		return {}
	var minute := floori(world.minute_of(world.tick))
	var row := world.get_component(bee,POST.KEY)
	if not POST._valid(world,bee,row,floori(float(minute)/POST.DAY),minute%POST.DAY) or row.visits<2:
		return {}
	return {"bee":bee,"settled":int(row.settled),"visits":int(row.visits),"day":int(row.last)}


static func _after_tea(source: Dictionary, sent: int) -> bool:
	return source.size()==EAVES.size() and source.has_all(EAVES) and POST._whole(source.bee,1) \
		and POST._whole(source.settled) and POST._whole(source.visits,2) and POST._whole(source.day,2) \
		and source.day*POST.DAY+POST.HANDOVER<=sent and source.day>=2*(source.visits-1)


static func _same_table(world: SimWorld, source: Dictionary) -> bool:
	var now := _eaves(world)
	if now.is_empty() or now.bee!=source.bee or now.settled!=source.settled:
		return false
	var delta: int = now.visits-int(source.visits)
	return (delta==0 and now.day==source.day) or (delta>0 and now.day-source.day>=delta*2)


static func _flat(seal: Dictionary) -> Dictionary:
	var one := seal.duplicate()
	one.erase("kept")
	return one


static func valid(journey: Dictionary, seal: Variant) -> bool:
	if not seal is Dictionary:
		return false
	if not seal.has("kept"):
		return _valid_one(journey,seal)
	var album: Variant = seal.kept
	if not album is Array or album.is_empty() or album.size()>=TO.size():
		return false
	var last := FIRST_MORNING
	var recipients := []
	for note in album+[_flat(seal)]:
		if not _valid_one(journey,note) or note.recipient in recipients or note.sent<last:
			return false
		recipients.append(note.recipient)
		last = status(note,int(note.sent)).arrival
	return true


static func _valid_one(journey: Dictionary, seal: Variant) -> bool:
	if not seal is Dictionary or not seal.has_all(FIELDS) or journey.get("stage") not in ["morning","sleep_pending"] \
			or not seal.recipient is String or seal.recipient not in TO or not seal.motif is String or seal.motif not in MOTIFS \
			or not FORMAT.is_canonical_uuid(seal.owner) or not FORMAT.is_canonical_uuid(seal.home) or seal.owner == seal.home \
			or seal.owner != journey.get("chibi_id") or seal.home != journey.get("home_adventure_id") \
			or not POST._whole(seal.sent,FIRST_MORNING) or seal.sent > 9007199254740991-2*POST.DAY:
		return false
	var flower: bool = seal.motif == "flower"
	if seal.size() != FIELDS.size() + (BLOOM.size() if flower else 0):
		return false
	if _needs_tea(seal.recipient,seal.motif) and seal.source is Dictionary and seal.source.has("visits"):
		if journey.has("witnessed_gift") or not _after_tea(seal.source,int(seal.sent)):
			return false
	elif _needs_tea(seal.recipient,seal.motif):
		var gift: Variant = journey.get("witnessed_gift")
		if not WITNESS.valid(gift) or not WITNESS.valid(seal.source) or gift.minute > seal.sent:
			return false
		for key in WITNESS.FIELDS:
			if seal.source[key] != gift[key]:
				return false
	elif not seal.source is String or seal.source != "nest" or journey.get("seams") != 2:
		return false
	if flower:
		var page: Variant = journey.get("journal")
		return seal.has_all(BLOOM) and page is Dictionary and page.get("flower_pose") == 5 \
			and POST._whole(seal.root,1) and seal.root == page.get("flower_id") \
			and POST._whole(seal.pigment) and seal.pigment <= 2 and POST._whole(seal.observed,FIRST_MORNING) \
			and POST._whole(page.get("observed_minute")) and seal.observed <= page.observed_minute and seal.observed <= seal.sent
	return true


static func normalize(seal: Dictionary) -> void:
	for record in seal.get("kept",[]):
		normalize(record)
	seal.sent = int(seal.sent)
	if seal.source is Dictionary:
		for field in (EAVES if seal.source.has("visits") else WITNESS.FIELDS):
			seal.source[field] = int(seal.source[field])
	if seal.motif == "flower":
		for field in BLOOM:
			seal[field] = int(seal[field])


## Check the original rooted plant, independent of a nursery move. A
## historical planting without a petal field is the original rosy flower.
static func _ink(world: SimWorld, root: int) -> int:
	if root <= 0 or not world.is_alive(root) or not world.has_component(root,GARDEN.SITE) \
			or world.get_field(root,PlantRules.IDENTITY,&"def") != GARDEN.SPECIES \
			or not world.has_component(root,PlantRules.MOISTURE) or world.get_field(root,PlantRules.GROWTH,&"stage") != 2:
		return -1
	var bed := StringName(str(world.get_field(root,GARDEN.SITE,&"id","")))
	var hue: Variant = world.get_field(root,GARDEN.SITE,&"petal",0)
	if bed not in GARDEN.SITES or not world.has_happened(bed) or not POST._whole(hue) or hue > 2:
		return -1
	return int(hue)


static func matches(world: SimWorld, seal: Dictionary) -> bool:
	if seal.sent > floori(world.minute_of(world.tick)):
		return false
	for earlier in seal.get("kept",[]):
		if not matches(world,earlier):
			return false
	if seal.source is Dictionary:
		if seal.source.has("visits"):
			if not _after_tea(seal.source,int(seal.sent)) or not _same_table(world,seal.source):
				return false
		elif not WITNESS.matches(world,seal.source):
			return false
	return seal.motif != "flower" or _ink(world,int(seal.root)) == seal.pigment


static func draw(journey: Dictionary, world: SimWorld, recipient: String, motif: String, now: int) -> Dictionary:
	if recipient not in TO or motif not in MOTIFS:
		return {}
	var seal := {"owner":journey.chibi_id,"home":journey.home_adventure_id,
		"recipient":recipient,"motif":motif,"sent":now,"source":"nest"}
	if journey.has("reply"):
		var prior: Dictionary = journey.reply
		if not valid(journey,prior) or not status(prior,now).get("delivered",false):
			return {}
		var history: Array = prior.get("kept",[]).duplicate(true)
		history.append(_flat(prior).duplicate(true))
		seal["kept"] = history
	if _needs_tea(recipient,motif):
		if journey.has("witnessed_gift"):
			seal.source = journey.witnessed_gift.duplicate()
		else:
			seal.source = _eaves(world)
			if seal.source.is_empty():
				return {}
	if motif == "flower":
		var page: Dictionary = journey.get("journal",{})
		if page.get("flower_pose") != 5:
			return {}
		seal["root"] = page.flower_id
		seal["observed"] = page.observed_minute
		seal["pigment"] = _ink(world,int(page.flower_id))
	return seal if valid(journey,seal) and matches(world,seal) else {}


## Strictly the next round. A note sealed during 07:58 misses that pickup.
static func status(seal: Dictionary, now: int) -> Dictionary:
	var sent := int(seal.sent)
	if now < sent:
		return {}
	var pickup := sent - sent % POST.DAY + PICKUP
	if pickup <= sent:
		pickup += POST.DAY
	var arrival := pickup + ARRIVAL - PICKUP
	var result := {"recipient":seal.recipient,"motif":seal.motif,"sent":sent,
		"pickup":pickup,"arrival":arrival,"picked_up":now >= pickup,"delivered":now >= arrival}
	if seal.motif == "flower":
		result["pigment"] = int(seal.pigment)
	if seal.has("kept"):
		result["kept"] = []
		for earlier in seal.kept:
			result.kept.append(status(earlier,now))
	return result
