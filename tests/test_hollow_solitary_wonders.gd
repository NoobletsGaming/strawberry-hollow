extends "res://tests/sandboxed_test.gd"
## Local physical responses only. No scene, save slot, player input or story
## is opened by this test.

const WONDERS := preload("res://features/hollow/solitary/bank_wonders.gd")
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	if ok:
		print("PASS: ", label)
	else:
		failures += 1
		push_error("FAIL: " + label)


func _advance(w: Node, seconds: float, at: Vector3) -> void:
	for i in ceili(seconds / 0.025):
		w.advance(0.025, at)


func _run() -> void:
	var hub := root.get_node("SaveHub")
	_check(DisplayServer.get_name() == "headless" and sandbox_problem(
		OS.get_environment(SANDBOX_ENV), OS.get_user_data_dir()).is_empty()
		and is_inside(ProjectSettings.globalize_path(hub.app.dir), OS.get_environment(SANDBOX_ENV)),
		"Disposable test scope")
	if failures:
		quit(1)
		return
	var bank := Node3D.new()
	root.add_child(bank)
	# The bank and its study have the same 20-fold miniature transform.
	bank.scale = Vector3.ONE * 20.0
	var bead := Node3D.new()
	bank.add_child(bead)
	bead.position = Vector3(48.0, 8.8, -20.0) * WONDERS.CM
	bead.rotation = Vector3(0.1, 0.2, -0.1)
	bead.scale = Vector3(0.8, 1.0, 0.8)
	var original_rotation := bead.rotation
	var original_scale := bead.scale
	var w := WONDERS.new()
	bank.add_child(w)
	w.setup(bead)
	var hits: Array[Vector3] = []
	w.drop_fell.connect(func(at: Vector3) -> void: hits.append(at))
	_check(w._tufts.size() == 3 and w._rings.size() == 2, "Small discoveries are built once")
	_check(w.find_children("*", "CollisionObject3D", true, false).is_empty()
		and w.find_children("*", "Control", true, false).is_empty(),
		"Nothing intercepts movement, touch or prompts")
	for site: Vector2 in WONDERS.GRASS_SITES:
		_check(site.x >= 3.0 and site.x <= 135.0 and site.y >= 0.0 and site.y <= 50.0,
			"Grass stays in the quiet bank")
	_advance(w, 1.0, Vector3(3, 0, 0))
	_check(w._tufts[0].bend.length() < 0.001 and hits.is_empty(), "Distant discoveries stay quiet")
	_advance(w, 0.55, Vector3(24.5, 8.5, 0))
	_check(w._tufts[0].bend.length() > 0.30, "Wet blades yield beside the walker")
	_advance(w, 2.0, Vector3(40, 15, 0))
	_check(w._tufts[0].bend.length() < 0.003, "Blades spring back after the walker passes")
	_advance(w, 0.25, Vector3(47, 20, 0))
	w.advance(0.025, Vector3(48, 20, 0))
	_check(not bead.rotation.is_equal_approx(original_rotation) and bead.scale.is_equal_approx(original_scale),
		"The clover bead can tilt without changing its owned scale")
	_advance(w, 2.0, Vector3(86, 39, 0))
	var impact: Vector3 = w._shelter.to_global(WONDERS.IMPACT * WONDERS.CM)
	_check(hits.size() == 1 and hits[0].distance_to(impact) < 0.001,
		"A single drop lands on the cupped leaf in world space")
	_check(w._phase == WONDERS.DropPhase.RING and w._rings[0].visible,
		"The impact leaves a visible ring")
	_advance(w, 12.0, Vector3(86, 39, 0))
	_check(hits.size() == 1 and w._phase == WONDERS.DropPhase.REST,
		"Lingering never creates a stream of drops")
	_advance(w, 0.5, Vector3(115, 45, 0))
	_check(w._phase == WONDERS.DropPhase.READY, "The leaf gathers dew while the walker is away")
	_advance(w, 2.0, Vector3(86, 39, 0))
	_check(hits.size() == 2, "A return visit can notice the drop again")
	w.reset()
	_check(w._phase == WONDERS.DropPhase.READY and not w._rings[0].visible
		and bead.rotation.is_equal_approx(original_rotation) and bead.scale.is_equal_approx(original_scale),
		"Reset restores the physical effects without touching the bead scale")
	bank.free()
	print("HOLLOW_SOLITARY_WONDERS ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)
