extends "res://tests/test_glen_walk.gd"
## A home from before the illustrated map, a pause, an actual conversation,
## a named page, a newly bred flower, then a trip back to that earlier page.
const BOOK := preload("res://ui/menu/journal/pause_journal.gd")
const FIELD := preload("res://features/hollow/book/field_book.gd")

func _find(rows: Array, key: String) -> Dictionary:
	for row: Dictionary in rows:
		if row.id==key:return row
	return {}

func _picture(_label: String) -> void:
	for i in 3:await process_frame

func _isolated() -> bool:
	var f:=FIELD.new()
	f.notes={"tracked":"","map":{"nest":2,"cottage":1},"seen":{}}
	f._current_zone="hollow"
	f._pens=FIELD.TRAIL.duplicate()
	f._timestamp=1.
	f._last("pip",FIELD.NEST)
	f._timestamp=2.
	var husk:=FIELD.HAZEL
	f._last("briar_pip",husk)
	var hunt:={"id":"pip_visit","point":FIELD.TREE}
	var first: Array=f.model([hunt],hunt).marks
	if not _check(_find(first,"pip").stage=="last_seen" and _find(first,"pip").point==FIELD.NEST
			and _find(first,"cottage").stage=="outline" and _find(first,"hazel").is_empty(),
			"A sighting, a faint outline and unmarked paper remain distinct"):return false
	var words:=f.ask_briar()
	var told: Array=f.model([hunt],hunt).marks
	if not _check("hazel" in words and _find(told,"pip").stage=="rumour" and _find(told,"hazel").is_empty()
			and not f.notes.map.has("hazel") and _find(told,"pip").point.distance_to(husk)<1.46
			and _find(f.model([hunt],{}).marks,"pip").is_empty(),
			"Asking about an unseen place adds only a dotted note while tracking Pip"):return false
	f._timestamp=3.
	f._last("pip",FIELD.TREE)
	var latest: Dictionary=f.notes.seen.duplicate(true)
	f.ask_briar()
	hunt.point=FIELD.SUNRISE
	var own:=_find(f.model([hunt],hunt).marks,"pip")
	if not _check(latest==f.notes.seen and not f.notes.seen.has("told") and own.point==FIELD.TREE
			and own.point!=hunt.point,"An older report cannot replace a sighting or follow a live destination"):return false
	var search:={"id":"seeds","point":FIELD.PODS,"radius":1.7,"title":"Pods","words":"Listen.","search":true}
	var rows: Array=f.model([search],search).marks
	return _check(_find(rows,"search_seeds").radius==1.7 and _find(rows,"pods").is_empty(),
			"A search circle does not discover the answer")

