extends "res://tests/test_glen_rain_diary.gd"
## Walk home from the little spur. The title and manual pages should
## restore the exact leaf, petals, owner and time of the two meetings.
const PEEK := preload("res://features/hollow/glen/copselane/peek.gd")
const NOOK := PEEK.WAY
const SCENT := PEEK.S
var original: Dictionary
var first_slot: Dictionary
var next_slot: Dictionary
var left_leaf := -1
var other_leaf := -1

func _has_pin() -> bool:
	var found := 0
	for pin: Dictionary in glen.pins():
		if pin.id=="glen_maple_nook":
			found += 1
	return found==1

func _edition(index: int, title: String) -> Dictionary:
	if not _check(not glen.busy() and scene.album.slots.manual(index,title),"Bookmark "+title):
		return {}
	var file: String = scene.album.slots.path(index)
	var saved: Variant = SaveFile.parse(file)
	if not _check(saved is Dictionary,"Read the new manual page"):
		return {}
	var problem: String = scene.album.slots._check(saved)
	if not _check(problem.is_empty(),"Accepted page "+title+" "+problem):
		return {}
	var stored: Dictionary = saved.records.hollow_glen.data.garden
	# Dictionary equality is type-sensitive, while JSON numbers load as
	# floats. Compare every key and value at the same serialisation boundary.
	var source: Variant = JSON.parse_string(JSON.stringify(_garden().get(SCENT.KEY,{})))
	if not _check(stored.has(SCENT.KEY)==_garden().has(SCENT.KEY) and SCENT.valid(stored)
			and stored.get(SCENT.KEY,{})==source,
			"Slot contains exactly the remembered scent for this visit"):
		print("MAPLE PAGE ",stored.get(SCENT.KEY,{})," in play ",source)
		return {}
	return {"at":clock.world_minutes,"feet":path.local_feet,"stamp":SCENT.current(_garden()),
		"page":FileAccess.get_file_as_string(file),"owner":[glen.record.trip._home,glen.record.trip._chibi,glen.record.scope().dir]}

func _check_slot(index: int, wanted: Dictionary) -> bool:
	if not scene.album.slots.activate(index) or not await _reload():
		return _check(false,"Activate manual page "+str(index))
	var stamp: Dictionary = wanted.stamp
	await _beat(.42)
	return _check(is_equal_approx(wanted.at,clock.world_minutes) and wanted.feet.distance_to(path.local_feet)<.31
			and glen.record.owns() and wanted.owner==[glen.record.trip._home,glen.record.trip._chibi,glen.record.scope().dir]
			and _has_pin()==(not stamp.is_empty())
			and _garden().has(SCENT.KEY)==(not stamp.is_empty()) and SCENT.current(_garden())==stamp
			and not glen.busy() and not glen.rain.nook.visit and R.valid(_garden()),
			"Clock, owner, approach and leaf state return for "+str(index))

## Compact fixture for the integrated journal. Stand in an actual eastern
## adventure and call this after _reach(). Only aiming the runner and the
## passage of time are shortcuts. The leaf, page and answer are real inputs.
func _maple_evening(code: String) -> bool:
	if clock.time_of_day < 18.67:
		clock.advance_to_hour(18.67)
	await _ready_at(NOOK.point(),PI)
	await _beat(.57)
	if not await _at_work(NOOK.PEEK):
		return false
	var p = glen.rain.play
	var which := NOOK.side(_garden())
	if p.peek.side!=which:
		await _answer_on(KEY_D,.35)
	await _answer_on(KEY_E,2.35)
	if not _check(p.stage==PEEK.BROWSE and not p.saved,"A first hello today"):
		return false
	for i in p.peek.packets.size():
		if p.peek.packets[p.peek.packet]==code:
			break
		await _answer_on(KEY_D,.22)
	if not _check(p.peek.packets[p.peek.packet]==code,"A real flower is in the book"):
		return false
	await _answer_on(KEY_E,.31)
	# Missing frames must not jump over the one actual contact sample.
	p.shot(1.62)
	if not _check(p.peek._locked and is_equal_approx(p.peek._age,PEEK.CONTACT) and p.saved,
			"One long render step still presents the first contact"):
		return false
	await _beat(.20)
	if not _check(SCENT.today(_garden()) and SCENT.current(_garden()).get("code","")==code and
			p.saved and p.peek.touch_gap<.004 and _has_pin() and R.valid(_garden()),
			"A long frame samples the moment of contact once"):
		return false
	await _beat(1.91)
	await _snap("together-"+code)
	return await _leave_rain()

func _returning() -> bool:
	await _ready_at(MAP.position_on(Vector2(97.10,-41.4)),PI-.23)
	if not await _follow(NOOK.point(),.2):
		return false
	await _beat(1.2)
	var local = glen.rain.nook
	await _snap("yesterday")
	if not _check(local.trail.visible and local.trail.carried and local.trail.motif=="1111" and
			not local.waking and not SCENT.today(_garden()) and _has_pin() and SCENT.first(_garden())==first_slot.stamp,
			"Yesterday's honey petals lead back to the leaves by day"):
		return false
	if not await _maple_evening("0000"):
		return false
	other_leaf = NOOK.side(_garden())
	next_slot = _edition(3,"Clover on my sleeve")
	return not next_slot.is_empty() and _check(SCENT.first(_garden())==first_slot.stamp and
		SCENT.current(_garden())!=SCENT.first(_garden()) and not local.trail.carried and local.trail.motif=="0000",
		"A different evening changes the next trail and keeps the first flower")

func _visit() -> bool:
	if not await _reach():
		return false
	await _ready_at(NOOK.point(),PI)
	original = _edition(1,"Before following a trail")
	if original.is_empty() or not _check(not _has_pin() and not _garden().has(SCENT.KEY),
			"Old manual page has no discovery"):
		return false
	if not await _maple_evening("1111"):
		return false
	left_leaf = NOOK.side(_garden())
	first_slot = _edition(2,"A little sneeze")
	if first_slot.is_empty() or not await _sleep_at_home():
		return false
	var dawn: float = clock.world_minutes
	if not _check(scene.album.capture(false,true),"Morning after the first meeting") or not await _continue_from_title():
		return false
	if not _check(_has_pin() and SCENT.current(_garden())==first_slot.stamp and is_equal_approx(clock.world_minutes,dawn)
			and not SCENT.awake(_garden()),"Continue remembers the same scent from home"):
		return false
	if not await _returning():
		return false
	if not await _check_slot(1,original) or not await _check_slot(2,first_slot):
		return false
	if not _check(NOOK.side(_garden())==left_leaf and SCENT.today(_garden()) and SCENT.first(_garden())==first_slot.stamp,
			"Same leaf and flower on the first evening"):
		return false
	if not await _check_slot(3,next_slot):
		return false
	# Restore the same processing used in play for a few complete frames.
	# A resumed clock flag alone does not guarantee the world advances.
	var before_tick: float = clock.world_minutes
	clock.set_process(true)
	for i in 4:
		await process_frame
	clock.set_process(false)
	if not _check(clock.is_counting() and clock.world_minutes>before_tick and not glen.busy(),
			"Time actually resumes on the evening of the second meeting"):
		return false
	return _check(NOOK.side(_garden())==other_leaf and SCENT.first(_garden())==first_slot.stamp
		and FileAccess.get_file_as_string(scene.album.slots.path(1))==original.page
		and FileAccess.get_file_as_string(scene.album.slots.path(2))==first_slot.page
		and FileAccess.get_file_as_string(scene.album.slots.path(3))==next_slot.page,
		"Three manual pages, two scents and the unmarked trail remain intact")
