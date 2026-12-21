extends RefCounted
## Per-actor additions to the imported facial controls. Geometry is prepared once.

const HairFinish := preload("res://features/character/chibi_hair_finish.gd")
static var _fringe_meshes: Dictionary = {}

var skin: MeshInstance3D
var eyes: MeshInstance3D
var mouth: MeshInstance3D
var skin_tint: ShaderMaterial
var blush: ShaderMaterial
var round_mouth: MeshInstance3D
var round_base: Transform3D
var curious_mouth: MeshInstance3D
var tongue: MeshInstance3D
var curious_mouth_base: Transform3D
var extra: Dictionary = {}
var fringe_parts: Array[MeshInstance3D] = []
var brow_parts: Array[MeshInstance3D] = []
var fringe_indices: Array[int] = []
var brow_indices: Array[int] = []
var jaw_index := -1
var mouth_rest: Transform3D
var cached_bounds: AABB
var smile_bounds: AABB
var blush_materials: Array[StandardMaterial3D] = []
var blush_alpha: Array[float] = []
var mouth_materials: Array[StandardMaterial3D] = []
var mouth_alpha: Array[float] = []
var _originals: Array[Dictionary] = []
var _remembered: Dictionary = {}
var _bound := false

func bind(actor: Node, hair_finish_enabled := true) -> void:
	release()
	for node in actor.find_children("*", "MeshInstance3D", true, false):
		var m := node as MeshInstance3D
		if str(m.name).begins_with("Chibi Face"):
			skin = m
		elif str(m.name) == "ExpressionEyes":
			eyes = m
		elif str(m.name) == "ExpressionMouth":
			mouth = m
	if skin == null or eyes == null or mouth == null:
		return
	for part in [skin, eyes, mouth]:
		if not part.mesh is ArrayMesh or part.mesh.get_blend_shape_count() == 0:
			return
	_remember(skin)
	_remember(eyes)
	_remember(mouth)
	# Fade any authored blush surface during the inspection pose.
	for node in actor.find_children("*", "MeshInstance3D", true, false):
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh == null:
			continue
		for surface in mesh_instance.mesh.get_surface_count():
			var material := mesh_instance.get_active_material(surface)
			if material is StandardMaterial3D and "blush" in material.resource_name.to_lower():
				_remember(mesh_instance)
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

	mouth_rest = mouth.transform
	jaw_index = _append_deformation(skin, "StudyJaw", "jaw")
	for node in actor.find_children("*", "MeshInstance3D", true, false):
		var instance := node as MeshInstance3D
		var label := str(instance.name)
		if label.begins_with("Fringe") or label == "Group Hero Chestnut":
			_remember(instance)
			fringe_parts.append(instance)
			fringe_indices.append(_append_deformation(instance, "StudyFringe", "fringe"))
			if hair_finish_enabled and label == "Group Hero Chestnut":
				HairFinish.prepare(instance)
		elif label == "Brow" or label == "Brow_001":
			_remember(instance)
			brow_parts.append(instance)
			brow_indices.append(_append_deformation(instance, "StudyBrow", "brow"))
	_prepare_mouth_materials()
	cached_bounds = _posed_mouth_bounds()
	var smile_index := mouth.find_blend_shape_by_name("StudySmile")
	if smile_index >= 0:
		mouth.set_blend_shape_value(smile_index, 1.0)
		smile_bounds = _posed_mouth_bounds()
		mouth.set_blend_shape_value(smile_index, 0.0)
	else:
		smile_bounds = cached_bounds
	_make_mouth_patches()
	if curious_mouth == null:
		release()
		return
	_bound = true
	apply(0.0, 0.0, 0.0)


func _remember(m: MeshInstance3D) -> void:
	if _remembered.has(m.get_instance_id()):
		return
	_remembered[m.get_instance_id()] = true
	var surfaces: Array[Material] = []
	if m.mesh != null:
		for i in m.mesh.get_surface_count():
			surfaces.append(m.get_surface_override_material(i))
	_originals.append({"node": m, "mesh": m.mesh, "override": m.material_override,
		"overlay": m.material_overlay, "surfaces": surfaces, "transform": m.transform})


