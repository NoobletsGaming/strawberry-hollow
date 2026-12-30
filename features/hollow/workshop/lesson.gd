extends Node3D
## An afternoon at the little hazel frame. Day owns the same two choices as
## the rest of the village. The shuttle, stool cover and colour chips share
## one design. Only an explicit decision after the last pass changes a save.

const FRAME := preload("res://features/hollow/workshop/workshop.gd")
const SWATCHES := preload("res://features/hollow/workshop/sampler.gd")
const POSE := preload("res://features/character/finishes/bench_pose.gd")
const HERE := FRAME.SITE + Vector3(0, 0, 1.18)
const STOOL := Vector3(1.343, .552, -2.115)
const PULLS := ["Pass the shuttle", "Bring it back", "Slip it through", "Tuck in the end"]
var day: Node
var bench := FRAME.new()
var sampler := SWATCHES.new()
var seat: Node3D
var to_stool := true
var grip := {}
var _offering := false
var _holding := false
var _leaving := false
var _time := 0.
var _paused := 0.
var _result := ""
var _problem := false
var _standing: Transform3D
var _walk_camera: Transform3D
var _last_near := .04
var _last_fov := 56.
var _start_fov := 56.
var _face: Node
var _rig: Skeleton3D
var _saved_retry := true

func setup(stage: Node) -> bool:
	day = stage
	bench.name = "BriarsFrame"
	add_child(bench)
	bench.setup(day.opening.runner, day.opening.gameplay_camera)
	if not bench.restore(day.opening.trip.read().get("weaving", {})):
		return false
	var palette := CanvasLayer.new()
	palette.name = "ColourCard"
	palette.layer = 37
	add_child(palette)
	palette.add_child(sampler)
	sampler.start(self)
	seat = bench.seat_for_stool()
	day.house.add_child(seat)
	seat.position = STOOL
	seat.scale = Vector3(.76, .8, .72)
	_rig = day.opening.player_skeleton()
	_face = day.opening.runner.get_node_or_null("HeroFace")
	day.opening.adaptive_actor.player.camera_arm.add_excluded_object(bench.contacts.get_rid())
	return true


func active() -> bool:
	return _holding


func handles() -> bool:
	return _holding or _offering


func _near() -> bool:
	var feet: Vector3 = day.route.traversal.local_feet
	var d := feet - HERE
	return absf(d.y) < .27 and absf(d.x) < .75 and d.z > -.47 and d.z < .79


func _available() -> bool:
	var live = day.opening
	if not day._solo or not day.awake or not day.garden or day.beat != &"morning" or day.away or day._garden_problem or day._wait != &"" \
			or live._leaving or live._is_paused() or live.trip._busy or live.album._writing \
			or not day.route.traversal.grounded or day.route.traversal._busy() or not _near() \
			or not live.gameplay_camera.current or not live.adaptive_actor.player._controls_enabled:
		return false
	if day.route.moss._locked or day.route.moss._visit >= 0. or day.window_view.active \
			or (day.maker and (day.maker.active or day.maker._held)) \
			or (day.rounds and (day.rounds.active or day.rounds.watching)) \
			or (day.desk and day.desk.phase != &"") or (day.glen and day.glen.busy()):
		return false
	return not day.garden.sim.pending and not day.garden.hands.active and not day.garden.watching \
		and day.garden.tending.phase == &"" and day.garden.sim._owns() and live.trip._owns_slot()


func prompt(delta: float) -> bool:
	if _holding:
		_step(delta)
		return true
	_paused = maxf(0., _paused - delta)
	_offering = _paused <= 0. and _available()
	if not _offering:
		if _paused > 0. and _near() and not _result.is_empty() and day.beat == &"morning" and not day.away:
			day.reply.ask(delta, &"put_away", "", "", _result)
			day.armed = false
			return true
		return false
	var record := bench.record()
	var first: bool = record.stool == -1 and record.rack == -1
	var words := "Briar left out some strips of hazel. I could weave a seat." if first else "There’s more hazel on the frame."
	day.reply.ask(delta, &"try_weaving", "Weave a seat", "", words)
	day.armed = day.reply.armed
	return true


func answer(yes: bool) -> void:
	if not _holding:
		if yes and _offering and _available():
			var garden = day.glen
			var oak: bool = is_instance_valid(garden) and garden.has_method("has_oak_stitch") and bool(garden.has_oak_stitch())
			var pigments: Array = garden.pigments() if is_instance_valid(garden) and garden.has_method("pigments") else []
			if bench.begin(oak, pigments):
				_begin()
		return
	if _leaving:
		return
	if not yes:
		_exit_work(false)
	elif bench.ready_to_finish():
		if not day.opening.trip.keep_weaving(self, to_stool):
			_problem = true
			return
		bench.finish(to_stool)
		_exit_work(true)
	elif bench.pull():
		day.route.sounds.cue(&"vine", .86 + .064 * float(bench.view()["pass"]), -17.)


func select(slot: int) -> void:
	if not active() or _leaving or _time < .18 or day.away:
		return
	var current := bench.view()
	if current.phase == &"choose" and slot >= 0 and slot < current.patterns + current.dyes.size():
		if slot < current.patterns:
			for i in posmod(slot - current.pattern, current.patterns):
				bench.cycle_pattern()
		else:
			var index: int = current.dyes.find(current.colour)
			for i in posmod(slot - current.patterns - index, current.dyes.size()):
				bench.cycle_colour()
	elif current.phase == &"finish" and slot in [0, 1]:
		to_stool = slot == 0
		_problem = false
	else:
		return
	day.route.sounds.cue(&"fold", 1.01 + .04 * slot, -21.)
	sampler.show_design(bench.view(), day.reply._mode)


