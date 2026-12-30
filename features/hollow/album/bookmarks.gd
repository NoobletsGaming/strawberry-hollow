extends RefCounted
## Page 0 is Continue. Pages 1 to 4 are named manual snapshots.
## A whole bookmark contains five *checked* save envelopes. Loading one
## records the player's intent in a single durable file before changing any
## world record. Startup finishes an interrupted load exactly once.
const GLEN := preload("res://features/hollow/glen/record.gd")
const AT := preload("res://features/hollow/album/place.gd")
const COUNT := 4
const VERSION := 1
const KEYS := ["world_clock","sim","hollow_journey","hollow_glen","hollow_album"]
const LIMIT := 24 * 1024 * 1024
var problem := ""
var _album: WeakRef
var _trip: SaveParticipant
var _dir := ""
var _scope: SaveScope
var _timer: SaveScope
var _legacy: SimRecord
var _seed: GLEN
var _loading := false

func bind(album: SaveParticipant) -> void:
	_album = weakref(album)
	_trip = album.trip
	_timer = SaveScope.new(_trip._directory)
	_scope = SaveScope.new(_trip._directory.path_join("levels/act_i"))
	_dir = _scope.dir.path_join("bookmarks")
	_seed = GLEN.new()
	_seed.trip = _trip
	_legacy = SimRecord.new(null)

func detach() -> void:
	_trip = null
	_seed = null
	_legacy = null
	_album = null

func _participants() -> Array[SaveParticipant]:
	return [_trip._clock._participant, _legacy, _trip, _seed, _album.get_ref()]

func _ready() -> bool:
	return _album != null and is_instance_valid(_album.get_ref()) and _album.get_ref().owns() and not _loading

func path(index: int) -> String:
	return _dir.path_join("continue.json" if index==0 else "page_%02d.json" % index)

func _pending() -> String:
	return _dir.path_join("turning.json")

func _fail(why: String) -> bool:
	problem = why
	return false

func _record_path(p: SaveParticipant) -> String:
	return _timer.path_of(p) if p.key==&"world_clock" else _scope.path_of(p)

func _available(p: SaveParticipant) -> bool:
	var file := _record_path(p)
	var result := SaveFile.read(file,_scope._checker(p))
	return result[0]!=SaveFile.Result.UNREADABLE and (result[0]!=SaveFile.Result.BACKUP or not AT.FORM.newer(file,p))

func _parts() -> Dictionary:
	var album: SaveParticipant = _album.get_ref()
	var story: Dictionary = _trip.read()
	if story.is_empty():
		story = {"chibi_id":_trip._chibi,"home_adventure_id":_trip._home,"before_twigs":true}
	var garden: SaveParticipant = _seed
	var route = album.opening.hollow.route
	if is_instance_valid(route) and is_instance_valid(route.day.glen):
		garden = route.day.glen.record
		if not garden.owns():
			return {}
	else:
		# A pre-Glen journey can have no plants in the new garden. A
		# blocked garden may hold newer data and cannot be packed this way.
		var read := SaveFile.read(_record_path(_seed),_scope._checker(_seed))
		if not _available(_seed) or (read[1]!=null and _explored(read[1].data.garden)):
			return {}
		_seed.state = GLEN.GARDEN.new_garden(floori(_trip._clock.world_minutes))
	var data := {}
	for record in [_trip._clock._participant,_trip._simulation,_trip,garden,album]:
		var field := String(record.key)
		data[field] = {"sh_save":SaveScope.FORMAT,"key":field,"version":record.version,
			"data":story if field=="hollow_journey" else record._save_data(),
			"set_aside":record._set_aside.duplicate(true)}
	return data

func _explored(garden: Dictionary) -> bool:
	# A shared meal can be the first thing remembered, even before the
	# player has stepped into the glen.
	return garden.seen or (garden.has("outing") and GLEN.normalize(garden.outing) != GLEN.GARDEN.WALK.fresh())

