extends "res://tests/sandboxed_test.gd"
## Verify the shared root's physical grip, anchors and cloth movement contract.

const ROOT_SCENE := preload("res://features/environment/catching_root/catching_root.tscn")
const BARK := preload("res://features/environment/catching_root/bark_grain.gdshader")
const FLUTTER := preload("res://features/environment/catching_root/ribbon_flutter.gdshader")
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL ", message)


func _run() -> void:
	var body := ROOT_SCENE.instantiate() as StaticBody3D
	root.add_child(body)
	current_scene = body
	for _i in 4:
		await physics_frame

	var grip := body.get_node("Grip") as Marker3D
	var tip := body.get_node("RibbonTip") as Marker3D
	check(grip.position.distance_to(Vector3(0, 0.18, 0)) < 0.0001, "grip anchor")
	check(tip.position.distance_to(Vector3(0, 0.12, 0)) < 0.0001, "ribbon tip anchor")
	var space := body.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(Vector3(0, 0.4, 0), Vector3(0, -0.1, 0))
	var hit := space.intersect_ray(query)
	check(not hit.is_empty() and hit.get("collider") == body, "grip ray hits shared bark")
	if not hit.is_empty():
		var height: float = hit.position.y
		check(height >= 0.17 and height <= 0.19, "grip surface height")
		print("ROOT grip collision height_m=", height)

	var tails := 0
	var fixed := 0
	var bark_surfaces := 0
	var crossing_bark := false
	for child in body.find_children("*", "MeshInstance3D", true, false):
		var mesh := child as MeshInstance3D
		var name_text := str(mesh.name)
		for surface in mesh.mesh.get_surface_count():
			var override := mesh.get_surface_override_material(surface) as ShaderMaterial
			if override != null and override.shader == BARK:
				bark_surfaces += 1
				if "crossing bark" in name_text.to_lower().replace("_", " "):
					crossing_bark = true
				check(bool(override.get_shader_parameter("use_vertex_color")), "bark preserves vertex palette")
		if "Ribbon_LongTail" in name_text or "Ribbon_ShortTail" in name_text:
			tails += 1
			for surface in mesh.mesh.get_surface_count():
				var material := mesh.get_surface_override_material(surface) as ShaderMaterial
				check(material != null and material.shader == FLUTTER, "tail uses flutter shader")
				var arrays := mesh.mesh.surface_get_arrays(surface)
				var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
				var minimum := 1.0
				var maximum := 0.0
				for coord in uv:
					minimum = minf(minimum, coord.x)
					maximum = maxf(maximum, coord.x)
				check(minimum <= 0.2 and maximum >= 0.9, "tail UV spans fixed to free edge")
		elif "Ribbon_Wrap" in name_text or "Ribbon_Knot" in name_text:
			fixed += 1
			for surface in mesh.mesh.get_surface_count():
				check(mesh.get_surface_override_material(surface) == null, "knot and wrap remain rigid")
	check(crossing_bark, "main crossing uses the bark shader")
	check(bark_surfaces > 0, "bark uses the grain shader")
	check(tails == 2, "two named flutter tails")
	check(fixed == 2, "fixed wrap and knot")
	print("ROOT tails=", tails, " fixed=", fixed, " failures=", failures)
	current_scene = null
	body.queue_free()
	for _i in 4:
		await process_frame
	quit(1 if failures else 0)
