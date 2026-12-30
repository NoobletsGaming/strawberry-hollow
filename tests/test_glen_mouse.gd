extends "res://tests/sandboxed_test.gd"
## The dormouse keeps its pose, gaze and seed in mouse-local space.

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
	_check(mouse.paws().is_empty() and mouse.head().is_finite(), "Unbuilt mouse has no paws")
	mouse.setup()
	mouse.setup()
	var head := mouse.get_node("Body/Head") as Node3D
	var seed := mouse.get_node("Body/Seed") as Node3D
	_check(head != null and seed != null and seed.visible, "The seated mouse cradles a seed")
	_check(head.find_children("*", "MeshInstance3D", true, false).size() > 12, "Face, ears and whiskers are modeled")
	var paws: Array[Vector3] = mouse.paws()
	_check(paws.size() == 2 and paws[0].is_finite() and paws[1].is_finite(), "Paws have local anchors")
	_check(paws[0].distance_to(paws[1]) < 0.11 and mouse.head().is_finite(), "Rounded paws cradle the seed")
	mouse.watch(Vector3(-0.8, 0.4, 1.0))
	for i in range(20):
		mouse.advance(0.05, 15.0, 1.0, 0.0)
	var left: Vector3 = mouse.head()
	mouse.watch(Vector3(0.8, 0.4, 1.0))
	for i in range(20):
		mouse.advance(0.05, 15.0, 1.0, 0.0)
	_check(mouse.head().x - left.x > 0.08, "The head follows a nearby visitor")
	var before_cover: Vector3 = mouse.paws()[1]
	mouse.respond("startle")
	for i in range(3):
		mouse.advance(0.05, 15.0, 1.0, 0.0)
	_check(mouse.paws()[1].y > before_cover.y + 0.025, "A startled mouse covers one eye")
	mouse.offer("toasted seed")
	mouse.advance(0.02, 15.0, 1.0, 0.0)
	var low: Vector3 = seed.position
	for i in range(18):
		mouse.advance(0.05, 15.0, 1.0, 0.0)
	_check(seed.visible and seed.position.distance_to(low) > 0.04, "An offered seed lifts to the face")
	mouse.carry("")
	mouse.advance(0.60, 15.0, 1.0, 0.0)
	_check(not seed.visible, "An empty carry sets the seed down")
	mouse.carry("toasted seed")
	mouse.advance(0.05, 15.0, 1.0, 1.0)
	_check(seed.visible, "A saved seed can be restored")
	var feet := mouse.get_node("Body") as Node3D
	_check(feet.position.y >= 0.0 and mouse.paws().size() == 2, "Scamper keeps local anchors valid")
	var blink_seen := false
	var eyes: Array = mouse.get("_eyes")
	for i in range(90):
		mouse.advance(0.05, 15.0, 1.0, 0.0)
		blink_seen = blink_seen or (eyes[0] as Node3D).scale.y < 0.25
	_check(blink_seen, "The mouse blinks")
	mouse.free()
	if failures == 0:
		print("PASS: Glen mouse pose and seed contract")
	quit(1 if failures else 0)
