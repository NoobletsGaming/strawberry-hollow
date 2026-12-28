extends SceneTree
## Verify the native Rooftop visual and its equipment bindings.
## Run in an isolated profile with
## godot --headless --path . --script res://tools/launch.gd -- -- --headless --script res://tools/wardrobe/verify_fit.gd

const VISUAL := preload("res://features/character/chibi_visual.tscn")
const OUTFIT := preload("res://features/act_opening/chibi_outfit.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if not OS.get_cmdline_user_args().is_empty():
		_fail("Legacy outfit fit options are retired.")
		return
	var model := VISUAL.instantiate() as Node3D
	root.add_child(model)
	var rigs := model.find_children("*", "Skeleton3D", true, false)
	if rigs.size() != 1:
		_fail("The shared Chibi visual must contain one skeleton.")
		return
	var rig := rigs[0] as Skeleton3D
	var skinned := 0
	for candidate in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := candidate as MeshInstance3D
		if mesh.skin == null:
			continue
		skinned += 1
		if mesh.get_node_or_null(mesh.skeleton) != rig:
			_fail("A native skin is bound to a different skeleton: " + str(mesh.name))
			return
	if skinned == 0:
		_fail("The shared visual has no skinned meshes.")
		return
	for kind in [OUTFIT.TRAINERS, OUTFIT.SCARF, OUTFIT.GOGGLES]:
		var parts := OUTFIT.parts_for(model, kind)
		if parts.is_empty():
			_fail("Missing native equipment: " + str(kind))
			return
		OUTFIT.set_parts_visible(parts, false)
		for part in parts:
			if (part as MeshInstance3D).visible or (part as MeshInstance3D).layers != 0:
				_fail("Could not hide native equipment: " + str(part.name))
				return
		OUTFIT.set_parts_visible(parts, true)
		for part in parts:
			if not (part as MeshInstance3D).visible or (part as MeshInstance3D).layers != 1:
				_fail("Could not restore native equipment: " + str(part.name))
				return
	print("Rooftop visual: ", rig.get_bone_count(), " bones, ", skinned, " skinned meshes. Native equipment toggles verified.")
	model.queue_free()
	await process_frame
	quit(0)


func _fail(message: String) -> void:
	printerr("CHIBI VISUAL CHECK FAILED: ", message)
	quit(1)
