extends SaveParticipant
## One Chibi's return point in the existing Act I world. Write only settled
## moments. The clock and the living meadow keep their own authoritative files.
const RECORD := preload("res://features/hollow/morning/journey_record.gd")
const WITNESS := preload("res://features/hollow/journal/gift_witness.gd")
const REPLY := RECORD.REPLY
const GARDEN := preload("res://features/hollow/meadow/meadow_sim.gd")
const WARDROBE := preload("res://features/runner/appearance/runner_appearance.gd")
const FORMAT := preload("res://addons/sh_world_format/world_format.gd")

var enabled := false
var problem := ""
var _session: WorldSession
var _identity: Node
var _clock: Node
var _simulation: SimRecord
var _home := ""
var _chibi := ""
var _directory := ""
var _snapshot := {}
var _busy := false
var _disabled := false


func _init() -> void:
	key = &"hollow_journey"
	version = 1
	host_only = true


## Called before binding time. Selection belongs to the Atlas. A visit with
## no local owner can play without creating any world or changing a clock.
func can_open(opening: Node) -> bool:
	if _disabled or scope() != null or not is_instance_valid(opening) or not opening.is_inside_tree():
		return false
	problem = ""
	if not opening.continue_story or OS.get_cmdline_user_args().has("--hollow-demo"):
		return false
	var root := opening.get_tree().root
	var hub := root.get_node_or_null("SaveHub")
	_clock = root.get_node_or_null("WorldClock")
	_identity = root.get_node_or_null("AdventureIdentity")
	if hub == null or hub.app == null or _clock == null or _identity == null:
		return false
	_chibi = _identity.chibi_id()
	_home = _identity.home_adventure_id()
	if not FORMAT.is_canonical_uuid(_chibi) or not FORMAT.is_canonical_uuid(_home) \
			or _home == _chibi or not _selected() or _clock.save_path != "":
		return false
	_directory = SaveScope.resolve(String(hub.worlds_dir).path_join("adventures").path_join(_home))
	# Preflight with the normal envelope and clock validators, without
	# registering a second clock or touching the previous adventure's time.
	var folder := SaveScope.new(_directory)
	var timer: SaveParticipant = _clock.get("_participant")
	var path := folder.path_of(timer)
	var result := SaveFile.read(path, folder._checker(timer))
	if result[0] == SaveFile.Result.UNREADABLE \
			or (result[0] == SaveFile.Result.BACKUP and RECORD.newer(path, timer)):
		return _fail("This adventure's clock could not be read safely.")
	return true


func mount(world_session: WorldSession) -> bool:
	if _disabled or scope() != null or not is_instance_valid(world_session) \
			or not world_session.is_running() or world_session.world_id != &"act_i" \
			or world_session.role != WorldSession.Role.LOCAL or not _selected():
		return _fail("A local Act I adventure must be selected.")
	_session = world_session
	var service := WorldSaveService.of(world_session)
	if service == null or service.scope == null or not service.scope.authority \
			or service.scope.dir != _directory.path_join("levels/act_i") or not _bound():
		return _fail("The clock and journey must belong to the same adventure.")
	for participant in service.scope.participants():
		if participant is SimRecord:
			_simulation = participant
			break
	if _simulation == null or _simulation.sim != SimService.of(world_session) or not _safe(_simulation):
		service.set_writes_enabled(false)
		return _fail("The meadow could not be read safely.")
	if not service.scope.register(self) or not _safe(self):
		service.set_writes_enabled(false)
		return _fail("This journey could not be read safely.")
	# A missing clock or an old backup must never issue an unbounded number
	# of day_started signals. Leave both files in place if they disagree.
	if _snapshot.get("wake_minute", 0) > (int(_clock.day) + 1) * RECORD.DAY + RECORD.DAWN:
		service.set_writes_enabled(false)
		return _fail("The saved morning and the clock are too far apart.")
	# Slot validation uses its own clock. Here a completed wake may also be
	# ahead of a recovered backup, and will be reconciled by _wake below.
	if _snapshot.has("briar_nest") and _snapshot.briar_nest.last_day > maxi(_clock.day, \
			floori(float(_snapshot.get("wake_minute", 0)) / RECORD.DAY)):
		service.set_writes_enabled(false)
		return _fail("Briar’s last visit and the saved morning disagree.")
	enabled = true
	problem = ""
	if _snapshot.get("stage") == "sleep_pending" or _snapshot.get("wake_minute", 0) > _clock.world_minutes:
		# Also covers a completed morning whose clock loaded an older
		# backup. Reconcile to the recorded instant, never a later day.
		_busy = true
		var restored := _wake(true)
		_busy = false
		if not restored:
			disable()
			return false
	world_session.saving.connect(_before_world_save)
	return true


