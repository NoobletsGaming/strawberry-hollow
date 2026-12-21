extends "res://tests/sandboxed_test.gd"
## WorldSession: service order, refusal rules, save de-duplication, teardown
## order, leak counts, SimService ticking and WorldInterest sources.


class FakeTime extends WorldTime:
	var minutes := 0.0

	func now_minutes() -> float:
		return minutes


class Rec extends WorldService:
	var label := ""
	var log: Array
	var attached_with: WorldSession

	func _init(text: String, into: Array) -> void:
		label = text
		log = into

	func _attach(world_session: WorldSession) -> void:
		attached_with = world_session
		log.append("attach:" + label)

	func _start() -> void:
		log.append("start:" + label)

	func _save(reason: StringName) -> void:
		log.append("save:%s:%s" % [label, reason])

	func _close() -> void:
		log.append("close:" + label)


class Other extends WorldService:
	pass


var _failed := false
var _count := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	_count += 1
	if not condition:
		_failed = true
		printerr("FAIL: " + message)


func _make(log: Array) -> Array:
	var holder := Node.new()
	var session := WorldSession.new()
	session.time = FakeTime.new()
	holder.add_child(session)
	return [holder, session]


func _run() -> void:
	var baseline := WorldSession.live_count()
	await _case_order_and_refusals()
	await _case_save()
	await _case_teardown(baseline)
	await _case_never_started(baseline)
	await _case_role()
	await _case_sim_service()
	await _case_interest()
	_check(WorldSession.live_count() == baseline, "live_count back to baseline at end")
	if _failed:
		printerr("test_world_session: FAIL")
		quit(1)
		return
	print("PASS test_world_session (%d checks)" % _count)
	quit(0)


func _case_order_and_refusals() -> void:
	var log: Array = []
	var pair := _make(log)
	var holder: Node = pair[0]
	var session: WorldSession = pair[1]
	root.add_child(holder)
	var a := Rec.new("a", log)
	var b := Rec.new("b", log)
	var started_count := [0]
	session.started.connect(func() -> void: started_count[0] += 1)
	_check(session.add_service(a) and session.add_service(b), "services added")
	_check(not session.add_service(a), "duplicate add refused")
	_check(not session.add_service(null), "null add refused")
	_check(log == ["attach:a", "attach:b"], "attach in add order: %s" % [log])
	_check(a.session == session and b.session == session, "service.session set")
	_check(session.start(), "first start true")
	_check(log == ["attach:a", "attach:b", "start:a", "start:b"], "start in order: %s" % [log])
	_check(started_count[0] == 1, "started emitted once")
	_check(not session.start(), "second start false")
	_check(started_count[0] == 1, "started still once")
	_check(not session.add_service(Other.new()), "add after start refused")
	_check(session.get_service(Rec) == a, "get_service(Rec) returns first")
	_check(session.get_service(Other) == null, "get_service of missing type null")
	_check(SimService.of(null) == null, "SimService.of(null) null")
	_check(SimService.of(session) == null, "SimService.of without service null")
	holder.free()
	print("case ok: order and refusals")

	var log2: Array = []
	var pair2 := _make(log2)
	var h2: Node = pair2[0]
	var s2: WorldSession = pair2[1]
	var sim := SimService.new(7)
	s2.add_service(sim)
	_check(s2.get_service(SimService) == sim, "get_service(SimService)")
	_check(SimService.of(s2) == sim, "SimService.of returns instance")
	_check(sim.world != null and sim.scheduler != null, "sim world exists after attach")
	h2.free()
	print("case ok: lookup")


func _case_save() -> void:
	var log: Array = []
	var pair := _make(log)
	var holder: Node = pair[0]
	var session: WorldSession = pair[1]
	session.add_service(Rec.new("a", log))
	session.add_service(Rec.new("b", log))
	root.add_child(holder)
	_check(not session.save(&"early"), "save before start false")
	session.start()
	log.clear()
	var saving_count := [0]
	session.saving.connect(func(_r: StringName) -> void: saving_count[0] += 1)
	_check(session.save(&"manual"), "save after start true")
	_check(saving_count[0] == 1, "saving emitted once")
	_check(log == ["save:a:manual", "save:b:manual"], "service saves in order: %s" % [log])
	_check(not session.save(&"again"), "second save same frame false")
	_check(saving_count[0] == 1 and log.size() == 2, "no extra save work")
	# SceneTree.process_frame fires before the frame counter increments, so the
	# first await can still be the same Engine frame; the second is a new one.
	await process_frame
	await process_frame
	_check(session.save(&"later"), "save works after a process frame")
	holder.free()
	print("case ok: save")


