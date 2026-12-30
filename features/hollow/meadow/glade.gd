extends Node3D
## Walk from the cottage into a pocket of sunshine. Interactions attach to
## objects here, never to an arbitrary point on the ground or on the Tree.
const PLOT := preload("res://features/hollow/meadow/sites.gd")
const GARDEN := preload("res://features/hollow/meadow/meadow_sim.gd")
const HANDS := preload("res://features/hollow/meadow/gardener.gd")
const BEE := preload("res://features/hollow/meadow/bee.gd")
const FLOWER := preload("res://features/hollow/flowers/flower_view.gd")
const AIM := preload("res://features/hollow/meadow/focus/aim.gd")
const CUE := preload("res://features/hollow/meadow/focus/cue.gd")
const LEAVES := preload("res://features/hollow/moss/choices.gd")
const PACKET := preload("res://features/hollow/nursery/packet.gd")
const SAMPLES := ["Rose  ·  Two freckles", "Honey  ·  Amber rays", "Lilac  ·  Cream stars"]
const SEEDS := ["Rose", "Honey", "Lilac"]
const BUD := ["A flash of pink.", "A streak of amber.", "A hint of lilac."]
const FIRST_MARKS := ["Rose  ·  Two little freckles.", "Honey  ·  An amber stripe.", "Lilac  ·  Cream speckles."]
const WILD := 3
const STUMP := 4
const CREEK := 5
const SHELF := preload("res://features/hollow/creek/shelf.gd")
var creek: SHELF
const TENDING := preload("res://features/hollow/nursery/tending.gd")
var tending: TENDING
const REACH := 1.32

var _layout := preload("res://features/hollow/nursery/positions.gd").new()
var sim: GARDEN
var terrain: PLOT
var hands: HANDS
var guest: BEE
var flowers := {}
var route: Node
var choices: LEAVES
var site := -1
var armed := false
var watching := false
var _wake: Node
var _condition := {}
var _plants := [{},{},{}]
var _action := &""
var _job := -1
var _packet: PACKET
var _selected := 0
var _sowing := 0
var _after := ""
var _until := 0.0
var _visit := 0.0
var _frame := Transform3D.IDENTITY
var _view := 0.0
var _old_near := 0.04
var _heading := Vector3.ZERO
var _shared := 0.0
var _tremble := -1.0
var _rustle := 0.21
var _found_pods := false
# Cleared before every prompt pass. The water round reads them afterwards.
var pods_in_view := false
var pip_in_view := false
var _saved := Transform3D.IDENTITY
var _from := Transform3D.IDENTITY
var _facing := Transform3D.IDENTITY
var _home: Node
var _opening: Node
var _looked := -1
var _focus_cue: CUE

func setup(day: Node) -> bool:
	_wake = day
	route = day.route
	_opening = route.opening
	_home = day.house
	sim = GARDEN.new()
	sim.name = "BelowGround"
	add_child(sim)
	if not sim.bind_world_session(_opening.world_session):
		return false
	terrain = PLOT.new()
	terrain.name = "PollenAndReeds"
	add_child(terrain)
	terrain.setup()
	_focus_cue = CUE.new()
	_focus_cue.name = "FlowerFocus"
	add_child(_focus_cue)
	_opening.adaptive_actor.player.camera_arm.add_excluded_object(terrain.stump.get_rid())
	hands = HANDS.new()
	hands.name = "Gardening"
	add_child(hands)
	hands.setup(route)
	guest = BEE.new()
	guest.name = "GoldDust"
	add_child(guest)
	guest.setup(terrain)
	guest.hide()
	choices = LEAVES.new()
	choices.name = "WithinReach"
	add_child(choices)
	choices.setup(_opening,route.story._mode)
	choices.chose.connect(_answer)
	creek = SHELF.new()
	creek.name = "CreekPath"
	add_child(creek)
	creek.setup(self)
	sim.changed.connect(_refresh)
	_refresh()
	tending = TENDING.new()
	tending.name = "CarryHome"
	add_child(tending)
	tending.setup(self)
	_space(0.0,route.traversal.local_feet)
	return true

