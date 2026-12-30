extends "res://tests/sandboxed_test.gd"
## The bank finish must dress the real shared root without changing the
## contact markers, physical shapes, imported meshes or fixed cloth.

const FINISH := preload("res://features/hollow/bank/root_finish.gd")
const ROOT := preload("res://features/environment/catching_root/catching_root.tscn")
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	if ok:
		print("PASS: ", message)
	else:
		failures += 1
		push_error("FAIL: " + message)


func _run() -> void:
	var catching := ROOT.instantiate() as Node3D
	get_root().add_child(catching)
	catching.position = Vector3(-1.2, 0.4, 0.0)
	catching.scale = Vector3.ONE * 20.0
	var pose := catching.transform
	var grip := catching.get_node("Grip") as Marker3D
	var tip := catching.get_node("RibbonTip") as Marker3D
	var grip_pose := grip.transform
	var tip_pose := tip.transform
	var shapes := catching.find_children("*", "CollisionShape3D", true, false).size()
	var visual := catching.get_node("Visual") as Node3D
	var meshes := visual.find_children("*", "MeshInstance3D", true, false)
	var original_meshes: Array[Mesh] = []
	for item: MeshInstance3D in meshes:
		original_meshes.append(item.mesh)
	_check(not FINISH.dress(null), "An absent root is left untouched")
	_check(FINISH.dress(catching), "The shared bark, moss and linen are dressed")
	var bark := 0
	var moss := 0
	var fixed_cloth := 0
	var tails := 0
	for i in meshes.size():
		var item := meshes[i] as MeshInstance3D
		_check(item.mesh == original_meshes[i], "Imported geometry remains shared")
		if not item.mesh:
			continue
		for surface in item.mesh.get_surface_count():
			var material := item.get_surface_override_material(surface) as ShaderMaterial
			if not material or material.shader != FINISH.FINISH:
				continue
			var kind := int(material.get_shader_parameter(&"kind"))
			if kind == 0:
				bark += 1
			elif kind == 1:
				moss += 1
			elif kind == 2:
				if bool(material.get_shader_parameter(&"free_tail")):
					tails += 1
					var length_ := float(material.get_shader_parameter(&"tail_extent"))
					var is_long := str(item.name).to_lower().contains("longtail")
					_check(is_equal_approx(length_, 0.145 if is_long else 0.061),
						"Each tail bends over its own spatial extent")
				else:
					fixed_cloth += 1
		var fray := item.get_node_or_null("LinenFray") as MeshInstance3D
		if fray:
			_check(fray.mesh != null and item.mesh.get_aabb().grow(0.006).encloses(fray.mesh.get_aabb()),
				"Loose fibres remain beside the original cloth edge")
			var arrays := fray.mesh.surface_get_arrays(0)
			var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
			var attached := not uv.is_empty()
			for coord: Vector2 in uv:
				attached = attached and is_equal_approx(coord.x, 1.0)
			_check(attached, "Fibres share the free-edge animation envelope")
	_check(bark >= 7 and moss >= 3, "All bark and moss layers use the finish")
	_check(fixed_cloth > 0 and tails >= 2, "Fixed cloth remains fixed and both tails flutter")
	var frays := catching.find_children("LinenFray", "MeshInstance3D", true, false).size()
	_check(frays == 2, "Both free tails have attached fibres")
	_check(FINISH.dress(catching) and catching.find_children("LinenFray", "MeshInstance3D", true, false).size() == frays,
		"Dressing twice does not duplicate the fibres")
	_check(catching.transform.is_equal_approx(pose) and grip.transform.is_equal_approx(grip_pose)
		and tip.transform.is_equal_approx(tip_pose), "Root and contact markers do not move")
	_check(catching.find_children("*", "CollisionShape3D", true, false).size() == shapes,
		"Bark collision remains unchanged")
	catching.free()
	quit(1 if failures else 0)
