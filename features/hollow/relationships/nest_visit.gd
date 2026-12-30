extends RefCounted
## The quiet visit by Briar's dormouse. The host supplies live reach, availability,
## world day and the adventure's memory. This object never writes any of them.

enum Phase { OUTSIDE, WAITING, OPENING, OFFER, REPLY, FINISHED }

const PAUSE := 0.70
const KNOT_LINE_TIME := 2.00
const ROOF_LINE_TIME := 2.80
const WAIT_LINE_AT := 1.55
const FIRST_REPLY_LINE_TIME := 1.95
const ROOF_REPLY_TIME := 4.15
const SHORT_ROOF_REPLY_TIME := 2.40
const LISTEN_REPLY_TIME := 4.48
const QUIET_REPLY_TIME := 2.35
const FIRST_LISTEN_AT := 0.20
const RETURN_LITTLE_AT := 4.00
const LITTLE_AT := 0.85
const CAPTION_TIME := 1.20
const LISTEN_LINE_AT := LITTLE_AT + CAPTION_TIME + 0.10
const MAX_STEP := 0.10
const LAST_DAY := 694444444 # floor(1e12 world minutes / 1440)

var phase: Phase = Phase.OUTSIDE
var _armed := false
var _elapsed := 0.0
var _visit_day := -1
var _previous := ""
var _memory := {}
var _delegated := false
var _roof := false
var _cue: StringName = &""


## nearby is the loose catchment. ready includes live reach, stillness, sight
## and freedom to interact. An initial sample inside never counts as an approach.
## Advance once per frame, even while another interaction owns the controls.
func advance(delta: float, nearby: bool, ready: bool, today: int, memory: Dictionary, delegated: bool) -> void:
	_cue = &""
	if not nearby:
		leave()
		return

	if phase == Phase.OUTSIDE:
		if not _armed:
			return
		_armed = false
		if not _eligible(today, memory):
			return
		_visit_day = today
		_memory = memory.duplicate()
		_previous = String(memory.get("response", ""))
		phase = Phase.WAITING

	# A day change underfoot cannot create a visit, including during a pause.
	if today != _visit_day:
		cancel()
		return
	var step := clampf(delta, 0.0, MAX_STEP) if is_finite(delta) else 0.0
	if phase == Phase.WAITING:
		if not _eligible(today, memory) or memory != _memory:
			cancel()
			return
		if not ready:
			_elapsed = 0.0
			return
		_elapsed += step
		if _elapsed >= PAUSE:
			phase = Phase.OPENING
			_elapsed = 0.0
			_delegated = delegated
		return

	if phase in [Phase.OPENING, Phase.OFFER, Phase.REPLY] and not ready:
		cancel()
		return
	# A successful save sets today's memory before the reply finishes.
	if phase in [Phase.OPENING, Phase.OFFER] and (not _eligible(today, memory) or memory != _memory):
		cancel()
		return

	var before := _elapsed
	match phase:
		Phase.OPENING:
			_elapsed += step
			var at := _snore_at()
			if before < at and _elapsed >= at:
				_cue = &"snore"
			if _previous == "listen" and before < RETURN_LITTLE_AT and _elapsed >= RETURN_LITTLE_AT:
				_cue = &"little"
			if _elapsed >= _opening_time():
				phase = Phase.OFFER
				_elapsed = 0.0
		Phase.REPLY:
			_elapsed += step
			if not _roof and _previous != "listen" and before < LITTLE_AT and _elapsed >= LITTLE_AT:
				_cue = &"little"
			if _elapsed >= _reply_time():
				phase = Phase.FINISHED
				_elapsed = 0.0


