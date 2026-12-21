extends Node

## The one world clock (autoload `WorldClock`). Every level's sky, light and
## other time-based visuals read this time of day, so it carries across level
## changes. In LAN play the host owns the clock and sends it to guests.
##
## The clock keeps one ever-increasing count, `world_minutes`. The hour and the
## day are derived from it, so time can only move forward. It advances only
## while the current scene is a playable level (its root is in the
## `world_time_level` group) and the game is not paused. The `world_clock`
## record follows the active adventure. Practice uses the legacy app record. The
## world waits while the game is closed: loading restores the saved count with
## no catch-up for time away.

signal time_changed(time_of_day: float)
## Fires once for each new day the count reaches, including several at once.
signal day_started(day: int)
## Shared display time and phase for the sky and other presentation-only systems.
## World minutes and day_started remain the simulation authority.
signal presentation_changed(time_of_day: float, moon_phase: float)

const HOURS_PER_DAY := 24.0
const MINUTES_PER_DAY := 1440.0
## A brand-new world starts on day 0 at 17:30.
const START_MINUTES := 17.5 * 60.0
const CLOUD_TIME_WRAP := 86400.0
## The root of a scene in this group lets the clock advance.
const LEVEL_GROUP := &"world_time_level"
const SAVE_VERSION := 1
## Seconds between host clock broadcasts to LAN guests.
const SYNC_INTERVAL := 2.0
## Guests snap to the host when they drift further than this many hours.
const SNAP_THRESHOLD_HOURS := 0.02

const SaveHubScript := preload("res://addons/sh_save/save_hub.gd")
const WorldFormat := preload("res://addons/sh_world_format/world_format.gd")

## The clock record: the count, the moon and the day length.
class ClockSave extends SaveParticipant:
	var clock: Node

	func _init(owner: Node) -> void:
		clock = owner
		key = &"world_clock"
		version = SAVE_VERSION

	func _save_data() -> Dictionary:
		return clock._to_data()

	func _load_data(data: Variant, _loaded: SaveLoad) -> void:
		clock._apply_data(data)

	func _check(data: Dictionary) -> String:
		return clock._problem(data)

	func _should_write() -> bool:
		return not clock._following_host and not clock._is_lan_guest()


## A file to use instead of the app scope's `world_clock.json`. Tests point a
## separate clock at their own file. Changing it while registered loads the
## new file.
var save_path := "":
	set(value):
		if value == save_path:
			return
		save_path = value
		_participant.path_override = value
		if _participant.scope() != null:
			var scope := _participant.scope()
			scope.unregister(_participant, false)
			scope.register(_participant)
## The LAN runtime asked whether this game hosts. Tests that build their own
## peers clear it so the multiplayer peer alone decides.
var lan_runtime_path := ^"/root/ColonyLan"
## Game minutes since the world began. Only ever increases, except on a LAN
## guest, which shows the host's count and never saves it.
var world_minutes := START_MINUTES:
	set(value):
		world_minutes = value if is_finite(value) and value >= 0.0 else world_minutes
## Hour of the day, 0–24, derived from world_minutes. Assigning an hour moves
## the clock forward to the next time that hour comes round; it never goes back.
var time_of_day: float:
	get:
		return fposmod(world_minutes / 60.0, HOURS_PER_DAY)
	set(value):
		advance_to_hour(value)
## Whole days since the world began.
var day: int:
	get:
		return int(floor(world_minutes / MINUTES_PER_DAY))
## 0 = new moon, 0.5 = full moon.
var moon_phase := 0.5:
	set(value):
		moon_phase = fposmod(value, 1.0)
## Real minutes for one 24 hour day.
var day_length_minutes := 16.0
## Whether the clock advances at all.
var running := true
## Seconds of cloud drift; shared so clouds line up across level changes.
var cloud_time := 0.0
## The hour currently shown by the sky and other presentation consumers. A solo
## developer override shifts this readout while world_minutes keeps advancing.
var presentation_time_of_day: float:
	get:
		if not can_override_presentation():
			return time_of_day
		if _presentation_frozen:
			return _frozen_presentation_hour
		return fposmod(time_of_day + _presentation_offset_hours, HOURS_PER_DAY)
## Phase currently shown by the sky and reflections. This override is never saved
## or sent to LAN guests; the persisted moon_phase remains authoritative.
var presentation_moon_phase: float:
	get:
		if not can_override_presentation() or not _has_presentation_moon_override:
			return moon_phase
		return _presentation_moon_override

var _sync_elapsed := 0.0
var _participant := ClockSave.new(self)
var _adventure_scope: SaveScope
var _bound_adventure := ""
var _guest_bound := false
## True while this game shows a LAN host's clock instead of its own.
var _following_host := false
var _presentation_offset_hours := 0.0
var _presentation_frozen := false
var _frozen_presentation_hour := 0.0
var _has_presentation_moon_override := false
var _presentation_moon_override := 0.5
## Mirrored from the active HUD's solo-session policy. A host that has opened
## to LAN with no guest connected is still playing solo, so
## `ColonyLan.is_host()` is not an authority for gameplay multiplayer state.
var _presentation_multiplayer_active := false