func release() -> void:
	if is_instance_valid(curious_mouth):
		curious_mouth.visible = false
		curious_mouth.queue_free()
	if is_instance_valid(tongue):
		tongue.visible = false
		tongue.queue_free()
	if is_instance_valid(round_mouth):
		round_mouth.visible = false
		round_mouth.queue_free()
	for original in _originals:
		var m: MeshInstance3D = original.node
		if not is_instance_valid(m):
			continue
		m.mesh = original.mesh
		m.material_override = original.override
		m.material_overlay = original.overlay
		if m == mouth:
			m.transform = original.transform
		for i in original.surfaces.size():
			m.set_surface_override_material(i, original.surfaces[i])
	_originals.clear()
	_remembered.clear()
	_bound = false
	skin = null
	eyes = null
	mouth = null
	curious_mouth = null
	round_mouth = null
	tongue = null
	skin_tint = null
	blush = null
	extra.clear()
	fringe_parts.clear()
	brow_parts.clear()
	fringe_indices.clear()
	brow_indices.clear()
	blush_materials.clear()
	blush_alpha.clear()
	mouth_materials.clear()
	mouth_alpha.clear()


func apply(curiosity: float, delight: float, surprise: float, speaking := false) -> void:
	if not _bound:
		return
	curiosity = clampf(curiosity, 0.0, 1.0)
	delight = clampf(delight, 0.0, 1.0)
	surprise = clampf(surprise, 0.0, 1.0)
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
	_weight(mouth, "StudySmile", 0.0 if speaking else delight)

	var jaw := 0.0 if speaking else maxf(curiosity * 0.36, maxf(delight, surprise * 0.36))
	if jaw_index >= 0:
		skin.set_blend_shape_value(jaw_index, jaw)
	var lift := maxf(curiosity, maxf(delight * 0.85, surprise))
	for i in fringe_parts.size():
		if fringe_indices[i] >= 0:
			fringe_parts[i].set_blend_shape_value(fringe_indices[i], lift)
	for i in brow_parts.size():
		if brow_indices[i] >= 0:
			brow_parts[i].set_blend_shape_value(brow_indices[i], lift)
	mouth.transform = mouth_rest
	mouth.position.y -= 0.004 * jaw
	for i in mouth_materials.size():
		var colour := mouth_materials[i].albedo_color
		colour.a = mouth_alpha[i] * (1.0 if speaking else 1.0 - maxf(curiosity, surprise))
		mouth_materials[i].albedo_color = colour
	for patch in [curious_mouth, round_mouth, tongue]:
		if patch != null:
			patch.transform = mouth.transform
	if curious_mouth != null:
		curious_mouth.visible = not speaking and curiosity > 0.025 and surprise < 0.98
		curious_mouth.set_blend_shape_value(0, curiosity)
		var lip := curious_mouth.material_override as StandardMaterial3D
		var colour := lip.albedo_color
		colour.a = 1.0 - surprise
		lip.albedo_color = colour
	if round_mouth != null:
		round_mouth.visible = not speaking and surprise > 0.025
		round_mouth.set_blend_shape_value(0, surprise)
		var round_material := round_mouth.material_override as StandardMaterial3D
		var colour := round_material.albedo_color
		colour.a = surprise
		round_material.albedo_color = colour
	if tongue != null:
		tongue.visible = not speaking and delight > 0.65 and curiosity < 0.1 and surprise < 0.1
		tongue.set_blend_shape_value(0, delight)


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


func _prepare_mouth_materials() -> void:
	for surface in mouth.mesh.get_surface_count():
		var material := mouth.get_active_material(surface)
		if material is StandardMaterial3D:
			var copy := material.duplicate() as StandardMaterial3D
			copy.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mouth.set_surface_override_material(surface, copy)
			mouth_materials.append(copy)
			mouth_alpha.append(copy.albedo_color.a)