func _refresh() -> void:
	_condition = sim.state()
	if creek:
		creek.refresh()
	for i in PLOT.PLACES.size():
		var record := sim.flower(i)
		_plants[i] = record
		terrain.dark[i].visible = not record.is_empty() and (record.moisture > FLOWER.DARK_SOIL or record.watering)
		if record.is_empty():
			if flowers.has(i):
				flowers[i].queue_free()
				flowers.erase(i)
			continue
		var bloom := flowers.get(i) as FLOWER
		if not bloom:
			bloom = FLOWER.new()
			bloom.name = "Sorrel%d" % (i+1)
			bloom.position = terrain.pots[i].position + Vector3.UP * PLOT.DIRT
			add_child(bloom)
			bloom.setup(record.id,FLOWER.MEADOW,record.petal)
			flowers[i] = bloom
		bloom.sync(record.stage,record.progress,record.moisture)
	refresh_layout(_layout.carried_id)

# Pass the flower's entity ID once at lift. Release with no argument.
# A changed signal during either gesture still updates the plant itself.
func refresh_layout(carried_id: int = 0) -> Dictionary:
	return _layout.sync(self,carried_id)

func _space(delta: float, feet: Vector3) -> void:
	var roots := to_global(feet)
	var crown: Array[Vector3] = []
	for i: int in flowers:
		var bloom: FLOWER = flowers[i]
		var held: bool = _plants[i].id == _layout.carried_id
		var sleeve := tending.motion.clear_cheek(bloom) if tending and tending.motion.active else Vector3.ZERO
		bloom.advance(delta,Vector3.INF if held else roots,sleeve)
		if not held and _plants[i].stage == 2:
			crown.append(to_local(bloom.crown_global()))
	var progress := 1.0
	if hands.active and hands.mode == &"build":
		progress = clampf((hands.progress - 0.43) / 0.57,0.0,1.0)
	terrain.advance(delta,_condition,progress)
	if creek:
		creek.frame(delta,feet)
	if _tremble >= 0.0:
		_tremble += delta
		terrain.tufts.rotation.z += _rustle*sin(18.0*_tremble)*exp(-3.4*_tremble)
		if _tremble > 1.12:
			_tremble = -1.0
	if _condition.resident:
		guest.advance(delta,_wake._sky(),feet,crown)

func first_seeds() -> bool:
	return not _found_pods and _condition.ready and _condition.seeds == 0 and flowers.is_empty()


func near_pods() -> bool:
	return route.traversal.local_feet.distance_to(PLOT.GATHER) < 4.15


func brush_pods(at := Vector3.INF) -> bool:
	# A late breeze is quieter and doesn't pretend Pip came back.
	if not pods_in_view or not near_pods() or not first_seeds() or _tremble >= 0.0 or hands.active or watching:
		return false
	if at.is_finite() and (not pip_in_view or at.distance_to(PLOT.GATHER) > 1.03):
		return false
	_rustle = 0.21 if at.is_finite() else 0.135
	_tremble = 0.0
	route.sounds.cue(&"leaf",1.17 if at.is_finite() else 1.08)
	return true


func _in_frame(lens: Camera3D, point: Vector3) -> bool:
	return lens.is_position_in_frustum(point) \
		and get_viewport().get_visible_rect().grow(-32.0).has_point(lens.unproject_position(point))


func _pointing() -> bool:
	if not _wake.rounds or not first_seeds() or not route.traversal.grounded or not near_pods():
		return false
	var neighbours = _wake.rounds.neighbours
	if not neighbours.seed_pending and not neighbours.show_pods:
		return false
	var lens := get_viewport().get_camera_3d()
	if not lens or lens != _opening.gameplay_camera or not terrain.tufts.is_visible_in_tree():
		return false
	# The cottage cutaway and the nearby dipper can both frame Pip alone.
	# Wait until Chibi can actually see the heads of the full sheaf too.
	pods_in_view = _in_frame(lens,terrain.tufts.to_global(Vector3(0.075,0.72,0)))
	var friend: Node3D = neighbours.pip
	pip_in_view = pods_in_view and neighbours.show_pods and friend.is_visible_in_tree() \
		and _in_frame(lens,friend.global_position+Vector3.UP*0.50)
	return pip_in_view


