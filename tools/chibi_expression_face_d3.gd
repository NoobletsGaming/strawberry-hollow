extends RefCounted
## Revision D3 study geometry and skin overlay on the live rig.

var skin: MeshInstance3D
var eyes: MeshInstance3D
var mouth: MeshInstance3D
var blush: ShaderMaterial
var skin_tint: ShaderMaterial
var curious_mouth: MeshInstance3D
var mouth_materials: Array[StandardMaterial3D] = []
var mouth_alpha: Array[float] = []
var curious_mouth_base: Transform3D
var tongue: MeshInstance3D
var interior: Array[MeshInstance3D] = []
var extra: Dictionary = {}
var blush_materials: Array[StandardMaterial3D] = []
var blush_alpha: Array[float] = []


func bind(actor: Node3D) -> void:
	for node in actor.find_children("*", "MeshInstance3D", true, false):
		var m := node as MeshInstance3D
		if str(m.name).begins_with("Chibi Face"):
			skin = m
		elif str(m.name) == "ExpressionEyes":
			eyes = m
		elif str(m.name) == "ExpressionMouth":
			mouth = m
	if skin == null or eyes == null or mouth == null:
		push_error("Expression D3: facial meshes missing")
		return
	# Fade any authored blush surface during the inspection pose.
	for node in actor.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		for surface in mesh_instance.mesh.get_surface_count():
			var material := mesh_instance.get_active_material(surface)
			if material is StandardMaterial3D and "blush" in material.resource_name.to_lower():
				var copy := material.duplicate() as StandardMaterial3D
				copy.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				mesh_instance.set_surface_override_material(surface, copy)
				blush_materials.append(copy)
				blush_alpha.append(copy.albedo_color.a)
	# The face carries its blush in vertex colors. Blend the cheek vertices
	# toward the nearby skin tone during inspection.
	skin_tint = ShaderMaterial.new()
	var skin_shader := Shader.new()
	skin_shader.code = """
shader_type spatial;
uniform float fade = 0.0;
varying vec3 local_p;
void vertex() { local_p = VERTEX; }
void fragment() {
	vec2 d = vec2((abs(local_p.x) - 0.101) / 0.055, (local_p.y - 0.793) / 0.043);
	float mask = exp(-dot(d, d) * 0.85) * smoothstep(0.065, 0.115, local_p.z);
	ALBEDO = mix(COLOR.rgb, vec3(1.0, 0.423, 0.207), mask * fade);
	ROUGHNESS = 0.56;
	SPECULAR = 0.48;
}
"""
	skin_tint.shader = skin_shader
	skin.material_override = skin_tint
	_add_shape(skin, "StudyCheeks", "cheeks")
	_add_shape(eyes, "StudyEyes", "eyes")
	_add_shape(eyes, "StudyLookUp", "lookup")
	_add_shape(mouth, "StudySmile", "smile")
	blush = ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back;