## The imported mouth is skinned entirely to the head. Use its same bind and
## skeleton for the apertures so they follow the posed face at every angle.
func _make_mouth_patches() -> void:
	if mouth.skin == null or mouth.get_node_or_null(mouth.skeleton) == null:
		return
	var skeleton := mouth.get_node(mouth.skeleton) as Skeleton3D
	if skeleton == null:
		return
	var head_bind := -1
	for i in mouth.skin.get_bind_count():
		var bone := mouth.skin.get_bind_bone(i)
		if bone >= 0 and bone < skeleton.get_bone_count() and skeleton.get_bone_name(bone).to_lower() == "head":
			head_bind = i
			break
	if head_bind < 0:
		return
	var centre := mouth.mesh.get_aabb().get_center()
	centre.z = mouth.mesh.get_aabb().end.z + 0.003
	var verts := PackedVector3Array()
	var colours := PackedColorArray()
	var indices := PackedInt32Array()
	var rows := [-1.30, -1.05, -0.78, 0.78, 1.05, 1.30]
	var tones := [Color(0.48, 0.20, 0.17, 0.0), Color(0.55, 0.25, 0.22, 0.85),
		Color(0.16, 0.035, 0.043), Color(0.16, 0.035, 0.043),
		Color(0.62, 0.29, 0.26, 0.85), Color(0.62, 0.29, 0.26, 0.0)]
	const STEPS := 48
	var parted_centre := centre
	for i in STEPS + 1:
		var x := -1.0 + 2.0 * float(i) / STEPS
		var taper := pow(maxf(0.0, 1.0 - x * x), 0.70)
		var curve := 0.20 * x * x + 0.40 * x
		for j in rows.size():
			verts.append(parted_centre + Vector3(x * 0.019, (curve + float(rows[j]) * taper) * 0.006, 0))
			colours.append(tones[j])
	for i in STEPS:
		for j in rows.size() - 1:
			var a := i * rows.size() + j
			var b := a + rows.size()
			indices.append_array(PackedInt32Array([a, b, a + 1, a + 1, b, b + 1]))
	var lip := StandardMaterial3D.new()
	lip.vertex_color_use_as_albedo = true
	lip.albedo_color = Color.WHITE
	curious_mouth = _patch("PartedMouth", verts, indices, colours, parted_centre, head_bind, skeleton, lip)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.16, 0.035, 0.043)
	round_mouth = _oval_patch("SurpriseMouth", centre,
		Vector2(0.012, 0.014), head_bind, skeleton, dark)
	var bounds := smile_bounds
	var tongue_centre := bounds.get_center()
	tongue_centre.y -= bounds.size.y * 0.23
	tongue_centre.z = bounds.end.z + 0.001
	var pink := StandardMaterial3D.new()
	pink.albedo_color = Color(0.65, 0.25, 0.31)
	tongue = _oval_patch("DelightTongue", tongue_centre,
		Vector2(bounds.size.x * 0.17, bounds.size.y * 0.10), head_bind, skeleton, pink)


func _oval_patch(label: String, centre: Vector3, radius: Vector2, head_bind: int,
		skeleton: Skeleton3D, material: StandardMaterial3D) -> MeshInstance3D:
	var verts := PackedVector3Array([centre])
	var indices := PackedInt32Array()
	for i in 32:
		var angle := TAU * float(i) / 32.0
		verts.append(centre + Vector3(cos(angle) * radius.x, sin(angle) * radius.y, 0))
	for i in 32:
		indices.append_array(PackedInt32Array([0, i + 1, (i + 1) % 32 + 1]))
	return _patch(label, verts, indices, PackedColorArray(), centre, head_bind, skeleton, material)


