extends "res://tests/sandboxed_test.gd"
## Custom solids have outward normals and clockwise front faces.

const HAZEL = preload("res://features/hollow/glen/visitors/hazel/hazel.gd")
const ATELIER = preload("res://features/hollow/glen/visitors/cress/atelier.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check_mesh(node: MeshInstance3D, label: String) -> void:
	var arrays := node.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var inward := 0
	var tested := 0
	for i in range(0,indices.size()-2,3):
		var a := indices[i]
		var b := indices[i+1]
		var c := indices[i+2]
		var cross := (vertices[b]-vertices[a]).cross(vertices[c]-vertices[a])
		if cross.length_squared() < 0.00000000000001:
			continue
		tested += 1
		if cross.dot(normals[a]+normals[b]+normals[c]) < 0.0:
			inward += 1
	if tested == 0 or float(inward)/float(tested) < 0.98:
		failures += 1
		printerr("FAIL: ",label," clockwise triangles ",inward,"/",tested)

func _run() -> void:
	var hazel := HAZEL.new()
	root.add_child(hazel)
	hazel.setup()
	var head: Node3D = hazel.get("_head")
	var tail: Node3D = hazel.get("_tail")
	_check_mesh(head.get_child(0) as MeshInstance3D,"Hazel skull")
	_check_mesh(tail.get_child(0) as MeshInstance3D,"Hazel tail")
	var host := Node3D.new()
	root.add_child(host)
	var anchors := {}
	for bone: String in ["head","spine","pelvis","arm_l","arm_r","leg_l","leg_r","wing_l","wing_r"]:
		var anchor := Node3D.new()
		host.add_child(anchor)
		anchors[bone]=anchor
	var art := ATELIER.new()
	art.build(anchors)
	var found := false
	for child: Node in (anchors.head as Node3D).get_children():
		if child is MeshInstance3D:
			var mesh := child as MeshInstance3D
			var material := mesh.mesh.surface_get_material(0) as ShaderMaterial
			if material != null and material.shader.resource_path.ends_with("face.gdshader"):
				_check_mesh(mesh,"Cress skull")
				found = true
				break
	if not found:
		failures += 1
		printerr("FAIL: Cress face mesh missing")
	hazel.free()
	host.free()
	if failures == 0:
		print("PASS: Hazel and Cress solids have clockwise front faces")
	quit(1 if failures else 0)
