extends "res://tests/test_hollow_album.gd"
## Start from the ordinary title. A pre-garden album belongs to the chosen
## portrait. Inspecting it cannot mount, repair or advance an adventure.
const CARD := preload("res://ui/menu/atlas/atlas_postcard.tscn")
const ATLAS := preload("res://ui/menu/atlas/atlas_catalog.gd")
const LABEL := preload("res://features/hollow/morning/bedside_postcard.gd")
const PRESET := preload("res://features/runner/appearance/runner_appearance.gd")
var card: Control
var intro: Dictionary

func _label(action: String, caption := "") -> bool:
	card.present(intro)
	var launch := card.get_node("LaunchButton")
	var text: String = launch.get_node("LaunchLabel").text
	var line: String = card.get_node("DescriptionLabel").text
	if text!=action or (caption!="" and line!=caption):
		print("POSTCARD instead saw ",text," ",line,"  bound=",clock._bound_adventure)
	return check(text==action and not launch.disabled and (caption=="" or (
			line==caption and launch.accessibility_description==caption)),
			"%s  %s" % [action,caption])


func _cycle() -> bool:
	var key := "hollow/story_preview"
	var previous: Variant = ProjectSettings.get_setting(key, false)
	ProjectSettings.set_setting(key,true)
	var catalog := ATLAS.new()
	catalog.read_catalog()
	intro = catalog.destinations[&"intro"]
	card=CARD.instantiate()
	root.add_child(card)
	if not _label("Play"): return false
	_open()
	s.advance(15.45)
	if not _save(1,"Up the hill"): return false
	var path: String=s.album.scope().path_of(s.album)
	var turn: String=s.album.slots._pending()
	var named: String=s.album.slots.path(1)
	check(LABEL.caption(card,true).is_empty(),"Cannot advertise a live world")
	s.queue_free()
	await s.tree_exited
	await process_frame
	var hub=root.get_node("SaveHub")
	var before: Array=[clock.world_minutes,hub.world_scopes().size(),FileAccess.get_sha256(path),FileAccess.get_sha256(named)]
	var ok := _label("Continue","In the car with Mum and Dad.")
	check(not LABEL.available(card),"No legacy morning is implied")
	ProjectSettings.set_setting(key,false)
	ok = _label("Play") and ok
	ProjectSettings.set_setting(key,true)
	var owner := PRESET.session_preset
	PRESET.session_preset="jade"
	ok = _label("Play") and ok
	PRESET.session_preset=owner
	ok = _label("Continue","In the car with Mum and Dad.") and ok
	var after: Array=[clock.world_minutes,hub.world_scopes().size(),FileAccess.get_sha256(path),FileAccess.get_sha256(named)]
	ok = check(before==after,"The clock, open scopes and both pages stay untouched") and ok
	if not ok: return false
	# The first automatic save can exist with no hollow_journey envelope.
	# Activate a manual page to exercise the explicit before_twigs variant.
	clock.load_saved()
	_open()
	if not check(absf(s.ride.elapsed-15.45)<.03,"Opening the actual journey resumes the car"):return false
	s.advance(52.)
	if not _save(2,"At the gate"):return false
	if not check(s.album.slots.activate(1),"Restore the climb"):return false
	s.queue_free()
	await s.tree_exited
	await process_frame
	if not _label("Continue","In the car with Mum and Dad."):return false
	# Stage an interrupted transfer in this disposable profile only.
	var pending: Variant=SaveFile.parse(named)
	var letter:=FileAccess.open(turn,FileAccess.WRITE)
	if not letter or not pending is Dictionary:return false
	letter.store_string(JSON.stringify(pending))
	letter.close()
	var stamp:=FileAccess.get_sha256(turn)
	if not _label("Play") or not check(stamp==FileAccess.get_sha256(turn),"The title leaves a pending turn to the loader"):return false
	clock.load_saved()
	_open()
	if not check(s.album.owns() and s.phase==&"ride" and absf(s.ride.elapsed-15.45)<.03,"The normal loader finishes a pending turn"):return false
	if not s.album.slots.activate(2):return false
	s.queue_free()
	await s.tree_exited
	await process_frame
	if not _label("Continue","Back to the front garden."):return false
	var doc: Variant=SaveFile.parse(path)
	doc.version+=1
	var bad:=FileAccess.open(path,FileAccess.WRITE)
	bad.store_string(JSON.stringify(doc))
	bad.close()
	var protected:=FileAccess.get_sha256(path)
	ok=_label("Play") and check(protected==FileAccess.get_sha256(path),"Do not repair a newer album")
	card.queue_free()
	ProjectSettings.set_setting(key,previous)
	return ok
