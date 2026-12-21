extends RefCounted
## Shared immutable hair geometry with actor-local material tint and weights.

# UV2 stores a coordinate across each lock and distance from tip to root.
# The noise follows those coordinates and fades below pixel resolution.
const STRAND_SHADER := """
shader_type spatial;
uniform vec4 base_color : source_color = vec4(1.0);

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1, 0)), f.x),
		mix(hash21(i + vec2(0, 1)), hash21(i + vec2(1)), f.x), f.y);
}
void fragment() {
	float variation = 0.0;
	float honey = 0.0;
	float carving = 0.0;
	if (UV2.x > -90.0) {
		float lock_id = floor(UV2.x / 32.0 + 0.5);
		float x = UV2.x - lock_id * 32.0;
		float t = UV2.y;
		float seed = hash21(vec2(lock_id, 4.3));
		float drift = (noise2(vec2(UV2.x * 1.4, t * 2.3)) - 0.5) * 0.23;
		float medium = noise2(vec2((UV2.x + drift) * 3.7, t * 2.0)) - 0.5;
		float fine = noise2(vec2((UV2.x + drift) * 15.0, t * 3.5)) - 0.5;
		float fine_filter = 1.0 - smoothstep(0.025, 0.12, fwidth(UV2.x));
		float medium_filter = 1.0 - smoothstep(0.10, 0.40, fwidth(UV2.x));
		float ends = smoothstep(0.0, 0.18, t) * (1.0 - smoothstep(0.84, 1.0, t));
		variation = (medium * 0.055 * medium_filter + fine * 0.025 * fine_filter) * ends;

		// A broad, curved stroke breaks across the lock, with a soft tapered end.
		float sweep = (seed - 0.5) * 0.75 + sin(t * 2.8 + seed * 4.0) * 0.28;
		float width = mix(0.38, 0.65, seed);
		float d = (x - sweep) / width;
		float stroke = exp(-d * d * 1.4);
		float length_mask = smoothstep(0.10 + seed * 0.10, 0.40, t)
			* (1.0 - smoothstep(0.64 + seed * 0.10, 0.96, t));
		honey = stroke * length_mask;
		// Unequal lengths and widths keep the carved groups from reading as stripes.
		float groove_x = sweep + (seed < 0.5 ? -0.72 : 0.72)
			+ sin(t * 5.0 + seed * 11.0) * 0.11;
		float groove_d = (x - groove_x) / mix(0.16, 0.23, seed);
		float long_mask = smoothstep(0.04 + seed * 0.12, 0.33, t)
			* (1.0 - smoothstep(0.63 + seed * 0.18, 0.98, t));
		float short_x = sweep - (seed < 0.5 ? -0.69 : 0.69)
			+ sin(t * 7.0 + seed * 9.0) * 0.12;
		float short_d = (x - short_x) / 0.15;
		float short_mask = smoothstep(0.19 + seed * 0.15, 0.46, t)
			* (1.0 - smoothstep(0.57, 0.79 + seed * 0.10, t));
		float groove_filter = 1.0 - smoothstep(0.05, 0.20, fwidth(UV2.x));
		carving = 0.70 * (exp(-groove_d * groove_d) * long_mask
			+ 0.64 * exp(-short_d * short_d) * short_mask) * groove_filter;
	}
	float grazing = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	vec3 tint = vec3(1.0 + variation * 1.08, 1.0 + variation, 1.0 + variation * 0.88);
	tint *= vec3(1.0 + 0.20 * honey, 1.0 + 0.12 * honey, 1.0 + 0.035 * honey);
	tint *= 1.0 - 0.19 * carving - 0.08 * grazing;
	ALBEDO = base_color.rgb * COLOR.rgb * tint;
	ROUGHNESS = 0.56 - 0.035 * honey + 0.025 * carving;
	SPECULAR = 0.40;
}
"""


static var _meshes: Dictionary = {}
static var _shader: Shader


