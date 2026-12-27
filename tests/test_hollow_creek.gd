extends "res://tests/test_hollow_nursery.gd"
## A real saved morning with the ordinary care rule installed. Physical
## reach, offer and withdrawal have a separate rendered checkpoint.
const BANK := preload("res://features/hollow/creek/bank.gd")
const SHELF := preload("res://features/hollow/creek/shelf.gd")
const WALKING_MAP := preload("res://features/hollow/journal/path_home.gd")


func _run() -> void:
	clock = root.get_node("WorldClock")
	var hub := root.get_node("SaveHub")
	var scratch := OS.get_environment(SANDBOX_ENV)
	if not _check(DisplayServer.get_name() == "headless" and sandbox_problem(scratch,OS.get_user_data_dir()).is_empty()
			and is_inside(ProjectSettings.globalize_path(hub.app.dir),scratch)
			and is_inside(ProjectSettings.globalize_path(SaveScope.resolve(hub.worlds_dir)),scratch)
			and clock.save_path == "" and root.get_node("AdventureIdentity").is_selected("chibi"), "Disposable home"):
		quit(1)
		return
	var ticking := clock.is_processing()
	clock.set_process(false)
	var ok := _open(true)
	if ok:
		ok = await _crossing()
	await _close()
	clock.set_process(ticking)
	print("HOLLOW_CREEK ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)


func _paper(shoot: Dictionary, bud: Dictionary, away: Dictionary, palm: Dictionary) -> bool:
	var sizes := PackedInt32Array()
	for fact in [{"id":0},shoot,bud,away,palm]:
		var mark := WALKING_MAP.stream_mark(fact)
		var ink := WALKING_MAP.ART.draw({"creek":mark})
		sizes.append(ink.surface_get_array_len(0))
	var plain := WALKING_MAP.stream_mark(shoot)
	var seen := WALKING_MAP.stream_mark(away)
	var known := WALKING_MAP.stream_mark(palm)
	return _check(WALKING_MAP.stream_mark({}).is_empty() and WALKING_MAP.stream_mark({"id":0}).is_empty()
			and plain.spot==WALKING_MAP.project(BANK.BED) and plain.stage==1 and plain.petal==0
			and WALKING_MAP.stream_mark(bud).petal==1 and seen.stage==3 and not seen.held and known.held
			and sizes[0]<sizes[1] and sizes[1]<sizes[2] and sizes[2]<sizes[3] and sizes[3]<sizes[4],
			"Draw the real flower. No secret colour or wings before their time")


func _crossing() -> bool:
	if not _check(BANK.root(garden._world)==0 and BANK.read(garden)=={"id":0}
			and not BANK.plant(garden,0) and not garden._world.has_happened(BANK.KEY)
			and garden.gather() and garden.state().seeds==3
			and not BANK.plant(garden,-1) and not BANK.plant(garden,3)
			and garden.plant(0,2) and garden.state().seeds==2,
			"Both banks share a packet. No planting without a real seed"):
		return false
	var cottage := int(garden.flower(0).id)
	var token := nursery.begin(&"move",cottage,3)
	if not _check(token>0 and not BANK.plant(garden,0) and not nursery.finish(token,false)
			and not nursery.active() and garden.state().seeds==2,"Carrying roots occupies both hands"):
		return false
	# Stop the world write after the clock has saved. The spent seed
	# must match a single flower on retry and on disk.
	# A second write of the same minute may be coalesced. Cross a
	# minute here to force a real clock flush and exercise the fault.
	var due := garden._world.tick+1
	clock.advance_minutes(1)
	var scope: SaveScope = level.trip.scope()
	var timer: SaveParticipant = clock.get("_participant")
	var revoke := func(_p: SaveParticipant, _ok: bool) -> void: scope.authority = false
	timer.scope().written.connect(revoke,CONNECT_ONE_SHOT)
	var saved := BANK.plant(garden,1)
	if timer.scope().written.is_connected(revoke):
		timer.scope().written.disconnect(revoke)
	var isolated := not scope.authority and BANK.read(garden).is_empty() and not BANK.plant(garden,1)
	scope.authority = true
	if not _check(isolated and not saved and garden._world.tick==due and garden.pending and BANK.read(garden).is_empty()
			and not BANK.plant(garden,0) and garden.flush() and not BANK.plant(garden,2)
			and garden.state().seeds==1 and not garden.pending,"Retry without sowing or charging twice"):
		return false
	var sprout := BANK.read(garden)
	if not _check(sprout.get("id",0)>0 and sprout.id!=cottage and sprout.petal==1 and sprout.stage==0
			and not sprout.visited and not sprout.present and not BANK.befriended(garden,sprout.id)
			and garden._world.query([GARDEN.SITE]).size()==1 and garden._world.query([BANK.KEY]).size()==1,
			"The new root stays separate from the home patch"):
		return false
	if not await _reload() or not _check(BANK.read(garden)==sprout,"Restore the packet and tiny shoot"):
		return false
	var world: SimWorld = garden._world
	var id := int(sprout.id)
	world.set_field(id,BANK.KEY,&"petal",1.5)
	var audit := preload("res://features/hollow/making/workshop.gd").new()
	var blocked := BANK.root(world)<0 and BANK.read(garden).is_empty() and not BANK.plant(garden,1) \
			and not audit.bind(garden)
	world.set_field(id,BANK.KEY,&"petal",1)
	world.set_field(id,BANK.KEY,&"home",id)
	blocked = blocked and BANK.root(world)<0
	world.set_field(id,BANK.KEY,&"home",garden._meadow)
	world.set_field(id,BANK.KEY,&"last",world.tick+1)
	blocked = blocked and BANK.root(world)<0
	world.set_field(id,BANK.KEY,&"last",-1)
	# A malformed sprout cannot appear as a fully open blossom or be
	# repaired by another seed. Never persist the deliberately broken row.
	for bad in [[PlantRules.GROWTH,&"stage",9],[PlantRules.GROWTH,&"progress",1.25],
			[PlantRules.NECTAR,&"amount",-0.01],[PlantRules.MOISTURE,&"level",1.1]]:
		var original: Variant = world.get_field(id,bad[0],bad[1])
		world.set_field(id,bad[0],bad[1],bad[2])
		blocked = blocked and BANK.root(world)<0 and BANK.read(garden).is_empty() and not audit.bind(garden)
		world.set_field(id,bad[0],bad[1],original)
	if not _check(blocked and not BANK._unit(INF) and not BANK._unit(NAN)
			and BANK.read(garden)==sprout,"Keep malformed growth out of the stream without changing a valid shoot"):
		return false
	# A creek seed cannot also be loose in the packet. Reject missing
	# stock and surplus alike and keep the world byte for byte intact.
	for wrong in [0,2]:
		world.set_field(garden._meadow,GARDEN.MEADOW,&"seeds",wrong)
		var before := world.to_data()
		blocked = blocked and not audit.bind(garden) and before==world.to_data()
	world.set_field(garden._meadow,GARDEN.MEADOW,&"seeds",1)
	if not _check(blocked and audit.bind(garden) and BANK.root(world)==id and garden.state().seeds==1,
			"Reject crossed homes, fractional colours and a visit from tomorrow"):
		return false
	for minute in 391:
		clock.advance_minutes(1)
		if not garden.sync():
			return _check(false,"A live minute failed")
	var bud := BANK.read(garden)
	if not _check(bud.stage==1 and bud.progress>0 and bud.progress<0.12 and not bud.visited
			and not BANK.befriended(garden,id),"The shoot opens into a bud, with no early visitor"):
		return false
	clock.advance_minutes(1440-391-1)
	if not garden.sync():
		return false
	for i in 16:
		clock.advance_minutes(1)
		if not garden.sync():
			return false
		if BANK.read(garden).visited:
			break
	var dawn := BANK.read(garden)
	if not _check(dawn.stage==2 and dawn.visited and dawn.present and dawn.light and dawn.moisture>0.60
			and dawn.nectar>0.0 and dawn.nectar<1.0 and not dawn.held and not BANK.befriended(garden,cottage)
			and garden.flower(0).id==cottage and garden.flower(0).petal==2 and garden.state().resident_id==0,
			"A visit in Chibi’s absence changes nectar and moisture without a reed resident or hand memory"):
		return false
	if not await _reload() or not _check(BANK.read(garden)==dawn,"Remount the unseen visit exactly once"):
		return false
	if not _check(BANK.befriended(garden,id) and BANK.read(garden).held and BANK.befriended(garden,id),
			"One witnessed hold belongs to this flower"):
		return false
	if not _paper(sprout,bud,dawn,BANK.read(garden)):
		return false
	var at := int(garden._world.get_field(id,BANK.KEY,&"held"))
	clock.advance_minutes(11*60)
	if not garden.sync():
		return false
	var night := BANK.read(garden)
	if not _check(not night.present and not night.light and night.held and night.visited and not BANK.befriended(garden,id),
			"At dusk the visitor goes home. The leaf still carries a fleck of gold"):
		return false
	clock.advance_minutes(14*60)
	if not garden.sync() or not await _reload():
		return false
	var next := BANK.read(garden)
	if not _check(next.present and next.held and next.last>night.last and next.id==id and next.petal==1
			and garden._world.get_field(id,BANK.KEY,&"held")==at and garden.state().seeds==1,
			"Another morning, one visit remembered and one seed still in the packet"):
		return false
	level.trip.disable()
	return _check(BANK.read(garden).is_empty() and not BANK.plant(garden,2) and not BANK.befriended(garden,id),
		"Another journey cannot spend the seed or stage a visit")