func _visit() -> bool:
	if not _isolated() or not _fixture() or not await _reload():return false
	var guide=scene.thoughts
	guide.refresh()
	var field=guide.field
	var atlas=scene.album
	var page: Dictionary=atlas.notes
	var map: Dictionary=field.model(guide.list,guide.current)
	if not _check(map.zone=="hollow" and page.map.has("tree") and page.map.has("cottage") and not page.map.has("glen_path")
			and not page.map.has("glen_frog") and glen.keepsakes().is_empty(),"Legacy checkpoints fill in only the established route"):return false
	_tap(KEY_M)
	await _picture("01-morning")
	if not _check(paused and scene.book.atlas.is_visible_in_tree() and scene.book.journal.story_map==scene.book.atlas
			and (not scene.book.journal._level_map or not scene.book.journal._level_map.is_visible_in_tree()),
			"Only the hand-drawn page appears for a story adventure"):return false
	_tap(KEY_ESCAPE)
	var bench=day.maker
	if not _check(bench.hand.available(),"Briar has time to talk"):return false
	var by_briar: Vector3=path.to_local(bench.hand.actor.global_position)+Vector3(.75,0,.03)
	path.at_mark(by_briar,PI*.5)
	await _wait(.92)
	await _picture("02-briar")
	if not _check(bench.spot==&"teacher" and bench._armed and "Pip" in bench.card.second,"Q has its own invitation beside Briar"):
		print("BENCH ",bench.spot," ",bench._armed," ",bench.card.first," ",bench.card.second," ",path.local_feet," ",by_briar)
		return false
	# Both encounters happened before arriving at the nest. The live Pip
	# must remain wherever her work took her during the conversation.
	field._timestamp=maxf(0.,clock.world_minutes-15.)
	field._last("pip",FIELD.TREE)
	field._timestamp=maxf(1.,clock.world_minutes-3.)
	field._last("briar_pip",FIELD.HAZEL)
	var before: Dictionary=bench.workshop.state().duplicate(true)
	var at: Vector3=day.rounds.neighbours.pip.global_position
	_tap(KEY_Q)
	if not _check(bench.workshop.state()==before and bench.phase==&"" and page.seen.has("told")
			and page.tracked=="pip_visit" and day.rounds.neighbours.pip.global_position==at,"Asking Briar costs no cord, begins no lesson and moves no one"):return false
	await _wait(.23)
	_tap(KEY_M)
	await _picture("03-last-seen")
	if not _check(paused and not _find(scene.book.atlas._marks(),"pip").is_empty(),"The reader can follow Briar’s remembered location"):return false
	_tap(KEY_ESCAPE)
	if not _check(atlas.slots.manual(1,"Before the gate"),"Save observations and the tracked thought"):
		print(atlas.problem," ",atlas.slots.problem," ",page.seen)
		for k in page.seen:print(k,": ",type_string(typeof(k)), " where ",type_string(typeof(page.seen[k].where)))
		return false
	var saved: Dictionary=page.seen.pip.duplicate(true)
	var mark: Dictionary=atlas._snapshot.duplicate(true)
	if not _check(atlas._check(JSON.parse_string(JSON.stringify(mark))).is_empty(),"The saved map passes JSON validation"):return false
	mark.notes.map.tree=1.7
	if not _check(not atlas._check(mark).is_empty(),"Fractional discovery levels fail validation"):return false
	path.at_mark(Vector3(33.48,2.2,-35.4),-PI*.5)
	await _wait(.61)
	var book=glen.record
	var noticed: bool=book.state.seen or book.commit("arrive")!=""
	if not _check(noticed and book.commit("pollen",3)!="" and book.commit("cross",0,1)!="" and book.state.lines.has("0100"),
			"A real new flower has a place in the garden"):return false
	guide.refresh()
	var pressed:=_find(guide.model().memories,"glen_kept_flower")
	if not _check(not pressed.is_empty() and pressed.code=="0100" and int(pressed.day)==int(clock.day)
			and guide.model().memories.filter(func(v):return v.id in ["glen_kept_flower","glen_cross"]).size()==1,
			"Only one illustrated memory of the actual cross, on the right day"):return false
	_tap(KEY_J)
	await _picture("04-today")
	scene.book.today.show_memories()
	await _picture("05-pressed")
	if not _check(paused and scene.book.today._study._pressing=="0100" and scene.book.today._study._draw_pressing.is_valid(),
			"The book displays the earned pressing in its original colours"):return false
	_tap(KEY_ESCAPE)
	path.at_mark(Vector3(40.1,2.2,-35.5),-PI*.5)
	await _wait(.47)
	guide.refresh()
	_tap(KEY_M)
	await _picture("06-glen")
	_tap(KEY_ESCAPE)
	if not _check(page.map.has("glen_path") and atlas.slots.manual(2,"Bumblecup"),"New discoveries stay on a separate named page"):return false
	if not await _reload():return false
	if not _check(_find(scene.thoughts.model().memories,"glen_kept_flower").get("code")=="0100"
			and scene.album.notes.map.has("glen_path"),"Reopening the adventure restores the flower and its surroundings"):return false
	if not _check(scene.album.slots.activate(1),"Select the pre-Glen bookmark"):return false
	scene._leaving=true
	if not await _reload():return false
	var old: Dictionary=scene.album.notes
	return _check(not old.map.has("glen_path") and not glen.record.state.seen and old.seen.has("told")
			and old.seen.pip.where==saved.where and old.tracked=="pip_visit"
			and _find(scene.thoughts.model().memories,"glen_kept_flower").is_empty(),
			"Rewinding erases later discoveries and retains Briar’s original report")
