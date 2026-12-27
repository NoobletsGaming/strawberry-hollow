extends "res://tests/sandboxed_test.gd"
## No receipt writes. The actual E lesson and reload belong to probe_plan.
const BOOK := preload("res://features/hollow/journal/home_journal.gd")
const PLAN := preload("res://features/hollow/journal/bridge_leaf.gd")
const ORDER := preload("res://features/hollow/making/receipt.gd")


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, reason: String) -> bool:
	if ok:
		print("PASS: ", reason)
	else:
		push_error("FAIL: " + reason)
	return ok


func _design() -> bool:
	var taught := ORDER.EMPTY.merged({"learned":1,"collected":2,"supplied":2,"blueprint":true,"cord_paid":2},true)
	var order := ORDER.decode(taught,2)
	if order.is_empty():
		return false
	var plan := ORDER.view(order,2,0,0)
	if plan.deck != [0,0,0,0] or plan.hazel_paid != 1 or plan.cord_paid != 2 or plan.reeds_paid != 0 \
			or plan.lacing != 0 or not plan.learned or ORDER.PIECES != 6:
		return false
	for i in 6:
		var previous := 0.0
		for sample in 101:
			var t := PLAN.STUDY.FINISH * sample / 100.0
			var p := PLAN.STUDY.progress(i,t)
			if p < previous or p < 0.0 or p > 1.0 or (p > 0.0 and i > 0 and PLAN.STUDY.progress(i-1,t) != 1.0):
				return false
			previous = p
		if previous != 1.0:
			return false
	return true


func _space(page: Control, leaf: PLAN, dimensions: Vector2, resume: Rect2) -> bool:
	page.size = dimensions
	leaf.ribbon.button_pressed = true
	var card := leaf.paper.get_rect()
	var tag := leaf.ribbon.get_rect()
	if not leaf.paper.visible or not Rect2(Vector2.ZERO,dimensions).encloses(card.merge(tag)) \
			or tag.intersects(resume) or card.intersects(tag) or tag.size.y < 55.0:
		return false
	for key in ["KnotTechnique","ChibiEntry","ThoughtOpening","ThoughtEnding","FieldSketch"]:
		var item := page.get_node(key) as Control
		if not item.visible or card.intersects(item.get_rect()) or tag.intersects(item.get_rect()):
			return false
	var inside := Rect2(Vector2.ZERO,card.size)
	var illustration := leaf.study.get_rect()
	if not inside.encloses(illustration):
		return false
	var last := 0.0
	for line in leaf.words:
		if not inside.encloses(line.get_rect()) or line.get_rect().intersects(illustration) \
				or line.position.y < last or line.get_theme_font_size("font_size") < 15:
			return false
		last = line.get_rect().end.y
	page.hide()
	var reset := not leaf.paper.visible and not leaf.ribbon.button_pressed and not leaf.study.is_processing()
	page.show()
	return reset


func _book(provider: BOOK, page: Control) -> bool:
	var trip := {"stage":"morning","gestures":{"stood_beside":true},"seams":2,"delegated":true,
		"witnessed_gift":{"bee":4,"settled":450,"minute":3408},
		"journal":{"thought":2,"flower_pose":5,"pollen":true,"flower_id":3,"knot":true}}
	var original := trip.duplicate(true)
	provider.refresh(trip)
	if not _check(not page.has_node("HazelLesson"),"A completed shelter, a knot and a friend are not a lesson"):
		return false
	provider.refresh(trip,true)
	var leaf := page.get_node_or_null("HazelLesson") as PLAN
	if not _check(leaf != null and not leaf.paper.visible and leaf.ribbon.visible,
			"Only after teaching, a folded plan"):
		return false
	if not _check(_space(page,leaf,Vector2(1280,720),Rect2(950,610,292,83))
			and _space(page,leaf,Vector2(923,426),Rect2(739,345,174,65)),
			"Both designs clear the portrait captions, illustration, thought and Resume"):
		return false
	if not _check(page.get_node("ThoughtOpening").text == BOOK.FIRST and page.get_node("ThoughtEnding").text == BOOK.LAST
			and page.get_node("KnotTechnique").text == "Two loops and a tuck." and trip == original,
			"The saved verse, knot and other discoveries do not change"):
		return false
	provider.refresh({},true)
	if page.has_node("HazelLesson"):
		return false
	provider.refresh(trip)
	return _check(not page.has_node("HazelLesson"),"No lesson on a different or older page")


func _run() -> void:
	if DisplayServer.get_name() != "headless" or not sandbox_problem(OS.get_environment(SANDBOX_ENV),OS.get_user_data_dir()).is_empty():
		quit(1)
		return
	var provider := BOOK.new()
	var page := provider.make_field_notes()
	root.add_child(page)
	var ok := _check(_design(),"Two cords, one bundle, four panels then both ties") and _book(provider,page)
	page.free()
	print("HOLLOW_TECHNIQUE ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)
