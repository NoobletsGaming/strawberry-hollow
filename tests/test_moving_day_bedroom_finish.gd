extends "res://tests/sandboxed_test.gd"
## The bedroom finish preserves the imported furniture and anchors it to the floor.

const BED := preload("res://features/houses/family_house/bedroom/bed.glb")
const FINISH := preload("res://features/act_opening/bedroom_finish.gd")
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
	var bed := BED.instantiate() as Node3D
	host.add_child(bed)
	bed.position = Vector3(3.1, 3.0, -2.75)
	var carton := Node3D.new()
	host.add_child(carton)
	var panel := MeshInstance3D.new()
	panel.mesh = BoxMesh.new()
	var paper := StandardMaterial3D.new()
	paper.albedo_color = Color("bd8955")
	panel.material_override = paper
	carton.add_child(panel)
	FINISH.setup(bed, carton, host)
	var quilt := false
	var oak := false
	for child in bed.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		for surface in part.mesh.get_surface_count():
			var material := part.get_active_material(surface) as ShaderMaterial
			if not material or not material.shader:
				continue
			quilt = quilt or "cells(vec3 p)" in material.shader.code
			oak = oak or "crossgrain" in material.shader.code
	_check(quilt, "The quilt uses the stitched cloth surface")
	_check(oak, "The oak retains a separate finish")
	_check(panel.material_override is ShaderMaterial, "The carton has a paper surface")
	var shade := host.get_node_or_null("BedContact") as MeshInstance3D
	_check(shade != null and absf(shade.global_position.y - 3.013) < 0.002,
		"The bed contact rests on the floor")
	_check(host.has_node("CartonContact"), "The carton has floor contact")
	host.queue_free()
	print("MOVING_DAY_BEDROOM_FINISH ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)
