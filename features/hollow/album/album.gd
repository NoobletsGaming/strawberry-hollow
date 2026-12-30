extends SaveParticipant
## Keep presentation, location and personal notes together. The journey, the
## simulation, the living garden and the clock still own their own progress.
const AT := preload("res://features/hollow/album/place.gd")
const POST := preload("res://features/hollow/album/postcard.gd")
const REOPEN := preload("res://features/hollow/album/reopen.gd")
const SLOTS := preload("res://features/hollow/album/bookmarks.gd")

var opening: Node
var trip: SaveParticipant
var slots := SLOTS.new()
var enabled := false
var recovery_only := false
var problem := ""
var notes := {"tracked":"", "memories":[], "map":{}, "seen":{}}
var photo := ""
var preview := ""
var _snapshot := {}
var _writing := false
var _interval := 0.0
var _page_interval := 0.0
var _needs_page := true
var _last_part := ""
var _hot := 0.0
var _stored_frame := -1
var _hub: Node

func _init() -> void:
	key = &"hollow_album"
	version = 1
	host_only = true
	compact = true

func prepare(s: Node) -> bool:
	opening = s
	trip = s.trip
	slots.bind(self)
	if not slots.recover():
		problem = "Your last page is still safe. I couldn't finish opening it."
		return false
	return true

func mount() -> bool:
	recovery_only = false
	if not trip._owns_slot() or not trip.scope().register(self) or not trip._safe(self):
		var service := WorldSaveService.of(opening.world_session)
		if service != null:
			service.set_writes_enabled(false)
		problem = "This album couldn't be read safely."
		return false
	# Keep the level and all its automatic writes closed if a detached
	# record would quietly reset discoveries the player already made.
	if not slots.garden_available(_snapshot):
		var service := WorldSaveService.of(opening.world_session)
		if service != null:
			service.set_writes_enabled(false)
			recovery_only = true
		problem = "The garden and the album don't match."
		return false
	enabled = true
	_hub = opening.get_node("/root/SaveHub")
	_hub.moment.connect(_on_moment)
	return true

func detach() -> void:
	if is_instance_valid(_hub) and _hub.moment.is_connected(_on_moment):
		_hub.moment.disconnect(_on_moment)
	enabled = false
	recovery_only = false
	slots.detach()

## The only permitted write in this state is an explicitly chosen,
## independently checked whole page. Normal capture and store stay off.
func can_restore() -> bool:
	if not recovery_only or enabled or not is_instance_valid(opening) or not opening.is_inside_tree() \
			or not opening._read_problem or opening._leaving or not trip.enabled:
		return false
	var session: WorldSession = opening.world_session
	return is_instance_valid(session) and session == trip._session and session.is_running() \
		and session.role == WorldSession.Role.LOCAL and scope() != null and scope() == trip.scope() \
		and not scope().is_closed() and not scope().authority and trip._selected() and trip._bound()

func owns() -> bool:
	return enabled and scope() != null and is_instance_valid(opening) and opening.is_inside_tree() \
			and trip._owns_slot() and scope() == trip.scope() and not opening._read_problem

func reopen(s: Node, story: Dictionary) -> void:
	var at: Dictionary = _snapshot.get("place",{})
	if not at.is_empty():
		s.photo_pose = StringName(at.pose)
	if not photo.is_empty():
		s.photo_frame = POST.texture(photo)
	REOPEN.restore(s,at,story)
	_last_part = _progress()
	_needs_page = not FileAccess.file_exists(slots.path(0))
	if _needs_page:
		_hot = 0.45

func keep_photo(frame: Image) -> void:
	photo = POST.capture(frame)
	_hot = 0.12

func preview_frame() -> void:
	if not owns() or opening._entry_covered or DisplayServer.get_name()=="headless" or not is_instance_valid(opening.runner):
		return
	var image := opening.get_viewport().get_texture().get_image()
	if image != null and not image.is_empty():
		preview = POST.capture(image,POST.PREVIEW)

func _progress() -> String:
	var at := String(opening.phase)
	if at == "hollow" and is_instance_valid(opening.hollow):
		at += "/" + String(opening.hollow.phase)
		if is_instance_valid(opening.hollow.route):
			var route = opening.hollow.route
			at += "/" + String(route.phase) + "/" + String(route.day.beat)
			at += "/" + str(trip._snapshot.get("stage","")) + "/" + str(trip._snapshot.get("seams",0))
	return at

func after_rest() -> void:
	_needs_page = true
	_hot = 0.5

func advance(delta: float) -> void:
	if not enabled or opening._leaving or opening._is_paused():
		return
	_interval += delta
	_page_interval += delta
	var next := _progress()
	if next != _last_part:
		_last_part = next
		_hot = 0.40
	if _hot > 0.0:
		_hot -= delta
		if _hot>0.0:
			return
	elif _interval<25. and _page_interval<25.:
		return
	if not capture(false):
		_hot = 2.

func _on_moment(reason: StringName) -> void:
	if reason not in [&"background",&"close",&"exit",&"interval"] or not owns() or opening._leaving \
			or not opening.automatic or not is_instance_valid(opening.runner):
		return
	if reason == &"interval" and _interval<12.:
		return
	if not opening._is_paused():
		preview_frame()
	capture(false,reason != &"interval")

