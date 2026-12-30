extends "res://tests/test_glen_maple_diary.gd"
## The folded leaves are a discovery. Crossing the same point without
## looking must leave it blank, including after turning back to an old page.

const MAPLE_ID := "glen_maple_nook"

func _leaf_map(known: bool, label: String) -> bool:
	scene.thoughts.refresh()
	_tap(KEY_M)
	for tick in 5: await process_frame
	var atlas = scene.book.atlas
	if not _check(paused and atlas.is_visible_in_tree(), "Open the map at the maple"):
		return false
	var marks: Array = atlas._marks().filter(func(row): return row.id == MAPLE_ID)
	if not _check(marks.size() == int(known), "The remembered map matches " + label):
		return false
	var sheet = atlas._sheet
	if known:
		var row: Dictionary = marks[0]
		if not _check(row.kind == "maple_pair" and row.stage == "visited" and
				row.point.distance_to(NOOK.point()) < .01, "Two leaves mark the path she explored"):
			return false
		atlas._go_home()
		for tick in 3: await process_frame
		var positions: Dictionary = sheet._positions(sheet._local_marks())
		if not _check(positions.has(MAPLE_ID), "Both leaves fit near the player"):
			return false
		var spot: Dictionary = positions[MAPLE_ID]
		var safe := Rect2(Vector2.ZERO, sheet.size).grow(-8.)
		if not _check(safe.has_point(spot.anchor) and safe.has_point(spot.at),
				"The leaves and their leader are inside the sheet"):
			return false
		sheet._pick(spot.at)
		if not _check(atlas._selected().get("id") == MAPLE_ID, "The drawing opens its own note"):
			return false
	else:
		if not _check(atlas._selected().get("id") != MAPLE_ID and not SCENT.seen(_garden()),
				"An unexamined leaf reveals no visitor"):
			return false
	await _snap(label)
	_tap(KEY_ESCAPE)
	await process_frame
	return _check(not paused, "Close the map without starting a second visit")

func _visit() -> bool:
	if not await _reach():
		return false
	await _ready_at(NOOK.point(), PI)
	original = _edition(1, "Two leaves on the path")
	if original.is_empty() or not await _leaf_map(false, "unseen"):
		return false
	if not await _maple_evening("1111"):
		return false
	first_slot = _edition(2, "A nose in the leaves")
	if first_slot.is_empty() or not await _leaf_map(true, "evening"):
		return false
	if not await _check_slot(1, original) or not await _leaf_map(false, "earlier"):
		return false
	if not await _check_slot(2, first_slot) or not await _leaf_map(true, "recalled"):
		return false
	return _check(FileAccess.get_file_as_string(scene.album.slots.path(1)) == original.page and
		FileAccess.get_file_as_string(scene.album.slots.path(2)) == first_slot.page,
		"Both original pages survive reading the map in either order")
