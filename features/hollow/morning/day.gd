extends Node3D
## Pick up the thread after the first piece of shared work. The path is
## continuous and sleep is an invitation. Only a waking starts world time.
const COTTAGE := preload("res://features/hollow/home/cottage.gd")
const WINDOW_VIEW := preload("res://features/hollow/home/window_view.gd")
const WEATHER := preload("res://features/hollow/morning/canopy_weather.gd")
const LIGHT := preload("res://features/hollow/morning/lamplight.gd")
const BED := preload("res://features/hollow/morning/bedtime.gd")
const CAMERA := preload("res://features/hollow/morning/doorway.gd")
const CARD := preload("res://features/hollow/moss/choices.gd")
const GLADE := preload("res://features/hollow/meadow/glade.gd")
const NOTES := preload("res://features/hollow/journal/observations.gd")
const NEST := preload("res://features/hollow/relationships/briar_nest.gd")
const DOOR := Vector3(27.0,2.2,-40.0)
const SETTLED := [&"twig", &"moss", &"carry", &"help", &"weave", &"rest"]
const DURATIONS := {&"reveal": 6.5, &"down": 4.5, &"dream": 3.0, &"up": 3.0}
signal woke

var route: Node
var opening: Node
var house: COTTAGE
var window_view := WINDOW_VIEW.new()
var reply: CARD
var light: LIGHT
var lens: CAMERA
var garden: GLADE
var glen: Node3D
var immersion: Node3D
var loom: Node3D
var _free_hands := false
var rounds: Node3D
var maker: Node3D
var briar_nest: NEST
var notebook: NOTES
var desk: Node3D
var chart := preload("res://features/hollow/journal/path_home.gd").new()
var away := false
var _in_background := false
var _no_focus := false
var _garden_problem := false
var bed := BED.new()
var beat := &"idle"
var elapsed := 0.0
var armed := false
var awake := false
var cutaway := 0.0
var _later := false
var _defer_time := 0.0
var _wait := &""
var _at_rest := 0.0
var _at_dusk := 10.5
var _bedtime := 19.0
var _clock: Node
var _solo := false
var _practice_minutes := 1050.0

