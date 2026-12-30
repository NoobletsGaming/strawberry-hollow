extends "res://tests/sandboxed_test.gd"
## The effects are local, bounded and reusable. No audio or world state is
## needed to verify their lifetimes and target distances.

const FX := preload("res://features/hollow/glen/blooms/dew_play.gd")
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		push_error("FAIL: " + message)


func _run() -> void:
	var fx := FX.new()
	root.add_child(fx)
	fx.setup()
	fx.setup()
	_check(fx.get_child_count() == 2, "Setup reuses the two drawing batches")
	fx.advance(1.0)
	_check(fx._live == 0, "An idle layer stays idle")
	fx.puff(Vector3.INF, Color.WHITE)
	fx.puff(Vector3.ZERO, Color.WHITE, 0.0)
	_check(fx._live == 0, "Invalid puffs are ignored")
	fx.puff(Vector3(40, 3, -40), Color("f0bc70"), 1.0)
	_check(fx._live == 6, "A gentle touch has six weighted grains")
	fx.advance(0.16)
	_check(fx._grain_view.multimesh.visible_instance_count > 0,
		"The grains are drawn during the touch")
	var origin := Vector3(40, 3, -40)
	fx.shower(origin, origin + Vector3(0.7, -0.2, 0.1))
	var near := 0
	var toward := 0
	for drop in fx._drops:
		if drop.active:
			_check(drop.end.is_finite() and drop.start.is_finite(), "Dew paths are finite")
			if drop.bead:
				near += 1
				_check(drop.end.distance_to(origin) < 0.4, "Leaf beads stay near the flower")
			else:
				toward += 1
				_check(drop.end.distance_to(origin) < 1.3, "The shower stays near its recipient")
	_check(near == 5 and toward == 8, "The shower divides between leaves and the hand")
	fx.advance(0.24)
	_check(fx._drop_view.multimesh.visible_instance_count > 0, "The shower draws in flight")
	fx.advance(4.0)
	_check(fx._live == 0 and fx._grain_view.multimesh.visible_instance_count == 0
		and fx._drop_view.multimesh.visible_instance_count == 0, "All particles clear after fading")
	for i in 20:
		fx.puff(origin, Color.WHITE, 1.5)
		fx.shower(origin, origin + Vector3.RIGHT)
	_check(fx._live <= FX.GRAINS + FX.DROPS, "Repeated cues cannot exceed the pools")
	fx.advance(5.0)
	_check(fx._live == 0, "A busy layer also clears")
	fx.free()
	quit(1 if failures else 0)