## Text and choices are always present. A cue lasts for one advance only.
## Captions distinguish the two sounds without requiring audio to be enabled.
func view(captions: bool) -> Dictionary:
	var line := ""
	var first := ""
	var second := ""
	if phase == Phase.OPENING:
		if captions and _in_caption(_snore_at()):
			line = "[A tiny snore]"
		elif _previous == "listen" and captions and _in_caption(RETURN_LITTLE_AT):
			line = "[A much smaller snore]"
		elif _previous == "roof" and _elapsed < ROOF_LINE_TIME:
			line = "Briar   ·   I asked the roof. It says it’s the mouse."
		elif _previous == "listen" and _elapsed >= WAIT_LINE_AT and _elapsed < RETURN_LITTLE_AT:
			line = "Briar   ·   Remember the little snore?"
		elif _previous.is_empty() and _elapsed < KNOT_LINE_TIME:
			line = "Briar   ·   My knot’s still holding." if _delegated else "Briar   ·   Your knot’s still holding."
	elif phase == Phase.OFFER:
		first = "Blame the roof"
		second = "Listen together"
	elif phase == Phase.REPLY:
		if _roof:
			if _previous == "roof":
				line = "Briar   ·   Roof’s asleep again."
			elif _elapsed < FIRST_REPLY_LINE_TIME:
				line = "Chibi   ·   I think it’s the roof."
			else:
				line = "Briar   ·   Best let it sleep, then."
		elif _previous == "listen":
			line = "Briar   ·   It’s nicer with you here."
		elif captions and _in_caption(LITTLE_AT):
			line = "[A much smaller snore]"
		elif _elapsed >= LISTEN_LINE_AT:
			line = "Briar   ·   I stay for that second snore."
	return {"line": line, "first": first, "second": second, "cue": _cue}


func _snore_at() -> float:
	if _previous == "listen":
		return FIRST_LISTEN_AT
	return ROOF_LINE_TIME + 0.15 if _previous == "roof" else KNOT_LINE_TIME + 0.15


func _opening_time() -> float:
	var last := RETURN_LITTLE_AT if _previous == "listen" else _snore_at()
	return last + CAPTION_TIME + 0.15


func _reply_time() -> float:
	if _roof:
		return SHORT_ROOF_REPLY_TIME if _previous == "roof" else ROOF_REPLY_TIME
	return QUIET_REPLY_TIME if _previous == "listen" else LISTEN_REPLY_TIME


func _in_caption(at: float) -> bool:
	return _elapsed >= at and _elapsed < at + CAPTION_TIME


## Pure proposal. Only the host can commit it. Invalid or stale offers cannot
## produce a record, even if the caller kept a button press from an old offer.
func proposal(roof: bool, today: int, memory: Dictionary) -> Dictionary:
	if phase != Phase.OFFER or today != _visit_day or not _eligible(today, memory) or memory != _memory:
		return {}
	return {"last_day": today, "response": "roof" if roof else "listen"}


## Call only after the host successfully commits the proposal. A rejected
## commit should call cancel() instead.
func answered(roof: bool) -> void:
	if phase != Phase.OFFER:
		return
	_roof = roof
	phase = Phase.REPLY
	_elapsed = 0.0
	_cue = &""


## Interruptions and explicit closes require leaving before another approach.
func cancel() -> void:
	_clear_visit()
	_armed = false


## Most of the day is spent elsewhere. Rearm once on exit.
func leave() -> void:
	if not _armed:
		_clear_visit()
		_armed = true


func reset() -> void:
	cancel()


func _clear_visit() -> void:
	phase = Phase.OUTSIDE
	_elapsed = 0.0
	_visit_day = -1
	_previous = ""
	_memory = {}
	_delegated = false
	_roof = false
	_cue = &""


## An absent entry is the first visit. A malformed, future or same-day entry
## cannot authorize another answer. The save owner validates at its boundary too.
func _eligible(today: int, memory: Dictionary) -> bool:
	if today < 1 or today > LAST_DAY:
		return false
	if memory.is_empty():
		return true
	return memory.size() == 2 and memory.has_all(["last_day", "response"]) \
		and memory.last_day is int and memory.last_day >= 1 and memory.last_day < today \
		and memory.response is String and memory.response in ["roof", "listen"]
