extends Node

## The one world clock (autoload `WorldClock`). Every level's sky, light and
## other time-based visuals read this time of day, so it carries across level
## changes. In LAN play the host owns the clock and sends it to guests.

signal time_changed(time_of_day: float)

const HOURS_PER_DAY := 24.0
const CLOUD_TIME_WRAP := 86400.0
## Seconds between host clock broadcasts to LAN guests.
const SYNC_INTERVAL := 2.0
## Guests snap to the host when they drift further than this many hours.
const SNAP_THRESHOLD_HOURS := 0.02

## Hour of the day, 0–24.
var time_of_day := 17.5:
	set(value):
		time_of_day = fposmod(value, HOURS_PER_DAY)
## 0 = new moon, 0.5 = full moon.
var moon_phase := 0.5:
	set(value):
		moon_phase = fposmod(value, 1.0)
## Real minutes for one 24 hour day.
var day_length_minutes := 16.0
## Whether the clock advances.
var running := true
## Seconds of cloud drift; shared so clouds line up across level changes.
var cloud_time := 0.0

var _sync_elapsed := 0.0


func _process(delta: float) -> void:
	cloud_time = fposmod(cloud_time + delta, CLOUD_TIME_WRAP)
	if running and day_length_minutes > 0.0:
		time_of_day += delta * HOURS_PER_DAY / (day_length_minutes * 60.0)
	time_changed.emit(time_of_day)
	_sync_elapsed += delta
	if _sync_elapsed >= SYNC_INTERVAL:
		_sync_elapsed = 0.0
		broadcast_to_guests()


func hours_per_second() -> float:
	if not running or day_length_minutes <= 0.0:
		return 0.0
	return HOURS_PER_DAY / (day_length_minutes * 60.0)


## Sends the clock to every connected LAN peer when this game is the host.
func broadcast_to_guests() -> void:
	if not _is_lan_host():
		return
	_rpc_clock.rpc(time_of_day, moon_phase, day_length_minutes, running, cloud_time)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_clock(host_time: float, host_phase: float, host_day_length: float,
		host_running: bool, host_cloud_time: float) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	if not (is_finite(host_time) and is_finite(host_phase) and is_finite(host_day_length) and is_finite(host_cloud_time)):
		return
	day_length_minutes = clampf(host_day_length, 0.5, 1440.0)
	running = host_running
	moon_phase = host_phase
	var drift := absf(wrapf(host_time - time_of_day, -12.0, 12.0))
	if drift > SNAP_THRESHOLD_HOURS:
		time_of_day = host_time
		cloud_time = fposmod(host_cloud_time, CLOUD_TIME_WRAP)


func _is_lan_host() -> bool:
	var peer := multiplayer.multiplayer_peer
	if peer == null or peer is OfflineMultiplayerPeer or not multiplayer.is_server():
		return false
	if multiplayer.get_peers().is_empty():
		return false
	var lan := get_node_or_null(^"/root/ColonyLan")
	return lan == null or not lan.has_method("is_host") or bool(lan.call("is_host"))
