extends "res://tests/test_glen_river_visit.gd"
## Visit both landings with the live runner and controls. Time only moves
## via the host WorldClock. Test each of the costly interruptions.
const SHORE := preload("res://features/hollow/glen/ferry_stops.gd")
const F := SHORE.F
var first_tag := 0
var second_tag := 0
var start := 0

func _garden() -> Dictionary:
	return glen.record.state

func _ferry() -> Dictionary:
	return glen.record.state.ferry

func _reach() -> bool:
	if not await _settle():
		return false
	path.at_mark(MAP.position_on(Vector2(78.9,-37.1)),-PI*.5)
	await _wait(.52)
	for verb in ["meet_cress","grow_crossing","lift_board","build_crossing"]:
		var arg := "1111" if verb == "grow_crossing" else "drift" if verb == "build_crossing" else ""
		if not glen._commit(verb,-1,arg):
			return _check(false,"Could not "+verb+" because "+glen._brief)
	if not _check(glen.ferry.installed and SHORE.notes(glen,_garden(),true).is_empty(),
			"No ferry pins before a visit"):
		return false
	await _ready_at(SHORE.mark(2),-PI*.5)
	return _check(_ferry().found >= 0 and _ferry().cups[1].code == "1111" \
		and SHORE.notes(glen,_garden(),true).size() == 1,"Find one rooted plant in the east nursery")

func _go(action: String) -> bool:
	if not await _choose(action):
		return false
	await _beat(.46)
	var in_frame: bool = glen.busy() and glen.mode == action and scene.sequence_camera.current and not player._controls_enabled
	if not in_frame:
		print("FRAME ",glen.mode," BUSY ",glen.busy()," FEET ",path.local_feet," CAMERA ",scene.sequence_camera.current)
	return _check(in_frame and not glen.flush(),"Busy with "+action)

func _answer_on(key: Key, secs := .48) -> void:
	_tap(key)
	await _beat(secs)

func _nursery() -> bool:
	if not await _go("tend_cups"):
		return false
	await _snap("roots")
	await _answer_on(KEY_A)
	await _answer_on(KEY_E)
	await _snap("choose")
	if not _check(glen.ferry.play.gardener.sources.size() == _garden().lines.size() and _ferry().cups[0].is_empty(),"Preview without picking"):
		return false
	if not await _cancel() or not await _go("tend_cups"):
		return false
	await _answer_on(KEY_A)
	await _answer_on(KEY_E)
	var list = glen.ferry.play.gardener
	if not _check(list.sources.size() > 1 and list.sources[0] == _garden().selected,"Start on my own selected packet"):
		return false
	for i in list.sources.size():
		if list.sources[list.choice] == "0000":
			break
		await _answer_on(KEY_A)
	await _answer_on(KEY_E,.72)
	if not _check(not _ferry().cups[0].is_empty() and _ferry().cups[0].code == "0000","Grow my own dawn sprig"):
		return false
	first_tag = _ferry().cups[1].tag
	second_tag = _ferry().cups[0].tag
	await _snap("new")
	await _answer_on(KEY_D)
	await _answer_on(KEY_E,.75)
	await _answer_on(KEY_A)
	await _answer_on(KEY_E,.77)
	if not _check(_ferry().tray.size() == 2 and _ferry().tray[0].tag == first_tag \
			and _ferry().tray[1].tag == second_tag,"Two specific cuttings move to the tray"):
		return false
	if not await _cancel():
		return false
	await _wait(.21)
	var yoke = glen.ferry.yoke
	await _snap("cradle")
	return _check(yoke.visible and yoke._hands.active and yoke._hands.grip_distance < .045 \
		and glen.flush(),"Both palms support the sprigs, gap %.4f" % yoke._hands.grip_distance)

