extends "res://tests/test_glen_river_visit.gd"
## Two versions of the same day on opposite banks. The open bridge belongs
## to the page that made it. No later meeting or drawing survives a rewind.
const AT := preload("res://features/hollow/album/place.gd")
const DRAWINGS := ["glen_kept_cress","glen_kept_timber","glen_kept_living"]
const PINS := ["glen_planks","glen_leaves","glen_farshore"]


func _look_back(label: String) -> void:
	pass


func _read(known: bool) -> bool:
	var guide = scene.thoughts
	guide.refresh()
	var marks: Array = guide.field.model(guide.list, guide.current).marks
	var book: Dictionary = guide.model()
	for page in DRAWINGS:
		var pages := 0
		for m in book.memories:
			if m.id == page:
				pages += 1
				if not _check(m.day >= 0 and m.has("code") and book.draw_pressing.is_valid(), "The dated pressing has a drawing"): return false
		if pages != int(known): return _check(false,"Page %s count=%d" % [page,pages])
	for pin in PINS:
		if not _check(marks.any(func(row):return row.id == pin and row.stage=="visited")==known, "Remember only earned crossings at %s" % pin):
			return false
	if not known and marks.any(func(row): return row.id == "glen_cress"):
		return _check(false, "No Cress on the page before meeting her")
	return _check(marks.any(func(row):return row.id=="glen_high_stream" and row.title=="Clover Reach"), "The familiar stream stays on the map")


func _visit() -> bool:
	if not await _settle():
		return false
	var west := MAP.overlook_pose(0).origin
	var east := MAP.overlook_pose(1).origin
	await _ready_at(west,-PI*.52)
	if not _check(path.grounded and AT.where(AT.describe(scene))=="Clover Reach" and not glen.contains(east)
			and glen.safe_point(east).x<82.2 and not glen.trail_points(west,east).size(), "The far side is closed"):return false
	if not _read(false): return false
	var guide = scene.thoughts
	var local: String = guide.current.id
	if not _check(local in ["glen_cress","glen_storm","glen_planks"] and guide.current.point.x > 68., "Offer the stream before the distant seed pods"):return false
	if guide.list.any(func(row):return row.id == "seeds"):
		guide.track(&"seeds")
		guide.refresh()
		if not _check(guide.current.id=="seeds", "Keep a chosen walk back to the pods"):return false
		guide.track(StringName(local))
		if not _check(guide.current.id==local,"Resume the stream outing"):return false
	if not _check(scene.album.slots.manual(1,"A stream above the pools"),"Write a page with neither crossing"):
		return false
	var start := FileAccess.get_file_as_string(scene.album.slots.path(1))
	if not await _pickup() or not await _timber() or not await _leaves():return false
	if not await _follow(east,.26):return false
	if not _read(true):return false
	var feet: Vector3 = path.local_feet
	var yaw: float = player._camera_yaw
	var save = scene.album.slots
	if not _check(feet.x>86. and glen.contains(feet) and path.grounded and AT.where(AT.describe(scene))=="Clover Reach"
			and save.manual(2,"Between the crossings"),"A new page beside the living bridge"):return false
	var after := FileAccess.get_file_as_string(save.path(2))
	await _look_back("first")
	if not _check(save.activate(1),"Open the earlier page") or not await _reload():return false
	if not _read(false):return false
	if not _check(path.local_feet.distance_to(west)<.35 and not glen.contains(east) and glen.safe_point(east).x<82.2
			and FileAccess.get_file_as_string(scene.album.slots.path(1))==start, "Return west without inventing or altering a bridge"):return false
	await _look_back("earlier")
	if not scene.album.slots.activate(2) or not await _reload():return false
	if not _read(true):return false
	if not _check(scene.thoughts.current.point.x >= 65.1, "Return to a local thought after the last crossing"):return false
	var river: Dictionary = glen.record.state.river
	if not _check(path.local_feet.distance_to(feet)<.24 and absf(angle_difference(yaw,player._camera_yaw))<.018
			and river.timber>=0 and river.living>=0 and river.line=="1111" and player._controls_enabled
			and FileAccess.get_file_as_string(scene.album.slots.path(2))==after,"Reopen on the east bank with my chosen Hum bell and camera"):
		print("East ",path.local_feet," expected ",feet," yaw ",player._camera_yaw," vs ",yaw, " work ",river)
		return false
	await _look_back("later")
	return await _follow(west,.41)