# WorldSession writes the level at exit even if the pause menu has not
# taken a postcard. The clock belongs to the adventure one level above it.
# Save that clock first so the plants cannot wake ahead of their own day.
func _before_world_save(_reason: StringName) -> void:
	if not _owns_slot():
		return
	if not _clock.save() or not _owns_slot():
		var service := WorldSaveService.of(_session)
		if service != null:
			service.set_writes_enabled(false)
		_fail("I couldn't save the time. The previous garden is still safe.")


func read() -> Dictionary:
	return _snapshot.duplicate(true) if _owns_slot() else {}


func disable() -> void:
	enabled = false
	_disabled = true
	# A replay can stay in the same scene. Silence the simulation record too.
	if is_instance_valid(_session):
		var service := WorldSaveService.of(_session)
		if service != null:
			service.set_writes_enabled(false)


func commit(route: Node, stage: StringName) -> bool:
	if _busy or not _owns_slot() or not is_instance_valid(route) or route.opening != _session.get_parent():
		return _fail("This adventure is not available to save.")
	var next := String(stage)
	if next not in RECORD.STAGES or _snapshot.get("stage") in ["sleep_pending", "morning"] \
			or RECORD.STAGES.find(next) < RECORD.STAGES.find(_snapshot.get("stage", "")):
		return _fail("This moment has already passed.")
	var moment := RECORD.capture(route, next, _snapshot)
	moment["chibi_id"] = _chibi
	moment["home_adventure_id"] = _home
	if moment.seams < _snapshot.get("seams", 0) or not _check(moment).is_empty():
		return _fail("Wait until this part of the work is finished.")
	_busy = true
	problem = ""
	var ok := _save_world() and _store(moment)
	_busy = false
	return ok


## Only the view can say that Chibi looked. Never advance a tick, open
## another root or decide from the clock which pages she must have seen.
func remember(memory: Dictionary) -> bool:
	if _busy or not _owns_slot() or _snapshot.get("stage") != "morning":
		return _fail("The journal is unavailable on this visit.")
	var before: Dictionary = _snapshot.get("journal", RECORD.blank_journal())
	var now := floori(_clock.world_minutes)
	if not RECORD.can_remember(before, memory, now):
		return _fail("That note does not follow the last page.")
	var observation: bool = memory.flower_pose != before.flower_pose or memory.pollen != before.pollen \
		or (before.thought == 1 and memory.thought == 2)
	var witness: bool = observation or memory.observed_minute != before.observed_minute
	if not _matches_page(memory, before, witness):
		return _fail("This note could not be matched to the meadow.")
	problem = ""
	# Watching the same pose for another minute is not a new save event.
	if not observation and memory.knot == before.knot and memory.thought == before.thought:
		return true
	var moment := _snapshot.duplicate(true)
	moment["journal"] = memory.duplicate(true)
	if not _check(moment).is_empty():
		return _fail("This page could not be matched to the journey.")
	_busy = true
	# The regular daytime save does not catch up the scheduler. SaveScope
	# skips identical records, and a rejected journey write rolls back.
	var ok := _save_world()
	if ok and (not _owns_slot() or not _matches_page(moment.journal, before, witness)):
		ok = _fail("The adventure changed while saving the journal.")
	if ok:
		ok = _store(moment)
	_busy = false
	return ok


## A recovered clock, meadow and journey can each be valid separately.
## Read the old page only once its original plant can vouch for it.
func page_in_meadow() -> bool:
	if not _owns_slot() or _snapshot.get("stage") != "morning":
		return false
	if not _snapshot.has("journal"):
		return true
	var page: Dictionary = _snapshot.journal
	if not RECORD._valid_journal(page) or page.observed_minute > floori(_clock.world_minutes):
		return false
	return page.flower_id == 0 or _matches_page(page,page,false)


