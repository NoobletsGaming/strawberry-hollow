extends RefCounted
## A page belongs to a single play session. Actions never depend on the page.
## Only record the flower actually examined or a knot Chibi stopped to notice.
const PAGES := preload("res://features/hollow/journal/home_journal.gd")
const RECORD := preload("res://features/hollow/morning/journey_record.gd")
const OPENING_HOLD := 2.45
const FINISH_HOLD := 4.65

var _day: Node
var pages := PAGES.new()
var _memory := {}
var _knot_time := 0.0
var _knotted := 0.0
var _focused := 0
var _held := 0.0
var _thought_time := 0.0
var _line := ""
var _closed := false
var _retry_in := 0.0
var _previous: JournalLevelProgressProvider
var _active := false
var _taught := false
var _listening


func open(day: Node) -> void:
	_day = day
	var facts: Dictionary = day.opening.trip.read()
	if facts.get("stage") != "morning" or not day.opening.trip.page_in_meadow():
		return
	_memory = facts.get("journal", RECORD.blank_journal()).duplicate(true)
	pages.reading.connect(_read_again)
	_publish(facts)
	_previous = day.opening.adaptive_actor.hud.journal_level_progress_provider
	day.opening.adaptive_actor.hud.bind_journal_level_progress(pages)
	_active = true
	# The saved lesson is already part of the workshop. Never infer it
	# from stock, a finished crossing, a choice to help, or a shared knot.
	if is_instance_valid(day.garden) and day.garden.sim.get("making") != null:
		_listening = day.garden.sim
		_listening.changed.connect(_listen_for_briar)
		_listen_for_briar()


func _publish(facts: Dictionary) -> void:
	var gift: Dictionary = _day.opening.trip.witnessed_gift()
	var witnessed: bool = not gift.is_empty() and facts.get("witnessed_gift") == gift
	pages.refresh(facts,_taught,witnessed,_ink(facts))


# Pigment belongs to the root, not the current pot or seed wallet. Keep
# the remembered growth stage and the saved journal schema unchanged.
func _ink(facts: Dictionary) -> int:
	var note: Dictionary = facts.get("journal",{})
	var root := int(note.get("flower_id",0))
	if root <= 0 or not is_instance_valid(_day.garden):
		return 0
	return pigment(_day.garden.sim,root)


static func pigment(sim: Node, root: int) -> int:
	if root <= 0 or not is_instance_valid(sim) or not sim.enabled or not sim._owns():
		return 0
	for i in 3:
		var plant: Dictionary = sim.flower(i)
		if plant.get("id") == root:
			return int(plant.get("petal",0))
	return 0


func _read_again() -> void:
	if _active and is_instance_valid(_day):
		_publish(_day.opening.trip.read())


func _listen_for_briar() -> void:
	if not _active or not is_instance_valid(_listening) or _listening._dirty or not _listening._owns():
		return
	var kit: Variant = _listening.get("making")
	if kit == null:
		return
	var state: Dictionary = kit.state()
	if state.get("learned") == true:
		_taught = true
		_disconnect_plan()
		_read_again()


func _disconnect_plan() -> void:
	if is_instance_valid(_listening) and _listening.changed.is_connected(_listen_for_briar):
		_listening.changed.disconnect(_listen_for_briar)
	_listening = null


func reset() -> void:
	if pages.reading.is_connected(_read_again):
		pages.reading.disconnect(_read_again)
	_disconnect_plan()
	_taught = false
	if _active and is_instance_valid(_day) and is_instance_valid(_day.opening.adaptive_actor.hud):
		var hud: Node = _day.opening.adaptive_actor.hud
		if hud.journal_level_progress_provider == pages:
			hud.bind_journal_level_progress(_previous)
	_previous = null
	_leave()
	_active = false
	_memory.clear()
	_day = null


func _remember(change: Dictionary) -> bool:
	if not _day.opening.trip.remember(change):
		# A failed write must not spend the first line or a whole visit.
		_leave()
		_retry_in = 6.0
		if _day.opening.trip.read().is_empty():
			reset()
		return false
	var facts: Dictionary = _day.opening.trip.read()
	if not facts.has("journal"):
		reset()
		return false
	_memory = facts.journal.duplicate(true)
	_publish(facts)
	return true


func interrupted() -> void:
	_leave()
	_knot_time = 0.0
	_knotted = 0.0


