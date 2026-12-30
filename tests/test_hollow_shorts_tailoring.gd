extends "res://tests/sandboxed_test.gd"
## Tailoring follows the native shorts without replacing the body or skin.

const NATIVE := preload("res://assets/characters/chibi_personality.scn")
const VISUAL := preload("res://features/character/chibi_visual.tscn")
const SHORTS := preload("res://features/character/finishes/shorts_tailoring.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if ok:
		print("PASS: ", message)
	else:
		failures += 1
		printerr("FAIL: ", message)

func _run() -> void:
	var native := NATIVE.instantiate() as Node3D
	var first := VISUAL.instantiate() as Node3D
	var second := VISUAL.instantiate() as Node3D
	root.add_child(native)
	root.add_child(first)
	root.add_child(second)
	var original := native.find_child("Group Shorts | lavender", true, false) as MeshInstance3D
	var a := first.find_child("Group Shorts | lavender", true, false) as MeshInstance3D
	var b := second.find_child("Group Shorts | lavender", true, false) as MeshInstance3D
	_check(original != null and a != null and b != null, "All three native shorts are present")
	if original and a and b:
		_check(SHORTS.uses_detail(a, 0) and SHORTS.uses_detail(b, 0), "Both pairs carry the tailored UVs")
		var source := original.mesh.surface_get_arrays(0)
		var result := a.mesh.surface_get_arrays(0)
		_check(source[Mesh.ARRAY_VERTEX] == result[Mesh.ARRAY_VERTEX] and
			source[Mesh.ARRAY_BONES] == result[Mesh.ARRAY_BONES] and
			source[Mesh.ARRAY_WEIGHTS] == result[Mesh.ARRAY_WEIGHTS], "Native vertices and skin are unchanged")
		_check(result[Mesh.ARRAY_TEX_UV2] is PackedVector2Array and
			result[Mesh.ARRAY_TEX_UV2].size() == result[Mesh.ARRAY_VERTEX].size(), "Every vertex has a seam coordinate")
		var ma := a.get_active_material(0) as StandardMaterial3D
		var mb := b.get_active_material(0) as StandardMaterial3D
		_check(ma != null and mb != null and ma != mb and ma.detail_enabled and
			ma.detail_normal != null and ma.detail_albedo != null, "Private cloth finishes retain their seam relief")
		_check(a.skin == original.skin and a.skeleton == original.skeleton, "The authored skin and skeleton path remain")
	native.free()
	first.free()
	second.free()
	await process_frame
	await process_frame
	print("HOLLOW SHORTS TAILORING ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