func _matches_page(page: Dictionary, before: Dictionary, observation: bool) -> bool:
	if _simulation == null or _simulation.sim == null or _simulation.scope() != scope() \
			or _simulation.sim != SimService.of(_session) \
			or _session.time == null or _session.time.now_minutes() != _clock.world_minutes:
		return false
	var world: SimWorld = _simulation.sim.world
	if world == null or world.tick != floori((_clock.world_minutes - world.start_minute) / SimWorld.TICK_MINUTES):
		return false
	if page.flower_id == 0:
		return true
	# Validate against the bound view of this world's real planted sites.
	# A missing or set-aside plant must never silently become a new one.
	if not _session.has_meta(GARDEN.MEADOW) or not world.is_alive(page.flower_id) \
			or not world.has_component(page.flower_id, PlantRules.GROWTH) \
			or not world.has_component(page.flower_id, PlantRules.MOISTURE):
		return false
	var binding := _session.get_meta(GARDEN.MEADOW) as WeakRef
	var meadow: GARDEN = binding.get_ref() as GARDEN if binding else null
	if not is_instance_valid(meadow) or meadow._trip != self or not meadow._owns() or meadow._world != world:
		return false
	var site := GARDEN.SITES.find(StringName(str(world.get_field(page.flower_id, GARDEN.SITE, &"id", ""))))
	var flower := meadow.flower(site)
	if flower.get("id", 0) != page.flower_id \
			or world.get_field(page.flower_id, PlantRules.IDENTITY, &"def") != GARDEN.SPECIES:
		return false
	var pose := floori(flower.pose)
	if observation and (page.observed_minute != floori(_clock.world_minutes) or page.flower_pose != pose):
		return false
	if page.pollen and not before.pollen and not meadow.state().resident:
		return false
	return page.flower_pose <= pose


## Waiting on the bank is a same-day action. No clock rollover, free
## overnight effects, command completion or replay of unwitnessed events.
## The view may ask while the choice is open. Completing it requires the
## view to dismiss its panel and release its live interaction first.
func can_rest_today(day: Node, target_hour: float) -> bool:
	if _busy or not _owns_slot() or _snapshot.get("stage") != "morning" \
			or not is_finite(target_hour) or target_hour < 0.0 or target_hour >= 24.0 \
			or not is_instance_valid(day) or not day.is_inside_tree() \
			or not is_instance_valid(day.opening) or day.opening != _session.get_parent() \
			or day.opening.trip != self or day.opening._is_paused() or day.opening._leaving \
			or day.beat != &"morning" or not day.awake or day.away or day._wait != &"" \
			or day._garden_problem or not is_instance_valid(day.garden) \
			or not is_instance_valid(day.rounds) or not is_instance_valid(day.glen):
		return false
	var target := int(_clock.day)*RECORD.DAY + roundi(target_hour*60.0)
	if target <= _clock.world_minutes or target >= (int(_clock.day)+1)*RECORD.DAY:
		return false
	var sim = day.garden.sim
	if not is_instance_valid(sim) or not sim._owns() or sim._trip != self or sim._record != _simulation \
			or _simulation.sim == null or _simulation.sim.world != sim._world or sim.pending \
			or sim._saving or sim._world.pending_commands() > 0 or day.garden.watching \
			or day.garden.hands.active or day.rounds.active or day.rounds.watching \
			or (day.maker and day.maker.active) or (day.loom and day.loom.active()) or day.glen.breakfast_active() \
			or (is_instance_valid(day.window_view) and day.window_view.active) \
			or not day.route.traversal.grounded or not day.glen.record.owns():
		return false
	var row: Dictionary = day.rounds.service.state()
	return row.get("phase", "") == "idle" and sim._world.tick == floori(
		(_clock.world_minutes - sim._world.start_minute) / SimWorld.TICK_MINUTES)


func rest_today(day: Node, target_hour: float) -> bool:
	if not can_rest_today(day,target_hour) or day.glen.busy():
		return false
	# Flush before moving time. If the machine is interrupted after the
	# clock save, normal session catch-up finishes the remaining work.
	# The rounded absolute minute makes a repeat on that day a no-op.
	if not day.glen.flush() or not _save_world() or not can_rest_today(day,target_hour):
		return false
	var target := int(_clock.day)*RECORD.DAY + roundi(target_hour*60.0)
	problem = ""
	_busy = true
	_clock.advance_minutes(target - float(_clock.world_minutes))
	var ok: bool = _save_world(true) and day.garden.sim.sync() and day.glen.flush() and _owns_slot()
	_busy = false
	if not ok:
		return _fail("The garden could not finish saving. Please try saving again.")
	# Frame the actual dusk lighting after the next draw. Earlier installations
	# with only a journey record have no album to signal.
	var album = day.opening.get("album")
	if is_instance_valid(album) and album.has_method("after_rest"):
		album.after_rest()
	return true


