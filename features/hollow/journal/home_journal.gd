extends "res://ui/hud/journal_level_progress_provider.gd"
## Owned by the journey. The pause menu only sees observed, already saved
## details, never the session, the live simulation or a clock.
const NOTES := preload("res://features/hollow/journal/field_notes.gd")
# Seedling Meadows, from Words to keep. Shared verbatim with the world.
const FIRST := "Good things take time..."
const LAST := "...and little things can become something wonderful."

signal notes_changed(fields: Dictionary)
signal reading

var _fields := {}


func _init(area_name: String = "Strawberry Hollow") -> void:
	super(area_name)


## Supply the full checkpoint after binding, a new observation or a reload.
## An empty checkpoint clears the spread, including any previous character.
func refresh(trip: Dictionary, taught := false, witnessed := false, petal := 0) -> void:
	var journal: Dictionary = trip.get("journal", {})
	var gestures: Dictionary = trip.get("gestures", {})
	var thought := int(journal.get("thought", 0))
	var knot := bool(journal.get("knot", false))
	var next := {
		# Briar speaks by the nest even if she finishes all the ties herself.
		"met_briar": int(trip.get("seams", 0)) == 2,
		"beads": trip.get("beads", []),
		"took_dipper": bool(trip.get("took_dipper", false)),
		"returned_with": int(trip.get("returned_with", 0)),
		"stood_beside": bool(gestures.get("stood_beside", false)),
		# Seeing the same binding at home earns the illustrated technique.
		# A construction receipt by itself would give the discovery away.
		"seams": int(trip.get("seams", 0)) if knot else 0,
		"delegated": bool(trip.get("delegated", false)),
		"flower_id": int(journal.get("flower_id", 0)),
		"flower_pose": clampi(floori(float(journal.get("flower_pose", -1))), -1, 5),
		"pollen": bool(journal.get("pollen", false)),
		"knot": knot,
		"first": FIRST if thought in [1, 2] else "",
		"last": LAST if thought == 2 else "",
	}
	if next.flower_id > 0 and next.flower_pose >= 0 and petal in [1,2]:
		next["petal"] = petal
	if taught and trip.get("stage") == "morning":
		next["briar_plan"] = true
	# A journey field alone cannot stand in for the bound witness check.
	if witnessed and trip.get("stage") == "morning" and trip.has("witnessed_gift"):
		next["tea_for_two"] = true
	if _fields == next:
		return
	_fields = next.duplicate(true)
	notes_changed.emit(_fields)


## A view can outlive the visit. Refresh the spread before laying out the tabs.
func read_field_notes() -> void:
	reading.emit()


## Optional extension of the ordinary area provider. A fresh view belongs
## to each menu. Freeing the view also drops its signal connection.
func make_field_notes() -> Control:
	var page := NOTES.new()
	notes_changed.connect(page.show_notes)
	page.show_notes(_fields)
	return page
