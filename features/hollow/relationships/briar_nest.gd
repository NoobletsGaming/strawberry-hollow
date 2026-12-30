extends RefCounted
## Adapts the quiet visit to the live morning. The scene model owns timing,
## and the adventure owns the one durable reply. No actor or camera is moved.

const VISIT := preload("res://features/hollow/relationships/nest_visit.gd")
const GESTURE := preload("res://features/hollow/relationships/nest_gesture.gd")
const NOOK := preload("res://features/hollow/moss/nook.gd")
const BED := NOOK.BED
const OPENING := &"briar_nest_opening"
const OFFER := &"briar_nest_offer"
const REPLY := &"briar_nest_reply"

var visit := VISIT.new()
var _gesture := GESTURE.new()
var _day: Node
var _inside := false
var _delegated := false
var _offered := false
var _retry := false


func setup(day: Node) -> void:
	reset()
	_day = day
	var moss = day.route.moss
	if "idle_expression" in moss.carry._partner:
		moss.carry._partner.idle_expression = _expression
	if "sleeping_twitch" in moss.mouse:
		moss.mouse.sleeping_twitch = _twitch


# The actor controllers run before the day's prompts. Recheck live availability
# before borrowing an idle pose, even during the frame a walk starts.
func _expression() -> Dictionary:
	if visit.phase != VISIT.Phase.OPENING and visit.phase != VISIT.Phase.REPLY:
		return {}
	if not _free(false) or not _ready(_day.route.traversal.local_feet):
		return {}
	return _gesture.sample(visit)


func _twitch() -> float:
	if visit.phase != VISIT.Phase.OPENING and visit.phase != VISIT.Phase.REPLY:
		return 0.0
	return _expression().get("twitch", 0.0)


func _ours() -> bool:
	return is_instance_valid(_day) and is_instance_valid(_day.reply) \
		and _day.reply._serial in [OPENING, OFFER, REPLY]


func _clear_card() -> void:
	# A different interaction may already have taken the shared card.
	if _ours() and (_day.reply.visible or _day.armed or _offered):
		_day.armed = false
		_day.reply.clear()
	_offered = false
	_retry = false


func interrupt() -> void:
	_clear_card()
	visit.cancel()
	_inside = false
	_delegated = false


func reset() -> void:
	if is_instance_valid(_day) and is_instance_valid(_day.route.moss):
		var moss = _day.route.moss
		if is_instance_valid(moss.carry) and "idle_expression" in moss.carry._partner \
				and moss.carry._partner.idle_expression == _expression:
			moss.carry._partner.idle_expression = Callable()
		if is_instance_valid(moss.mouse) and "sleeping_twitch" in moss.mouse \
				and moss.mouse.sleeping_twitch == _twitch:
			moss.mouse.sleeping_twitch = Callable()
	_clear_card()
	visit.reset()
	_inside = false
	_delegated = false
	_day = null


func handles() -> bool:
	# The shared card clears itself before it emits its choice.
	return _offered and visit.phase == VISIT.Phase.OFFER and _ours()


## Other neighbours may yield a sound or gesture during a silent beat too.
func busy() -> bool:
	return visit.phase in [VISIT.Phase.OPENING, VISIT.Phase.OFFER, VISIT.Phase.REPLY]


func attention() -> Dictionary:
	if not busy() or not _free(false) or not _ready(_day.route.traversal.local_feet):
		return {}
	var moss = _day.route.moss
	return _gesture.listener(visit, moss.mouse.eyes.global_position,
		moss.builder.global_position + Vector3.UP * 0.666)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _nearby(feet: Vector3) -> bool:
	# Only leaving the area earns another approach. A jump in place does not.
	return _flat(feet, BED) <= 3.95