## Sleeping is a durable intent. A retry, including the first mount after
## interruption, always finishes the original target. Only a fresh request
## at the bed with another_day=true authorises a subsequent night.
func sleep_to_morning(another_day := false) -> bool:
	if _busy or not _owns_slot():
		return _fail("This adventure is not available to save.")
	var stage: String = _snapshot.get("stage", "")
	if stage not in ["home", "sleep_pending", "morning"]:
		return _fail("Come home before sleeping.")
	problem = ""
	if stage == "morning" and not another_day:
		return true
	_busy = true
	var ok := _wake(stage == "sleep_pending")
	_busy = false
	return ok


func _wake(resuming: bool) -> bool:
	if not resuming:
		var pending := _snapshot.duplicate(true)
		pending.stage = "sleep_pending"
		pending["wake_minute"] = (int(_clock.day) + 1) * RECORD.DAY + RECORD.DAWN
		if not _store(pending):
			return false
	if not _owns_slot():
		return _fail("Sleep is saved. Reopen the adventure to finish waking.")
	var remaining := float(_snapshot.wake_minute) - float(_clock.world_minutes)
	if remaining > 0.0:
		_clock.advance_minutes(remaining)
	if not _save_world(true):
		return false
	var morning := _snapshot.duplicate(true)
	morning.stage = "morning"
	return _store(morning)


## The only author is this morning's live close-up, after a completed draw.
## Capture the observed minute, not the (possibly next) minute of the save.
func _gift_bound(view: Node, note: Dictionary) -> bool:
	if not _owns_slot() or _snapshot.get("stage") != "morning" or _snapshot.has("witnessed_gift") \
			or not is_instance_valid(view) or view._opening != _session.get_parent() \
			or view._day.rounds != view or not view._at_table() or view._witness.memory != note \
			or view.service.session != _session or not is_instance_valid(view.service._garden) \
			or view.service._garden._trip != self or view.service._garden.pending \
			or _simulation == null or _simulation.scope() != scope() \
			or _simulation.sim == null or _simulation.sim != SimService.of(_session) \
			or _session.time == null or _session.time.now_minutes() != _clock.world_minutes:
		return false
	var world: SimWorld = _simulation.sim.world
	var state: Dictionary = view.service.post()
	return world != null and view.service._world == world and world.tick == floori((_clock.world_minutes - world.start_minute) / SimWorld.TICK_MINUTES) \
		and WITNESS.can_commit(world,note,state)


func remember_gift(view: Node) -> bool:
	if _busy or not is_instance_valid(view) or not view.has_method("_at_table") or not view._at_table():
		return false
	var note: Dictionary = view._witness.memory.duplicate()
	if not _gift_bound(view,note):
		return false
	var moment := _snapshot.duplicate(true)
	moment["witnessed_gift"] = note
	if not _check(moment).is_empty():
		return false
	_busy = true
	problem = ""
	var ok := _save_world() and _gift_bound(view,note) and _store(moment)
	_busy = false
	return ok


func witnessed_gift() -> Dictionary:
	if not _owns_slot() or _snapshot.get("stage") != "morning" or not _snapshot.has("witnessed_gift") \
			or _simulation == null or _simulation.sim == null or _simulation.sim != SimService.of(_session):
		return {}
	var note: Dictionary = _snapshot.witnessed_gift
	return note.duplicate() if note.minute <= _clock.world_minutes and WITNESS.matches(_simulation.sim.world,note) else {}


## The desk asks about one design at a time. Browsing, closing the desk
## and the postman's rounds never add anything to the journey.
func _reply_world() -> SimWorld:
	if not _owns_slot() or _snapshot.get("stage") != "morning" \
			or _snapshot.get("chibi_id") != _chibi or _snapshot.get("home_adventure_id") != _home \
			or _simulation == null or _simulation.scope() != scope() or _simulation.sim == null \
			or _simulation.sim != SimService.of(_session) or _session.time == null \
			or _session.time.now_minutes() != _clock.world_minutes:
		return null
	return _simulation.sim.world


