extends "res://tests/sandboxed_test.gd"
## The skin finish uses the native face UVs without changing the mesh, its
## blend shapes, skin binding or the independent materials of another actor.

const CHIBI := preload("res://features/character/chibi_visual.tscn")
const SKIN := preload("res://features/character/finishes/skin_finish.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if ok: print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)

func _face(visual: Node3D) -> MeshInstance3D:
	for child in visual.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		if part != null and "chibi face" in str(part.name).to_lower(): return part
	return null

func _run() -> void:
	var first := CHIBI.instantiate() as Node3D
	var face := _face(first)
	if face == null or face.mesh == null:
		_check(false, "Native Chibi face exists")
		first.free()
		quit(1)
		return
	var source := face.mesh
	var skin := face.skin
	var uv: PackedVector2Array = source.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
	var shapes: int = source.get_blend_shape_count()
	root.add_child(first)
	var second := CHIBI.instantiate() as Node3D
	root.add_child(second)
	var other := _face(second)
	var mat := face.get_active_material(0) as StandardMaterial3D
	var other_mat := other.get_active_material(0) as StandardMaterial3D if other != null else null
	_check(face.mesh == source and face.skin == skin and shapes >= 18 and face.mesh.get_blend_shape_count() == shapes \
		and face.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV] == uv,
		"The original face mesh, UVs, skin and facial shapes remain intact")
	_check(mat != null and mat.albedo_texture != null and mat.normal_enabled and mat.normal_texture != null,
		"The face carries fine colour and normal detail")
	_check(mat != null and other_mat != null and mat != other_mat and mat.resource_name == other_mat.resource_name,
		"The skin finish remains private to each actor and keeps its native name")
	if shapes > 0 and other != null:
		face.set_blend_shape_value(0, .65)
		_check(is_equal_approx(face.get_blend_shape_value(0), .65) and is_zero_approx(other.get_blend_shape_value(0)),
			"Facial acting remains independent across actors")
		face.set_blend_shape_value(0, 0.)
	_check(SKIN._blush(Vector3(.104, .795, .15)) > .85 and SKIN._blush(Vector3(0., 1.05, .15)) < .01 \
		and SKIN._blush(Vector3(0., .795, -.18)) < .01, "Warmth follows cheeks and nose, away from the scalp")
	first.free()
	second.free()
	await process_frame
	await process_frame
	print("HOLLOW SKIN FINISH ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
