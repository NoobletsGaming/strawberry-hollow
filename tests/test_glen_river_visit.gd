extends "res://tests/test_glen_bank_walk.gd"
## No task is spent, bridge opened or resident claimed by a preview.
## Try every cancel path on the actual morning before completing the span.
const MAP := preload("res://features/hollow/glen/land/reach_map.gd")
const FIX := preload("res://features/hollow/glen/land/bridge_repair.gd")
const DRIFT := preload("res://features/hollow/glen/land/stormfall.gd")
const R := preload("res://features/hollow/glen/record.gd")

# Shared by the compass, bridge and Rainwater return walks. Keep the
# walks as siblings so the runner can discover album tests below them.
func _follow(goal: Vector3, radius: float) -> bool:
	for i in ceili(32.0/dt):
		await physics_frame
		scene.advance(dt)
		var here: Vector3 = path.local_feet
		var distance := Vector2(here.x-goal.x,here.z-goal.z).length()
		if distance <= radius:
			player.set_touch_move(Vector2.ZERO)
			await _wait(.24)
			return _check(path.grounded and glen.contains(path.local_feet),"Walked to %s at %s" % [goal,path.local_feet])
		var marks: PackedVector3Array = glen.trail_points(here,goal)
		if marks.is_empty():
			return _check(false,"No direction from %s to %s" % [here,goal])
		var next := marks[0]-here
		next.y = 0
		var direction := next.normalized().rotated(Vector3.UP,-player._camera_yaw)
		player.set_touch_move(Vector2(direction.x,direction.z)*clampf(distance,.30,.78))
		if i % 120 == 0:
			print("Compass ",here," to ",marks[0]," -> ",goal)
	return _check(false,"Stopped on the way to %s at %s" % [goal,path.local_feet])

func _snap(_label: String) -> void:
	pass

func _beat(seconds: float) -> void:
	for i in ceili(seconds/.04):
		scene.advance(.04)
	await _wait(.066)

func _press(label: String) -> bool:
	for i in 24:
		if glen.busy() and glen.river.scene.waiting() and glen.card.armed:
			break
		await _beat(.14)
	if not _check(glen.river.scene.waiting() and glen.card.armed,"Wait for "+label+" at "+str(glen.mode)):
		return false
	_tap(KEY_E)
	await _beat(.16)
	return true

func _ready_at(p: Vector3, aim: float) -> void:
	path.at_mark(p,aim)
	await _wait(.52)

func _cancel() -> bool:
	_tap(KEY_Q)
	await _wait(.39)
	print("CANCEL ",glen.mode," hands ",glen.work.active," run ",player._controls_enabled," camera ",scene.gameplay_camera.current," visible ",day.garden.hands._pivot.visible)
	return _check(not glen.busy() and not glen.work.active and player._controls_enabled \
			and scene.gameplay_camera.current and day.garden.hands._pivot.visible,"Step back returns the camera and runner")

func _pickup() -> bool:
	var at := DRIFT.stance()
	await _ready_at(at.origin,at.basis.get_euler().y)
	if not _check(glen._current.verb == "lift_board","The storm board can be picked up"):
		return false
	_tap(KEY_E)
	await _beat(.79)
	await _snap("bend")
	if not _check(glen.record.state.river.board < 0 and glen.mode == "tend","No loss before pickup"):
		return false
	if not await _cancel() or not _check(glen.river.storm.item_node().visible,"Board stays in the bed"):
		return false
	_tap(KEY_E)
	await _beat(1.59)
	await _snap("lift")
	await _beat(.93)
	await _wait(.24)
	var item = glen.river.carry
	print("CARRY ",item.global_position," hand gap ",item.hands.grip_distance)
	await _snap("carry")
	return _check(item.visible and item.hands.grip_distance < .04 and not glen.river.storm.item_node().visible \
			and glen.record.state.river.board >= 0,"One board in both arms")

