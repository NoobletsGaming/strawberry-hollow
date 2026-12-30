extends "res://tests/sandboxed_test.gd"
## The three requests should have recognisably different physical responses.

const MUM := preload("res://features/act_opening/family/mum.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	if ok:
		print("PASS: ", label)
	else:
		failures += 1
		push_error("FAIL: " + label)

func _run() -> void:
	var host := Node3D.new()
	root.add_child(host)
	var mum := MUM.new()
	mum.mount(host)
	if not is_instance_valid(mum.actor):
		_check(false, "Mum's rig mounts")
	else:
		mum.place(Vector3.ZERO, 0.0, 0.0, 0.0, 0.0)
		var shoulder := mum.skeleton.to_global(mum._pose("upperarml").origin)
		var child := shoulder + Vector3(-0.15, -0.22, 0.27)
		mum.answer_tug(1, child, 0.65)
		var index := (mum._pose("index02l").origin - mum._pose("index01l").origin).normalized()
		var middle := (mum._pose("middle02l").origin - mum._pose("middle01l").origin).normalized()
		_check(index.dot(Vector3.UP) > 0.85, "The first request raises her index finger")
		_check(index.dot(middle) < 0.93, "The other fingers fold under the raised index")
		var first_hand := mum.hand("l")
		mum.place(Vector3.ZERO, 0.0, 0.0, 0.0, 0.0)
		mum.answer_tug(2, child, 0.65)
		var pat := mum.hand("l")
		_check(pat.distance_to(child) < 0.075, "The second request reaches a nearby child")
		_check(first_hand.distance_to(pat) > 0.12, "The pat has a different silhouette from the raised finger")
		mum.place(Vector3.ZERO, 0.0, 0.0, 0.0, 0.0)
		mum.answer_tug(2, Vector3(4.0, 1.1, 4.0), 0.65)
		_check(mum.hand("l").distance_to(Vector3(0.14, 1.10, 0.18)) < 0.08,
			"A distant child gets a hand-to-heart response")
		mum.place(Vector3.ZERO, 0.0, 0.0, 0.0, 0.0)
		var rest := mum.hand("l")
		mum.answer_tug(1, child, 1.6)
		_check(mum.hand("l").distance_to(rest) < 0.001, "The gesture releases to the idle pose")
	host.queue_free()
	await process_frame
	print("MOVING DAY TUGS ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
