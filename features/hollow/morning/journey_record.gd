extends RefCounted
## Plain, bounded data only. A stage records settled work, never an input
## to replay. The construction ledger must describe that same moment.
const FABRIC := preload("res://features/hollow/workshop/woven.gd")
const STAGES := ["twig", "moss", "carry", "help", "weave", "rest", "promise", "home"]
const FLAGS := ["took_dipper", "deferred", "helped", "delegated"]
const COUNTS := ["returned_with", "gathered", "spent", "seams"]
const GESTURES := ["climbed", "balanced", "swung", "stood_beside", "heard_elders"]
const WITNESS := preload("res://features/hollow/journal/gift_witness.gd")
const REPLY := preload("res://features/hollow/neighbours/reply_record.gd")
const DAY := 1440
const DAWN := 420
const MIN_THOUGHT_MINUTES := 240
const JOURNAL_INTS := ["flower_id", "flower_pose", "thought", "began_minute", "observed_minute"]


static func capture(route: Node, stage: String, previous: Dictionary) -> Dictionary:
	var marks := []
	for bead in route.silk._drops:
		var at: Vector3 = bead.landing + bead.shift
		marks.append([at.x, at.y, bead.radius])
	var work = route.moss
	var gestures := {
		"climbed": route.traversal.has_climbed,
		"balanced": route.traversal.has_balanced,
		"swung": route.traversal.has_swung,
		"stood_beside": route.council.stood_beside,
		"heard_elders": route.council.heard_elders,
	}
	# A restored east bank does not re-enact or imply a particular crossing.
	if previous.has("gestures"):
		gestures = previous.gestures.duplicate()
	return {
		"stage": stage,
		"took_dipper": route.story.took_dipper,
		"returned_with": route.story.returned_with,
		"beads": marks,
		"gestures": gestures,
		"deferred": route.council.deferred,
		"gathered": work.gathered,
		"spent": work.spent,
		"seams": work.seams,
		"helped": work.helped,
		"delegated": work.delegated,
	}


static func check(data: Dictionary) -> String:
	var stage: Variant = data.get("stage")
	if not stage is String or (stage not in STAGES and stage not in ["sleep_pending", "morning"]):
		return "Unknown journey stage"
	if data.has("journal") and (stage not in ["sleep_pending", "morning"] or not _valid_journal(data.journal, true)):
		return "Invalid journal page"
	if data.has("witnessed_gift") and (stage not in ["sleep_pending", "morning"] or not WITNESS.valid(data.witnessed_gift)):
		return "Invalid tea memory"
	if data.has("weaving") and (stage not in ["sleep_pending", "morning"] or not valid_weaving(data.weaving)):
		return "Unrecognised woven seat"
	if data.has("briar_nest") and (stage not in ["sleep_pending", "morning"] or not valid_briar_nest(data.briar_nest)):
		return "Invalid conversation with Briar"
	if data.has("reply") and not REPLY.valid(data,data.reply):
		return "Invalid sealed letter"
	for field in FLAGS:
		if not data.get(field) is bool:
			return "Missing choice " + field
	for field in COUNTS:
		if not _whole(data.get(field)):
			return "Invalid count " + field
	if not data.get("gestures") is Dictionary or data.gestures.size() != GESTURES.size():
		return "Invalid meeting history"
	for field in GESTURES:
		if not data.gestures.get(field) is bool:
			return "Missing gesture " + field
	if data.returned_with > 0 and not data.took_dipper:
		return "A drop needs the dipper"
	var marks: Variant = data.get("beads")
	# The original pearl and Pip's example precede the player's first pour.
	# Merged and older drops may have left the pattern since then.
	if not marks is Array or marks.is_empty() or marks.size() > 24 or marks.size() > data.returned_with + 2:
		return "Invalid silk pattern"
	for mark in marks:
		if not mark is Array or mark.size() != 3 or not _between(mark[0], 1.07, 2.37) \
				or not _between(mark[1], 0.21, 0.97) or not _between(mark[2], 0.025, 0.044):
			return "Invalid dew position or radius"
	if stage in ["sleep_pending", "morning"]:
		if not _whole(data.get("wake_minute")) or data.wake_minute < DAY + DAWN \
				or int(data.wake_minute) % DAY != DAWN:
			return "Invalid wake time"
	elif data.has("wake_minute"):
		return "Wake time before sleep"
	var gathered := 0 if stage == "twig" else (1 if stage == "moss" else 2)
	var spent := 0 if stage in ["twig", "moss", "carry", "help"] else 2
	var seams := 0 if spent == 0 else 2
	if data.gathered != gathered or data.spent != spent:
		return "Materials do not match the shelter"
	if stage == "weave":
		if data.seams > 1:
			return "Shelter is already tied"
	elif data.seams != seams:
		return "Ties do not match the shelter"
	if (data.delegated and (not data.helped or data.seams == 0)) or (stage == "help" and not data.helped) \
			or (stage in ["twig", "moss", "carry"] and data.helped):
		return "Help does not match the shelter"
	return ""