## Prepare once per imported source mesh. Each actor keeps its own material.
static func prepare(instance: MeshInstance3D) -> void:
	var source := instance.mesh as ArrayMesh
	var original := instance.get_active_material(0) as StandardMaterial3D
	if source == null or source.get_surface_count() != 1 or original == null:
		return
	if original.albedo_texture != null or original.normal_texture != null or original.roughness_texture != null:
		return
	if not _meshes.has(source):
		var finished := _build(source)
		if finished == null:
			return
		_meshes[source] = finished
	if _shader == null:
		_shader = Shader.new()
		_shader.code = STRAND_SHADER
	var satin := ShaderMaterial.new()
	satin.shader = _shader
	satin.set_shader_parameter("base_color", original.albedo_color)
	var values: Array[float] = []
	for b in instance.get_blend_shape_count():
		values.append(instance.get_blend_shape_value(b))
	instance.mesh = _meshes[source]
	instance.material_override = satin
	for b in values.size():
		instance.set_blend_shape_value(b, values[b])


static func _root(parent: PackedInt32Array, index: int) -> int:
	while parent[index] != index:
		parent[index] = parent[parent[index]]
		index = parent[index]
	return index


static func _join(parent: PackedInt32Array, a: int, b: int) -> void:
	a = _root(parent, a)
	b = _root(parent, b)
	if a != b:
		parent[b] = a


static func _cell(p: Vector3, size: float) -> Vector3i:
	return Vector3i(floori(p.x / size), floori(p.y / size), floori(p.z / size))