func _mooring() -> bool:
	var frame := SHORE.LANE.shore_pose(0)
	await _ready_at(frame.origin,frame.basis.get_euler().y)
	if not _check(_ferry().posts[0] >= 0 and _ferry().posts[1] < 0,"One bank seen"):
		return false
	await _snap("mooring")
	if not await _go("load_pots"):
		return false
	await _snap("ready")
	await _answer_on(KEY_E,.21)
	var pole = glen.ferry.lift.hoist
	if not _check(pole.visible and pole.fork(0).is_finite() and pole.fork(1).is_finite(),"Two slings support both of the pots"):
		return false
	if not await _cancel() or not _check(not pole.visible and _ferry().aboard.is_empty() and _ferry().tray.size() == 2,
			"Abort a loading motion with both pots safe"):
		return false
	if not await _go("load_pots"):
		return false
	await _answer_on(KEY_E,.26)
	await _snap("lift")
	await _beat(.245)
	await _snap("swing")
	await _beat(.91)
	await _snap("loaded")
	if not _check(not pole.visible and _ferry().aboard.size() == 2 and _ferry().tray.is_empty(),"The pole returns empty after both slings land"):
		return false
	if not await _cancel() or not await _go("trim_flag"):
		return false
	await _snap("wave")
	await _answer_on(KEY_D)
	await _snap("acorn")
	if not await _cancel() or not _check(_ferry().emblem == 0 and not glen.ferry.previewing,"Untying a preview restores the wave"):
		return false
	if not await _go("trim_flag"):
		return false
	await _answer_on(KEY_D)
	await _answer_on(KEY_E,1.96)
	if not _check(_ferry().emblem == 1 and not glen.busy(),"Tie the acorn for a new scent"):
		return false
	return true

func _voyage() -> bool:
	if not await _go("untie_boat") or not await _cancel():
		return false
	if not _check(_ferry().cast == -1 and _ferry().aboard.size() == 2,"A look at the knot leaves it tied"):
		return false
	if not await _go("untie_boat"):
		return false
	await _snap("slip")
	await _answer_on(KEY_E)
	start = _ferry().cast
	if not _check(start == _garden().minute and F.moving(_garden()),"World clock launches the boat"):
		return false
	clock.world_minutes = float(start) + 4.375
	await _beat(.32)
	await _snap("drift")
	var here: float = glen.ferry.t
	if not _check(here > .29 and here < .49 and _ferry().pair.size() == 3 \
			and F.waiting(_garden()) == "", "On the current with both parents, no early seed"):
		return false
	if not await _cancel() or not _check(glen.flush(),"Commit the journey midway"):
		return false
	if not await _resume_voyage(here):
		return false
	await _ready_at(SHORE.mark(1),PI*.5)
	if not _check(F.moving(_garden()) and _ferry().posts[1] >= 0 and glen.entries.size() == 1 \
			and glen.entries[0].verb == "follow_boat","Only watching is offered before arrival"):
		return false
	if not await _go("follow_boat"):
		return false
	clock.world_minutes = float(start)+6.85
	await _beat(.14)
	await _snap("willow")
	var pos: Vector3 = glen.ferry.boat.position
	var contact: Vector4 = glen.river.wood._boat
	if not _check(Vector2(contact.x,contact.y).distance_to(Vector2(pos.x,pos.z)) < .002 and contact.z*contact.z+contact.w*contact.w > .16,
			"The wide raft shades the water underneath its own reeds"):
		return false
	clock.world_minutes = float(start+F.DRIFT)
	await _beat(.32)
	await _snap("land")
	if not await _cancel():
		return false
	return _check(F.waiting(_garden()) == "1101" and not _garden().lines.has("1101"),"Arrived with a folded seed")

func _resume_voyage(here: float) -> bool:
	if not await _reload():
		return false
	await _ready_at(SHORE.mark(0),-PI*.5)
	return _check(absf(glen.ferry.t-here)<.002 and _ferry().aboard.size() == 2 \
		and _ferry().aboard[0].tag == first_tag and _ferry().aboard[1].tag == second_tag,"Restore position, cargo and direction midstream")

func _parcel() -> bool:
	if not await _go("unfold_seed"):
		return false
	await _snap("fold")
	await _answer_on(KEY_E,1.08)
	await _snap("seed")
	if not await _cancel() or not _check(F.waiting(_garden()) == "1101" and not _garden().lines.has("1101"),
			"Examining a seed leaves it where it was"):
		return false
	if not await _go("unfold_seed"):
		return false
	await _answer_on(KEY_E,1.08)
	await _answer_on(KEY_E,1.9)
	return _check(_garden().selected == "1101" and _garden().lines["1101"].donor == "0000" \
			and F.waiting(_garden()) == "" and not glen.ferry.pod.visible,"Acorn inherited the scent exactly once")