func _timber() -> bool:
	var p := FIX.near_shore(0)
	await _ready_at(p.origin,-PI*.5)
	if not await _choose("build_crossing","drift") or not await _press("turn rails"):
		return false
	await _beat(.43)
	await _snap("rail")
	var gap: float = glen.work._arms.gap
	if not _check(gap < .025,"Pressing fork on the near rail at %s" % gap):
		return false
	if not await _press("planks"):
		return false
	await _beat(.91)
	await _snap("planks")
	var shore = glen.river
	if not _check(glen.record.state.river.timber < 0 and shore.wood._bridges[0].collision_layer == 0 \
			and not player._controls_enabled,"The preview is never a live crossing"):
		return false
	if not await _cancel() or not _check(shore.carry.visible and not shore.repairs[0].visible,"Interrupted bridge keeps the board"):
		return false
	if not await _choose("build_crossing","drift"):
		return false
	for beat: String in ["turn rails","planks","tie cord"]:
		if not await _press(beat):
			return false
	await _beat(.92)
	await _snap("tied")
	await _beat(1.5)
	return _check(not glen.busy() and glen.record.state.river.timber >= 0 and shore.wood._bridges[0].collision_layer == 1 \
			and not shore.carry.visible and player._controls_enabled,"Tie the last knot and cross")

func _leaves() -> bool:
	var p := FIX.near_shore(1)
	await _ready_at(p.origin,-PI*.5)
	if not await _choose("meet_cress"):
		return false
	await _beat(.27)
	await _snap("cress")
	if not await _cancel() or not _check(glen.record.state.river.met < 0,"A meeting can wait"):
		return false
	if not await _choose("meet_cress") or not await _press("I'm Chibi") or not await _press("how"):
		return false
	await _wait(.35)
	if not _check(glen.record.state.river.met >= 0,"Cress remembered") or not await _choose("grow_crossing","1111"):
		return false
	if not await _press("plant together"):
		return false
	await _beat(.65)
	await _snap("seed")
	if not _check(glen.river.down.visible and glen.river.down.flying(0) and not glen.river.scene.waiting(),
			"A seed leaves the fork and drifts across before the roots grow"):
		return false
	if not await _press("call the roots"):
		return false
	if not _check(glen.river.down.positions()[0].distance_to(MAP.bridge_ends(1)[1]) < .022 and glen.river.scene._air < 4.0,
			"The real seed reached the distant planting hollow"):
		return false
	await _beat(1.03)
	await _snap("reach")
	if not await _cancel() or not _check(glen.record.state.river.living < 0 and not glen.river.flower.visible and not glen.river.down.visible,"A seed returns to its packet"):
		return false
	if not await _choose("grow_crossing","1111"):
		return false
	for beat: String in ["plant together","call the roots","open the bloom"]:
		if not await _press(beat):
			return false
	await _beat(.69)
	await _snap("bloom")
	await _beat(2.28)
	if not _check(glen.record.state.river.line == "1111" and glen.river.flower.visible and not glen.busy() \
			and player._controls_enabled and R.valid(glen.record.state),"Hum bell holds both banks"):
		return false
	if not await _choose("rill_look"):
		return false
	await _snap("flower")
	if not await _press("Look closer"):
		return false
	await _beat(.73)
	if not _check(glen.river.scene._near >= .99 and glen.busy(),"Linger over the little bell"):
		return false
	await _snap("petals")
	return await _cancel()

func _visit() -> bool:
	if not await _settle() or not await _pickup() or not await _timber() or not await _leaves():
		return false
	var pages: Array = glen.keepsakes().filter(func(p: Dictionary):return p.id in ["glen_kept_cress","glen_kept_timber","glen_kept_living"])
	if not _check(pages.size() == 3 and pages.any(func(p: Dictionary):return p.code == "living:1111"),
			"The journal draws our chosen Hum bell and both crossings"):
		return false
	var book: Dictionary = glen.record.state.river.duplicate(true)
	if not glen.flush() or not await _reload():
		return false
	await _ready_at(MAP.overlook_pose(1).origin,PI*.5)
	var d: Dictionary = glen.record.state
	for page in pages:
		if not _check(page in glen.keepsakes() and glen.contains(page.point),"Keep earned river pages and usable points"):
			return false
	return _check(book.timber == d.river.timber and book.living == d.river.living and glen.river.flower.visible \
			and d.river.line == "1111" and d.river.east >= 0 and player._controls_enabled and glen.contains(path.local_feet), \
			"Return to the same banks with the selected bloom")