func _drawing(recipient: String, motif: String) -> Dictionary:
	var world := _reply_world()
	if world == null or world.tick != floori((_clock.world_minutes-world.start_minute)/SimWorld.TICK_MINUTES) \
			or not _session.has_meta(GARDEN.MEADOW):
		return {}
	var binding := _session.get_meta(GARDEN.MEADOW) as WeakRef
	var meadow: GARDEN = binding.get_ref() as GARDEN if binding else null
	if not is_instance_valid(meadow) or meadow._trip != self or not meadow._owns() or meadow._world != world \
			or meadow.pending or meadow._saving:
		return {}
	if motif == "flower" and (not _snapshot.has("journal") or not page_in_meadow()):
		return {}
	return REPLY.draw(_snapshot,world,recipient,motif,floori(_clock.world_minutes))


## WorldClock can cross a minute one physics step before the garden.
## Wait only for that step. Sending still requires a fresh, owned snapshot.
func reply_waiting_for_tick() -> bool:
	var world := _reply_world()
	return world != null and world.tick + 1 == floori((_clock.world_minutes-world.start_minute)/SimWorld.TICK_MINUTES)


func can_reply(recipient := "briar", motif := "sun") -> bool:
	return not _busy and not _drawing(recipient,motif).is_empty()


func send_reply(recipient: String, motif: String) -> bool:
	if _busy:
		return false
	var seal := _drawing(recipient,motif)
	if seal.is_empty():
		return false
	var moment := _snapshot.duplicate(true)
	_busy = true
	problem = ""
	var ok := _save_world()
	# A save callback may have changed identity, the source or the round.
	if ok and (moment != _snapshot or seal != _drawing(recipient,motif)):
		ok = _fail("The adventure changed while sealing the letter.")
	if ok:
		moment["reply"] = seal
		ok = _check(moment).is_empty() and _store(moment)
	_busy = false
	return ok


func reply() -> Dictionary:
	if not _snapshot.has("reply"):
		return {}
	var world := _reply_world()
	if world == null or not REPLY.matches(world,_snapshot.reply):
		return {}
	# The carrier can reach a minute only once both clocks have reached it.
	var now := floori(minf(_clock.world_minutes,world.minute_of(world.tick)))
	return REPLY.status(_snapshot.reply,now)


## One answer per world day, on this adventure only. The caller owns the
## invitation and the live scene. Looking or walking away never writes here.
func briar_nest() -> Dictionary:
	if not _snapshot.has("briar_nest") or _reply_world() == null:
		return {}
	var note: Dictionary = _snapshot.briar_nest
	return note.duplicate() if int(note.last_day) <= _clock.day else {}


func remember_briar_nest(proposal: Dictionary) -> bool:
	if _busy or _reply_world() == null or not RECORD.valid_briar_nest(proposal) \
			or not proposal.last_day is int or proposal.last_day != _clock.day:
		return false
	if _snapshot.has("briar_nest") and _snapshot.briar_nest.last_day >= proposal.last_day:
		return false
	# Save hooks can change the selected adventure or roll the day over.
	# Keep a detached copy of the committed choice across those callbacks.
	var note := proposal.duplicate()
	var moment := _snapshot.duplicate(true)
	_busy = true
	problem = ""
	var ok := _save_world()
	if ok and (moment != _snapshot or _reply_world() == null or _clock.day != note.last_day):
		ok = _fail("The day changed while remembering the conversation.")
	if ok:
		moment["briar_nest"] = note
		ok = _check(moment).is_empty() and _store(moment)
	_busy = false
	return ok


## Save just one finished panel. Taking a seat cover home never erases the
## rack or commits an unfinished pass. The bench updates only on success.
func _woven_here(loom: Node) -> bool:
	if not is_instance_valid(loom) or not is_instance_valid(loom.day) or loom.day.loom != loom \
			or not is_instance_valid(loom.day.opening) or loom.day.opening.trip != self \
			or loom.day.opening != _session.get_parent() or loom.day.beat != &"morning" or loom.day.away \
			or not loom.bench.ready_to_finish() or loom.day.opening._is_paused():
		return false
	var world := _reply_world()
	if world == null or not is_instance_valid(loom.day.garden):
		return false
	var sim = loom.day.garden.sim
	return sim != null and sim._world == world and sim._owns() and not sim.pending and not sim._saving \
		and _snapshot.get("weaving", {"stool":-1,"rack":-1}) == loom.bench.record()