func _ready() -> void:
	load_saved()
	var hub := get_node_or_null(^"/root/SaveHub") as SaveHubScript
	if hub != null:
		hub.moment.connect(_on_save_moment)


func _exit_tree() -> void:
	save()
	if _participant.scope() != null:
		_participant.scope().unregister(_participant, false)
	if _adventure_scope != null:
		_adventure_scope.close()
		_adventure_scope = null


## Switch the clock with the adventure. An empty ID uses the legacy app clock
## for practice. Guests hold a transient clock and never open a local record.
func bind_adventure(id: String, guest := false) -> void:
	if not id.is_empty() and not WorldFormat.is_canonical_uuid(id):
		guest = true
		id = ""
	if id == _bound_adventure and guest == _guest_bound:
		return
	if not _guest_bound and not _following_host and not _is_lan_guest():
		save()
	if _participant.scope() != null:
		_participant.scope().unregister(_participant, false)
	if _adventure_scope != null:
		_adventure_scope.close()
		_adventure_scope = null
	_bound_adventure = id
	_guest_bound = guest
	_following_host = false
	running = true
	if guest:
		_apply_data(null)
		return
	if not id.is_empty():
		var hub := get_node_or_null(^"/root/SaveHub") as SaveHubScript
		var worlds_dir := hub.worlds_dir if hub != null else "user://worlds"
		_adventure_scope = SaveScope.new(worlds_dir.path_join("adventures").path_join(id))
		_adventure_scope.register(_participant)
	else:
		load_saved()
	reset_presentation_overrides()


func _on_save_moment(_reason: StringName) -> void:
	if _adventure_scope != null:
		save()


func _process(delta: float) -> void:
	cloud_time = fposmod(cloud_time + delta, CLOUD_TIME_WRAP)
	if _following_host and not _is_lan_guest():
		# The visit is over: go back to this world's own saved count.
		_following_host = false
		running = true
		load_saved()
	if is_counting():
		advance_minutes(delta * hours_per_second() * 60.0)
	time_changed.emit(time_of_day)
	presentation_changed.emit(presentation_time_of_day, presentation_moon_phase)
	_sync_elapsed += delta
	if _sync_elapsed >= SYNC_INTERVAL:
		_sync_elapsed = 0.0
		broadcast_to_guests()


## True when time is passing: the clock runs and a playable level is current.
func is_counting() -> bool:
	if not running or day_length_minutes <= 0.0 or not is_inside_tree():
		return false
	var scene := get_tree().current_scene
	return scene != null and scene.is_in_group(LEVEL_GROUP)


func hours_per_second() -> float:
	if not running or day_length_minutes <= 0.0:
		return 0.0
	return HOURS_PER_DAY / (day_length_minutes * 60.0)


## Moves the clock forward by `minutes` game minutes. Negative values do nothing.
func advance_minutes(minutes: float) -> void:
	if not is_finite(minutes) or minutes <= 0.0:
		return
	var before := day
	world_minutes += minutes
	for new_day in range(before + 1, day + 1):
		day_started.emit(new_day)


## Moves forward to the next time the clock shows `hour` (less than a day).
func advance_to_hour(hour: float) -> void:
	var target := fposmod(hour, HOURS_PER_DAY) * 60.0
	advance_minutes(fposmod(target - fposmod(world_minutes, MINUTES_PER_DAY), MINUTES_PER_DAY))


# --- Presentation-only developer overrides ------------------------------------

## True only in an editor-free solo session. The playable HUD forwards the
## same multiplayer/waiting state it uses for console permissions, avoiding a
## false denial while the app-level LAN host merely listens in the background.
## These values never affect the simulation clock, its save record, or LAN clock
## messages.
func can_override_presentation() -> bool:
	return not Engine.is_editor_hint() and is_inside_tree() \
		and not _following_host and not _presentation_multiplayer_active


## Mirrors the current playable HUD's `is_solo_console_session()` policy.
## Called only on LAN/waiting state changes, so presentation getters do not
## look up the LAN runtime or traverse the scene tree every frame.
func set_presentation_multiplayer_active(active: bool) -> void:
	if _presentation_multiplayer_active == active:
		return
	_presentation_multiplayer_active = active
	_emit_presentation_changed()


## Set the displayed hour without moving the authoritative world clock.
## When running, the sky continues at the world's normal rate from this hour.
func set_presentation_time(hour: float) -> bool:
	if not can_override_presentation() or not is_finite(hour):
		return false
	var normalized := fposmod(hour, HOURS_PER_DAY)
	if _presentation_frozen:
		_frozen_presentation_hour = normalized
	else:
		_presentation_offset_hours = fposmod(normalized - time_of_day, HOURS_PER_DAY)
	_emit_presentation_changed()
	return true


## Shift the displayed hour by minutes. Positive and negative changes wrap over midnight.
func adjust_presentation_time_minutes(minutes: float) -> bool:
	if not is_finite(minutes):
		return false
	return set_presentation_time(presentation_time_of_day + minutes / 60.0)