func _validate_parts(records: Variant) -> String:
	if not records is Dictionary or records.size()!=KEYS.size() or not records.has_all(KEYS):
		return "Incomplete bookmark"
	for item in _participants():
		var doc: Variant = records[String(item.key)]
		if not doc is Dictionary:
			return "Unreadable leaf"
		var error: String = _scope._checker(item).call(doc)
		if not error.is_empty():
			return error
	var journal: Dictionary = records.hollow_journey.data
	var album: Dictionary = records.hollow_album.data
	var simulation: Dictionary = records.sim.data
	var clock: float = records.world_clock.data.world_minutes
	var epoch: float = SimSave.number(simulation.start_minute)
	var tick := floori((clock-epoch)/SimWorld.TICK_MINUTES)
	if not AT.number(clock,0,1.e12) or not is_equal_approx(clock,float(album.minute)) \
			or simulation.tick>tick+1 or tick-simulation.tick>SimRecord.CATCH_UP_CAP_MINUTES/SimWorld.TICK_MINUTES \
			or epoch<0. or not is_finite(epoch) or epoch>clock+0.0001:
		return "The clock and the garden disagree"
	if journal.get("stage","")=="sleep_pending" or not AT.matches(album.place,journal) \
			or journal.get("wake_minute",0)>clock or records.hollow_glen.data.garden.minute>floori(clock):
		return "This page comes from a different day"
	if _explored(records.hollow_glen.data.garden) and journal.get("stage","")!="morning":
		return "The glen has not opened yet"
	if journal.has("journal") and journal.journal.observed_minute>floori(clock):
		return "The sketch is from a later day"
	return ""

func _check(d: Dictionary) -> String:
	if d.get("format")!=VERSION or d.get("chibi")!=_trip._chibi or d.get("world")!=_trip._home:
		return "This is someone else’s story"
	if not d.get("name") is String or d.name.length()>36 or not AT.number(d.get("written"),0,1.e12):
		return "Unknown title"
	return _validate_parts(d.get("records"))

func _page(index: int) -> Array:
	var file := path(index)
	for suffix in ["",SaveFile.BACKUP]:
		if FileAccess.file_exists(file+suffix):
			var stream := FileAccess.open(file+suffix,FileAccess.READ)
			if not stream or stream.get_length()>LIMIT:
				return [SaveFile.Result.UNREADABLE,null]
			stream.close()
	return SaveFile.read(file,_check)

func _protected(file: String) -> bool:
	var current: Variant = SaveFile.parse(file)
	if current == null:
		return false
	if current.get("format") != VERSION or current.get("chibi")!=_trip._chibi or current.get("world")!=_trip._home:
		return true
	var parts: Variant = current.get("records")
	if parts is Dictionary:
		for item in _participants():
			var doc: Variant = parts.get(String(item.key))
			if doc is Dictionary and (AT.FORM._above(doc.get("sh_save"),SaveScope.FORMAT) or AT.FORM._above(doc.get("version"),item.version)):
				return true
			if item is SimRecord and doc is Dictionary and doc.get("data") is Dictionary \
					and AT.FORM._above(doc.data.get("version"),SimWorld.SAVE_VERSION):
				return true
	return false

func info(index: int) -> Dictionary:
	if index<0 or index>COUNT or not _ready():
		return {}
	var read := _page(index)
	if read[0]==SaveFile.Result.NOTHING:
		return {}
	if read[0]==SaveFile.Result.UNREADABLE or (read[0]==SaveFile.Result.BACKUP and _protected(path(index))):
		return {"damaged":true}
	var page: Dictionary = read[1]
	var leaf: Dictionary = page.records.hollow_album.data
	var mins := int(leaf.get("display_minute",floori(leaf.minute)))
	return {"name":page.name,"day":floori(leaf.minute/1440.)+1,"clock":"%02d:%02d" % [floori(mins/60.)%24,mins%60],
		"where":AT.where(leaf.place),"elapsed":leaf.place.playtime,"written":page.written,
		"preview":leaf.preview,"backup":read[0]==SaveFile.Result.BACKUP}