func after_sleep() -> void:
	_found_pods = true
	_tremble = -1.0
	if sim.enabled:
		sim.sync()
		_refresh()
		_space(0.0,route.traversal.local_feet)

func _position(which: int) -> Vector3:
	if which == CREEK:
		return SHELF.BANK.BED
	if which == WILD:
		return PLOT.GATHER
	if which == STUMP:
		return terrain.reed_bank.position
	return terrain.pots[which].position

func _nearest(feet: Vector3) -> int:
	if feet.x < 4.3 and creek and creek.can_stand(feet):
		return CREEK
	if not route.traversal.grounded or feet.x < 23.85 or absf(feet.y-PLOT.SHELTER.y) > 0.12:
		return -1
	var best := REACH
	var found := -1
	for i in 5:
		var gap := _position(i).distance_to(feet)
		if gap < best:
			best = gap
			found = i
	if _wake.rounds and _wake.rounds.visits.spot(feet, best) != &"":
		return -1
	return found

## The camera may choose between overlapping flower crowns. Everything else
## keeps the original distance-based interaction, including unplanted soil.
func _aimed_flower(feet: Vector3) -> int:
	if not is_inside_tree() or not route or not route.traversal.grounded \
			or feet.x < 23.85 or absf(feet.y - PLOT.SHELTER.y) > 0.12:
		return -1
	var lens := get_viewport().get_camera_3d()
	if not lens or not is_instance_valid(_opening) or lens != _opening.gameplay_camera:
		return -1
	var viewport := get_viewport().get_visible_rect()
	if viewport.size.x < 1 or viewport.size.y < 1:
		return -1
	var samples: Array = []
	for i: int in flowers:
		var bloom: FLOWER = flowers[i]
		if not is_instance_valid(bloom) or not bloom.is_visible_in_tree() or i >= _plants.size() \
				or _plants[i].is_empty() or _plants[i].id == _layout.carried_id:
			continue
		var distance := _position(i).distance_to(feet)
		if distance > AIM.RANGE:
			continue
		var crown := bloom.crown_global()
		if not _in_frame(lens, crown):
			continue
		var offset := (lens.unproject_position(crown) - viewport.get_center()) / (viewport.size * 0.5)
		samples.append({"id": i, "offset": offset, "distance": distance})
	return AIM.choose(samples, _looked)

func _interaction_site(feet: Vector3, looked: int) -> int:
	var nearest := _nearest(feet)
	if nearest < 0 or nearest >= WILD or not flowers.has(nearest) \
			or looked < 0 or looked >= WILD or not flowers.has(looked):
		return nearest
	return looked if _position(looked).distance_to(feet) < REACH else nearest

func _reachable(which: int, feet: Vector3) -> bool:
	var nearest := _nearest(feet)
	if nearest == which:
		return true
	# A flower selected by sight remains usable after the inspection camera
	# moves. Non-flower marks and occupied visitor spaces still use _nearest.
	return nearest >= 0 and nearest < WILD and which >= 0 and which < WILD \
		and flowers.has(nearest) and flowers.has(which) and _position(which).distance_to(feet) < REACH

func _clear_focus() -> void:
	_looked = -1
	if is_instance_valid(_focus_cue):
		_focus_cue.clear()

