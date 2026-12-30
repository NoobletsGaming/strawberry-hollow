extends "res://tests/sandboxed_test.gd"
## The hip map retains the same print and Mum's ink as the open sheet.

const FOLDED := preload("res://features/character/finishes/folded_map.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, description: String) -> void:
	if ok: print("PASS: ", description)
	else:
		failures += 1
		printerr("FAIL: ", description)

func _run() -> void:
	var map := Node3D.new()
	root.add_child(map)
	FOLDED.build(map)
	var panel := map.get_node_or_null("PrintedSheet") as Node3D
	var front: MeshInstance3D = panel.find_child("BrochureFront", true, false) as MeshInstance3D if panel else null
	var ink: MeshInstance3D = panel.find_child("BackAtFour", true, false) as MeshInstance3D if panel else null
	var edges := map.get_node_or_null("FoldedEdges") as MeshInstance3D
	var stock: ShaderMaterial = front.material_override as ShaderMaterial if front else null
	_check(front != null and stock != null and stock.get_shader_parameter(&"print_art") is Texture2D,
		"The folded sheet uses the printed map and paper stock")
	_check(ink != null and ink.mesh != null and ink.mesh.get_surface_count() > 0,
		"The house and clock are the same drawn strokes as the open map")
	_check(edges != null and edges.mesh != null and edges.mesh.get_surface_count() == 1,
		"The folded paper edges are batched in one surface")
	if panel:
		var back := panel.find_child("BrochureBack", true, false) as Node3D
		var paper := panel.find_child("MapPaper", true, false) as Node3D
		_check(back != null and not back.visible and paper != null and not paper.visible,
			"Only the outward print is exposed over the folded edges")
	var children := map.get_child_count()
	FOLDED.build(map)
	_check(children == map.get_child_count(), "Building the folded map twice adds no duplicate sheets")
	map.free()
	await process_frame
	await process_frame
	print("HOLLOW FOLDED MAP ", "PASS" if failures == 0 else "FAIL")
	quit(0 if failures == 0 else 1)
