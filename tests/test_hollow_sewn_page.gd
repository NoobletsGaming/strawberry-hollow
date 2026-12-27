extends "res://tests/sandboxed_test.gd"
## Exercise the display boundary in isolation. The transfer itself belongs
## to the witnessed, interrupted and unwatched runs of probe_friend.
const NOTES := preload("res://features/hollow/journal/observations.gd")
const PAGE := preload("res://features/hollow/journal/field_notes.gd")
const TEA := preload("res://features/hollow/journal/tea_leaf.gd")
const LESSON := preload("res://features/hollow/journal/bridge_leaf.gd")


class Receipt:
	var confirmation := {}
	var facts := {"stage":"morning","gestures":{"stood_beside":true},"seams":2,
		"journal":{"thought":2,"flower_pose":5,"pollen":true,"flower_id":3,"knot":true},
		"witnessed_gift":{"bee":4,"settled":450,"minute":3408,"tick":2988}}

	func page_in_meadow() -> bool:
		return true

	func read() -> Dictionary:
		return facts.duplicate(true)

	func witnessed_gift() -> Dictionary:
		return confirmation.duplicate()


class Reader extends Node:
	var trip := Receipt.new()
	var opening: Node
	var adaptive_actor: Node
	var hud: Node
	var garden: Node
	var journal_level_progress_provider: JournalLevelProgressProvider

	func _init() -> void:
		opening = self
		adaptive_actor = self
		hud = self

	func bind_journal_level_progress(provider: JournalLevelProgressProvider) -> void:
		journal_level_progress_provider = provider


var day := Reader.new()
var notes := NOTES.new()
var tab := Button.new()
var options := Button.new()
var resume := Button.new()
var page: PAGE


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, title: String) -> bool:
	if ok:
		print("PASS: ",title)
	else:
		push_error(title)
	return ok


func _fit(mark: Button) -> bool:
	var font := mark.get_theme_font("font")
	var px := mark.get_theme_font_size("font_size")
	var width := font.get_string_size(mark.text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	return width + 8.0 <= mark.size.x and mark.size.y >= 55 and mark.focus_mode == Control.FOCUS_ALL \
		and mark.accessibility_name == mark.text


func _layout(small: bool) -> bool:
	page.size = Vector2(923,426) if small else Vector2(1280,720)
	var game := Rect2(739,345,174,65) if small else Rect2(950,610,292,83)
	var tea := page.get_node("TeaForTwo") as TEA
	var plan := page.get_node("HazelLesson") as LESSON
	var a := tea.ribbon.get_rect()
	var b := plan.ribbon.get_rect()
	var paper := tea.paper.get_rect()
	if a.intersects(b) or a.intersects(game) or b.intersects(game) or paper.intersects(game) \
			or paper != plan.paper.get_rect() or not Rect2(Vector2.ZERO,page.size).encloses(a.merge(b).merge(paper)):
		return false
	for label in [page._sketch,page._entry,page._knot,page._opening,page._ending]:
		if not label.visible or paper.intersects(label.get_rect()) or a.intersects(label.get_rect()) or b.intersects(label.get_rect()):
			return false
	var inside := Rect2(Vector2.ZERO,paper.size)
	if not inside.encloses(tea.study.get_rect()) or not inside.encloses(tea.caption.get_rect()) \
			or tea.study.get_rect().intersects(tea.caption.get_rect()) or not _fit(tea.ribbon) or not _fit(plan.ribbon):
		return false
	page.wire_bookmarks(tab,options,resume)
	if tab.get_node(tab.focus_neighbor_bottom) != plan.ribbon or plan.ribbon.get_node(plan.ribbon.focus_next) != tea.ribbon \
			or tea.ribbon.get_node(tea.ribbon.focus_neighbor_bottom) != resume or options.get_node(options.focus_previous) != tea.ribbon:
		return false
	plan.ribbon.button_pressed = true
	if not plan.paper.visible or tea.paper.visible or not _fit(plan.ribbon):
		return false
	tea.ribbon.button_pressed = true
	if not tea.paper.visible or plan.paper.visible or plan.study.is_processing() or not tea.study.is_processing() \
			or not _fit(tea.ribbon) or tea.caption.text != TEA.LINE:
		return false
	tea.study._process(TEA.STUDY.FINISH)
	if tea.study.is_processing() or not tea.paper.visible:
		return false
	tea.ribbon.button_pressed = false
	if tea.paper.visible or plan.paper.visible:
		return false
	tea.ribbon.button_pressed = true
	if tea.study.elapsed != 0.0:
		return false
	plan.ribbon.button_pressed = true
	if tea.study.is_processing() or tea.paper.visible or not plan.paper.visible:
		return false
	page.hide()
	page.show()
	return not tea.ribbon.button_pressed and not plan.ribbon.button_pressed \
		and not tea.paper.visible and not plan.paper.visible and not plan.study.is_processing()


func _exercise() -> bool:
	var original := day.trip.read()
	notes.open(day)
	page = notes.pages.make_field_notes() as PAGE
	day.add_child(page)
	page.size = Vector2(1280,720)
	if not _check(not page.has_node("TeaForTwo") and not page.has_node("HazelLesson"),"No hint from a raw record"):
		return false
	day.trip.confirmation = original.witnessed_gift.duplicate()
	day.trip.confirmation.bee += 1
	notes.pages.read_field_notes()
	if not _check(not page.has_node("TeaForTwo"),"A different resident cannot lend this sketch"):
		return false
	day.trip.confirmation = original.witnessed_gift.duplicate()
	day.trip.confirmation.tick -= 1
	notes.pages.read_field_notes()
	if not _check(not page.has_node("TeaForTwo"),"Matching minutes cannot substitute for the original tick"):
		return false
	day.trip.confirmation = original.witnessed_gift.duplicate()
	notes.pages.read_field_notes()
	var tea := page.get_node_or_null("TeaForTwo") as TEA
	if not _check(tea != null and not tea.paired and not tea.paper.visible and not page.has_node("HazelLesson"),
			"The already-bound page can gain tea alone"):
		return false
	notes._taught = true
	notes.pages.read_field_notes()
	if not _check(_layout(false) and _layout(true),"Exclusive slips, tab order, type, replay and both layouts"):
		return false
	day.trip.confirmation.clear()
	notes.pages.read_field_notes()
	if not _check(not page.has_node("TeaForTwo") and page.has_node("HazelLesson") and not page._plan.paired,
			"Loss of the witness leaves the ordinary lesson"):
		return false
	return _check(page._opening.text == NOTES.PAGES.FIRST and page._ending.text == NOTES.PAGES.LAST \
		and page._knot.text == "Two loops and a tuck." and day.trip.read() == original,
		"The field page and record are intact")


func _run() -> void:
	if DisplayServer.get_name() != "headless" or not sandbox_problem(OS.get_environment(SANDBOX_ENV),OS.get_user_data_dir()).is_empty():
		day.free()
		tab.free()
		options.free()
		resume.free()
		quit(1)
		return
	root.add_child(day)
	day.add_child(tab)
	day.add_child(options)
	day.add_child(resume)
	var ok := _exercise()
	notes.reset()
	day.free()
	print("HOLLOW_SEWN_PAGE ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)