func _show_focus(delta: float, feet: Vector3) -> void:
	if not is_instance_valid(_focus_cue) or watching:
		_clear_focus()
		return
	var lens := get_viewport().get_camera_3d()
	if not lens or not is_instance_valid(_opening) or lens != _opening.gameplay_camera:
		_clear_focus()
		return
	var chosen := _looked
	if site >= 0:
		# The distance-based fallback remains actionable, but a flower only
		# receives the light when the camera is actually facing it.
		if site != chosen or site >= WILD or not flowers.has(site):
			chosen = -1
	elif chosen >= 0 and _position(chosen).distance_to(feet) < REACH:
		# A visitor owns this space, or the player is not grounded here.
		chosen = -1
	if chosen < 0 or not flowers.has(chosen):
		if is_instance_valid(_focus_cue):
			_focus_cue.clear()
		return
	var bloom: FLOWER = flowers[chosen]
	if not _in_frame(lens, bloom.crown_global()):
		_focus_cue.clear()
		return
	var prompt := ""
	if site == chosen and _position(chosen).distance_to(feet) < REACH:
		var action := choices.first if not choices.first.is_empty() else choices.second
		if not action.is_empty():
			var key := "E · " if choices._mode == &"keys" else ("X · " if choices._mode == &"pad" else "")
			prompt = key + action
	_focus_cue.point(bloom, delta, prompt)

func _hint(text: String, length := 2.65) -> void:
	_after = text
	_until = length

func _seed_choice() -> bool:
	if site == CREEK:
		return creek.has_seed()
	return site >= 0 and site < _plants.size() and _plants[site].is_empty() and sim.can_plant(site)


func _examine() -> void:
	var eye: Camera3D = _opening.gameplay_camera
	var lens: Camera3D = _opening.sequence_camera
	_frame = eye.global_transform
	_old_near = lens.near
	_view = 0.0
	_shared = 1.0 if _company() else 0.0
	_saved = hands._pivot.transform
	_from = global_transform.affine_inverse() * hands._pivot.global_transform
	var center := _position(site)
	var to_child := _from.origin - center
	to_child.y = 0.0
	if to_child.length_squared() < 0.0001:
		to_child = -_from.basis.z
	var behind := to_child.normalized()
	var shoulder := _from.origin
	var natural := 0.83 if site == STUMP else 0.52
	if to_child.length() < natural:
		shoulder = center + natural * behind
		shoulder.y = _from.origin.y
	var side := 1.0 if to_child.x < 0.0 else -1.0
	_heading = Vector3(0.47 * side,0,0.89).normalized()
	if site == STUMP:
		# The mouths of the little rooms tell the story of each visit.
		var entrance := Vector3.BACK.rotated(Vector3.UP,-0.56)
		var gap := entrance.signed_angle_to(behind,Vector3.UP)
		var sign_side := -1.0 if gap < 0.0 else 1.0
		# Share the small sidestep with the lens if we came straight up
		# the flight path. Both eyes and the light stay on the open reeds.
		if absf(gap) < 0.425:
			behind = entrance.rotated(Vector3.UP,sign_side * 0.425)
			shoulder = center + behind * maxf(natural,to_child.length())
			shoulder.y = _from.origin.y
		var arc := clampf(0.94 - absf(gap),0.0,0.515)
		_heading = entrance.rotated(Vector3.UP,-sign_side * arc)
	else:
		if site == WILD:
			_heading = Vector3(0.62,0,0.78).normalized()
		if behind.dot(_heading) > 0.38:
			var arc := 1.16 if _heading.cross(behind).y < 0.0 else -1.16
			_heading = _heading.rotated(Vector3.UP,arc)
	_facing = Transform3D(Basis.looking_at(behind,Vector3.UP),shoulder)
	if _seed_choice():
		if not _packet:
			_packet = PACKET.new()
			_packet.name = "SeedWallet"
			add_child(_packet)
			_packet.setup()
		_packet.position = center + Vector3.UP * (PLOT.DIRT + 0.005)
		_packet.rotation.y = atan2(_heading.x,_heading.z)
		_packet.act(0.0,_selected)
		_packet.show()
	watching = true
	route.moss._lock(true)
	choices.clear()
	_until = 0.0

func _company() -> bool:
	if not _wake.rounds or not flowers.has(site):
		return false
	var state: Dictionary = _wake.rounds.service.state()
	if state.is_empty() or state.kind != "flower" or state.site != site or state.cancelled:
		return false
	return state.phase == "offer" or (state.phase == "travel" and state.progress > 0.58) \
		or (state.phase == "return" and state.progress < 0.24)