func _leave() -> void:
	_focused = 0
	_held = 0.0
	_line = ""
	_thought_time = 0.0
	_closed = false


func _in_step(garden: Node) -> bool:
	# Physics advances the neighbours before this frame's clock runs.
	# A boundary needs one more physics tick. Never force it to happen.
	var world: SimWorld = garden.sim._world
	if not garden.sim._owns():
		reset()
		return false
	return _retry_in <= 0.0 and not garden.sim.pending and garden.sim.problem.is_empty() \
		and world != null and world.tick == floori((_day._clock.world_minutes - world.start_minute) / SimWorld.TICK_MINUTES)


func advance(delta: float) -> void:
	if not _active:
		return
	var garden = _day.garden
	if _day.beat != &"morning" or not is_instance_valid(garden):
		_leave()
		_knot_time = 0.0
		_knotted = 0.0
		return
	# A different owner must never inherit the open notebook, even after
	# every discovery has already been made.
	if not garden.sim._owns():
		reset()
		return
	if _day.away or _day.opening._is_paused() or delta <= 0.0:
		return
	_retry_in = maxf(0.0, _retry_in - delta)
	if not garden.watching:
		if _focused:
			_leave()
		if _knotted > 0.0:
			_knotted = maxf(0.0, _knotted - delta)
		if not _memory.knot:
			_bedside(delta)


func _bedside(delta: float) -> void:
	# Walking back to the bed is different from being placed beside it on load.
	var eye: Camera3D = _day.opening.sequence_camera
	if _day._later or _day.elapsed < 4.0 or not _day._at_pillow() or not eye.current \
			or not eye.is_position_in_frustum(_day.house.bed.to_global(Vector3(0.503,0.634,-0.884))):
		_knot_time = 0.0
		return
	if not _in_step(_day.garden):
		return
	_knot_time += minf(delta, 0.05)
	if _knot_time >= 1.25:
		var note := _memory.duplicate(true)
		note.knot = true
		if _remember(note):
			_knotted = 2.9


func bedside_line() -> String:
	if _active and _knotted > 0.0 and _day._at_pillow() and not _day._later:
		return "Two loops and a tuck."
	return ""


func observe(garden: Node, delta: float, plant: Dictionary, sip: bool, original: String) -> String:
	if not _active or _day.away or not garden.watching or _day.beat != &"morning" \
			or _day.opening._is_paused() or not _day.opening.sequence_camera.current \
			or garden._view < 0.54 or delta <= 0.0 or _day.elapsed < 4.0 \
			or not garden.flowers.has(garden.site) or plant.is_empty() or garden.hands.active:
		return original
	var id := int(plant.id)
	if id <= 0 or (_memory.flower_id != 0 and id != _memory.flower_id):
		return original
	if _focused != id:
		_leave()
		_focused = id
	if not _in_step(garden):
		return original if _line.is_empty() else _line
	_held += minf(delta, 0.05)
	if _held < 0.62:
		return original
	var now := floori(_day._clock.world_minutes)
	var pose := clampi(floori(plant.pose),0,5)
	var note := _memory.duplicate(true)
	if _memory.flower_id == 0 or pose > _memory.flower_pose or (sip and not _memory.pollen):
		note.flower_id = id
		note.flower_pose = maxi(pose,_memory.flower_pose)
		note.pollen = sip or _memory.pollen
		note.observed_minute = now
	if not _closed and _held >= 1.66 and _line.is_empty() and garden._until <= 0.0:
		if _memory.thought == 0:
			note.thought = 1
			note.began_minute = now
			note.observed_minute = now
			# Even a first discovery of an open flower gets its own visit.
			_closed = true
			_line = PAGES.FIRST
		elif _memory.thought == 1 and pose == 5 and RECORD.ending_due(_memory.began_minute, now):
			_line = PAGES.FIRST
	if not _line.is_empty():
		_thought_time += minf(delta,0.05)
		if _line == PAGES.FIRST and _thought_time >= OPENING_HOLD:
			if _closed:
				_line = ""
			elif now > maxi(note.observed_minute, note.began_minute):
				note.thought = 2
				note.observed_minute = now
				_line = PAGES.LAST
				_thought_time = 0.0
				_closed = true
		elif _line == PAGES.LAST and _thought_time >= FINISH_HOLD:
			_line = ""
	if note != _memory and not _remember(note):
		return original
	return original if _line.is_empty() else _line
