extends "res://tests/test_glen_hazel_visit.gd"
## Stage approaches between locations, then use the live prompts and actual
## book. A patch belongs to one adventure, including the gaps in a palette.
const CORNER := preload("res://features/hollow/glen/colour_corner.gd")
const DRAWINGS := ["glen_kept_oak","glen_kept_swatch","my_weaving"]


func _station(kind: String) -> void:
	var mark := CORNER.mark(kind)
	var look := mark-CORNER.point(kind)
	await _ready_at(mark,atan2(look.x,look.z))


func _press_colour(label: String) -> bool:
	for i in 22:
		if glen.busy() and glen.colours.play.ready() and glen.card.armed:
			await _snap(label)
			_tap(KEY_E)
			await _beat(.13)
			return true
		await _beat(.14)
	return _check(false,"Missing cue for "+label)


func _tint() -> bool:
	if not _check(glen._commit("grow_crossing",-1,"1111"),"Follow a flowering span"):
		return false
	await _ready_at(MAP.overlook_pose(1).origin,PI*.5)
	await _station("lilac")
	if not await _choose("gather_sprig","lilac") or not await _press_colour("pick-lilac"):
		return false
	await _beat(3.31)
	if not _check(glen.record.state.dyes.picked.has("lilac") and glen.pigments().is_empty(),"The sprig needs soaking"):
		return false
	await _station("dye_press")
	if not await _choose("dye_ribbon","lilac"):
		return false
	for label: String in ["load","press","dip"]:
		if not await _press_colour(label):return false
	await _beat(1.69)
	await _snap("hem")
	await _beat(2.3)
	return _check(glen.pigments()==["lilac"] and not glen.busy() and player._controls_enabled,"Only lilac has been learned")


func _swatch(slot: int) -> void:
	var card: Control = day.loom.sampler
	var touch := InputEventScreenTouch.new()
	touch.index = 5
	touch.position = card.get_global_transform_with_canvas()*card._bounds[slot].get_center()
	touch.pressed = true
	root.push_input(touch,true)
	touch.pressed = false
	root.push_input(touch,true)


func _weave() -> bool:
	await _ready_at(Vector3(11.86,2.24,-33.85),0.)
	if not _check(day.armed and day.loom.handles(),"Briar’s frame is free"):return false
	_tap(KEY_E)
	await _wait(.65)
	var loom = day.loom.bench
	var state: Dictionary = loom.view()
	if not _check(state.patterns==4 and state.dyes==PackedInt32Array([0,1,2,5]) and day.loom.sampler._bounds.size()==8,
			"Prints and lilac in the fourth column"):return false
	_swatch(3)
	_swatch(7)
	await _wait(.34)
	await _snap("loom")
	if not _check(loom.view().code==23, "Sparse presentation uses the permanent design code"):return false
	for i in 4:
		_tap(KEY_E)
		await _wait(.49)
		if i==2:await _snap("pass")
		await _wait(.66)
	if not _check(loom.ready_to_finish() and day.armed,"All four rows on the loom"):return false
	await _snap("woven")
	_tap(KEY_E)
	await _wait(.92)
	return _check(day.loom.seat.visible and scene.trip.read().weaving=={"stool":23,"rack":-1},"Take the patch to the stool")


func _pages(kept: bool) -> bool:
	var guide = scene.thoughts
	guide.refresh()
	var memory: Array = guide.model().memories
	var marks: Array = guide.field.model(guide.list,guide.current).marks
	for id in DRAWINGS:
		var found := memory.filter(func(row):return row.id == id)
		if not _check(found.size()==int(kept),"Keepsake "+id):return false
		if kept and id=="my_weaving" and not _check(found[0].code=="23,-1" and "Lilac paw prints" in found[0].words,"The same fabric in the album"):return false
		if kept and id=="glen_kept_swatch" and not _check(found[0].code=="swatch:lilac","Only the one pressed sample"):return false
	for id in ["glen_dye_press","glen_lilac"]:
		if not _check(marks.any(func(row):return row.id==id)==kept,"The right sightings for "+id):return false
	return _check(glen.has_oak_stitch()==kept and (glen.pigments()==["lilac"] if kept else glen.pigments().is_empty()) \
			and day.loom.seat.visible==kept and scene.trip.read().has("weaving")==kept,"The pattern, colours, seat and record agree")


func _look_back(_label:String) -> void:
	pass


func _visit() -> bool:
	if not await _settle() or not _pages(false):return false
	if not _check(scene.album.slots.manual(1,"Before the ribbons"),"A garden without a pattern"):return false
	var start := FileAccess.get_file_as_string(scene.album.slots.path(1))
	if not await _first() or not await _search() or not await _post():return false
	if not await _tint() or not await _weave() or not _pages(true):return false
	if not _check(scene.album.slots.manual(2,"Hazel’s paw prints"),"A second page with my cloth"):return false
	var made := FileAccess.get_file_as_string(scene.album.slots.path(2))
	if not scene.album.slots.activate(1) or not await _reload() or not _pages(false):return false
	if not scene.album.slots.activate(2) or not await _reload() or not _pages(true):return false
	await _look_back("later")
	return _check(FileAccess.get_file_as_string(scene.album.slots.path(1))==start and \
			FileAccess.get_file_as_string(scene.album.slots.path(2))==made and day.loom.bench.record()=={"stool":23,"rack":-1},
			"A round trip without writing into either page")
