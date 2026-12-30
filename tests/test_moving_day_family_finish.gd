extends "res://tests/sandboxed_test.gd"
## The family keeps the studio colours, with softer skin and hair highlights.

const FINISH := preload("res://features/act_opening/family/material_finish.gd")
const MUM := preload("res://features/act_opening/family/mum.gd")
const DAD := preload("res://features/act_opening/family/dad.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + label)

func _run() -> void:
	var host := Node3D.new()
	root.add_child(host)
	for actor_rig in [MUM.new(), DAD.new()]:
		var actor: Node3D = actor_rig.mount(host)
		_check(actor != null, "Studio rig mounts")
		if actor == null:
			continue
		var hair := false
		var skin := false
		var eyes := false
		for child in actor.find_children("*", "MeshInstance3D", true, false):
			var part := child as MeshInstance3D
			if not part.mesh:
				continue
			for i in part.mesh.get_surface_count():
				var mat := part.get_active_material(i) as BaseMaterial3D
				if not mat:
					continue
				var label := mat.resource_name.to_lower()
				if label.contains("chestnut"):
					hair = true
					_check(mat.roughness >= 0.649 and mat.metallic_specular <= 0.31, "Hair highlights stay soft")
					_check(mat.normal_enabled and mat.normal_texture != null and mat.uv1_triplanar,
						"Hair has fine grain on both UV and unwrapped surfaces")
				elif label.contains("peach") or label.contains("apricot"):
					skin = true
					_check(mat.roughness >= 0.639 and mat.vertex_color_use_as_albedo, "Skin keeps studio colour")
				elif label == "eye" or label == "glass":
					eyes = true
					_check(mat.roughness < 0.5, "Eyes retain their clear highlights")
		_check(hair and skin and eyes, "Studio hair, skin and eye surfaces are present")
	var source := StandardMaterial3D.new()
	source.resource_name = "Chestnut"
	source.roughness = 0.48
	var result := FINISH.finish(source)
	_check(result != source and is_equal_approx(source.roughness, 0.48), "Imported material remains unchanged")
	_check(FINISH.finish(source) == result, "The same source retains one shared finish")
	var dad := DAD.new()
	_check(dad.mount(host) != null, "Dad mounts for the photo reaction")
	dad.look(Vector3(0, 1.5, 3), 1.0)
	var relaxed: float = dad._eyes.get_blend_shape_value(dad._blink)
	dad.photo_lids(1.0)
	_check(dad._eyes.get_blend_shape_value(dad._blink) > relaxed + 0.25,
		"Dad's playful photo squint is visible")
	# Ride handoff can remove newly mounted rigs in the same simulation step.
	var transient := Node3D.new()
	root.add_child(transient)
	for rig in [MUM.new(), DAD.new()]:
		_check(rig.mount(transient) != null, "A transient rig mounts")
	root.remove_child(transient)
	transient.free()
	# Let the renderer register the skinned instances, then release the tree
	# before quitting. The dummy renderer can otherwise inspect a freed RID.
	await process_frame
	host.queue_free()
	await host.tree_exited
	await process_frame
	print("MOVING_DAY_FAMILY_FINISH ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)
