extends "res://tests/test_glen_rain_diary.gd"
## A real first cross at home, two paid margin prints, then a second cross
## from the living west flower. All three margin attempts use the hand UI.
const LINE := preload("res://features/hollow/glen/seed_book.gd")
var _before_page := ""
var _after_page := ""
var _first_cross: Dictionary = {}
var _child := ""
var _locus := 1

## Override in a private rendered probe. The base walk owns all time/input.
func _on_packet(_name: String) -> void:
	await process_frame

func _history() -> Dictionary:
	var d := _garden()
	return {"margin": d.get(BANK.KEY, {}).duplicate(true), "brush": d.brush,
		"lines": d.lines.duplicate(true), "memories": d.get("memories", {}).duplicate(true),
		"selected": d.selected}

func _first_home_cross() -> bool:
	# These are the same two home beds and actual prompts as the bank walk.
	await _ready_at(Vector3(35.14, 2.24, -35.40), -PI*.5)
	if not await _walk([Vector2(36.86,37.24)]):
		return false
	if not await _choose("pollen") or not _check(_garden().brush == "1111", "Take home-bell pollen"):
		return false
	if not await _walk([Vector2(37.56, 34.0)]) or not await _choose("cross", 1):
		return false
	var d := _garden()
	if not _check(d.lines.has("0100") and d.lines["0100"].mother == "0000" \
			and d.lines["0100"].donor == "1111" and d.brush == "" \
			and d.get("memories", {}).get("flower", {}).get("line", "") == "0100",
			"Keep the first home cross in its original direction"):
		return false
	_first_cross = d.lines["0100"].duplicate(true)
	await _spot(HOLLOW.LEAF)
	return _check(glen.rain.installed and _rain().cast < 0, "Back at the two prepared banks")

func _pick_margin(verb: String, locus := -1) -> bool:
	var p = glen.rain.play
	var m = p.margin
	for i in m.choices.size():
		if m.choices.is_empty():
			break
		var item: Dictionary = m.choices[m.cursor]
		if item.verb == verb and (locus < 0 or item.get("locus", -1) == locus):
			return true
		await _answer_on(KEY_D, .36)
	return _check(false, "No margin choice " + verb + " at locus " + str(locus))

func _write_page(index: int, title: String) -> bool:
	if not _check(scene.album.slots.manual(index, title), "Write " + title):
		return false
	var doc: Variant = SaveFile.parse(scene.album.slots.path(index))
	return _check(doc is Dictionary and scene.album.slots._check(doc).is_empty(),
		"The manual page is a coherent adventure")

func _take_east() -> bool:
	await _bank_place(1)
	if not await _at_work("tend_sill") or not await _pick_margin(KNEEL.DUST):
		return false
	await _answer_on(KEY_E, .21)
	var p = glen.rain.play
	if not _check(p.stage == KNEEL.REACH and _garden().brush == "", "Pollen waits for contact"):
		return false
	await _beat(1.19)
	if not _check(p.saved and _garden().brush == "0000", "Take pollen from the east flower"):
		return false
	return await _leave_rain()

func _confirm_cross() -> bool:
	await _bank_place(0)
	if not await _at_work("tend_sill") or not await _pick_margin("sill_cross", _locus):
		return false
	var p = glen.rain.play
	var item: Dictionary = p.margin.choices[p.margin.cursor]
	if not _check(item.code == _child, "The preview uses the living west flower and carried pollen"):
		return false
	await _on_packet("choice")
	await _answer_on(KEY_E, .21)
	if not _check(p.stage == KNEEL.CHECK and not p.saved, "Crossing asks for confirmation"):
		return false
	await _on_packet("confirm")
	await _beat(.15)
	return true

func _start_cross() -> bool:
	await _answer_on(KEY_E, .12)
	return _check(glen.rain.play.stage == KNEEL.REACH and not glen.rain.play.saved,
		"The second action starts the reach")

func _short_of_contact() -> bool:
	var p = glen.rain.play
	for i in 30:
		if p.age >= KNEEL.CONTACT - .02:
			break
		scene.advance(minf(.02, KNEEL.CONTACT - .02 - p.age))
	return _check(p.stage == KNEEL.REACH and p.age < KNEEL.CONTACT and not p.saved,
		"The hand is just short of contact")

func _refuse_disk(before: Dictionary) -> bool:
	var record = glen.record
	var scope: SaveScope = record.scope()
	var original: String = scope.path_of(record)
	# The same impossible child-of-a-file path used by
	# test_adventure_inventory_record. Never write to or replace that file.
	if not _check(FileAccess.file_exists(original) and
			is_inside(ProjectSettings.globalize_path(original), OS.get_user_data_dir()),
			"The existing garden file is inside the disposable profile"):
		return false
	var bytes := FileAccess.get_file_as_bytes(original)
	var attempts: Array = []
	var observe := func(participant: SaveParticipant, ok: bool) -> void:
		if participant == record:
			attempts.append(ok)
	var prior_override: String = record.path_override
	scope.written.connect(observe)
	record.path_override = original + "/not_a_directory.json"
	scene.advance(.04)
	record.path_override = prior_override
	scope.written.disconnect(observe)
	return _check(attempts == [false] and glen.rain.play.failed and not glen.rain.play.saved
		and _history() == before and FileAccess.get_file_as_bytes(original) == bytes,
		"A failed disk write rolls back the cross and leaves the existing file untouched")