func _patch(label: String, vertices: PackedVector3Array, indices: PackedInt32Array,
		colours: PackedColorArray, centre: Vector3, head_bind: int, skeleton: Skeleton3D,
		material: StandardMaterial3D) -> MeshInstance3D:
	var base := PackedVector3Array()
	var normals := PackedVector3Array()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	for i in vertices.size():
		base.append(centre)
		normals.append(Vector3.BACK)
		bones.append_array(PackedInt32Array([head_bind, 0, 0, 0]))
		weights.append_array(PackedFloat32Array([1, 0, 0, 0]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = base
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	arrays[Mesh.ARRAY_INDEX] = indices
	if not colours.is_empty():
		arrays[Mesh.ARRAY_COLOR] = colours
	var shape := []
	shape.resize(Mesh.ARRAY_MAX)
	shape[Mesh.ARRAY_VERTEX] = vertices
	shape[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	mesh.add_blend_shape("Open")
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [shape])
	var patch := MeshInstance3D.new()
	patch.name = label
	patch.mesh = mesh
	patch.skin = mouth.skin
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	patch.material_override = material
	patch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mouth.get_parent().add_child(patch)
	patch.skeleton = patch.get_path_to(skeleton)
	patch.transform = mouth.transform
	patch.extra_cull_margin = 1.0
	patch.visible = false
	return patch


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

func _append_deformation(instance: MeshInstance3D, label: String, kind: String) -> int:
	var src := instance.mesh as ArrayMesh
	if src == null:
		return -1
	var index := src.get_blend_shape_count()
	var cache_fringe := kind == "fringe" and str(instance.name) == "Group Hero Chestnut"
	if cache_fringe and _fringe_meshes.has(src):
		var values: Array[float] = []
		for i in instance.get_blend_shape_count():
			values.append(instance.get_blend_shape_value(i))
		instance.mesh = _fringe_meshes[src]
		for i in values.size():
			instance.set_blend_shape_value(i, values[i])
		return index
	var dst := ArrayMesh.new()
	dst.blend_shape_mode = src.blend_shape_mode
	for i in index:
		dst.add_blend_shape(src.get_blend_shape_name(i))
	dst.add_blend_shape(label)
	for s in src.get_surface_count():
		var arrays := src.surface_get_arrays(s)
		var original := src.surface_get_blend_shape_arrays(s)
		var shapes: Array = []
		for shape in original:
			shapes.append(shape)
		var added: Array = []
		added.resize(Mesh.ARRAY_MAX)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var target := verts.duplicate()
		for j in verts.size():
			var p := verts[j]
			var delta := Vector3.ZERO
			if kind == "jaw":
				# Rotate the lower face about a hinge behind the jaw.
				var weight := (1.0 - smoothstep(0.745, 0.800, p.y))
				weight *= smoothstep(-0.14, 0.08, p.z)
				var pivot := Vector3(0, 0.780, -0.07)
				var rotated := (p - pivot).rotated(Vector3.RIGHT, 0.060) + pivot
				delta = (rotated - p) * weight
			elif kind == "fringe":
				var front := smoothstep(0.035, 0.13, p.z)
				var lower := 1.0 - smoothstep(0.94, 1.095, p.y)
				var centre := 1.0 - smoothstep(0.10, 0.205, absf(p.x))
				var w := front * lower * centre
				delta = Vector3(signf(p.x) * 0.009, 0.020, -0.002) * w
			elif kind == "brow":
				var cx := 0.094 * signf(p.x)
				var arch := 1.0 - smoothstep(0.0, 0.042, absf(p.x - cx))
				delta.y = 0.003 + 0.004 * arch
			if src.blend_shape_mode == Mesh.BLEND_SHAPE_MODE_RELATIVE:
				target[j] = delta
			else:
				target[j] = p + delta
		added[Mesh.ARRAY_VERTEX] = target
		if arrays[Mesh.ARRAY_NORMAL] != null:
			added[Mesh.ARRAY_NORMAL] = arrays[Mesh.ARRAY_NORMAL]
		if arrays[Mesh.ARRAY_TANGENT] != null:
			added[Mesh.ARRAY_TANGENT] = arrays[Mesh.ARRAY_TANGENT]
		shapes.append(added)
		dst.add_surface_from_arrays(src.surface_get_primitive_type(s), arrays, shapes)
		dst.surface_set_material(s, src.surface_get_material(s))
	if cache_fringe:
		_fringe_meshes[src] = dst
	var values: Array[float] = []
	for i in instance.get_blend_shape_count():
		values.append(instance.get_blend_shape_value(i))
	instance.mesh = dst
	for i in values.size():
		instance.set_blend_shape_value(i, values[i])
	return index