func _begin() -> void:
	var live = day.opening
	_offering = false
	_holding = true
	_leaving = false
	_time = 0.
	_result = ""
	_problem = false
	to_stool = true
	_standing = live.runner.global_transform
	_walk_camera = live.gameplay_camera.global_transform
	_start_fov = live.gameplay_camera.fov
	_last_near = live.sequence_camera.near
	_last_fov = live.sequence_camera.fov
	_saved_retry = day.route.traversal.retry_enabled
	day.route.moss._lock(true)
	live._disable_runner()
	day.route.sounds.cue(&"fold", .98, -16.)


func _exit_work(keep: bool) -> void:
	_time = 0.
	_leaving = true
	day.armed = false
	day.reply.clear()
	sampler.close()
	if keep:
		_result = "It’ll be waiting on the stool by my desk." if to_stool else "Mine, just beside Briar’s."
		day.route.sounds.cue(&"leaf",1.15,-13.)
	else:
		bench.cancel()


func _step(delta: float) -> void:
	if day.away or day.beat != &"morning" or day.opening._leaving or not day.opening.trip._owns_slot():
		interrupt()
		return
	_time += delta
	if _leaving and _time >= .60:
		_release()
		return
	var pulling: bool = bench.view().phase == &"pull"
	bench.advance(delta)
	var v := bench.view()
	if pulling and v.phase != &"pull":
		day.route.sounds.cue(&"fold", .78 + .09 * int(v["pass"]), -13.)
	_frame(delta)
	if _leaving or _time < .34:
		return
	sampler.show_design(v, day.reply._mode)
	var primary := ""
	var line := ""
	match v.phase:
		&"choose":
			primary = PULLS[0]
			line = "A pattern and a colour. Which ones shall I use?"
		&"ready":
			primary = PULLS[int(v["pass"])]
		&"finish":
			primary = "Take it home" if to_stool else "Hang it up"
			line = "Where shall I keep it?" if not _problem else "I couldn’t save it. I’ll try again."
	day.reply.ask(delta, StringName("weave_%s" % v.phase), primary, "Step back", line)
	day.armed = day.reply.armed


func _frame(delta: float) -> void:
	var t := maxf(0., .58 - _time) if _leaving else _time
	var walk := smoothstep(.0, .56, t)
	var lean := smoothstep(.38, .58, t)
	var live = day.opening
	var low := smoothstep(.16,.34,t)
	var high := smoothstep(.34,.52,t)
	var stance := FRAME.STEP_APPROACH.lerp(FRAME.STEP_LOW,low).lerp(FRAME.STAND,high)
	stance.y += .024 * (sin(PI*low)+sin(PI*high))
	bench.step_slide(smoothstep(.0,.17,t))
	var target := Transform3D(global_basis.orthonormalized(), to_global(stance))
	live.runner.global_transform = _standing.interpolate_with(target,smoothstep(0.,.19,t))
	live.adaptive_actor.stage_walk(1.37 * sin(walk * PI), delta)
	grip = POSE.apply(_rig, bench.global_transform, bench.work_point(), lean)
	POSE.apply_face(_face, _rig, bench.global_transform, bench.work_point(), lean)
	var eye := to_global(FRAME.CAMERA)
	var aim := bench.focus_point().lerp(bench.work_point(), .092) + Vector3.UP*.194
	var destination := Transform3D(Basis.looking_at(aim - eye, Vector3.UP), eye)
	var camera: Camera3D = live.sequence_camera
	camera.near = .03
	camera.fov = lerpf(_start_fov, 45.8, walk)
	# Guide the lens around her left arm, clearing the front post.
	var frame := _walk_camera.interpolate_with(destination, walk)
	var sweep := sin(PI * walk)
	frame.origin += global_basis * Vector3(-.92,.046,.07) * sweep
	var offset := aim - frame.origin
	if offset.length_squared() > .02 and absf(offset.normalized().y) < .98:
		frame.basis = frame.basis.orthonormalized().slerp(Basis.looking_at(offset,Vector3.UP),sweep * .86)
	camera.global_transform = frame
	if not camera.current:
		camera.make_current()


func _release() -> void:
	_holding = false
	_offering = false
	_leaving = false
	_paused = 2.25 if not _result.is_empty() else .46
	var live = day.opening
	POSE.release_face(_face)
	bench.step_slide(0.)
	live.sequence_camera.near = _last_near
	live.sequence_camera.fov = _last_fov
	live.runner.global_transform = _standing
	live._enable_runner()
	day.route.moss._lock(false)
	day.route.traversal.retry_enabled = _saved_retry
	day.armed = false
	day.reply.clear()


func interrupt() -> void:
	_offering = false
	if not _holding:
		return
	bench.cancel()
	sampler.close()
	_release()


func reset() -> void:
	interrupt()
	if is_instance_valid(bench.contacts):
		day.opening.adaptive_actor.player.camera_arm.remove_excluded_object(bench.contacts.get_rid())
	if is_instance_valid(seat):
		seat.queue_free()
	queue_free()
