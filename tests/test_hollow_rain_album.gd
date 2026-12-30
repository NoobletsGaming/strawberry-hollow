extends "res://tests/test_glen_rain_boat.gd"
## Two manual pages on the same morning, with the paper skiff in flight
## and after both landings. The watercourse fixture earns the journey, and
## the ordinary journal and save participants decide which view to restore.

const INK_SPOTS := {"glen_rain_leaf":"catcher","glen_rain_pool":"still_water","glen_rain_flow":"paper_skiff"}
var during:=""
var at_home:=""
var where_aboard:=Vector3.INF
var first_time:=0.
var imprint:=""
var map_ok:=true

func _framed() -> bool:
	if not paused or not is_instance_valid(scene.book.atlas):
		return _check(false,"The real map is open")
	var spread = scene.book.atlas
	var sheet = spread._sheet
	var selected:Dictionary=spread._selected()
	if selected.is_empty() or selected.id not in INK_SPOTS:
		return _check(false,"A discovered bank is selected")
	var safe:=Rect2(Vector2.ZERO,sheet.size).grow(-10.)
	var place:Vector2=sheet._project(sheet.SURVEY.xz(sheet._player))
	var drawn:Vector2=sheet._project(sheet.SURVEY.xz(selected.point))
	return _check(sheet.is_visible_in_tree() and safe.has_point(place) and safe.has_point(drawn),
		"Map shows both Chibi and "+selected.title)

func _page(label:String) -> void:
	if label not in ["early-page","late-page"]:return
	_tap(KEY_M)
	for i in 4:await process_frame
	map_ok=_framed() and map_ok
	if paused:_tap(KEY_ESCAPE)
	await process_frame
	map_ok=_check(not paused,"The walk resumes after the map") and map_ok

func _drawings(n:int, memory:bool)->bool:
	var notes=scene.thoughts
	notes.refresh()
	var sheet:Dictionary=notes.field.model(notes.list,notes.current)
	var count:=0
	for pin:Dictionary in sheet.marks:
		if not INK_SPOTS.has(pin.id):continue
		count+=1
		if not _check(pin.kind==INK_SPOTS[pin.id] and pin.stage=="visited","Recorded "+pin.id):return false
	var cards:Array=notes.model().memories.filter(func(row):return row.id=="glen_kept_rain")
	if memory and cards.size()==1 and imprint.is_empty():imprint=cards[0].code
	return _check(count==n and cards.size()==int(memory) and (not memory or
			(imprint.begins_with("rain:") and cards[0].code==imprint)),"Only seen places and the first welcome enter the book")

func _leave_rain()->bool:
	if not await super._leave_rain():return false
	if not during.is_empty() or not W.under_way(_garden()) or absf(glen.rain.race.phase-.171)>.003:
		return true
	if not _drawings(2,false):return false
	where_aboard=path.local_feet
	first_time=clock.world_minutes
	if not _check(scene.album.slots.manual(1,"Under the arch"),"Save the skiff mid-voyage"):return false
	during=FileAccess.get_file_as_string(scene.album.slots.path(1))
	if not _check(not during.is_empty() and scene.album.slots.info(1).where=="Rainwater Hollow","The album names the clearing"):return false
	await _page("under-arch")
	return true

func _visit()->bool:
	if not await super._visit():return false
	if not _check(not during.is_empty(),"The voyage was recorded") or not _drawings(3,true):return false
	if not _check(scene.album.slots.manual(2,"A seat in the fold"),"Save both little banks"):return false
	at_home=FileAccess.get_file_as_string(scene.album.slots.path(2))
	await _page("both-landings")
	if not scene.album.slots.activate(1) or not await _reload():return false
	await _beat(.36)
	if not _drawings(2,false):return false
	if not _check(path.local_feet.distance_to(where_aboard)<.32 and is_equal_approx(clock.world_minutes,first_time)
			and W.under_way(_garden()) and _rain().mark==first_stamp and absf(glen.rain.race.phase-.171)<.003
			and _rain().sketch.is_empty() and player._controls_enabled,"The paper returns to the same ripple and Chibi stands on land"):return false
	await _page("early-page")
	if not scene.album.slots.activate(2) or not await _reload():return false
	await _beat(.32)
	if not _drawings(3,true):return false
	await _page("late-page")
	return map_ok and _check(W.rooted(_garden()) and not W.under_way(_garden()) and player._controls_enabled
			and _rain().sketch==first_stamp and not glen.busy() and FileAccess.get_file_as_string(scene.album.slots.path(1))==during
			and FileAccess.get_file_as_string(scene.album.slots.path(2))==at_home,"The later page keeps both completed banks without rewriting either page")