func _cups_out() -> bool:
	if not _wake.rounds or not _wake.rounds.visits:
		return false
	var pair = _wake.rounds.visits.eaves
	return is_instance_valid(pair) and pair.is_visible_in_tree()


func _inspect(delta: float) -> void:
	_view += delta
	if site == CREEK and creek.watch(delta):
		return
	var center := _position(site)
	var target := center + Vector3.UP*0.47
	var away := 1.85 if site == WILD else 1.65
	var shoot := 0.0
	if site == STUMP and _condition.built:
		# Once a neighbour lives here we need to see the doorstep as
		# well as the holes. Keep the landing pad, cups and any paper
		# pinned to the lip above the subtitle. Take the same sightline
		# before and after a delivery so the lens never jumps.
		target = center + Vector3.UP * (0.425 if _condition.resident else 0.55)
		if _condition.resident:
			away += 0.09
		# Include both little cups in the door frame. Follow the eave if
		# Chibi moved it. Never snap the lens as a visit ends.
		if _cups_out():
			var hook: Vector3 = _wake.rounds.visits.eaves.to_global(Vector3(-0.36,0.48,0.44))
			var settle := smoothstep(0.0,1.0,float(_wake.rounds.visits.eaves.settle))
			target = target.lerp(to_local(hook),0.26*settle)
	elif flowers.has(site):
		var top := to_local(flowers[site].crown_global())
		# Follow the same eased transitions as the three earliest poses.
		# Leave space above the open cup for a visitor's outstretched wings.
		var age: float = flowers[site].maturity
		shoot = 1.0 - 0.42 * smoothstep(0.0,1.0,age) - 0.58 * smoothstep(1.0,2.0,age)
		var open := smoothstep(3.0,5.0,age)
		target = center.lerp(top,0.44 + 0.04 * shoot) + Vector3.UP * (0.03 - 0.013 * shoot + 0.064 * open)
		away = 0.48 + 1.52 * center.distance_to(top) - 0.30 * shoot + 0.12 * open
	var above := 0.234 if site == STUMP and _condition.built else 0.25 + 0.33 * away
	above -= 0.17 * shoot
	var choosing := _packet != null and _packet.visible
	if choosing:
		target = center + Vector3.UP * (PLOT.DIRT + 0.08)
		above = 0.79
		away = 0.92
		_packet.act(delta,_selected)
	# Give both faces room while a neighbour holds the can. Settle
	# back onto the same stem after the head has lifted.
	_shared = move_toward(_shared,1.0 if _company() else 0.0,delta * 1.65)
	var pull := smoothstep(0.0,1.0,_shared)
	target = target.lerp(center + Vector3.UP * 0.615,pull)
	away = lerpf(away,2.91,pull)
	above = lerpf(above,0.765,pull)
	var eye := target + _heading * away + Vector3.UP * above
	var close := Transform3D(Basis.looking_at(target-eye,Vector3.UP),to_global(eye))
	var lens: Camera3D = _opening.sequence_camera
	var ease := smoothstep(0.0,0.48,_view)
	hands._pivot.global_transform = global_transform * _from.interpolate_with(_facing,ease)
	lens.global_transform = _frame.interpolate_with(close,ease)
	lens.near = 0.034
	var close_angle := 39.0 if choosing else 46.0 - 10.0 * shoot * (1.0 - pull)
	lens.fov = lerpf(_opening.gameplay_camera.fov,close_angle,ease)
	if not lens.current:
		lens.make_current()

func _step_back() -> void:
	if watching:
		watching = false
		if creek and site == CREEK:
			creek.leave()
		if _packet:
			_packet.hide()
		hands._pivot.transform = _saved
		_opening.sequence_camera.near = _old_near
		route.moss._lock(false)
		choices.clear()

