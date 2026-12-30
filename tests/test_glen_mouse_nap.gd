extends "res://tests/sandboxed_test.gd"
## The dormouse sleeps on the bed without changing the seed contract.

const MOUSE := preload("res://features/hollow/glen/visitors/mouse/mouse.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + detail)

func _run() -> void:
	var mouse := MOUSE.new()
	root.add_child(mouse)
	mouse.setup()
	mouse.advance(0.1, 15.0, 1.0, 0.0)
	var awake_head: Vector3 = mouse.head()
	var eyes: Array = mouse.get("_eyes")
	var lids: Array = mouse.get("_closed_eyes")
	var body := mouse.get_node("Body") as Node3D
	mouse.curl_up(1.0)
	_check(mouse.head().y < awake_head.y - 0.06, "The head tucks toward the bed")
	_check(not (eyes[0] as Node3D).visible and (lids[0] as Node3D).visible, "A sleeping eye is closed")
	_check(not (eyes[1] as Node3D).visible and (lids[1] as Node3D).visible, "Both lids close")
	_check(mouse.has_seed() and mouse.take_transfer().is_empty(), "Sleeping preserves the held seed")
	var height := body.scale.y
	mouse.advance(0.4, 15.0, 1.0, 0.0)
	_check(absf(body.scale.y - height) > 0.0001, "The sleeping body breathes")
	mouse.curl_up(0.0)
	_check((eyes[0] as Node3D).visible and not (lids[0] as Node3D).visible, "Waking opens the eyes")
	mouse.curl_up(1.0)
	mouse.advance(1.0, 15.0, 1.0, 1.0)
	_check((eyes[0] as Node3D).visible, "Walking suppresses the sleep pose")
	mouse.advance(1.0, 15.0, 1.0, 0.0)
	var target := Vector3(0.10, 0.22, 0.22)
	_check(mouse.present_to(target), "A held seed can still be presented")
	mouse.advance(MOUSE.GIVE_SECONDS + 0.01, 15.0, 1.0, 0.0)
	var event: Dictionary = mouse.take_transfer()
	_check(event.get("kind", 0) == MOUSE.Transfer.PRESENTED, "The handoff commits once")
	_check(mouse.take_transfer().is_empty(), "The handoff event is consumed")
	mouse.free()
	if failures == 0:
		print("PASS: Glen mouse nap and transfer contract")
	quit(1 if failures else 0)