func _ready_for_page(final: bool) -> bool:
	if trip._busy or trip._snapshot.get("stage","") == "sleep_pending":
		return false
	if not is_instance_valid(opening.hollow.route):
		return true
	var day = opening.hollow.route.day
	if not is_instance_valid(day) or day._garden_problem or day._wait != &"":
		return false
	if is_instance_valid(day.loom) and day.loom.active() and not final:
		return false
	var window = day.get("window_view")
	if is_instance_valid(window) and window.active and not final:
		return false
	if is_instance_valid(day.garden) and is_instance_valid(day.garden.sim):
		var sim = day.garden.sim
		if sim.pending or sim._saving:
			# Only settled actions belong in the snapshot. A queued intent
			# can be dropped on quit, but never silently on manual save.
			if not final:
				return false
	if is_instance_valid(day.glen):
		if day.glen.busy() and not final:
			return false
		if not day.glen.record.flush():
			return false
	return true

func capture(manual: bool, final := false) -> bool:
	if _writing or not owns() or opening.phase == &"shelved" or not is_instance_valid(opening.runner):
		return _fail("This visit can’t be saved.")
	if not manual and not final and _stored_frame == Engine.get_process_frames():
		return true
	_writing = true
	var ok := _ready_for_page(final)
	if ok:
		ok = _capture(manual,final)
	else:
		_fail("Let me finish this first, then I can save.")
	_writing = false
	return ok

func _capture(manual: bool, final: bool) -> bool:
	var place := AT.describe(opening)
	if not AT.valid(place):
		return _fail("I can’t save this moment yet. Try again in a moment.")
	var write_page := manual or final or _page_interval >= 25.0 or _needs_page
	if write_page and not manual and not final:
		preview_frame()
	if not trip._save_world() or not owns():
		return _fail("I couldn’t save the time and garden. Please try again.")
	var next := {"chibi_id":trip._chibi,"home_adventure_id":trip._home,
		"place":place, "photo":photo,"notes":notes.duplicate(true),
		"preview":preview,"minute":trip._clock.world_minutes, "display_minute":_display_minute()}
	if "glen_kept_rain_garden" in notes.memories:
		var route = opening.hollow.route
		if is_instance_valid(route) and is_instance_valid(route.day.glen):
			var pair := SLOTS.rain_pair(route.day.glen.record.state)
			if not pair.is_empty():
				next.rain_pair = pair
	var previous := _snapshot
	_snapshot = next
	if not save_now():
		_snapshot = previous
		return _fail("I couldn’t put that page away safely. Please try again.")
	_interval = 0.
	_stored_frame = Engine.get_process_frames()
	problem = ""
	if write_page:
		# Full, independently loadable snapshots use a separate namespace.
		# No player-named page is touched by a save moment.
		if not slots.store(0,""):
			# Preserve any newer or damaged page without retrying it each
			# frame. The base adventure can still keep its own checkpoint.
			_page_interval = 0.
			_needs_page = false
			return _fail(slots.problem)
		_page_interval = 0.
		_needs_page = false
	return true

func _display_minute() -> int:
	var hour: float = trip._clock.presentation_time_of_day
	var route = opening.hollow.route
	if is_instance_valid(route) and is_instance_valid(route.day) and route.day.beat != &"idle":
		hour = route.day._sky()
	return floori(fposmod(hour,24.)*60.0) % 1440

func _fail(why: String) -> bool:
	problem = why
	return false

func _should_write() -> bool:
	return owns() and not _snapshot.is_empty()

func _save_data() -> Dictionary:
	return _snapshot

func _load_data(data: Variant, loaded: SaveLoad) -> void:
	if loaded.has_data():
		_snapshot = data.duplicate(true)
		photo = data.photo
		preview = data.preview
		notes = data.notes.duplicate(true)

func _check(data: Dictionary) -> String:
	if trip==null or data.get("chibi_id")!=trip._chibi or data.get("home_adventure_id")!=trip._home:
		return "Another adventure owns this album"
	if not data.get("place") is Dictionary or not AT.valid(data.place):
		return "Unknown place"
	if not AT.number(data.get("display_minute",0),0,1439) or not AT.number(data.get("minute"),0,1.0e12) or not POST.valid(data.get("photo")) \
			or not POST.valid(data.get("preview"),POST.PREVIEW):
		return "Missing day or damaged photograph"
	var entry: Variant = data.get("notes")
	if not entry is Dictionary or not _name(entry.get("tracked")) or not entry.get("memories") is Array \
			or entry.memories.size()>192 or not entry.get("map") is Dictionary or entry.map.size()>256 \
			or not entry.get("seen") is Dictionary or entry.seen.size()>64:
		return "Incomplete page"
	for id in entry.memories:
		if not _name(id): return "Unknown memory"
	if data.has("rain_pair") and ("glen_kept_rain_garden" not in entry.memories \
			or not SLOTS.valid_pair(data.rain_pair,data.minute)):
		return "The two petal prints are incomplete"
	for id in entry.map:
		# JSON restores whole numbers as floats. Array.has is type-strict.
		var depth: Variant=entry.map[id]
		if not _name(id) or not AT.number(depth,1,2) or depth!=floorf(depth): return "Unknown landmark"
	for id in entry.seen:
		var sight: Variant = entry.seen[id]
		if not _name(id) or not sight is Dictionary or not _name(sight.get("where")) \
				or not AT.number(sight.get("when"),0,1.e12) or not AT.vec(sight.get("at"),3):
			return "Unknown sighting"
	return ""

static func _name(id: Variant) -> bool:
	return id is String and id.length()<=80 and (id.is_empty() or id.is_valid_identifier())