## Hold the current displayed hour. Simulation minutes, day events and clouds continue.
func freeze_presentation_time() -> bool:
	if not can_override_presentation():
		return false
	if _presentation_frozen:
		return true
	_frozen_presentation_hour = presentation_time_of_day
	_presentation_frozen = true
	_emit_presentation_changed()
	return true


## Resume presentation progression from the held hour without changing simulation time.
func resume_presentation_time() -> bool:
	if not can_override_presentation():
		return false
	if not _presentation_frozen:
		return true
	_presentation_offset_hours = fposmod(_frozen_presentation_hour - time_of_day, HOURS_PER_DAY)
	_presentation_frozen = false
	_emit_presentation_changed()
	return true


func is_presentation_time_frozen() -> bool:
	return can_override_presentation() and _presentation_frozen


## Override the displayed phase in normalized [0, 1) form, without saving it.
func set_presentation_moon_phase(phase: float) -> bool:
	if not can_override_presentation() or not is_finite(phase):
		return false
	_presentation_moon_override = fposmod(phase, 1.0)
	_has_presentation_moon_override = true
	_emit_presentation_changed()
	return true


## Clear every transient display override. Used when a fresh solo presentation is needed.
func reset_presentation_overrides() -> void:
	_presentation_offset_hours = 0.0
	_presentation_frozen = false
	_frozen_presentation_hour = time_of_day
	_has_presentation_moon_override = false
	_presentation_moon_override = moon_phase
	_emit_presentation_changed()


func _emit_presentation_changed() -> void:
	presentation_changed.emit(presentation_time_of_day, presentation_moon_phase)


# --- Saving -------------------------------------------------------------------

## Writes the count if it changed. A LAN guest never saves the host's time.
func save() -> bool:
	if _guest_bound or _following_host or _is_lan_guest():
		return false
	if _participant.scope() == null:
		load_saved()
	if not _participant.save_now():
		push_warning("WorldClock: could not save %s" % _participant.scope().path_of(_participant))
		return false
	return true


## Restores the saved count (registering the record the first time). With no
## usable save, the world starts fresh.
func load_saved() -> SaveLoad.Result:
	if _guest_bound:
		return SaveLoad.Result.NO_AUTHORITY
	if _participant.scope() != null:
		return _participant.scope().reload(_participant)
	var hub := get_node_or_null(^"/root/SaveHub") as SaveHubScript if is_inside_tree() else null
	var scope: SaveScope = hub.app if hub != null and hub.app != null else SaveScope.new("user://app")
	scope.register(_participant)
	return _participant.load_result


func _apply_data(data: Variant) -> void:
	if data == null:
		world_minutes = START_MINUTES
		moon_phase = 0.5
	else:
		world_minutes = float(data.world_minutes)
		moon_phase = float(data.moon_phase)
		day_length_minutes = float(data.day_length_minutes)


func _to_data() -> Dictionary:
	return {world_minutes = world_minutes, moon_phase = moon_phase, day_length_minutes = day_length_minutes}


func _problem(data: Dictionary) -> String:
	for key in ["world_minutes", "moon_phase", "day_length_minutes"]:
		var value: Variant = data.get(key)
		if not (value is float or value is int) or not is_finite(float(value)) or float(value) < 0.0:
			return "%s is missing or invalid" % key
	return "" if float(data.day_length_minutes) > 0.0 else "day_length_minutes must be positive"


# --- LAN ------------------------------------------------------------------------

## Sends the clock to every connected LAN peer when this game is the host.
func broadcast_to_guests() -> void:
	if not _is_lan_host():
		return
	_rpc_clock.rpc(world_minutes, moon_phase, day_length_minutes, running, cloud_time)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_clock(host_minutes: float, host_phase: float, host_day_length: float,
		host_running: bool, host_cloud_time: float) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	if not (is_finite(host_minutes) and host_minutes >= 0.0 and is_finite(host_phase)
			and is_finite(host_day_length) and is_finite(host_cloud_time)):
		return
	# This world's own count is already on disk: the scene change into the
	# session was a save point, and nothing is saved while following.
	_following_host = true
	day_length_minutes = clampf(host_day_length, 0.5, 1440.0)
	running = host_running
	moon_phase = host_phase
	if absf(host_minutes - world_minutes) > SNAP_THRESHOLD_HOURS * 60.0:
		world_minutes = host_minutes
		cloud_time = fposmod(host_cloud_time, CLOUD_TIME_WRAP)


func _is_lan_host() -> bool:
	if not is_inside_tree():
		return false
	var peer := multiplayer.multiplayer_peer
	if peer == null or peer is OfflineMultiplayerPeer or not multiplayer.is_server():
		return false
	if multiplayer.get_peers().is_empty():
		return false
	var lan := get_node_or_null(lan_runtime_path) if not lan_runtime_path.is_empty() else null
	return lan == null or not lan.has_method("is_host") or bool(lan.call("is_host"))


func _is_lan_guest() -> bool:
	if not is_inside_tree():
		return false
	var peer := multiplayer.multiplayer_peer
	if peer == null or peer is OfflineMultiplayerPeer or multiplayer.is_server():
		return false
	return peer.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED
