extends Node3D
## Two supplies become one roof. A second pair of hands changes the work,
## never the cost. Only a first placement may spend the gathered materials.
const NOOK := preload("res://features/hollow/moss/nook.gd")
const MOUSE := preload("res://features/hollow/moss/dormouse.gd")
const CARRY := preload("res://features/hollow/moss/carry.gd")
const LEAVES := preload("res://features/hollow/moss/choices.gd")
const CAMERA := preload("res://features/hollow/moss/eyelevel.gd")
const THREAD := preload("res://features/hollow/moss/hum.gd")
const LENGTH := {&"escort": 2.8, &"pluck": 1.2, &"lift": 1.22, &"pass": 1.35, &"place": 1.45,
	&"arrive": 1.3, &"tie": 2.2, &"settle": 3.45, &"notice": 2.1, &"laugh": 3.4}
const FREE := [&"escort", &"twig", &"moss", &"carry", &"help", &"weave", &"rest"]
const REACH := 1.8
signal friends
signal changed

var route: Node
var opening: Node
var nook: NOOK
var mouse: MOUSE
var bundle: Node3D
var carry: CARRY
var reply: LEAVES
var lens: CAMERA
var song: THREAD
var builder: Node3D
var beat := &"idle"
var elapsed := 0.0
var near := false
var armed := false
var gathered := 0
var spent := 0
var seams := 0
var helped := false
var delegated := false
var completed := false
var _locked := false
var _hud_was_visible := true
var _first_look := true
var _yaw := 0.0
var _old_yaw := 0.0
var _twig_rig: Skeleton3D
var _visit := -1.0
var _visitor_visible := true

func setup(journey: Node) -> void:
	route = journey
	opening = route.opening
	builder = route.council.company.builder
	nook = NOOK.new()
	nook.name = "HazelShelter"
	add_child(nook)
	nook.setup()
	preload("res://features/hollow/trail/roof_view.gd").new().setup(self)
	bundle = nook.bundle
	mouse = MOUSE.new()
	mouse.name = "Pipkin"
	mouse.position = NOOK.PERCH
	mouse.rotation.y = -0.91
	add_child(mouse)
	mouse.setup()
	lens = CAMERA.new()
	add_child(lens)
	lens.setup(self)
	reply = LEAVES.new()
	add_child(reply)
	reply.setup(opening, route.story._mode)
	reply.chose.connect(_answer)
	song = THREAD.new()
	add_child(song)
	song.setup(route)

func begin() -> void:
	if beat != &"idle":
		return
	route.traversal.open_east()
	_yaw = opening.adaptive_actor.player._camera_yaw
	_old_yaw = _yaw
	_enter(&"escort")

func _lock(state: bool) -> void:
	if state == _locked:
		return
	_locked = state
	route.traversal.retry_enabled = not state
	var hud: Node = opening.adaptive_actor.hud
	var panel := hud.get_node_or_null("HUDRoot") as CanvasItem
	if state and panel:
		_hud_was_visible = panel.visible
	# While a close look owns the screen the hidden HUD must not also
	# accept Journal or Start and pause behind it. Restore ordinary HUD
	# shortcuts after the player steps back. Never expose a hidden parent.
	hud.set_world_modal(state, true)
	if not state and panel:
		panel.visible = _hud_was_visible
	if not state:
		opening.adaptive_actor.player.refresh_camera_target()
		opening.gameplay_camera.make_current()

func _enter(next: StringName) -> void:
	beat = next
	elapsed = 0.0
	armed = false
	near = false
	reply.clear()
	_lock(next not in FREE)
	match beat:
		&"twig":
			_bind_carry()
		&"pluck":
			gathered = 1
		&"place":
			spent = 2
		&"rest":
			if not completed:
				completed = true
				friends.emit()
			if is_instance_valid(carry):
				carry.bank_visit = true
			route.council.begin_return()
	song.start(beat)
	changed.emit()

func _bind_carry() -> void:
	if is_instance_valid(carry):
		return
	route.council.company.builder_away = true
	carry = CARRY.new()
	carry.name = "HelpingHands"
	add_child(carry)
	carry.setup(route, builder, bundle)
	_twig_rig = opening.player_skeleton()
	if is_instance_valid(_twig_rig) and not _twig_rig.skeleton_updated.is_connected(_keep_twig):
		_twig_rig.skeleton_updated.connect(_keep_twig)

func restore_work(record: Dictionary) -> void:
	# Hydrate only a settled beat. Calling _enter would replay the giggle,
	# tell the save system to write and announce a second friendship.
	var stage := StringName(record.stage)
	gathered = int(record.gathered)
	spent = int(record.spent)
	seams = int(record.seams)
	helped = record.helped
	delegated = record.delegated
	completed = stage in [&"rest", &"promise", &"home", &"morning"]
	beat = &"rest" if completed else stage
	elapsed = 6.0 if completed else 0.0
	_first_look = false
	var mark := Vector3(14.57, 2.24, -32.32)
	builder.position = Vector3(16.80, 2.20, -31.75)
	match beat:
		&"twig":
			mark = Vector3(5.72, 2.24, -32.44)
			builder.position = Vector3(7.09, 2.20, -32.37)
		&"moss":
			mark = Vector3(8.81, 2.24, -32.91)
			builder.position = Vector3(10.19, 2.20, -33.64)
		&"carry", &"help":
			mark = Vector3(11.13, 2.24, -32.23)
			builder.position = Vector3(11.55, 2.20, -33.17)
	route.traversal.at_mark(mark)
	_bind_carry()
	if completed:
		carry.bank_visit = true
		if stage in [&"promise", &"home", &"morning"]:
			route.council.finish_return()
		else:
			route.council.begin_return(true)
	var feet: Vector3 = route.traversal.local_feet
	nook.advance(0.0, beat, elapsed, seams, feet, spent == 2)
	_mouse(0.0)
	carry.advance(0.016, beat, elapsed, _next_mark())

func _keep_twig() -> void:
	# Use the rendered hand after the fingers and torso have moved, even
	# when the pickup comes from the other side of the stem. The small fork
	# rides on the back of the hoodie until she lays out the materials.
	if beat not in [&"pluck", &"moss", &"lift", &"pass", &"carry", &"help", &"place"]:
		return
	if not is_instance_valid(_twig_rig) or not is_instance_valid(carry) or not is_instance_valid(carry._hands):
		return
	var rig := _twig_rig
	var take := smoothstep(0.19, 0.61, elapsed) if beat == &"pluck" else 1.0
	var tuck := smoothstep(0.88, 1.20, elapsed) if beat == &"pluck" else 1.0
	var lay := smoothstep(0.04, 0.83, elapsed) if beat == &"place" else 0.0
	var trim := 1.0 - 0.43 * tuck
	var fork := nook.stick
	var back := rig.global_basis.orthonormalized()
	var palm := rig.to_global(Vector3(-0.06,0.41,0.31))
	if tuck < 1.0:
		var joint := rig.find_bone("hand_r")
		var grip: Transform3D = carry._hands._palms.get("_r", Transform3D.IDENTITY)
		if joint >= 0:
			palm = rig.to_global(rig.get_bone_global_pose(joint) * grip.origin)
	var hem := rig.global_position + back * Vector3(-0.095, 0.51, -0.204)
	var goal := palm.lerp(hem, tuck)
	goal += back * Vector3(-0.33, 0.06, 0.0) * sin(PI * tuck)
	var bound := back * Basis(Vector3.BACK, 0.17 + tuck * 0.20)
	var root_angle := Basis(Vector3.UP, -1.44)
	var orientation := Basis.IDENTITY.slerp(bound, take).slerp(root_angle, lay)
	var at := to_global(NOOK.STICK).lerp(goal - orientation * Vector3(-0.238, 0.055, -0.065) * trim, take)
	at.y += 0.072 * sin(PI * take)
	at = at.lerp(to_global(NOOK.BED + NOOK.POSTS[0] - Vector3.UP * 0.26), lay)
	at.y += 0.23 * sin(PI * lay)
	var size := maxf(0.015, trim * (1.0 - smoothstep(0.73, 1.0, lay)))
	fork.global_transform = Transform3D(orientation.scaled(Vector3.ONE * size), at)
	fork.visible = lay < 0.998

func _answer(primary: bool) -> void:
	if _visit >= 0.0:
		if not primary:
			_end_visit()
		return
	if not armed or opening._is_paused() or _locked or not route.traversal.grounded:
		return
	var by_item := _close_to(_next_mark())
	match beat:
		&"rest":
			if primary and route.council.returned and _close_to(NOOK.BED):
				_visit = 0.0
				armed = false
				# This is a close view from the visitor's eyeline. A player may
				# approach from any side, so their head can cover the entire lens.
				_visitor_visible = opening.runner.visible
				opening.runner.hide()
				route.story.talk.hush()
				_lock(true)
		&"twig":
			if primary and by_item and gathered == 0:
				_enter(&"pluck")
		&"moss":
			if by_item and gathered == 1:
				gathered = 2
				helped = not primary
				_enter(&"lift" if primary else &"pass")
		&"carry":
			if primary:
				if by_item:
					_place()
			elif _can_pass(route.traversal.local_feet):
				helped = true
				_enter(&"pass")
		&"weave":
			if by_item and spent == 2 and seams < 2:
				delegated = not primary
				helped = helped or delegated
				_enter(&"tie")

func _can_pass(feet: Vector3) -> bool:
	return feet.x > 4.86 and feet.y > 2.09 and builder.position.distance_to(feet) < 3.5

func _place() -> void:
	if spent == 0 and gathered == 2 and beat in [&"help", &"carry"]:
		_enter(&"place")

func _advance_script() -> void:
	match beat:
		&"escort": _enter(&"twig")
		&"pluck": _enter(&"moss")
		&"lift": _enter(&"carry")
		&"pass": _enter(&"help")
		&"place": _enter(&"arrive")
		&"arrive": _enter(&"weave")
		&"tie":
			seams += 1
			_enter(&"settle" if seams == 1 else &"notice")
		&"settle": _enter(&"tie" if delegated else &"weave")
		&"notice": _enter(&"laugh")
		&"laugh": _enter(&"rest")

func _close_to(target: Vector3) -> bool:
	var gap: Vector3 = route.traversal.local_feet - target
	return absf(gap.y) < 0.96 and Vector2(gap.x, gap.z).length() <= REACH

func _next_mark() -> Vector3:
	match beat:
		&"escort", &"twig", &"pluck": return NOOK.STICK
		&"moss", &"lift": return NOOK.MOSS
		&"tie": return NOOK.BED + NOOK.POSTS[mini(seams, 1)]
		&"notice", &"laugh", &"rest": return to_local(mouse.eyes.global_position)
	return NOOK.BED

func _orient() -> void:
	# Follow her first turn into the gap. Manual look releases the guide.
	var player: ChibiPlayer = opening.adaptive_actor.player
	if absf(angle_difference(_old_yaw, player._camera_yaw)) > 0.001:
		_first_look = false
	if not _first_look:
		return
	var aim: Vector3 = Vector3(5.7, 2.2, -32.66) - route.traversal.local_feet
	var angle := atan2(-aim.x, -aim.z)
	player._camera_yaw = lerp_angle(_yaw, angle, smoothstep(0.33, 2.53, elapsed))
	_old_yaw = player._camera_yaw

func _questions(delta: float, feet: Vector3) -> void:
	var one := ""
	var two := ""
	var hint := ""
	var stand: bool = route.traversal.grounded
	near = stand and _close_to(_next_mark())
	match beat:
		&"escort":
			if elapsed > 0.48:
				hint = "Briar   ·   This way. Mind the roots."
		&"twig":
			if near:
				one = "Take the twig"
			elif elapsed < 5.4 or fposmod(elapsed, 16.8) < 3.6:
				hint = "Briar   ·   Look for the forked twig."
		&"moss":
			if near:
				one = "Carry it myself"
				two = "Let Briar take it"
			elif elapsed < 4.9:
				hint = "Briar   ·   Just the loose moss. Leave the roots."
		&"carry":
			if near:
				one = "Lay the bed"
			else:
				hint = "Walk it to the bed by the red flower."
				if elapsed < 2.5 and route.story._saved_cc:
					hint += "\nA muffled huff from behind the moss."
			if stand and _can_pass(feet):
				two = "Give it to Briar"
		&"help":
			if not near and elapsed < 3.4:
				hint = "Briar   ·   Meet me by the red flower."
			elif not near and fposmod(elapsed, 14.0) < 8.7:
				hint = "Briar   ·   Come and help me spread it out."
		&"weave":
			if near:
				one = "Tie the arch" if seams == 0 else "Tie the roof"
				two = "Let Briar finish"
			elif elapsed < 4.3:
				hint = "Briar   ·   Here. Two loops and a tuck."
		&"settle":
			if elapsed > 2.35 and route.story._saved_cc:
				hint = "A very small snore."
		&"laugh":
			if elapsed > 0.36 and elapsed < 2.44 and route.story._saved_cc:
				hint = "Two stifled giggles."
		&"rest":
			if route.council.returned and stand and _close_to(NOOK.BED):
				one = "Watch the mouse"
			elif not route.council.returned and route.council.return_phase in [&"leave", &"gather_wait"] \
					and fposmod(elapsed, 15.0) < 4.4:
				hint = "Walk back to the Tree. Briar has gone ahead."
	reply.notes_above = beat in [&"carry", &"help"]
	reply.ask(delta, beat, one, two, hint)
	armed = reply.armed and stand and (one != "" or two != "")