## No page is created by reading a journey or advancing the clock.
static func blank_journal() -> Dictionary:
	return {"flower_id": 0, "flower_pose": -1, "pollen": false, "knot": false,
		"thought": 0, "began_minute": -1, "observed_minute": -1}


## The words belong to two different days. Waiting at midnight alone
## does not give Chibi the time to see the change.
static func ending_due(began: int, observed: int) -> bool:
	return began >= DAY + DAWN and observed - began >= MIN_THOUGHT_MINUTES \
		and observed - (observed % DAY) > began


static func _valid_journal(page: Variant, from_file := false) -> bool:
	if not page is Dictionary or page.size() != JOURNAL_INTS.size() + 2 \
			or not page.get("knot") is bool or not page.get("pollen") is bool:
		return false
	for field in JOURNAL_INTS:
		var number: Variant = page.get(field)
		# JSON parses numbers as doubles. The live UI supplies integer snapshots.
		if not number is int and not (from_file and number is float):
			return false
		if number != -1 and not _whole(number):
			return false
	if page.flower_id < 0 or page.flower_pose > 5 or page.thought < 0 or page.thought > 2:
		return false
	if page.flower_id == 0:
		return page.flower_pose == -1 and page.observed_minute == -1 and not page.pollen \
			and page.thought == 0 and page.began_minute == -1
	if page.flower_pose < 0 or page.observed_minute < DAY + DAWN or (page.pollen and page.flower_pose != 5):
		return false
	if page.thought == 0:
		return page.began_minute == -1
	if page.began_minute < DAY + DAWN or page.began_minute > page.observed_minute:
		return false
	return page.thought == 1 or (page.flower_pose == 5 and ending_due(int(page.began_minute), int(page.observed_minute)))


## A journal is a sequence of observations of one root. Revisiting a fully
## grown flower is valid. Unseen intermediate poses need no synthetic entry.
static func can_remember(before: Dictionary, page: Dictionary, now: int) -> bool:
	if not _valid_journal(before) or not _valid_journal(page) or page.observed_minute > now:
		return false
	if (before.flower_id != 0 and before.flower_id != page.flower_id) \
			or page.flower_pose < before.flower_pose or page.observed_minute < before.observed_minute \
			or (before.pollen and not page.pollen) or (before.knot and not page.knot) \
			or page.thought < before.thought or page.thought > before.thought + 1:
		return false
	if before.thought > 0 and before.began_minute != page.began_minute:
		return false
	# A retained thought may predate a subsequent sketch. A newly heard
	# line is witnessed now, even when the flower has not changed pose.
	if before.thought == 0 and page.thought == 1 and page.began_minute != now:
		return false
	if before.thought == 1 and page.thought == 2 and page.observed_minute <= before.observed_minute:
		return false
	return true


## This is the last choice Chibi actually made, never an invitation or a
## queue of visits. JSON may decode a saved integer as an integral float.
static func valid_briar_nest(value: Variant) -> bool:
	return value is Dictionary and value.size() == 2 \
		and _whole(value.get("last_day")) and value.last_day >= 1 and value.last_day <= floori(1.e12 / DAY) \
		and value.get("response") is String and value.response in ["roof", "listen"]


## A pattern number 0..23 combines a weave and a dye. Empty slots have no
## art. A legacy journey with no weaving field has two empty slots.
static func valid_weaving(value: Variant) -> bool:
	if not value is Dictionary or value.size() != 2:
		return false
	for slot: String in ["stool", "rack"]:
		var code: Variant = value.get(slot)
		if not _between(code, -1., FABRIC.CODE_COUNT-1.) or floorf(code) != code:
			return false
	return true


static func _whole(value: Variant) -> bool:
	return _between(value, 0, 9007199254740991.0) and value == floorf(value)


static func _between(value: Variant, low: float, high: float) -> bool:
	return (value is float or value is int) and is_finite(float(value)) and value >= low and value <= high


## A valid older backup may conceal a newer primary. Keep that primary
## intact until the player opens it with a build that understands it.
static func newer(path: String, record: SaveParticipant) -> bool:
	var doc: Variant = SaveFile.parse(path)
	if not doc is Dictionary:
		return false
	if _above(doc.get("sh_save"), SaveScope.FORMAT) or _above(doc.get("version"), record.version):
		return true
	return record is SimRecord and doc.get("data") is Dictionary \
		and _above(doc.data.get("version"), SimWorld.SAVE_VERSION)


static func _above(value: Variant, maximum: int) -> bool:
	return (value is float or value is int) and value > maximum
