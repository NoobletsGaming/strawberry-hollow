extends "res://tests/sandboxed_test.gd"
## Clover Reach joins the old fern walk, with two independently gated bridges.
const REACH := preload("res://features/hollow/glen/land/woodland_clearing.gd")
const MAP := preload("res://features/hollow/glen/land/reach_map.gd")
const BANK := preload("res://features/hollow/glen/land/fern_bank.gd")

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	if ok:
		print("PASS: ", detail)
	else:
		failures += 1
		push_error("FAIL: " + detail)

func _ray(land: Node3D, from: Vector3, to: Vector3) -> Dictionary:
	return land.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to))

func _run() -> void:
	var entry := REACH.entry()
	_check(entry.is_finite() and BANK.contains(entry, 2), "The lip starts on the old fern walk")
	var bank_y := BANK.height_at(Vector2(entry.x, entry.z))
	_check(absf(entry.y - bank_y) < 0.06, "The old walk and new lip share a height")
	_check(REACH.opens_bank_edge(MAP.LIP) and not REACH.opens_bank_edge(Vector2(70.0, -32.0)),
		"Only the intended piece of the fern rim opens")
	_check(not REACH.contains(entry, false, false, false), "The closed lip excludes the new region")
	_check(REACH.safe_point(Vector3(INF, 0.0, 0.0), true, true, true).distance_to(entry) < 0.01,
		"Invalid positions recover to the old walk")
	for i in 2:
		var ends := REACH.bridge_ends(i)
		var mid := ends[0].lerp(ends[1], 0.5)
		_check(not REACH.contains(mid, true, false, false), "Bridge %d is closed before assembly" % i)
		_check(REACH.contains(mid, true, i == 0, i == 1), "Bridge %d opens independently" % i)
		for end in 2:
			var pose := REACH.bridge_anchor(i, end)
			_check(pose.origin.is_finite() and pose.basis.y.is_finite() and pose.basis.y.y > 0.5,
				"Bridge %d end %d has a usable surface normal" % [i, end])
		var path := REACH.walk_route(i)
		var valid := true
		var gentle := true
		for j in path.size() - 1:
			var a := path[j]
			var b := path[j + 1]
			var count := maxi(1, ceili(Vector2(b.x - a.x, b.z - a.z).length() / 0.12))
			var previous := a
			for k in count + 1:
				var q := a.lerp(b, float(k) / count)
				var ground := REACH.safe_point(q, true, i == 0, i == 1)
				valid = valid and REACH.contains(q, true, i == 0, i == 1)
				if k > 0:
					var run := Vector2(ground.x - previous.x, ground.z - previous.z).length()
					if run > 0.001:
						gentle = gentle and absf(ground.y - previous.y) / run < 1.35
				previous = ground
		_check(valid, "Bridge %d has a continuous walk in both directions" % i)
		_check(gentle, "Bridge %d has no abrupt height changes" % i)
		var plot := REACH.plot(i)
		var view := REACH.overlook(i)
		_check(REACH.contains(plot.origin, true, true, true) and REACH.contains(view.origin, true, true, true),
			"Plot and overlook %d are on their banks" % i)
		var p := Vector2(plot.origin.x, plot.origin.z)
		_check(absf(MAP.terrain(p) - float(MAP.PLOT_HEIGHTS[i])) < 0.01, "Plot %d has a level pad" % i)
	var land := REACH.new()
	root.add_child(land)
	land.set_open(false, false, false)
	land.setup()
	var nodes := land.get_child_count()
	land.setup()
	_check(nodes > 0 and land.get_child_count() == nodes, "Setup is idempotent")
	await physics_frame
	await physics_frame
	var lip := MAP.LIP
	var y := MAP.floor_y(lip) + 0.7
	var near := lip - MAP.FORWARD * 0.35
	var far := lip + MAP.FORWARD * 0.35
	_check(not _ray(land, Vector3(near.x, y, near.y), Vector3(far.x, y, far.y)).is_empty(),
		"The closed lip blocks a horizontal ray")
	land.set_open(true, true, false)
	await physics_frame
	await physics_frame
	_check(_ray(land, Vector3(near.x, y, near.y), Vector3(far.x, y, far.y)).is_empty(),
		"Opening the lip removes its wall")
	for i in 2:
		var ends := REACH.bridge_ends(i)
		var mid := ends[0].lerp(ends[1], 0.5)
		var hit := _ray(land, Vector3(mid.x, mid.y + 2.0, mid.z), Vector3(mid.x, mid.y - 2.0, mid.z))
		_check(not hit.is_empty(), "A floor is present below bridge %d" % i)
		if not hit.is_empty():
			var at: Vector3 = hit.position
			_check(at.y > mid.y - 0.18 if i == 0 else at.y < mid.y - 0.30,
				"Only the open bridge has a deck collider at %d" % i)
	land.set_open(true, true, true)
	await physics_frame
	await physics_frame
	var ends := REACH.bridge_ends(1)
	var mid := ends[0].lerp(ends[1], 0.5)
	var hit := _ray(land, Vector3(mid.x, mid.y + 2.0, mid.z), Vector3(mid.x, mid.y - 2.0, mid.z))
	_check(not hit.is_empty(), "The living bridge has a collider after opening")
	if not hit.is_empty():
		var at: Vector3 = hit.position
		_check(at.y > mid.y - 0.18, "The living deck meets the walking surface")
	for deck in 2:
		var shores := REACH.bridge_ends(deck)
		var feet := shores[0].lerp(shores[1],.5)
		for side: float in [-1,1]:
			var away := Vector3.BACK * side
			var centre := feet + Vector3.UP * .44
			var guard := _ray(land,centre,centre + away * 1.25)
			_check(not guard.is_empty(),"Side %s of deck %d stops a sideways walk" % [side,deck])
			if not guard.is_empty():
				var edge: Vector3 = guard.position
				var limit := absf(edge.z - centre.z) - .34
				_check(limit > .38 and limit < float(MAP.BRIDGE_HALF[deck]),"Guards at the visible edge")
			var offset := away * (float(MAP.BRIDGE_HALF[deck]) - .09) + Vector3.UP * .44
			_check(_ray(land,shores[0]+offset,shores[1]+offset).is_empty(),"Approach across either shoulder")
	land.free()
	print("GLEN_REACH ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)
