extends "res://tests/sandboxed_test.gd"

const ACTOR := preload("res://features/character/chibi.tscn")
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var first := ACTOR.instantiate() as Node3D
	var second := ACTOR.instantiate() as Node3D
	root.add_child(first)
	root.add_child(second)
	var hair_a := first.find_child("Group Hero Chestnut", true, false) as MeshInstance3D
	var hair_b := second.find_child("Group Hero Chestnut", true, false) as MeshInstance3D
	check(hair_a != null and hair_b != null, "Both actors have hair")
	if hair_a != null and hair_b != null:
		check(hair_a.mesh == hair_b.mesh, "Prepared hair mesh is shared")
		check(hair_a != hair_b, "Each actor owns its hair instance")
		check(hair_a.get_active_material(0) != hair_b.get_active_material(0),
			"Hair material state is per actor")
	var face_a = first.get_node("HeroFace")
	var face_b = second.get_node("HeroFace")
	face_a.automatic_blink = false
	face_b.automatic_blink = false
	face_a.transition_seconds = 0.0
	face_b.transition_seconds = 0.0
	face_a.set_expression("curious")
	face_b.set_expression("surprised")
	face_a.advance_face(0.0)
	face_b.advance_face(0.0)
	check(face_a.get_expression() == "curious" and face_b.get_expression() == "surprised",
		"Expressions remain independent")
	var details_a = face_a.get("_details")
	var details_b = face_b.get("_details")
	check(details_a.curious_mouth.visible and not details_a.round_mouth.visible
		and details_b.round_mouth.visible and not details_b.curious_mouth.visible,
		"Each actor displays its own expression")
	if hair_a != null and hair_b != null:
		var finished := hair_a.mesh
		face_b.set_hair_finish_enabled(false)
		check(hair_b.mesh != finished and hair_a.mesh == finished,
			"Disabling one actor's finish leaves the other unchanged")
		face_b.set_hair_finish_enabled(true)
		check(hair_b.mesh == finished, "Reenabled finish reuses the cached mesh")
		check(face_a.get_expression() == "curious" and face_b.get_expression() == "surprised",
			"Toggling hair leaves expressions independent")
	first.queue_free()
	second.queue_free()
	print("CHIBI_HAIR_FINISH failures=", failures)
	quit(1 if failures else 0)


func check(ok: bool, description: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL ", description)