func _free(check_plan := true) -> bool:
	if not is_instance_valid(_day) or not _day._solo or not _day.awake \
			or _day.beat != &"morning" or _day.away or _day._garden_problem \
			or _day._wait != &"" or _day.cutaway > 0.002:
		return false
	var opening = _day.opening
	var path = _day.route.traversal
	var moss = _day.route.moss
	var garden = _day.garden
	var maker = _day.maker
	if not is_instance_valid(opening) or not is_instance_valid(_day._clock) \
			or not is_instance_valid(garden) or not is_instance_valid(maker) \
			or not is_instance_valid(_day.rounds):
		return false
	if opening._leaving or opening._is_paused() or opening.trip._busy \
			or opening.album._writing \
			or not garden.sim._owns() or garden.sim.pending \
			or not opening.gameplay_camera.current or not opening.adaptive_actor.player._controls_enabled \
			or opening.adaptive_actor.hud.is_world_modal() or opening.adaptive_actor.hud._console_open \
			or not path.grounded or path._busy():
		return false
	if _day.window_view.active or (is_instance_valid(_day.loom) and _day.loom.handles()) \
			or (is_instance_valid(_day.desk) and _day.desk.phase != &"") \
			or (is_instance_valid(_day.glen) and (_day.glen.busy() or _day.glen.breakfast_active() \
				or _day.glen.actions.visible)):
		return false
	if maker.active or maker.phase != &"" or maker._held != 0 or maker.card.visible or maker.invited \
			or maker.workshop.carrying() or garden.sim.nursery.active() \
			or _day.rounds.active or _day.rounds.watching or _day.rounds.armed \
			or garden.watching or garden.hands.active or garden.tending.phase != &"" \
			or garden.armed or garden.site >= 0 or garden.choices.visible:
		return false
	if moss._locked or moss._visit >= 0.0 or moss.armed or moss.reply.visible \
			or _day.route.council.commons.phase != &"":
		return false
	if (_day.armed or _day.reply.visible) and not _ours():
		return false
	var story = _day.route.story
	if is_instance_valid(story.talk) and story.talk.visible:
		return false
	# Read the plan on prompt and acceptance. Idle pose samples still check
	# both live radii and the hand before the next prompt update.
	if check_plan:
		var plan: Dictionary = maker.workshop.state()
		if plan.is_empty() or maker._where(plan) != &"" \
				or (plan.supplied and plan.delegated and not plan.complete):
			return false
	return true


func _ready(feet: Vector3) -> bool:
	var path = _day.route.traversal
	var moss = _day.route.moss
	var hand = _day.maker.hand
	if not moss.completed or moss.beat != &"rest" or moss.spent != 2 or moss.seams != 2 \
			or not is_instance_valid(hand) or not hand.available() or hand.away or hand.testing \
			or not is_instance_valid(hand.actor) or hand.actor != moss.builder \
			or not hand.actor.is_visible_in_tree() or not is_instance_valid(moss.mouse) \
			or not moss.mouse.is_visible_in_tree():
		return false
	var mouse: Vector3 = path.to_local(moss.mouse.global_position)
	var briar: Vector3 = path.to_local(hand.actor.global_position)
	var bed_gap := _flat(feet, BED)
	var briar_gap := _flat(feet, briar)
	# Keep the ordinary mouse and teacher choices reachable from every side.
	if mouse.distance_to(NOOK.PILLOW) > 0.18 or absf(feet.y - BED.y) > 0.40 or feet.z < BED.z + 0.20 \
			or bed_gap <= 1.85 or bed_gap > 3.55 or briar_gap <= 1.47 or briar_gap > 3.60:
		return false
	var opening = _day.opening
	if opening._is_moving():
		return false
	var camera: Camera3D = opening.gameplay_camera
	var gaze: Vector3 = Vector3.FORWARD.rotated(Vector3.UP, opening.adaptive_actor.player._display_yaw)
	var forward: Vector3 = -opening.runner.global_basis.z.normalized()
	var toward: Vector3 = path.global_basis * feet.direction_to(BED)
	# A glance from the side is welcome. Do not speak behind Chibi's back
	# simply because she orbited the camera while facing away.
	return forward.dot(toward) > 0.14 and gaze.dot(toward) > 0.58 \
		and camera.is_position_in_frustum(moss.mouse.eyes.global_position) \
		and camera.is_position_in_frustum(hand.actor.global_position + Vector3.UP * 0.62)