static func _build(source: ArrayMesh) -> ArrayMesh:
	var arrays := source.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var triangles: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if vertices.size() < 100 or normals.size() != vertices.size() or triangles.is_empty():
		return null
	var parent := PackedInt32Array()
	parent.resize(vertices.size())
	var weld := {}
	for i in vertices.size():
		parent[i] = i
		var p := vertices[i]
		var key := Vector3i(roundi(p.x * 100000), roundi(p.y * 100000), roundi(p.z * 100000))
		if weld.has(key):
			_join(parent, i, weld[key])
		else:
			weld[key] = i
	for i in range(0, triangles.size(), 3):
		_join(parent, triangles[i], triangles[i + 1])
		_join(parent, triangles[i], triangles[i + 2])
	var groups := {}
	var group_ids := PackedInt32Array()
	group_ids.resize(vertices.size())
	for i in vertices.size():
		var id := _root(parent, i)
		group_ids[i] = id
		if not groups.has(id):
			groups[id] = []
		groups[id].append(i)
	# The small connected shells are the broad overlapping locks. Leave the
	# scalp, front fringe and sprout alone so their outlines stay intact.
	var locks := {}
	var lock_order := {}
	for id in groups:
		var members: Array = groups[id]
		if members.size() < 130 or members.size() > 300:
			continue
		var box := AABB(vertices[members[0]], Vector3.ZERO)
		for i in members:
			box = box.expand(vertices[i])
		if box.position.z > 0.09:
			continue
		lock_order[id] = locks.size()
		locks[id] = box
	if locks.is_empty():
		return null

	# Sample nearby locks for a restrained contact shadow in vertex colour.
	const CELL := 0.022
	var grid := {}
	for i in vertices.size():
		if not locks.has(group_ids[i]):
			continue
		var cell := _cell(vertices[i], CELL)
		if not grid.has(cell):
			grid[cell] = []
		grid[cell].append(i)
	# Keep existing UV2 untouched if a different asset uses it.
	if arrays[Mesh.ARRAY_TEX_UV2] != null and not arrays[Mesh.ARRAY_TEX_UV2].is_empty():
		return null
	var strand_uv := PackedVector2Array()
	strand_uv.resize(vertices.size())
	strand_uv.fill(Vector2(-100, 0))
	# Smooth centre lines through height samples for curved, irregular fibres.
	var centres := {}
	for id in locks:
		var box: AABB = locks[id]
		var bins := []
		for j in 9:
			bins.append({"sum": Vector3.ZERO, "count": 0})
		for i in groups[id]:
			var p := vertices[i]
			var t := clampf((p.y - box.position.y) / maxf(box.size.y, 0.001), 0.0, 1.0)
			var bin := mini(8, roundi(t * 8.0))
			bins[bin].sum += p
			bins[bin].count += 1
		var line := PackedVector3Array()
		for bin in bins:
			line.append(bin.sum / float(bin.count) if bin.count > 0 else box.get_center())
		centres[id] = line
	var moved := vertices.duplicate()
	var softened := normals.duplicate()
	var colors := PackedColorArray()
	if arrays[Mesh.ARRAY_COLOR] != null:
		colors = arrays[Mesh.ARRAY_COLOR].duplicate()
	if colors.size() != vertices.size():
		colors.resize(vertices.size())
		colors.fill(Color.WHITE)
	for i in vertices.size():
		var id := group_ids[i]
		if not locks.has(id):
			continue
		var box: AABB = locks[id]
		var p := vertices[i]
		var centre := box.get_center()
		var t := clampf((p.y - box.position.y) / maxf(box.size.y, 0.001), 0.0, 1.0)
		var end := 1.0 - smoothstep(0.07, 0.43, t)
		var falloff := smoothstep(0.0, 0.13, t) * (1.0 - smoothstep(0.82, 1.0, t))
		var radial := Vector3(centre.x, 0.0, centre.z + 0.05).normalized()
		var across := Vector3.UP.cross(radial).normalized()
		var line: PackedVector3Array = centres[id]
		var line_t := t * 8.0
		var low := mini(7, floori(line_t))
		var line_centre := line[low].lerp(line[low + 1], line_t - float(low))
		strand_uv[i] = Vector2(float(lock_order[id]) * 32.0
			+ (p - line_centre).dot(across) / 0.025, t)
		var width := (0.045 * sin(float(id) * 2.31) - 0.075 * end) * falloff
		var shift := clampf((p - centre).dot(across) * width, -0.0035, 0.0035)
		moved[i] = p + across * shift
		# A small, smooth displacement of the lowest rear tips breaks their
		# shared baseline. All upper locks and the satin normals stay unchanged.
		if box.position.y < 0.82 and centre.z < -0.06:
			var tip := 1.0 - smoothstep(0.0, 0.34, t)
			var stagger := 0.0025 * sin(float(lock_order[id]) * 2.31 + 0.7)
			moved[i].y += stagger * tip
		# Blend the imported normals toward the broad cross-section.
		var n := normals[i]
		var outward := Vector3(p.x - centre.x, 0.0, p.z - centre.z)
		if outward.length_squared() > 0.00001:
			outward = outward.normalized()
			if n.dot(outward) > 0.0:
				softened[i] = n.lerp(outward, 0.14 * falloff).normalized()
		var cell := _cell(p, CELL)
		var nearest := CELL
		for x in range(-1, 2):
			for y in range(-1, 2):
				for z in range(-1, 2):
					var key := cell + Vector3i(x, y, z)
					if not grid.has(key):
						continue
					for other in grid[key]:
						if group_ids[other] != id:
							nearest = minf(nearest, p.distance_to(vertices[other]))
		var contact := 1.0 - smoothstep(0.002, CELL, nearest)
		var shade := 1.0 - 0.17 * contact
		var band := 1.0 - smoothstep(0.0, 0.32, absf(t - 0.58))
		var tint := Color(shade * (1.0 + 0.035 * band), shade * (1.0 + 0.012 * band),
			shade * (1.0 - 0.018 * band), 1.0)
		colors[i] = colors[i] * tint

	var result := ArrayMesh.new()
	result.blend_shape_mode = source.blend_shape_mode
	for b in source.get_blend_shape_count():
		result.add_blend_shape(source.get_blend_shape_name(b))
	var shapes: Array = source.surface_get_blend_shape_arrays(0)
	if source.blend_shape_mode == Mesh.BLEND_SHAPE_MODE_NORMALIZED:
		for b in shapes.size():
			var shape: Array = shapes[b].duplicate()
			if shape[Mesh.ARRAY_VERTEX] != null:
				var points: PackedVector3Array = shape[Mesh.ARRAY_VERTEX].duplicate()
				for i in points.size():
					points[i] += moved[i] - vertices[i]
				shape[Mesh.ARRAY_VERTEX] = points
			if shape[Mesh.ARRAY_NORMAL] != null:
				var sn: PackedVector3Array = shape[Mesh.ARRAY_NORMAL].duplicate()
				for i in sn.size():
					sn[i] = (sn[i] + softened[i] - normals[i]).normalized()
				shape[Mesh.ARRAY_NORMAL] = sn
			shapes[b] = shape
	arrays[Mesh.ARRAY_VERTEX] = moved
	arrays[Mesh.ARRAY_NORMAL] = softened
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV2] = strand_uv
	result.add_surface_from_arrays(source.surface_get_primitive_type(0), arrays, shapes)
	result.surface_set_material(0, source.surface_get_material(0))
	return result
