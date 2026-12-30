extends "res://tests/sandboxed_test.gd"
## The bank pools sit beyond the walking lip and their controls remain reachable.
const WATER := preload("res://features/hollow/glen/land/bank_water.gd")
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

func _run() -> void:
	for point: Vector3 in [WATER.diverter(), WATER.lantern(), WATER.moonfern(), WATER.view(), WATER.still_view()]:
		_check(BANK.contains(point, 2) and not BANK.contains(point, 1), "Control is reachable after restoration at %s" % point)
		_check(absf(point.y - BANK.height_at(Vector2(point.x, point.z))) < 0.05, "Control follows the walking floor at %s" % point)
	var main := WATER.splash_point()
	var still := WATER.still()
	var frog := WATER.frog()
	_check(main.distance_to(still) > 4.0 and main.y > still.y, "The two pools have distinct positions and levels")
	_check(frog.y > main.y and Vector2(frog.x - main.x, frog.z - main.z).length() < 2.3,
		"The frog's perch is above the water and within jumping distance")
	var water := WATER.new()
	root.add_child(water)
	_check(water.ambient_pool() == {"ring_id":0,"diverted":false,"point":main,"second":false},"No cue until the first real drop")
	water.setup()
	var count := water.get_child_count()
	water.setup()
	_check(count > 0 and water.get_child_count() == count, "Repeated setup keeps one installation")
	water.set_diverted(true)
	water.shade(true)
	water.show_roost(true)
	water.advance(0.0, 19.0, 2)
	_check(is_equal_approx(water._flow, 1.0) and is_equal_approx(water._shade_amount, 1.0) and is_equal_approx(water._growth, 1.0),
		"Saved controls and roost restore immediately")
	_check(water._fern.visible and is_equal_approx(float(water._branch.get_shader_parameter("flow")), 1.0),
		"The moonfern and diverted stream show their restored states")
	water.splash(main, 0.8)
	water.advance(0.12, 19.0, 2)
	var wave: Dictionary = water._waves[0]
	var wave_point: Vector3 = wave.point
	_check(wave_point.distance_to(main) < 0.01 and float(wave.age) > 0.0 and float(wave.strength) > 0.0,
		"A landing creates an expanding ripple and droplets")
	water.advance(2.0, 19.0, 2)
	_check(is_equal_approx(float(water._waves[0].age), WATER.WAVE_LIFE), "Ripples expire")
	water.set_diverted(false)
	water.shade(false)
	water.show_roost(false)
	water.advance(0.0, 8.0, 0)
	_check(is_zero_approx(water._flow) and is_zero_approx(water._shade_amount) and not water._fern.visible,
		"The controls return to the unaltered state")
	var snapshot := water.ambient_pool()
	var index: int = water._slot
	snapshot.ring_id = -25
	water.set_diverted(true)
	water._drip_in = .009
	var before := water.ambient_pool()
	water.advance(.08,8.0,0)
	var info := water.ambient_pool()
	_check(info.diverted and not info.second and info.ring_id == before.ring_id+1 and info.point == water._waves[index].point,
		"Observe the main impact before its optional echo in the other pool")
	water.splash(main)
	_check(water.ambient_pool() == info and info.ring_id > 0, "Footfalls and arbitrary splashes cannot tick ambient sound")
	water.advance(0.0,8.0,0)
	_check(water.ambient_pool() == info, "Moving the water cannot rewrite the last drop")
	water._drip_in = .009
	water.advance(.08,8.0,0)
	var both := water.ambient_pool()
	_check(both.second and both.ring_id == info.ring_id+1, "A fully diverted splash actually reached both pools")
	water.set_diverted(false)
	water._drip_in = .009
	water.advance(.08,8.0,0)
	var late := water.ambient_pool()
	_check(late.second and not late.diverted and late.ring_id == both.ring_id+1, "The stream can still run after the handle has turned back")
	water.advance(0.0,8.0,0)
	water._drip_in = .009
	water.advance(.08,8.0,0)
	var solo := water.ambient_pool()
	_check(not solo.second and solo.ring_id == late.ring_id+1, "A dry second channel does not echo")
	water.free()
	print("GLEN_BANK_WATER ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)