func _today() -> int:
	return _day._clock.day


func prompt(delta: float) -> bool:
	if not is_instance_valid(_day) or not is_instance_valid(_day.route) \
			or not is_instance_valid(_day.route.traversal):
		return false
	var feet: Vector3 = _day.route.traversal.local_feet
	if not _nearby(feet):
		if _inside:
			_clear_card()
			_inside = false
			_delegated = false
		visit.leave()
		return false
	if not _free():
		# Passing the teacher or the mouse on the way in should not cost
		# an invitation. Once the visit begins it yields without resuming.
		if visit.phase == VISIT.Phase.WAITING:
			visit.advance(delta, true, false, _today(), _day.opening.trip.briar_nest(), _delegated)
		elif visit.phase != VISIT.Phase.OUTSIDE:
			interrupt()
		return false
	var today := _today()
	if today < 1:
		interrupt()
		return false
	var trip = _day.opening.trip
	if not _inside:
		_inside = true
		_delegated = bool(trip.read().get("delegated", false))
	var memory: Dictionary = trip.briar_nest()
	visit.advance(delta, true, _ready(feet), today, memory, _delegated)
	return _present(delta)


func _present(delta: float) -> bool:
	var identity: StringName
	match visit.phase:
		VISIT.Phase.OPENING: identity = OPENING
		VISIT.Phase.OFFER: identity = OFFER
		VISIT.Phase.REPLY: identity = REPLY
		_:
			_clear_card()
			return false
	var view: Dictionary = visit.view(bool(_day.route.story._saved_cc))
	if _retry and visit.phase == VISIT.Phase.OFFER:
		view.line = "Couldn’t save that answer. Try again or walk on."
	var cue: StringName = view.get("cue", &"")
	if cue == &"snore":
		_day.route.voice.play(&"reed", 0.56, -23.0)
	elif cue == &"little":
		_day.route.voice.play(&"reed", 0.94, -28.0)
	# The thought ribbon ordinarily returns when the card is hidden. Keep
	# the empty, input-free layer up across a breath so the ribbon doesn't
	# flash between the two speakers, even with sound captions turned off.
	var card = _day.reply
	if view.line.is_empty() and visit.phase != VISIT.Phase.OFFER:
		if card._serial != identity or not card.message.is_empty() or not card.visible:
			card.ask(delta, identity, "", "", "")
			card.show()
			card._paper.queue_redraw()
	else:
		card.ask(delta, identity, view.first, view.second, view.line)
	_offered = visit.phase == VISIT.Phase.OFFER
	_day.armed = _offered and _day.reply.armed
	# Own quiet gaps too, while leaving the player's controls alone.
	return true


func answer(roof: bool) -> void:
	if not handles():
		return
	if not _free() or not _ready(_day.route.traversal.local_feet):
		interrupt()
		return
	var trip = _day.opening.trip
	var proposal: Dictionary = visit.proposal(roof, _today(), trip.briar_nest())
	if proposal.is_empty():
		interrupt()
		return
	if not trip.remember_briar_nest(proposal):
		# A stale choice is gone. A failed write with the same valid offer
		# can be retried by hand. Never repeat a press or play an unsaved reply.
		if not trip.problem.is_empty() and _free() and _ready(_day.route.traversal.local_feet) \
				and not visit.proposal(roof, _today(), trip.briar_nest()).is_empty():
			_retry = true
			_present(0.0)
		else:
			interrupt()
		return
	_offered = false
	_retry = false
	visit.answered(roof)
	_present(0.0)