func manual(index: int, title: String) -> bool:
	if index<1 or index>COUNT or not _ready():
		return _fail("That page isn’t available.")
	var owner = _album.get_ref()
	if not owner.capture(true):
		return _fail(owner.problem)
	return store(index,title)

func store(index: int, title: String) -> bool:
	if index<0 or index>COUNT or not _ready():
		return _fail("That page isn’t available.")
	var existing := _page(index)
	if existing[0]==SaveFile.Result.UNREADABLE or (existing[0]==SaveFile.Result.BACKUP and _protected(path(index))):
		return _fail("That page needs a closer look. I’ll keep it safe.")
	var clean := title.strip_edges().replace("\n"," ").replace("\r"," ").left(36)
	if index==0 or clean.is_empty():
		clean = "Autosave" if index==0 else "My adventure %d" % index
	var doc := {"format":VERSION,"chibi":_trip._chibi,"world":_trip._home,"name":clean,
		"written":Time.get_unix_time_from_system(),"records":_parts()}
	problem = _check(doc)
	if not problem.is_empty() or not _ready():
		return false
	var encoded := SaveFile.encode(doc,"")
	if encoded.length()>LIMIT or not SaveFile.write_text(path(index),encoded,_check):
		return _fail("I couldn’t save that page. Please try again.")
	return true

func _intent(doc: Dictionary) -> String:
	if doc.get("chibi")!=_trip._chibi or doc.get("world")!=_trip._home or doc.get("format")!=VERSION:
		return "This load belongs to another adventure"
	if doc.has("done") and doc.done is bool and doc.done and doc.size()==4:
		return ""
	return _validate_parts(doc.get("records"))

func _finish() -> bool:
	return SaveFile.write(_pending(),{"chibi":_trip._chibi,"world":_trip._home,
		"format":VERSION,"done":true},_intent,"")

func _apply(parts: Dictionary) -> bool:
	if not _trip._selected() or not _validate_parts(parts).is_empty():
		return false
	var all := _participants()
	for item in all:
		if not _available(item):
			return false
	# Enable idempotent recovery. Never rotate the only usable previous
	# record away just because the same intent is being completed again.
	for item in all:
		if not _trip._selected():
			return false
		var file := _record_path(item)
		var doc: Dictionary = parts[String(item.key)]
		var current: Variant = SaveFile.parse(file)
		if current!=null and current==doc:
			continue
		if not SaveFile.write(file,doc,_scope._checker(item),"" if item.compact else "\t"):
			return false
	return _finish()

func recover() -> bool:
	if not FileAccess.file_exists(_pending()):
		return true
	# A backup intent was superseded. Opening it would rewind the player.
	var doc: Variant = SaveFile.parse(_pending())
	if doc==null or not _intent(doc).is_empty():
		return false
	if not doc.has("records"):
		return true
	if not _apply(doc.records):
		return false
	var clock: Node = _trip._clock
	if clock._bound_adventure==_trip._home and clock.load_saved()!=SaveLoad.Result.SAVE:
		return false
	return true

func activate(index: int) -> bool:
	if not _ready() or index<0 or index>COUNT:
		return _fail("That story isn’t available.")
	var saved := _page(index)
	if saved[1]==null or (saved[0]==SaveFile.Result.BACKUP and _protected(path(index))):
		return _fail("I couldn’t open that page safely.")
	var pending: Dictionary = saved[1].duplicate(true)
	for item in _participants():
		if not _available(item):
			return _fail("A newer adventure is already here.")
	if not _ready() or not SaveFile.write(_pending(),pending,_intent,""):
		return _fail("I couldn’t put the old page away.")
	_loading = true
	# Do not let the outgoing scope write yesterday over tomorrow or vice
	# versa. Regular mounted participants read these records on re-entry.
	_trip.disable()
	if not recover():
		return _fail("I couldn’t finish turning the page. Please reopen this adventure.")
	problem = ""
	return true
