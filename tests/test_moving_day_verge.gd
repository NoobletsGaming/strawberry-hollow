extends "res://tests/sandboxed_test.gd"
## Check the tree across the drive in the same level as the moving family.
const OPEN := preload("res://levels/act_i/opening.tscn")
const GREEN := preload("res://levels/act_i/layout/first_clover/green.gdshader")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _expect(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + what)

func _run() -> void:
	# The rooted flower must remain solid in both the colour and shadow passes.
	var shader_text: String = GREEN.code
	_expect(not shader_text.contains("discard") and not shader_text.contains("FRAGCOORD"),
		"The follow lens never leaves a screen-door flower silhouette")
	_expect(shader_text.contains("bend_about(turn, lens_axis") and shader_text.contains("NORMAL = normalize"),
		"The lens response rotates the rooted flower and its normals together")
	_expect(shader_text.contains("t <= 0. || t >= 1.") and shader_text.contains(".46 * u * u"),
		"The flower response uses the camera-to-player segment and a tapered crown")
	var opening = OPEN.instantiate()
	opening.automatic = false
	root.add_child(opening)
	var stage = opening.stage
	var verge := stage.get_node_or_null("WaysideCherry") as Node3D
	_expect(verge != null, "The driveway has a planted tree")
	if verge:
		var bark := verge.find_child("Bark", true, false) as MeshInstance3D
		var blossom := verge.find_child("OrchardPink", true, false) as MeshInstance3D
		_expect(bark != null and blossom != null, "Bark and blossom are separate models")
		_expect(verge.find_children("*", "CollisionObject3D", true, false).is_empty(),
			"The tree adds no new obstacle to the road or the dog walk")
		_expect(verge.global_position.distance_to(Vector3(-7.3, 0, 20.3)) < 0.02,
			"Tree stays at the measured level verge")
		if bark and blossom:
			var wood := bark.global_transform * bark.get_aabb()
			var crown := blossom.global_transform * blossom.get_aabb()
			_expect(wood.position.y < -0.04 and wood.end.y > 2.0, "Root flare enters the lawn")
			_expect(crown.position.y > 1.0 and crown.end.y < 5.5,
				"Blossoms stay above the walking height of the terrier")
			_expect(wood.intersects(crown), "Crown and fork overlap")
		var count := verge.get_child_count()
		opening._on_ride_finished()
		opening.advance(2.02)
		_expect(verge.is_visible_in_tree() and verge.get_child_count() == count,
			"The same tree remains in place at the cut to the driveway")
	opening.queue_free()
	await opening.tree_exited
	await process_frame
	print("WAYSIDE CHERRY ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
