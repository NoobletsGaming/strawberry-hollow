extends "res://tests/sandboxed_test.gd"
## The map is a record of discoveries and old sightings, never a live radar.

const SPREAD := preload("res://features/hollow/book/atlas/spread.gd")
const SURVEY := preload("res://features/hollow/book/atlas/projection.gd")
const FIELD := preload("res://features/hollow/book/field_book.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, description: String) -> void:
	if ok:
		print("PASS: ", description)
	else:
		failures += 1
		printerr("FAIL: ", description)

func _run() -> void:
	var journal := FIELD.new()
	var maple := "glen_maple_nook"
	var nook := Vector3(96.,8.2,-38.63)
	journal.notes = {"tracked":"","map":{},"seen":{},"memories":[]}
	journal._current_zone = FIELD.HOLLOW
	journal._pens[maple] = [FIELD.GLEN_KINDS[maple],nook,2.36,5.9,"Two maple leaves","A little turn away from the path."]
	_check(journal.model([],{}).marks.is_empty(), "The optional bend stays off the page before a visit")
	journal._discover(maple,FIELD.FAMILIAR)
	var ink: Array = journal.model([],{}).marks
	_check(ink.size()==1 and ink[0].kind=="maple_pair" and ink[0].track=="" and ink[0].point==nook,
		"The leaf drawing carries the remembered place without an invented task")
	journal.notes.map = {}
	_check(journal.model([],{}).marks.is_empty(), "An earlier page keeps its own discoveries")
	var bounds := SURVEY.bounds_for("town")
	var area := Vector2(640, 260)
	var centre := Vector2(80, -25)
	var p := Vector2(115, -2)
	var pixel := SURVEY.project(p, centre, 3.2, area)
	_check(SURVEY.unproject(pixel, centre, 3.2, area).is_equal_approx(p), "Survey projection round-trips")
	_check(SURVEY.project(centre + Vector2(1, -1), centre, 3.2, area).x > area.x * .5
		and SURVEY.project(centre + Vector2(1, -1), centre, 3.2, area).y < area.y * .5,
		"East is right and north is up")
	_check(SURVEY.clamp_center(Vector2(-500, 700), bounds, area, 12.).x > bounds.position.x,
		"Pan stays inside the survey")
	var marks := [
		{"id":"home","title":"Home","words":"The little house.","point":Vector3.ZERO,
			"kind":"house","stage":"visited","zone":"town","radius":0.,"track":""},
		{"id":"log","title":"Fallen log","words":"A log in the distance.","point":Vector3(115,0,-2),
			"kind":"log","stage":"outline","zone":"town","radius":0.,"track":""},
		{"id":"pip","title":"Pip","words":"Pip was by the tree.","point":Vector3(35,2,-35),
			"kind":"pip","stage":"last_seen","zone":"hollow","radius":0.,"track":"find_pip"},
		{"id":"rumour","title":"An unseen pool","words":"Briar spoke of it.","point":Vector3(52,2,-35),
			"kind":"pool","stage":"rumour","zone":"hollow","radius":4.,"track":""},
		{"id":"walk_a","title":"","words":"","point":Vector3(12,0,5),"path_id":"walk_1",
			"kind":"path","stage":"visited","zone":"town","radius":3.,"track":""}
	]
	_check(SURVEY.visible_land(Vector2(2, 1), marks, "town"), "A visit reveals nearby land")
	_check(not SURVEY.visible_land(Vector2(115, -2), marks, "town")
		and not SURVEY.visible_land(Vector2(52, -35), marks, "hollow"),
		"Outlines, rumours and sightings leave surrounding paper blank")
	_check(SURVEY.visible_land(Vector2(13, 5), marks, "town")
		and not SURVEY.visible_land(Vector2(17, 5), marks, "town"),
		"A walked path reveals only its recorded width")
	var spread := SPREAD.new()
	root.add_child(spread)
	spread.size = Vector2(1280, 720)
	var model := {"zone":"town","player":Vector3(0, 0, 5),"facing":Vector3.FORWARD,
		"marks":marks,"tracked":""}
	spread.present(model)
	await process_frame
	_check(spread._zone == "town" and spread._selected_id == "home", "The current sheet opens near the player")
	_check(not spread._hollow.disabled, "A discovered forest sheet can be opened")
	var sheet = spread._sheet
	_check(not sheet._positions(marks).has("walk_a"), "Path ink cannot be selected as a drawing")
	spread._selected_id = "walk_a"
	_check(spread._selected().is_empty(), "Path samples cannot open a place note")
	spread._choose("home")
	sheet.frame_points(Vector2(0, 5), Vector2(15, 5))
	_check(Rect2(Vector2.ZERO, sheet.size).has_point(sheet._project(Vector2(15, 5))),
		"Framing keeps a nearby destination visible")
	sheet.whole()
	var before: float = sheet._view().zoom
	sheet.zoom_by(1.35)
	_check(float(sheet._view().zoom) > before, "Zoom changes the scale")
	var old_center: Vector2 = sheet._view().center
	sheet._pan(Vector2(-20, 0))
	_check(not Vector2(sheet._view().center).is_equal_approx(old_center), "Dragging pans the sheet")
	spread._switch("hollow")
	_check(spread._zone == "hollow" and spread._home.disabled, "The other sheet has no live player marker")
	spread._choose("pip")
	_check(spread._stage.text == "Last seen" and spread._track.visible, "A remembered friend has a note and optional thought")
	var links: Array = []
	spread.track.connect(func(id: StringName): links.append(id))
	spread._request_track()
	_check(links == [&"find_pip"], "Tracking sends the thought ID")
	model.tracked = "find_pip"
	spread.present(model)
	_check(spread._track.disabled, "An already tracked thought is indicated")
	model.zone = "hollow"
	model.player = Vector3(71, 8, -36)
	spread.present(model)
	_check(sheet._extent().end.x > 90., "Clover Reach expands the forest survey on arrival")
	var old_marks:Array=model.marks.duplicate(true)
	for viewport_size in [Vector2(1280,720), Vector2(923,426)]:
		spread.size=viewport_size
		await process_frame
		var bank={"id":"glen_rain_pool","title":"The still pool","words":"Quiet.","point":Vector3(105.46,8.2,-39.75),
			"kind":"still_water","stage":"visited","zone":"hollow","radius":4.,"track":"glen_rain_pool"}
		model.marks=old_marks.duplicate(true)
		model.marks.append(bank)
		model.marks.append(ink[0])
		model.tracked="glen_rain_pool"
		for spot in [Vector3(105.46,8.2,-39.75),Vector3(112.7,8.2,-41.)]:
			model.player = spot
			spread.present(model)
			await process_frame
			var safe:=Rect2(Vector2.ZERO,sheet.size).grow(-12.)
			_check(safe.has_point(sheet._project(SURVEY.xz(spot))) and safe.has_point(sheet._project(SURVEY.xz(bank.point))),
				"Arrow and chosen pool have room on the east of the page at "+str(viewport_size))
			sheet.home()
			_check(safe.has_point(sheet._project(SURVEY.xz(spot))),"My Place keeps the player in frame")
		model.player=nook
		model.tracked=""
		spread.present(model)
		spread._choose(maple)
		await process_frame
		_check(spread._selected().get("id","")==maple and sheet._positions(model.marks).has(maple),
			"The leaf drawing and pool are separate choices at "+str(viewport_size))
		model.marks=old_marks.duplicate(true)
		model.tracked="find_pip"
		model.player=Vector3(35.,2.,-35.)
		spread.present(model)
		_check(sheet._extent()==SURVEY.BOUNDS.hollow,"Older bookmark restores its own survey")
	for viewport_size in [Vector2(1280,720), Vector2(923,426)]:
		spread.size = viewport_size
		for name_at in ["Where are the seeds?", "The wild daisy", "A moment by the water", "One more plank", "A little house of reeds"]:
			spread._model.marks[2].title = name_at
			spread._choose("pip")
			await process_frame
			var title = spread._place_title
			_check(title.get_visible_line_count()==title.get_line_count() and title.get_line_count()<=2
				and title.position.y+title.size.y<=spread._stage.position.y
				and spread._reading.position.y+spread._reading.size.y<=spread._track.position.y,
				"Complete heading and separate note for "+name_at+" at "+str(viewport_size))
	_check(sheet.size.x >= 400. and sheet.size.y >= 170., "The compact page retains a usable map")
	spread.queue_free()
	await process_frame
	print("HOLLOW DRAWING ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)