func _finger(down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.position = root.get_visible_rect().size * Vector2(.52,.47)
	event.index = 4
	event.pressed = down
	root.push_input(event,true)

func _closing_time() -> bool:
	# The west mother can be hummed open. A Dawn cup closes at three.
	await _bank_place(0)
	if not await _at_work("tend_sill") or not await _pick_margin(KNEEL.DUST):
		return false
	await _answer_on(KEY_E,1.40)
	if not _check(_garden().brush=="1111","Take the west flower's pollen on the way out") or not await _leave_rain():
		return false
	await _bank_place(1)
	if not await _at_work("tend_sill") or not await _pick_margin(KNEEL.CROSS,LINE.SCENT):
		return false
	var before := _history()
	var p = glen.rain.play
	_finger(true)
	if not _check(p._touch==4,"Hold a bank choice under one finger"):
		return false
	clock.world_minutes = floor(clock.world_minutes/1440.)*1440. + 900.01
	await _beat(.16)
	if not _check(p._touch==4 and p.margin.choices[p.margin.cursor].verb==KNEEL.CROSS
			and not BANK.ready(_garden(),1),"Closing petals do not replace the held choice"):
		return false
	_finger(false)
	await _beat(.25)
	if not _check(p.stage==KNEEL.RESULT and not p.saved and _history()==before
			and p.margin._answer.contains("closed"), "A closed cup explains why the brush still has pollen"):
		return false
	await _on_packet("closed")
	return await _leave_rain()

func _visit() -> bool:
	if not await _ready_paper() or not await _shape(0) or not await _shape(1):
		return false
	if not await _first_home_cross():
		return false
	for side in 2:
		var line := "1111" if side == 0 else "0000"
		if not glen._commit("sill_sow", side, [0, line]):
			return _check(false, "Plant the setup seed: " + glen._brief)
	if not glen._commit("rain_bowl") or not glen._commit("rain_moss") \
			or not glen._commit("rain_turn", -2) or not glen._commit("rain_tip", -2):
		return _check(false, "Send overflow to both beds: " + glen._brief)
	clock.world_minutes = _rain().pour + BANK.UNFURL + .12
	await _beat(.41)
	if not _check(BANK.ready(_garden(), 0) and BANK.ready(_garden(), 1), "Both flowers open"):
		return false
	if not await _print(0) or not await _print(1):
		return false
	first_code = "rain:garden:1111:0000"
	if not _memories(1) or not await _take_east():
		return false
	_child = LINE.cross("1111", "0000", _locus)
	if not _check(not _garden().lines.has(_child), "The margin child is still new") \
			or not _write_page(1, "Pollen across the stream"):
		return false
	_before_page = FileAccess.get_file_as_string(scene.album.slots.path(1))
	var before := _history()
	if not await _confirm_cross() or not await _start_cross() or not _short_of_contact():
		return false
	# Escape is the immediate interrupt during a reach, before the next step.
	_tap(KEY_ESCAPE)
	await _beat(.41)
	if not _check(not glen.busy() and player._controls_enabled and scene.gameplay_camera.current,
			"Escape at the bristle returns the camera and runner"):
		return false
	if not _check(_history() == before, "Cancel before contact preserves prints, brush and book"):
		return false
	# Exercise the existing synchronous write guard at contact. This refuses
	# the transaction before any disk write and does not alter save paths.
	if not await _confirm_cross() or not await _start_cross():
		return false
	if not _short_of_contact():
		return false
	var p = glen.rain.play
	glen.record._writing = true
	scene.advance(.04)
	glen.record._writing = false
	if not _check(p.failed and not p.saved and _history() == before,
			"A refused write at contact leaves the entire lineage and brush unchanged"):
		return false
	await _beat(.28)
	if not await _leave_rain() or not await _confirm_cross() or not await _start_cross():
		return false
	if not _short_of_contact() or not _refuse_disk(before):
		return false
	await _beat(.28)
	if not await _leave_rain() or not await _confirm_cross() or not await _start_cross():
		return false
	await _beat(KNEEL.RELEASE + .24)
	var d := _garden()
	if not _check(p != null and glen.rain.play.saved and d.brush == "" and d.lines.has(_child) \
			and d.lines[_child].mother == "1111" and d.lines[_child].donor == "0000" \
			and d.lines[_child].locus == _locus and d.lines["0100"] == _first_cross \
			and d.memories.flower == before.memories.flower and d[BANK.KEY].prints == before.margin.prints,
			"The new child keeps both parents without repainting earlier memories"):
		return false
	await _on_packet("after")
	if not await _leave_rain() or not _write_page(2, "A new seed from the bank"):
		return false
	_after_page = FileAccess.get_file_as_string(scene.album.slots.path(2))
	var after := _history()
	if not scene.album.slots.activate(1) or not await _reload():
		return false
	if not _check(_history() == before, "The first page restores the carried pollen and old book"):
		return false
	if not scene.album.slots.activate(2) or not await _reload():
		return false
	if not _check(_history() == after and _garden().lines["0100"] == _first_cross \
		and FileAccess.get_file_as_string(scene.album.slots.path(1)) == _before_page \
		and FileAccess.get_file_as_string(scene.album.slots.path(2)) == _after_page,
		"Both pages retain their own cross and unchanged bytes"):
		return false
	return await _closing_time()