func _answer(primary: bool) -> void:
	if not armed or _wake.away or _opening._is_paused() or _wake.beat != &"morning" or hands.active:
		return
	armed = false
	if _action == &"tend":
		tending.answer(primary)
		return
	if _action == &"retry":
		if primary and sim.flush():
			_refresh()
			_hint("Everything’s tucked away.")
		return
	if site < 0 or not _reachable(site, route.traversal.local_feet):
		_step_back()
		return
	if site == WILD:
		# Either Gather or an intentional close look answers the invitation.
		_found_pods = true
	if watching and _action == &"choose" and primary:
		if _seed_choice():
			_selected = (_selected + 1) % SEEDS.size()
			choices.clear()
		else:
			_step_back()
		return
	if not primary:
		if watching:
			_step_back()
		else:
			_examine()
		return
	if _action == &"creek" and site == CREEK:
		creek.invite()
		return
	if _action in HANDS.CLIPS:
		_step_back()
		_job = site
		_sowing = _selected
		_until = 0.0
		if _action == &"water" and _wake.rounds and not _wake.rounds.service.reserve(site):
			_refresh()
			return
		hands.begin(_action,_position(site))

func _contact() -> void:
	match hands.mode:
		&"gather":
			if sim.gather():
				_hint("Three seeds and a bundle of reeds.")
		&"build":
			if sim.build():
				_hint("The little rooms are ready.")
		&"plant":
			if _job == CREEK:
				if creek.plant(_sowing):
					_hint("Look! The water’s reaching it.")
			elif sim.plant(_job,_sowing):
				_hint("A shoot! The soil’s quite dry.")
		&"water":
			var poured := false
			if _wake.rounds:
				poured = _wake.rounds.service.help(&"flower", _job)
			else:
				poured = sim.water(_job)
			if poured and flowers.has(_job):
				flowers[_job].watered()
	_refresh()

func _sip_here() -> bool:
	return watching and _condition.resident and guest.mode == &"sip" and flowers.has(site) \
		and guest.guest.global_position.distance_to(flowers[site].crown_global()) < 0.25

func _offer(dt: float, key: StringName, action: StringName, first: String, second: String, message: String) -> void:
	_action = action
	if watching and action != &"retry" and site >= 0 and site < _plants.size() and _wake.notebook:
		message = _wake.notebook.observe(self,dt,_plants[site],_sip_here(),message)
	choices.ask(dt,key,first,second,message)
	armed = choices.armed and (first != "" or second != "")

# New shoots still want their first drink. Read this root each time so
# the reassurance travels with a transplant, never with the empty bed.
static func _has_enough(plant: Dictionary) -> bool:
	return not plant.watering and not plant.thirsty and plant.moisture > GARDEN.DRY_SOIL

static func water_label(plant: Dictionary, slot: int, care) -> String:
	if plant.watering or plant.moisture >= 0.99 or (care and not care.can_help(&"flower",slot)):
		return ""
	return "Add a drop" if _has_enough(plant) else "Water"

static func _observe_plant(plant: Dictionary, close := true) -> String:
	if plant.watering:
		return "A bead runs down the stem."
	if plant.thirsty:
		return "The leaves are curling in."
	if not close:
		return "All watered for now." if _has_enough(plant) else ""
	if plant.stage == 2:
		if plant.nectar > 0.01:
			return "Nectar glints between the petals."
		return "The flower is open."
	if plant.stage == 1:
		return BUD[plant.petal] if plant.pose > 3.55 else "The bud is still folded tight."
	if plant.pose < 0.81:
		return FIRST_MARKS[plant.petal]
	return "A little higher each hour."

