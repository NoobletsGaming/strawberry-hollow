extends "res://tests/sandboxed_test.gd"
## Geometry-only checks. No camera, GPU readback or game state is needed.

const SCENE := preload("res://features/hollow/homemaking/bark_wren.tscn")
const WREN := preload("res://features/hollow/homemaking/bark_wren.gd")
const PARTS := ["Moss", "Carving", "Eyes"]

var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + label)


func _run() -> void:
	var first := SCENE.instantiate() as WREN
	var second := SCENE.instantiate() as WREN
	_check(first != null and second != null, "The scene has a Node3D wren root")
	if first == null or second == null:
		if first != null:
			first.free()
		if second != null:
			second.free()
		quit(1)
		return
	# Both explicit construction before parenting and automatic construction
	# on ready must lead to the same three shared meshes.
	first.setup()
	root.add_child(first)
	root.add_child(second)
	first.setup()
	second.setup()
	_check(first.get_child_count() == 3 and second.get_child_count() == 3,
		"Ready and repeated setup do not duplicate pieces")
	_check(first.transform == Transform3D.IDENTITY and second.transform == Transform3D.IDENTITY,
		"The root remains at its soil-contact frame")
	var triangles := 0
	var top := -INF
	var bottom := INF
	var radius := 0.0
	var bill := false
	var tail := false
	var head := false
	var eye_left := false
	var eye_right := false
	for part: String in PARTS:
		var a := first.get_node_or_null(part) as MeshInstance3D
		var b := second.get_node_or_null(part) as MeshInstance3D
		_check(a != null and b != null, part + " is a mesh instance")
		if a == null or b == null:
			continue
		_check(a.transform == Transform3D.IDENTITY and a.get_child_count() == 0,
			part + " is static and in the root frame")
		_check(a.mesh != null and a.mesh == b.mesh, part + " shares its mesh")
		if a.mesh == null:
			continue
		var mesh := a.mesh as ArrayMesh
		_check(mesh != null and mesh.get_surface_count() == 1, part + " has one surface")
		if mesh == null or mesh.get_surface_count() != 1:
			continue
		var material := mesh.surface_get_material(0) as ShaderMaterial
		_check(material != null, part + " has its finish")
		if material != null:
			var expected := PARTS.find(part)
			# The named parts are ordered moss, carving, eyes. Shader kinds
			# are cut wood, moss, and the eye inlay.
			var kind := int([1, 0, 2][expected])
			_check(material.shader != null and int(material.get_shader_parameter(&"finish_kind")) == kind,
				part + " has the matching finish")
		var arrays := mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		_check(vertices.size() > 20 and normals.size() == vertices.size()
			and colours.size() == vertices.size(), part + " carries normals and colour")
		_check(indices.size() > 0 and indices.size() % 3 == 0, part + " has indexed triangles")
		triangles += int(float(indices.size()) / 3.0)
		var valid_indices := true
		for index: int in indices:
			if index < 0 or index >= vertices.size():
				valid_indices = false
				break
		_check(valid_indices, part + " indices are in range")
		var finite := true
		for p: Vector3 in vertices:
			if not p.is_finite():
				finite = false
				continue
			top = maxf(top, p.y)
			bottom = minf(bottom, p.y)
			radius = maxf(radius, Vector2(p.x, p.z).length())
			if part == "Carving":
				bill = bill or (p.x > .105 and p.y > .13 and p.y < .16)
				tail = tail or (p.x < -.08 and p.y > .213)
				head = head or (p.x > .030 and p.x < .065 and p.y > .18 and absf(p.z) > .015)
			elif part == "Eyes":
				eye_left = eye_left or p.z < -.02
				eye_right = eye_right or p.z > .02
		for n: Vector3 in normals:
			finite = finite and n.is_finite()
		_check(finite, part + " vertices and normals are finite")
	_check(triangles > 3000 and triangles < 24000, "The ornament has a modest shared triangle count")
	_check(radius <= .14, "The horizontal footprint fits the approved perch")
	_check(bottom < -.01 and bottom >= -.025, "The moss sinks slightly into the soil")
	_check(top >= .215 and top <= .26, "The raised tail fits the approved height")
	_check(bill and tail and head, "The +X bill, raised -X tail and round head are present")
	_check(eye_left and eye_right, "Both sides carry an eye inlay")
	_check(not first.is_processing() and not first.is_physics_processing()
		and not first.is_processing_input() and not first.is_processing_unhandled_input(),
		"The ornament has no movement or input loop")
	first.free()
	second.free()
	print("Bark Wren art checks ", checks, " failures ", failures, " triangles ", triangles,
		" radius ", radius, " vertical range ", bottom, " to ", top)
	quit(1 if failures else 0)