uniform float warmth = 0.0;
varying vec3 local_p;
void vertex() { local_p = VERTEX; }
void fragment() {
	float x = abs(local_p.x);
	float spread = mix(0.036, 0.052, warmth);
	vec2 d = vec2((x - 0.101) / spread, (local_p.y - 0.793) / 0.033);
	float mask = exp(-dot(d, d) * 1.65) * smoothstep(0.070, 0.115, local_p.z);
	ALBEDO = vec3(0.87, 0.25, 0.20);
	ROUGHNESS = 0.74;
	ALPHA = mask * mix(0.08, 0.67, warmth);
}
"""
	blush.shader = shader
	skin.material_overlay = blush
	_make_curious_mouth()



func apply(curiosity: float, delight: float) -> void:
	if blush == null:
		return
	for i in blush_materials.size():
		var colour := blush_materials[i].albedo_color
		colour.a = blush_alpha[i] * (1.0 - 0.85 * curiosity)
		blush_materials[i].albedo_color = colour
	skin_tint.set_shader_parameter("fade", curiosity * 0.90)
	var warmth := clampf(delight * 0.60, 0.0, 1.0)
	blush.set_shader_parameter("warmth", warmth)
	_weight(skin, "StudyCheeks", delight * 0.85)
	_weight(eyes, "StudyEyes", delight * 0.85)
	_weight(eyes, "StudyLookUp", curiosity)
	_weight(mouth, "StudySmile", delight)
	for i in mouth_materials.size():
		var colour := mouth_materials[i].albedo_color
		colour.a = mouth_alpha[i] * (1.0 - curiosity)
		mouth_materials[i].albedo_color = colour
	if curious_mouth != null:
		curious_mouth.visible = curiosity > 0.025
		curious_mouth.transform = curious_mouth_base * Transform3D(
			Basis.from_scale(Vector3(maxf(curiosity, 0.001), maxf(curiosity, 0.001), 1.0)), Vector3.ZERO)
	if tongue != null:
		tongue.visible = delight > 0.65
		if tongue.visible:
			var bounds := _posed_mouth_bounds()
			var centre := bounds.get_center()
			centre.y -= bounds.size.y * 0.23
			centre += Vector3(0.045, -0.035, 0.0)
			centre.z = bounds.end.z + 0.001
			tongue.transform = Transform3D(Basis.from_scale(Vector3(
				bounds.size.x * 0.17, bounds.size.y * 0.10, 0.001)), centre)


func _weight(mesh: MeshInstance3D, key: String, value: float) -> void:
	if mesh != null and extra.has(key):
		mesh.set_blend_shape_value(int(extra[key]), value)


func _add_shape(instance: MeshInstance3D, key: String, kind: String) -> void:
	var src := instance.mesh as ArrayMesh
	if src == null:
		return
	var dst := ArrayMesh.new()
	dst.blend_shape_mode = src.blend_shape_mode
	var happy := -1
	var surprise := -1
	for i in src.get_blend_shape_count():
		var shape := src.get_blend_shape_name(i)
		dst.add_blend_shape(shape)
		if shape == &"Happy": happy = i
		if shape == &"Surprise": surprise = i
	extra[key] = src.get_blend_shape_count()
	dst.add_blend_shape(key)
	for s in src.get_surface_count():
		var arrays := src.surface_get_arrays(s)
		var shapes := src.surface_get_blend_shape_arrays(s)
		var shape_arrays: Array = []
		for entry in shapes:
			shape_arrays.append(entry)
		var added: Array = shapes[0].duplicate()
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var target := verts.duplicate()
		var hv: PackedVector3Array = shapes[happy][Mesh.ARRAY_VERTEX] if happy >= 0 else verts
		var sv: PackedVector3Array = shapes[surprise][Mesh.ARRAY_VERTEX] if surprise >= 0 else verts
		for j in verts.size():
			var p := verts[j]
			var q := p
			if kind == "cheeks":
				var d := Vector2((absf(p.x) - 0.10) / 0.058, (p.y - 0.795) / 0.048)
				var w := exp(-d.length_squared() * 1.5) * smoothstep(0.065, 0.12, p.z)
				q += Vector3(signf(p.x) * 0.003, 0.004, 0.002) * w
			elif kind == "eyes":
				var cx := 0.082 * signf(p.x)
				q += Vector3((p.x - cx) * 0.01, -(p.y - 0.85) * 0.12, 0.001)
			elif kind == "lookup":
				var material_name := str(src.surface_get_material(s).resource_name) if src.surface_get_material(s) != null else ""
				if material_name != "M_Chibi_EyeDark":
					q.y += 0.007
					q.z += 0.0015
			elif kind == "smile":
				q = p + (hv[j] - p) * 0.9 + (sv[j] - p) * 0.35
				# Round the smile and give the curious onset a softer asymmetric edge.
				q.x *= 0.72
				q.y = 0.750 + (q.y - 0.750) * 1.05 + q.x * 0.035
				q.z += 0.0015
			target[j] = q
		added[Mesh.ARRAY_VERTEX] = target
		shape_arrays.append(added)
		dst.add_surface_from_arrays(src.surface_get_primitive_type(s), arrays, shape_arrays)
		dst.surface_set_material(s, src.surface_get_material(s))
	instance.mesh = dst


func _make_curious_mouth() -> void:
	# ExpressionMouth follows the head through a BoneAttachment3D. Its
	# coordinates are local to the attachment, and it has no Skin resource.
	var bounds := mouth.mesh.get_aabb()
	var centre := bounds.get_center()
	for surface in mouth.mesh.get_surface_count():
		var material := mouth.get_active_material(surface)
		if material is StandardMaterial3D:
			var copy := material.duplicate() as StandardMaterial3D
			copy.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mouth.set_surface_override_material(surface, copy)
			mouth_materials.append(copy)
			mouth_alpha.append(copy.albedo_color.a)
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 32
	sphere.rings = 12
	curious_mouth = MeshInstance3D.new()
	curious_mouth.name = "StudyCuriousMouth"
	curious_mouth.mesh = sphere
	curious_mouth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.16, 0.035, 0.043)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = true
	mat.render_priority = 127
	curious_mouth.material_override = mat
	curious_mouth.extra_cull_margin = 1.0
	mouth.add_child(curious_mouth)
	centre += Vector3(0.045, -0.035, 0.0)
	centre.z = bounds.end.z + 0.003
	curious_mouth_base = Transform3D(
		Basis.from_scale(Vector3(0.012, 0.014, 0.001)), centre)
	curious_mouth.transform = curious_mouth_base
	curious_mouth.visible = false
	tongue = MeshInstance3D.new()
	tongue.name = "StudyDelightTongue"
	tongue.mesh = sphere
	tongue.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tongue.extra_cull_margin = 1.0
	var pink := StandardMaterial3D.new()
	pink.albedo_color = Color(0.65, 0.25, 0.31)
	pink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pink.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pink.no_depth_test = true
	pink.render_priority = 126
	tongue.material_override = pink
	mouth.add_child(tongue)
	var tongue_centre := centre + Vector3(0, -0.007, 0.001)
	tongue.transform = Transform3D(Basis.from_scale(Vector3(0.011, 0.0035, 0.001)), tongue_centre)
	tongue.visible = false

## Bounds of the live mouth after the face and study shapes are applied.
func _posed_mouth_bounds() -> AABB:
	var mesh := mouth.mesh as ArrayMesh
	var result := AABB()
	var initialized := false
	for surface in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(surface)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var shapes := mesh.surface_get_blend_shape_arrays(surface)
		for j in vertices.size():
			var base := vertices[j]
			var point := base
			for i in shapes.size():
				var weight := mouth.get_blend_shape_value(i)
				if weight == 0.0:
					continue
				var target: PackedVector3Array = shapes[i][Mesh.ARRAY_VERTEX]
				if target.size() != vertices.size():
					continue
				point += (target[j] if mesh.blend_shape_mode == Mesh.BLEND_SHAPE_MODE_RELATIVE
					else target[j] - base) * weight
			if not initialized:
				result = AABB(point, Vector3.ZERO)
				initialized = true
			else:
				result = result.expand(point)
	return result