func keep_weaving(loom: Node, to_stool: bool) -> bool:
	if _busy or not _owns_slot() or not _woven_here(loom):
		return false
	var result: Dictionary = loom.bench.record()
	var code: int = loom.bench.view().code
	result["stool" if to_stool else "rack"] = code
	if not RECORD.valid_weaving(result):
		return false
	if _snapshot.get("weaving") == result:
		return true
	var prior := _snapshot.duplicate(true)
	_busy = true
	problem = ""
	var ok := _save_world()
	if ok and (prior != _snapshot or not _owns_slot() or not _woven_here(loom) or loom.bench.view().code != code):
		ok = _fail("The adventure changed while putting away the weaving.")
	if ok:
		prior["weaving"] = result
		ok = _check(prior).is_empty() and _store(prior)
	_busy = false
	return ok


func _save_world(overnight := false) -> bool:
	if not _owns_slot() or not _clock.save():
		return _fail("The time could not be saved. Please try again.")
	# Checking again matters when a day/clock callback changed ownership.
	if not _owns_slot():
		return _fail("The adventure changed while saving.")
	# Only a sleep interval is unwatched. Regular daytime save moments
	# leave the normal physics step and its visible outcomes intact.
	if overnight:
		var limit := floori(SimRecord.CATCH_UP_CAP_MINUTES / SimWorld.TICK_MINUTES)
		_simulation.sim.scheduler.catch_up(_clock.world_minutes, limit)
	if not _simulation.save_now():
		return _fail("The meadow could not be saved. Please try again.")
	return true


func _store(moment: Dictionary) -> bool:
	var before := _snapshot
	_snapshot = moment
	if not save_now():
		_snapshot = before
		return _fail("The journey could not be saved. Please try again.")
	return true


func _selected() -> bool:
	return is_instance_valid(_identity) and is_instance_valid(_clock) \
		and not _identity.is_practice() and not _clock._is_lan_guest() \
		and _identity.is_selected(WARDROBE.selected_preset()) and _identity.chibi_id() == _chibi \
		and _identity.home_adventure_id() == _home and _identity.adventure_id() == _home \
		and _identity.get("_guest_adventure") == ""


func _bound() -> bool:
	var timer: SaveParticipant = _clock.get("_participant")
	return _clock.get("_bound_adventure") == _home and not _clock.get("_guest_bound") \
		and not _clock.get("_following_host") and _clock.save_path == "" \
		and timer.scope() != null and timer.scope().dir == _directory \
		and timer.load_result != SaveLoad.Result.UNREADABLE


func _owns_slot() -> bool:
	return enabled and is_instance_valid(_session) and _session.is_running() \
		and _session.role == WorldSession.Role.LOCAL and scope() != null and scope().authority \
		and _selected() and _bound()


func _safe(record: SaveParticipant) -> bool:
	if record.load_result in [SaveLoad.Result.UNREADABLE, SaveLoad.Result.NO_AUTHORITY]:
		return false
	return record.load_result != SaveLoad.Result.BACKUP or not RECORD.newer(record.scope().path_of(record), record)


func _fail(message: String) -> bool:
	problem = message
	return false


func _check(data: Dictionary) -> String:
	if data.get("chibi_id") != _chibi or data.get("home_adventure_id") != _home:
		return "Journey belongs to a different adventure"
	# An explicitly loaded pre-work bookmark must reset an older trip.
	# Do not infer this from a missing or malformed key.
	if data.size() == 3 and data.get("before_twigs") is bool and data.before_twigs:
		return ""
	return RECORD.check(data)


func _save_data() -> Dictionary:
	return _snapshot


func _load_data(data: Variant, loaded: SaveLoad) -> void:
	_snapshot = {}
	if loaded.has_data() and not (data.size() == 3 and data.get("before_twigs",false)):
		_snapshot = data.duplicate(true)
		for field in RECORD.COUNTS:
			_snapshot[field] = int(_snapshot[field])
		if data.has("journal"):
			for field in RECORD.JOURNAL_INTS:
				_snapshot.journal[field] = int(_snapshot.journal[field])
		if data.has("witnessed_gift"):
			for field in WITNESS.FIELDS:
				_snapshot.witnessed_gift[field] = int(_snapshot.witnessed_gift[field])
		if data.has("reply"):
			REPLY.normalize(_snapshot.reply)
		if data.has("briar_nest"):
			_snapshot.briar_nest.last_day = int(data.briar_nest.last_day)
		if data.has("weaving"):
			for slot: String in ["rack","stool"]:
				_snapshot.weaving[slot] = int(data.weaving[slot])
		if data.has("wake_minute"):
			_snapshot.wake_minute = int(data.wake_minute)


func _should_write() -> bool:
	return not _snapshot.is_empty() and _owns_slot()