func _prompt(dt: float, feet: Vector3) -> void:
	if sim.pending and not sim.problem.is_empty():
		_offer(dt,&"retry",&"retry","Try again","","The garden didn’t save.")
		return
	if not watching:
		_looked = _aimed_flower(feet)
		site = _interaction_site(feet, _looked)
	else:
		_looked = -1
		_inspect(dt)
	if site < 0:
		var line := ""
		if feet.x > 23.94 and feet.x < 28.48 and feet.z > -38.20 and feet.z < -31.15:
			if _until > 0.0:
				line = _after
			elif _pointing():
				line = "Pip   ·   Hear the seeds rattle?"
		elif feet.x < 2.3 and feet.x > -2.3 and feet.z < -33.8:
			line = "The roots here are older than the village."
		_offer(dt,&"wandering",&"","","",line)
		return
	if site == CREEK:
		creek.offer(dt)
		return
	var one := ""
	var two := "Step back" if watching else "Look closer"
	var verb := &""
	var note := ""
	if site == WILD:
		if _condition.ready:
			one = "Gather"
			verb = &"gather"
			note = "The pods are ripe."
		else:
			note = "New shoots by tomorrow."
	elif site == STUMP:
		if not _condition.built:
			note = "A bundle of reeds would fit here."
			if _condition.material > 0:
				note = "One bundle of reeds"
				one = "Make a nest"
				verb = &"build"
		elif _condition.resident:
			if watching and _cups_out():
				note = "Two little cups hung up to dry."
			elif guest.sleeping:
				note = "A low hum in the reeds."
			elif guest.mode == &"roost":
				note = "Two little feet on the doorstep."
			else:
				note = "Tiny footprints in the pollen."
		elif _condition.tracks:
			note = "That gold dust wasn’t here before."
		else:
			note = "Dry inside. Nothing stirring yet."
	else:
		var plant: Dictionary = _plants[site]
		if plant.is_empty():
			if sim.can_plant(site):
				# Keep the direct planting action. Handling a packet is optional,
				# and turning it over never commits a seed or touches the soil.
				if watching:
					one = "Next seed"
					two = "Keep this one"
					verb = &"choose"
					note = SAMPLES[_selected]
				else:
					one = "Plant %s" % SEEDS[_selected]
					two = "Choose seed"
					verb = &"plant"
					var stock := "%d seeds left" % _condition.seeds if _condition.seeds != 1 else "One seed left"
					note = "%s  ·  %s" % [SEEDS[_selected],stock]
			else:
				note = "Soft earth. A seed might take here."
		else:
			one = water_label(plant,site,_wake.rounds.service if _wake.rounds else null)
			if not one.is_empty():
				verb = &"water"
			note = _observe_plant(plant,watching)
			if watching:
				if _company() and _wake.rounds.neighbours.pouring:
					note = "A little rain, just for you."
				if _sip_here():
					note = "A quiet sip. A dusting of gold."
	if _until > 0.0:
		note = _after
	_offer(dt,StringName("site_%d" % site),verb,one,two,note)

func advance(delta: float) -> void:
	pods_in_view = false
	pip_in_view = false
	if not sim.enabled or _opening._is_paused():
		_clear_focus()
		return
	if delta <= 0.0:
		return
	route.traversal.plant_mark = Vector3.INF
	if _wake.beat != &"morning":
		_clear_focus()
		choices.clear()
		armed = false
		site = -1
		return
	_visit += delta
	_until -= delta
	var feet: Vector3 = route.traversal.local_feet
	sim.advance(delta)
	if hands.active:
		_clear_focus()
		if hands.act(delta):
			_contact()
		_space(delta,feet)
		return
	_space(delta,feet)
	if _wake.reply.visible or (_wake.maker and _wake.maker.active) \
			or (_wake.rounds and (_wake.rounds.active or _wake.rounds.watching)):
		_clear_focus()
		choices.clear()
		armed = false
		site = -1
		return
	if tending.advance(delta,feet):
		_clear_focus()
		return
	_prompt(delta,feet)
	_show_focus(delta, feet)
	if not watching and site >= 0:
		route.traversal.plant_mark = _position(site)

func reset() -> void:
	_clear_focus()
	if tending:
		tending.reset()
	if route and route.traversal:
		route.traversal.plant_mark = Vector3.INF
	_step_back()
	if _packet:
		_packet.reset()
		_packet.free()
		_packet = null
	if terrain and terrain.stump:
		_opening.adaptive_actor.player.camera_arm.remove_excluded_object(terrain.stump.get_rid())
	if hands:
		hands.finish()
	if guest:
		guest.reset()
	if creek:
		creek.reset()
		creek = null
	for flower in flowers.values():
		flower.reset()
	if choices:
		choices.clear()