func _blue() -> bool:
	if not await _go("meet_blue"):
		return false
	await _snap("offer")
	await _answer_on(KEY_E,.63)
	await _snap("hello")
	if not await _cancel() or not _check(_ferry().flight < 0 and not glen.ferry.palm.active(),"The damselfly can wait"):
		return false
	if not await _go("meet_blue"):
		return false
	await _answer_on(KEY_E,.93)
	await _snap("flutter")
	await _beat(.68)
	await _snap("settle")
	await _beat(.59)
	await _snap("perched")
	var gap: float = glen.ferry.palm.gap()
	var feet: Vector3 = glen.ferry.guide.global_position
	if not _check(_ferry().flight >= 0 and feet.distance_to(glen.ferry.palm.perch().origin)<.002 and gap < .035 \
			and SHORE.pages(_garden()).size() == 1,"Six feet on a steady hand with %.4f reach error" % gap):
		return false
	var sites := 0
	var farthest := .0
	for toe in 6:
		var skin: Vector3 = glen.ferry.palm.skin_point(toe)
		if skin.is_finite():
			var mark: Vector3 = glen.ferry.guide.to_global(glen.ferry.guide.foot_point(toe))
			farthest = maxf(farthest,mark.distance_to(skin))
			sites += 1
	if not _check(sites == 6 and farthest < .001,"Furthest foot %.5f from skin, %d touches" % [farthest,sites]):
		return false
	await _answer_on(KEY_E,1.6)
	return _check(not glen.busy() and not glen.ferry.palm.active() and day.garden.hands._pivot.visible,"Fly back to the boat")

func _home() -> bool:
	if not await _go("land_pots"):
		return false
	await _answer_on(KEY_E,1.43)
	if not await _cancel() or not _check(_ferry().tray.size() == 2 and _ferry().aboard.is_empty(),"Unload the same two plants"):
		return false
	await _ready_at(Vector3(29.04,2.20,-35.32),.0)
	if not _check(not glen.ferry.yoke.visible and not glen.ferry.yoke._hands.active \
			and _ferry().tray.size() == 2,"Hands free in Sunrise, both tags safe"):
		return false
	await _ready_at(glen.POINTS[1]+Vector3(.0,.05,.83),.0)
	await _snap("home")
	if not _check(glen.ferry.yoke.visible and glen._current.verb == "plant_out","Ready at a vacant bed"):
		return false
	_tap(KEY_E)
	await _beat(.25)
	if not await _cancel() or not _check(_garden().beds[1].is_empty() and _ferry().tray.size() == 2,
			"No early planting when lowering interrupted"):
		return false
	_tap(KEY_E)
	await _beat(.54)
	await _snap("plant-grip")
	await _beat(.34)
	await _snap("plant-lower")
	await _beat(.34)
	await _snap("plant-contact")
	await _beat(1.22)
	if not _check(not glen.busy() and not glen.ferry.lift._active, "Release the pot and both hands"):
		return false
	await _snap("home-bell")
	if not _check(_garden().beds[1].tag == first_tag and _garden().beds[1].age == SHORE.G.bloom_age() and _ferry().tray.size() == 1,
			"An established bell keeps its age and identity"):
		return false
	await _ready_at(glen.POINTS[2]+Vector3(.0,.05,.83),.0)
	if not await _choose("plant_out"):
		return false
	await _snap("home-shoot")
	return _check(_garden().beds[2].tag == second_tag and _garden().beds[2].age == F.DRIFT \
			and _ferry().tray.is_empty() and not glen.ferry.yoke.visible and R.valid(_garden()) and glen.flush(), "Second cutting grew through the crossing")

func _visit() -> bool:
	return await _reach() and await _nursery() and await _mooring() and await _voyage() \
		and await _parcel() and await _blue() and await _home()