func _case_teardown(baseline: int) -> void:
	var log: Array = []
	var pair := _make(log)
	var holder: Node = pair[0]
	var session: WorldSession = pair[1]
	var a := Rec.new("a", log)
	var b := Rec.new("b", log)
	var c := Rec.new("c", log)
	var sim := SimService.new()
	for s: WorldService in [a, b, c, sim]:
		session.add_service(s)
	root.add_child(holder)
	session.start()
	_check(WorldSession.live_count() == baseline + 1, "live_count +1 while alive")
	var world_ref: WeakRef = weakref(sim.world)
	var closing_count := [0]
	var reasons: Array = []
	session.closing.connect(func() -> void: closing_count[0] += 1)
	session.saving.connect(func(r: StringName) -> void: reasons.append(r))
	log.clear()
	holder.free()
	_check(reasons == [&"level_exit"], "exactly one level_exit save: %s" % [reasons])
	_check(closing_count[0] == 1, "closing exactly once")
	var expected := ["save:a:level_exit", "save:b:level_exit", "save:c:level_exit",
			"close:c", "close:b", "close:a"]
	_check(log == expected, "save then reverse close: %s" % [log])
	_check(a.session == null and b.session == null and c.session == null and sim.session == null,
			"services' session null")
	sim = null
	await process_frame
	_check(WorldSession.live_count() == baseline, "live_count back to baseline: %d vs %d" % [WorldSession.live_count(), baseline])
	_check(world_ref.get_ref() == null, "SimWorld weakref dead")
	print("case ok: teardown")


func _case_never_started(baseline: int) -> void:
	var log: Array = []
	var pair := _make(log)
	var holder: Node = pair[0]
	var session: WorldSession = pair[1]
	session.add_service(Rec.new("a", log))
	root.add_child(holder)
	var closing_count := [0]
	session.closing.connect(func() -> void: closing_count[0] += 1)
	log.clear()
	holder.free()
	await process_frame
	_check(log.is_empty(), "unstarted session calls no hooks: %s" % [log])
	_check(closing_count[0] == 0, "unstarted session emits no closing")
	_check(WorldSession.live_count() == baseline, "unstarted live_count baseline")
	print("case ok: never started")


func _case_role() -> void:
	var session := WorldSession.new()
	var seen: Array = []
	session.role_changed.connect(func(r: WorldSession.Role) -> void: seen.append(r))
	session.role = WorldSession.Role.LOCAL
	_check(seen.is_empty(), "same role no emit")
	session.role = WorldSession.Role.GUEST
	session.role = WorldSession.Role.GUEST
	_check(seen == [WorldSession.Role.GUEST], "role_changed once on change: %s" % [seen])
	session.free()
	print("case ok: role")


func _case_sim_service() -> void:
	var time := FakeTime.new()
	var session := WorldSession.new()
	session.time = time
	var sim := SimService.new()
	session.add_service(sim)
	var holder := Node.new()
	holder.add_child(session)
	root.add_child(holder)
	session.start()
	time.minutes = 10.0
	for i in 5:
		await physics_frame
	_check(sim.world.tick == 10, "world.tick == 10, got %d" % sim.world.tick)
	holder.free()

	var time2 := FakeTime.new()
	var session2 := WorldSession.new()
	session2.time = time2
	var sim2 := SimService.new()
	sim2.max_ticks_per_frame = 3
	session2.add_service(sim2)
	var holder2 := Node.new()
	holder2.add_child(session2)
	root.add_child(holder2)
	session2.start()
	time2.minutes = 100.0
	await physics_frame
	await physics_frame
	var after := sim2.world.tick
	_check(after > 0 and after <= 6, "capped ticks over two frames <= 6, got %d" % after)
	var before := sim2.world.tick
	await physics_frame
	var delta := sim2.world.tick - before
	_check(delta <= 3, "one physics frame advances at most 3, got %d" % delta)
	holder2.free()
	print("case ok: sim service")


func _case_interest() -> void:
	var interest := WorldInterest.new()
	var node := Node3D.new()
	root.add_child(node)
	node.global_position = Vector3(1, 2, 3)
	interest.track(&"runner", node)
	_check(interest.position_of(&"runner") == Vector3(1, 2, 3), "tracked node position")
	node.global_position = Vector3(4, 5, 6)
	_check(interest.position_of(&"runner") == Vector3(4, 5, 6), "tracked position is live")
	interest.set_position(&"peer", Vector3(9, 0, 0))
	_check(interest.position_of(&"peer") == Vector3(9, 0, 0), "peer position")
	_check(interest.keys() == [&"peer", &"runner"], "keys sorted: %s" % [interest.keys()])
	_check(interest.positions() == [Vector3(9, 0, 0), Vector3(4, 5, 6)], "positions sorted by key")
	interest.set_position(&"peer", Vector3(INF, 0, 0))
	interest.set_position(&"peer", Vector3(NAN, 0, 0))
	_check(interest.position_of(&"peer") == Vector3(9, 0, 0), "non-finite ignored")
	interest.remove(&"peer")
	_check(not interest.has(&"peer") and interest.keys() == [&"runner"], "remove works")
	node.free()
	_check(interest.keys().is_empty(), "freed node drops out of keys")
	_check(not interest.has(&"runner"), "freed node not has")
	print("case ok: interest")