func _mouse(delta: float) -> void:
	var animal := &"perch"
	if beat == &"arrive":
		animal = &"arrive"
		var hop := smoothstep(0.22, 0.96, elapsed)
		mouse.position = NOOK.PERCH.lerp(NOOK.PILLOW, hop) + Vector3.UP * 0.30 * sin(PI * hop)
		mouse.rotation.y = lerp_angle(-0.91, -0.24, hop)
	elif spent == 2 and beat != &"place":
		mouse.position = NOOK.PILLOW
		mouse.rotation.y = -0.24
		animal = &"settle" if beat == &"settle" else &"asleep" if seams >= 1 else &"awake"
	var focus: Vector3 = opening.runner.global_position + Vector3.UP * 0.69
	if beat == &"arrive" or beat == &"place":
		focus = to_global(NOOK.PILLOW + Vector3.BACK * 0.33)
	mouse.advance(delta, animal, elapsed, focus)

func advance(delta: float) -> void:
	if beat == &"idle" or delta <= 0.0 or opening._is_paused():
		return
	if _visit >= 0.0:
		# A quiet look is voluntary and never spends materials or changes the
		# journey record. Return the walking camera as soon as the visit ends.
		_visit += delta
		if _visit >= 3.6:
			_end_visit()
			return
		lens.watch(_visit, route.traversal.local_feet)
		mouse.advance(delta, &"visit", _visit, opening.runner.global_position + Vector3.UP * 0.69)
		reply.ask(delta, &"watch_mouse", "", "Step back", "")
		armed = reply.armed
		return
	elapsed += delta
	if beat == &"escort":
		_orient()
	if LENGTH.has(beat) and elapsed + 0.00001 >= float(LENGTH[beat]):
		var carry_time := maxf(0.0, elapsed - float(LENGTH[beat]))
		_advance_script()
		elapsed += carry_time
	var feet: Vector3 = route.traversal.local_feet
	if beat == &"help" and route.traversal.grounded and _close_to(NOOK.BED) \
			and builder.position.distance_to(NOOK.BED) < 1.37:
		_place()
	nook.advance(delta, beat, elapsed, seams, feet, spent == 2)
	_mouse(delta)
	if is_instance_valid(carry):
		carry.advance(delta, beat, elapsed, _next_mark())
	lens.advance(delta, beat, elapsed, feet)
	song.advance(beat, elapsed)
	_questions(delta, feet)

func _end_visit() -> void:
	_visit = -1.0
	armed = false
	if is_instance_valid(opening.runner):
		opening.runner.visible = _visitor_visible
	reply.clear()
	lens.reset()
	_lock(false)

func reset() -> void:
	if _visit >= 0.0 and is_instance_valid(opening) and is_instance_valid(opening.runner):
		opening.runner.visible = _visitor_visible
	_visit = -1.0
	_disconnect_twig()
	_lock(false)
	reply.clear()
	lens.reset()
	if is_instance_valid(carry):
		carry.reset()
	mouse.reset()
	beat = &"idle"

func _disconnect_twig() -> void:
	# The player rig can outlive this scene on a real return to the title.
	# Disconnect the exact emitter used at pickup, even if opening is gone.
	if is_instance_valid(_twig_rig) and _twig_rig.skeleton_updated.is_connected(_keep_twig):
		_twig_rig.skeleton_updated.disconnect(_keep_twig)
	_twig_rig = null

func _exit_tree() -> void:
	if _visit >= 0.0 and is_instance_valid(opening) and is_instance_valid(opening.runner):
		opening.runner.visible = _visitor_visible
	_disconnect_twig()
