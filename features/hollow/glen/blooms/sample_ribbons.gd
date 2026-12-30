extends Node3D
## Three hanging dye samples. Mount at the workbank site frame. The rail and
## spools belong to the workbank; this node adds only the hanging cloth.

const SURFACE := preload("res://features/hollow/glen/blooms/sample_ribbons.gdshader")
const KINDS := ["bilberry", "marigold", "lilac"]
const PIGMENTS := [Color("485a9e"), Color("cb702f"), Color("ab88c4")]
const SPACING := 0.57

static var _cloth: ArrayMesh
var _known: Dictionary = {}
var _materials: Array[ShaderMaterial] = []
var _built := false


static func _path(t: float) -> Vector3:
	if t < 0.30:
		return Vector3(0, 0.737, -0.980).bezier_interpolate(Vector3(0, 0.860, -0.990),
			Vector3(0, 0.877, -0.888), Vector3(0, 0.837, -0.805), t / 0.30)
	if t < 0.90:
		return Vector3(0, 0.837, -0.805).bezier_interpolate(Vector3(0, 0.775, -0.747),
			Vector3(0, 0.505, -0.731), Vector3(0, 0.365, -0.745), (t - 0.30) / 0.60)
	return Vector3(0, 0.365, -0.745).bezier_interpolate(Vector3(0, 0.341, -0.748),
		Vector3(0, 0.344, -0.731), Vector3(0, 0.352, -0.717), (t - 0.90) / 0.10)


## One closed, gently folded strip, shared by all three samples.
static func _make_cloth() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows := 49
	var columns := 5
	for face in 2:
		var sign_value := 1.0 if face == 0 else -1.0
		for i in rows:
			var t := float(i) / float(rows - 1)
			var centre := _path(t)
			centre.x += 0.004 * sin(PI * t) * sin(4.0 * t)
			var tangent := (_path(minf(1.0, t + 0.001)) - _path(maxf(0.0, t - 0.001))).normalized()
			var normal := tangent.cross(Vector3.RIGHT).normalized()
			for j in columns:
				var u := float(j) / float(columns - 1) * 2.0 - 1.0
				var width := 0.022 * (1.0 + 0.025 * sin(PI * 12.0 * t))
				var p := centre + Vector3.RIGHT * u * width + normal * (0.0015 * (1.0 - u * u) + sign_value * 0.0007)
				tool.set_uv(Vector2((u + 1.0) * 0.5, t))
				tool.set_normal(normal * sign_value)
				tool.add_vertex(p)
			if i > 0:
				for j in columns - 1:
					var a := face * rows * columns + (i - 1) * columns + j
					var b := a + columns
					var indices: Array = [a, a + 1, b, a + 1, b + 1, b] if face == 0 else [a, b, a + 1, a + 1, b, b + 1]
					for index in indices:
						tool.add_index(index)
	# Sewn edges and the two short hems close the thin strip.
	var layer := rows * columns
	for i in rows - 1:
		for edge: int in [0, columns - 1]:
			var a := i * columns + edge
			var b := a + columns
			for index in [a, b, a + layer, b, b + layer, a + layer]:
				tool.add_index(index)
	for row: int in [0, rows - 1]:
		for j in columns - 1:
			var a := row * columns + j
			for index in [a, a + 1, a + layer, a + 1, a + 1 + layer, a + layer]:
				tool.add_index(index)
	return tool.commit()


func setup() -> void:
	if _built:
		return
	if _cloth == null:
		_cloth = _make_cloth()
	for i in KINDS.size():
		var mat := ShaderMaterial.new()
		mat.shader = SURFACE
		mat.set_shader_parameter("source_kind", i)
		mat.set_shader_parameter("pigment", PIGMENTS[i])
		mat.set_shader_parameter("phase", float(i) * 2.1)
		_materials.append(mat)
		var ribbon := MeshInstance3D.new()
		ribbon.name = "Sample_%s" % KINDS[i]
		ribbon.mesh = _cloth
		ribbon.material_override = mat
		ribbon.position.x = (float(i) - 1.0) * SPACING
		ribbon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ribbon)
	_build_complete()


func _build_complete() -> void:
	_built = true
	_apply()


## Stable pigment ids from the dye press. Unknown ids and duplicates are safe.
func show_samples(known: Array) -> void:
	_known.clear()
	for id in known:
		var key := str(id)
		if key in KINDS:
			_known[key] = true
	if _built:
		_apply()


func _apply() -> void:
	for i in KINDS.size():
		_materials[i].set_shader_parameter("dyed", _known.has(KINDS[i]))