# Never earn a page for time spent in another app. A brief glance is
# a new choice when the player comes back. Keep the last saved sketch.
func _notification(event: int) -> void:
	if briar_nest and event in [NOTIFICATION_PAUSED, NOTIFICATION_WM_GO_BACK_REQUEST,
			NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		briar_nest.interrupt()
	match event:
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT:
			_no_focus = true
		NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_WM_WINDOW_FOCUS_IN:
			_no_focus = false
		NOTIFICATION_APPLICATION_PAUSED:
			_in_background = true
		NOTIFICATION_APPLICATION_RESUMED:
			_in_background = false
		NOTIFICATION_WM_CLOSE_REQUEST:
			# The last idle frame can run after the final physics tick.
			# Retire only this morning's level. Normal saves still run.
			if _solo and awake and beat == &"morning" and is_inside_tree() and is_instance_valid(opening) \
					and get_tree().auto_accept_quit and get_tree().current_scene == opening \
					and opening.trip._owns_slot():
				_set_time(false)
			return
		NOTIFICATION_WM_GO_BACK_REQUEST:
			if is_instance_valid(loom) and loom.active():
				loom.interrupt()
				return
			if is_instance_valid(window_view) and window_view.active:
				window_view.close()
				return
			if is_instance_valid(desk) and desk.phase != &"":
				desk.interrupted()
				return
			if is_instance_valid(garden) and garden.watching:
				# Let the HUD finish consuming any duplicate native Back input.
				garden._step_back.call_deferred()
			return
		_:
			return
	away = _no_focus or _in_background
	if away:
		if is_instance_valid(loom):
			loom.interrupt()
		if is_instance_valid(window_view):
			window_view.close()
		if is_instance_valid(desk):
			desk.interrupted()
		if notebook:
			notebook.interrupted()
		if is_instance_valid(garden) and garden.watching:
			garden._step_back()


func setup(journey: Node) -> void:
	route = journey
	opening = route.opening
	add_child(window_view)
	_clock = get_node_or_null("/root/WorldClock")
	_solo = opening.trip.enabled
	reply = CARD.new()
	reply.name = "OneMoreMinute"
	add_child(reply)
	reply.setup(opening, route.story._mode)
	reply.chose.connect(_answer)
	lens = CAMERA.new()
	add_child(lens)
	lens.setup(self)
	route.moss.changed.connect(_changed)
	route.council.promised.connect(_promised)

func _promised() -> void:
	if beat == &"trail":
		route.traversal.open_bend()
		_commit(&"promise")

func _changed() -> void:
	var state: StringName = route.moss.beat
	if state not in SETTLED:
		return
	if state == &"rest":
		_prepare()
		_enter(&"trail")
	_commit(state)

func _prepare() -> void:
	if house != null:
		return
	# Build at dusk. Nell opens the way after the council meets again.
	if route.council.returned:
		route.traversal.open_bend()
	light = LIGHT.new()
	add_child(light)
	light.setup(opening)
	house = COTTAGE.new()
	house.name = "ChibisRoom"
	house.position = DOOR
	add_child(house)
	house.setup()
	if not _garden_problem and not loom:
		var work := preload("res://features/hollow/workshop/lesson.gd").new()
		work.name = "HazelLoom"
		add_child(work)
		if work.setup(self):
			loom = work
		else:
			work.queue_free()
			_garden_problem = true
	bed.prepare_photo(self, _solo and opening.trip.read().get("stage") == "morning")
	opening.adaptive_actor.player.camera_arm.add_excluded_object(house.walls.get_rid())

func _commit(stage: StringName) -> void:
	if _solo and not opening.trip.commit(route,stage):
		_wait = stage
		route.moss._lock(true)
		route.moss.reply.clear()
		reply.clear()

func _set_time(run: bool) -> void:
	var group := &"world_time_level"
	if _solo and run and not opening.is_in_group(group):
		opening.add_to_group(group)
	elif not run and opening.is_in_group(group):
		opening.remove_from_group(group)

func _hour() -> float:
	if _solo:
		return _clock.time_of_day
	return fposmod(_practice_minutes / 60.0, 24.0)

func weather() -> Dictionary:
	# Reflect the real day even when the clock jumps to supper or morning.
	# The scripted dream and a view through the bedroom window stay dry.
	var minutes:float = _clock.world_minutes if _solo and is_instance_valid(_clock) else _practice_minutes
	var outside:=awake and beat==&"morning" and not away and cutaway<.01 and not window_view.active
	return WEATHER.read(minutes if awake else 0.,outside)

func _at_pillow() -> bool:
	if not awake and not route.council.acting.goodnight_done:
		return false
	if maker and maker.phase != &"":
		return false
	if garden and garden.tending and garden.tending.phase != &"":
		return false
	var local := house.to_local(opening.runner.global_position)
	var difference := local - house.bedside.position
	return absf(difference.y) < 0.34 and local.z < -1.20 and local.x < 0.55 \
		and Vector2(difference.x, difference.z).length() < 1.08 and route.traversal.grounded

func _enter(next: StringName) -> void:
	if briar_nest:
		briar_nest.interrupt()
	beat = next
	elapsed = 0.0
	armed = false
	reply.clear()
	light.enter(beat)
	match beat:
		&"reveal":
			_at_dusk = lerpf(10.5,18.96,smoothstep(0.0,14.0,_at_rest))
			route.moss._lock(true)
			route.moss.reply.clear()
			lens.open()
		&"home":
			route.moss._lock(false)
			lens.release()
			_commit(beat)
		&"down":
			route.traversal.retry_enabled = false
			_bedtime = _hour() if awake else 19.0
			_set_time(false)
			bed.begin(self)
		&"morning":
			awake = true
			_later = true
			bed.release(route, true)
			route.traversal.retry_enabled = true
			_set_time(true)
			_meadow()
			woke.emit()

func _next() -> void:
	match beat:
		&"reveal": _enter(&"home")
		&"down":
			if _sleep():
				_enter(&"dream")
		&"dream": _enter(&"up")
		&"up": _enter(&"morning")

func _sleep() -> bool:
	if _solo:
		if not opening.trip.sleep_to_morning(awake):
			_wait = &"wake"
			reply.clear()
			return false
		_clock.reset_presentation_overrides()
	else:
		_practice_minutes = (floorf(_practice_minutes / 1440.0) + 1.0) * 1440.0 + 420.0
	return true

func _answer(yes: bool) -> void:
	if not armed or opening._is_paused():
		return
	armed = false
	reply.clear()
	if window_view.active:
		window_view.close()
		return
	if _wait != &"":
		if not yes:
			return
		var stage := _wait
		_wait = &""
		if stage == &"wake":
			if _sleep():
				_enter(&"dream")
		else:
			_commit(stage)
			if _wait == &"":
				route.moss._lock(false)
		return
	if _garden_problem:
		if yes:
			_meadow()
		return
	if is_instance_valid(loom) and loom.handles():
		loom.answer(yes)
		return
	if is_instance_valid(desk) and desk.phase != &"":
		desk.answer(yes)
		return
	if briar_nest and briar_nest.handles():
		briar_nest.answer(yes)
		return
	if yes and not _at_pillow() and window_view.available(self):
		window_view.begin(self)
		return
	if beat not in [&"home", &"morning"] or not _at_pillow():
		return
	if yes:
		# Never skip over a pending real water command. Time keeps ticking
		# until it settles and a fresh press can start the night.
		if garden and not garden.sim.flush():
			_defer_time = 1.7
			return
		_enter(&"down")
	else:
		_later = true
		_defer_time = 1.7

func restore(record: Dictionary) -> void:
	if not route.moss.completed:
		return
	_prepare()
	_at_rest = 17.0
	match StringName(record.stage):
		&"rest":
			beat = &"trail"
			elapsed = 5.3
		&"promise":
			beat = &"trail"
			elapsed = 0.15
			route.traversal.at_mark(Vector3(1.88,2.24,-32.75))
		&"home":
			beat = &"home"
			route.traversal.at_mark(Vector3(26.94,2.24,-37.33),0.0)
		&"morning":
			awake = true
			beat = &"morning"
			_later = true
			_clock.reset_presentation_overrides()
			at_bedside()
			cutaway = 1.0
			_set_time(true)
			_meadow(true)
	elapsed = 9.1 if beat != &"trail" else elapsed
	light.enter(&"quiet")
	var sun := light.set_hour(_hour() if awake else 18.96,cutaway,weather())
	house.advance(0.0,cutaway,sun,_sky())
	lens.frame(0.0,route.traversal.local_feet)

func _meadow(restored := false) -> void:
	if not _solo:
		return
	_garden_problem = false
	if garden:
		garden.after_sleep()
	else:
		var ready := GLADE.new()
		ready.name = "SunlitBank"
		add_child(ready)
		if not ready.setup(self):
			# Leave any unsafe or unrecognised simulation alone.
			ready.queue_free()
			_garden_problem = true
			return
		garden = ready
	_neighbours(restored)
	if not _garden_problem:
		if glen:
			glen.after_sleep()
		else:
			var nook := preload("res://features/hollow/glen/glen.gd").new()
			add_child(nook)
			if nook.setup(self):
				glen = nook
				if is_instance_valid(route.garden.hills) and route.garden.hills.ready_to_show:
					glen.use_shared_sky(true)
			else:
				nook.queue_free()
	if not _garden_problem:
		if immersion:
			immersion.after_sleep()
		else:
			immersion = preload("res://features/hollow/immersion/immersion.gd").new()
			add_child(immersion)
			immersion.setup(self)
	if not _garden_problem and not notebook:
		notebook = NOTES.new()
		_bind_book()
		desk = preload("res://features/hollow/neighbours/writing_desk.gd").new()
		desk.name = "WritingDesk"
		house.add_child(desk)
		desk.setup(self)

func _bind_book() -> void:
	# A saved flower can be checked only once the garden and clock
	# agree. If they mounted on opposite sides of a minute, leave the
	# journal unbound until its own validation succeeds. Never advance
	# time here or put a new page in place of the saved one.
	if notebook._active or beat != &"morning" or not _solo or _garden_problem:
		return
	notebook.open(self)
	if notebook._active:
		chart.open(self)


func _neighbours(restored := false) -> void:
	if rounds:
		return
	var visit = preload("res://features/hollow/rounds/round_view.gd").new()
	visit.name = "RoundTheVillage"
	add_child(visit)
	if not visit.setup(self,restored):
		visit.queue_free()
		_garden_problem = true
		return
	rounds = visit
	maker = preload("res://features/hollow/making/woodwork.gd").new()
	maker.name = "HandsAndHazel"
	add_child(maker)
	maker.setup(self,restored)
	briar_nest = NEST.new()
	briar_nest.setup(self)

func at_bedside() -> void:
	# Her feet face the way out. Keep the indoor view facing the window
	# so the transition never spins the child or reverses the controls.
	var mark := to_local(house.bedside.global_position) + Vector3.UP * 0.036
	route.traversal.at_mark(mark, PI)
	var player: ChibiPlayer = opening.adaptive_actor.player
	player.orient_camera_to(Transform3D(Basis.IDENTITY,player.chibi.global_position))
	player.refresh_camera_target()

func visit(feet: Vector3) -> Dictionary:
	# A familiar bobbing silhouette rounds the corner. She needs a little
	# time to cross the glade too. When Chibi lingers, wait on the leaf.
	var start := Vector3(-1.83,2.62,-33.10)
	var corner := Vector3(22.87,3.06,-31.83)
	var step := Vector3(28.31,3.12,-39.36)
	var focus := feet + Vector3.UP * 0.93
	var point := step
	var wave := 0.0
	match beat:
		&"trail":
			var u := smoothstep(0.10, 5.93, _at_rest)
			point = start.lerp(corner,u)
			point.y += 2.38 * sin(u * PI)
			point.z += 1.42 * sin(u * PI)
			wave = 0.73 * maxf(0.0,sin((elapsed - 6.0) * 3.2))
		&"reveal":
			var u := smoothstep(0.0, 2.95, elapsed)
			point = corner.lerp(step,u)
			point.y += 1.68 * sin(u * PI)
			point.x += sin(u * PI)
			wave = smoothstep(4.20,5.05,elapsed) - smoothstep(5.05,6.5,elapsed)
		&"home":
			# Keep the door free. Wait at the curtain when Chibi looks back.
			var side := smoothstep(3.8,8.7,elapsed)
			var pause := smoothstep(0.72,1.51,-feet.z-40.0)
			var answer := 1.7-clampf(_defer_time,0.0,1.7)
			var dip := smoothstep(0.06,0.47,answer)*(1.0-smoothstep(0.53,0.94,answer))
			point.x += lerpf(1.30*side,0.025,pause)
			point.z -= 0.23*pause
			point.y -= pause*(0.38+0.105*dip)
			wave = pause*0.67*smoothstep(0.49,0.82,answer)*(1.0-smoothstep(0.92,1.59,answer))
		&"morning":
			var wait := Vector3(29.15,3.02,-37.24)
			wait = wait.lerp(Vector3(27.78,3.14,-39.6),smoothstep(27.0,28.48,feet.x))
			var u := smoothstep(1.2,4.8,elapsed)
			point = step.lerp(wait, u)
			point.y += 0.48 * sin(u * PI)
			wave = 0.79 * (smoothstep(1.0,1.7,elapsed) - smoothstep(1.7,2.6,elapsed))
		_:
			point.x += 2.55
			focus = Vector3(30.1,2.4,-37.68)
	point.y += sin(opening.elapsed * 2.8) * 0.073
	return {"point": point, "look": focus, "wave": wave}

func _sky() -> float:
	match beat:
		&"trail": return lerpf(10.5, 18.96, smoothstep(0.0,14.0,_at_rest))
		&"reveal": return lerpf(_at_dusk, 19.0, smoothstep(0.0,3.0,elapsed))
		&"home": return 19.0
		&"down":
			# Control of the real clock waits until the held pose.
			var night := 21.6 if _bedtime < 21.6 else 23.95
			return lerpf(_bedtime, night, smoothstep(0.2,4.2,elapsed))
		&"dream": return lerpf(3.5,7.0,smoothstep(0.75,3.0,elapsed))
	return _hour()

func _dialogue(delta: float, feet: Vector3) -> void:
	if window_view.active:
		reply.ask(delta,&"window_back","","Look away",window_view.line)
		armed = reply.armed
		return
	var one := ""
	var two := ""
	var line := ""
	var t := elapsed
	match beat:
		&"trail":
			match route.council.return_phase:
				&"leave":
					if t > 1.9 and t < 6.50:
						line = "Briar   \u00b7   Walk back to the Tree with me?"
				&"gather_wait":
					if fposmod(t,16.0) < 4.0 and feet.x > 3.2:
						line = "I should go back past the moss. Pip is waiting at the Tree."
				&"done":
					if feet.x > 4.85 and feet.x < 20.8 and fposmod(t,20.0) < 4.15 \
							and (not is_instance_valid(route.moss) or route.moss._visit < 0.0) \
							and (not is_instance_valid(route.council.commons) or route.council.commons.phase == &""):
						line = "Nell   \u00b7   Past the little nest, then round the bend."
		&"reveal":
			if t > 0.48 and t < 3.68:
				line = "Nell   \u00b7   Here we are. The guest room is yours."
			elif t > 4.02 and t < 6.19:
				line = "Chibi   \u00b7   All of it?"
		&"home", &"morning":
			if not _at_pillow():
				if house.to_local(opening.runner.global_position).distance_to(house.bedside.position) > 1.42:
					_later = false
			elif not _later:
				one = "Sleep till dawn"
				two = "Stay up"
			if one == "" and window_view.available(self):
				one = "Look out"
				line = "The little grove beyond the window."
			if notebook and beat == &"morning":
				line = notebook.bedside_line()
			if _defer_time > 0.0:
				_defer_time -= delta
				line = "The bed can wait." if _later else "One last drop of water…"
			elif route.story._saved_cc and beat == &"morning" and t > 0.39 and t < 3.83:
				line = "Three notes outside the window."
		&"down":
			if route.story._saved_cc and bed.sleep_time(t) > 2.46 and bed.sleep_time(t) < 4.44:
				line = "A small sigh. The quilt rustles."
		&"up":
			if route.story._saved_cc and t > 0.48:
				line = "Two familiar notes. A third, higher one."
	reply.ask(delta,beat,one,two,line)
	armed = reply.armed and (one != "" or two != "")

func advance(delta: float) -> void:
	if _wait != &"":
		route.moss.reply.clear()
		reply.ask(delta,&"retry","Try again","","Couldn’t save your place. Your last save is safe.")
		armed = reply.armed
		return
	if beat == &"idle":
		return
	elapsed += delta
	_at_rest += delta
	var feet: Vector3 = route.traversal.local_feet
	if beat == &"trail" and route.council.returned:
		if not route.traversal.bend_open:
			route.traversal.open_bend()
		if feet.x >= 24.26 and route.traversal.grounded:
			_enter(&"reveal")
	var duration := float(DURATIONS.get(beat,0.0))
	if beat == &"down":
		duration += bed._look_time
	if duration > 0.0 and elapsed + 0.00001 >= duration:
		var carry := maxf(0.0,elapsed - duration)
		_next()
		if _wait != &"":
			return
		elapsed += carry
	if not _solo and beat == &"morning":
		_practice_minutes += delta * 1.50
	if beat != &"trail" and route.moss.reply.visible:
		route.moss.reply.clear()
	if beat in [&"down",&"dream",&"up"]:
		bed.act(delta, beat, elapsed)
	var hour := _sky()
	var sky:=weather()
	if is_instance_valid(route.garden.hills): route.garden.hills.set_hour(hour,sky)
	if is_instance_valid(route.garden._terraces): route.garden._terraces.set_breeze(sky.breeze)
	if is_instance_valid(route.garden._oak): route.garden._oak.set_hour(hour)
	var sun := light.set_hour(hour,cutaway,sky)
	light.play(elapsed)
	lens.frame(delta,feet)
	house.advance(delta,cutaway,sun,_sky())
	window_view.advance(delta)
	if _garden_problem and beat == &"morning":
		reply.ask(delta,&"garden_retry","Try again","","Couldn’t open this garden safely.")
		armed = reply.armed
		return
	if notebook:
		# Only retry the outstanding first bind. reset() clears the
		# owner, so leaving a different adventure cannot reclaim the HUD.
		if not notebook._active and notebook._day == self and not away and garden.sim._owns():
			_bind_book()
		notebook.advance(delta)
	# The window and the paper on the desk share a small area of floor.
	# A paper offer has no committed work. Let the window take priority
	# when Chibi steps up to it, while preserving a print in progress.
	if is_instance_valid(desk) and desk.phase == &"offer" and beat in [&"home", &"morning"] \
			and WINDOW_VIEW.near(house.to_local(opening.runner.global_position)):
		desk.interrupted()
	# Existing activities have first refusal. The visit borrows the same
	# two leaves only when nothing else is asking for the player's hands.
	var occupied: bool = loom and loom.prompt(delta)
	var by_window: bool = not occupied and (window_view.active or window_view.available(self))
	if not occupied and not by_window and desk:
		occupied = desk.ask(delta)
	if (occupied or by_window) and briar_nest:
		briar_nest.interrupt()
	if not occupied and (by_window or not briar_nest or not briar_nest.prompt(delta)):
		_dialogue(delta,feet)
	if maker:
		maker.advance(delta)
	if garden:
		garden.advance(delta)
	if rounds:
		rounds.advance(delta)
	if desk:
		desk.frame(delta)
	if glen:
		# Keep the same bag across the gate. A story action, lending
		# someone a hand or going through the door needs the palms back.
		var walking: bool = awake and beat == &"morning" and not away and cutaway <= .002 \
			and not window_view.active and not opening._is_paused() and opening.gameplay_camera.current \
			and opening.adaptive_actor.player._controls_enabled and not route.traversal._busy() \
			and not garden.watching and not garden.hands.active and garden.tending.phase == &"" \
			and (not maker or not maker.active) and (not rounds or not rounds.watching) \
			and (not desk or desk.phase == &"") and route.moss._visit < 0.
		if walking != _free_hands:
			glen.set_wearable_window(walking)
			_free_hands = walking
		glen.advance(delta)
	if immersion:
		immersion.advance(delta)
	chart.refresh()

func reset() -> void:
	_free_hands = false
	if briar_nest:
		briar_nest.reset()
		briar_nest = null
	if immersion:
		immersion.reset()
		immersion = null
	if loom:
		loom.reset()
		loom = null
	window_view.close()
	if glen:
		glen.reset()
		glen = null
	if desk:
		desk.reset()
		desk = null
	chart.reset()
	if maker:
		maker.reset()
		maker = null
	if notebook:
		notebook.reset()
		notebook = null
	if rounds:
		rounds.reset()
		rounds = null
	if garden:
		garden.reset()
	_set_time(false)
	bed.release(route, false)
	lens.reset()
	if house:
		opening.adaptive_actor.player.camera_arm.remove_excluded_object(house.walls.get_rid())
		house.reset()
		light.reset()
	reply.clear()
	beat = &"idle"
