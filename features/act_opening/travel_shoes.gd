extends RefCounted
## A soft canvas slip-on for the travel stage. The original sockets and their
## visibility remain in charge, so the shoes still follow the foot bones.

const SIDES := 24
static var _model: ArrayMesh
static var _canvas_normal: Texture2D

static func finish(actor: Node3D) -> void:
	if not is_instance_valid(actor):
		return
	if not _model:
		_model = _build()
	for child in actor.find_children("TravelShoe*", "MeshInstance3D", true, false):
		var shoe := child as MeshInstance3D
		shoe.mesh = _model
		shoe.material_override = null

## The same shoe at real-world scale, for the pair beside the door.
static func prop() -> MeshInstance3D:
	if not _model:
		_model = _build()
	var shoe := MeshInstance3D.new()
	shoe.mesh = _model
	shoe.scale = Vector3(0.16, 0.15, 0.30)
	shoe.rotation.y = PI
	shoe.position.y = 0.075
	return shoe

static func _build() -> ArrayMesh:
	var result := ArrayMesh.new()
	var sole := _ring(0.49, 0.49, 0.0, -0.50)
	var welt := _ring(0.50, 0.50, 0.0, -0.30)
	var seam := _ring(0.48, 0.48, 0.0, -0.24)
	var vamp := _ring(0.42, 0.42, -0.015, -0.02)
	var cuff := _ring(0.27, 0.25, -0.16, 0.29)
	var lining := _ring(0.25, 0.23, -0.16, 0.20)
	_surface(result, [sole, welt], Color("e3c29a"), true)
	_surface(result, [welt, seam], Color("a47860"))
	_surface(result, [seam, vamp, cuff], Color("e7b68d"), false, true)
	_surface(result, [cuff, lining], Color("ecd0a8"))
	_seams(result)
	_tread(result)
	return result

static func _upper_point(side: float, angle: float, t: float) -> Vector3:
	var blend := clampf(t / 0.43, 0.0, 1.0)
	var high := clampf((t - 0.43) / 0.57, 0.0, 1.0)
	var rx := lerpf(lerpf(0.48, 0.42, blend), 0.27, high)
	var rz := lerpf(lerpf(0.48, 0.42, blend), 0.25, high)
	var z := lerpf(lerpf(0.0, -0.015, blend), -0.16, high)
	var y := lerpf(lerpf(-0.24, -0.02, blend), 0.29, high)
	return Vector3(side * cos(angle) * (rx + 0.006) * (0.94 + 0.06 * sin(angle)),
		y + 0.003, z + sin(angle) * (rz + 0.006))

static func _seams(mesh: ArrayMesh) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Curved stitched panels run from the welt to the front of the opening.
	for side: float in [-1.0, 1.0]:
		for row in 16:
			for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1),
					Vector2(0, 1), Vector2(1, 0), Vector2(1, 1)]:
				var t: float = (float(row) + corner.y) / 16.0
				var a: float = 0.12 + 0.86 * t * t + (corner.x - 0.5) * 0.075
				tool.set_normal(Vector3(side, 0.6, sin(a) * 0.5).normalized())
				tool.add_vertex(_upper_point(side, a, t))
	tool.set_material(_mat(Color("f0cba1")))
	tool.commit(mesh)

static func _tread(mesh: ArrayMesh) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in range(-5, 6):
		var z := float(row) * 0.076
		var extent := 0.42 * sqrt(maxf(0.0, 1.0 - pow(z / 0.49, 2.0)))
		for col in 16:
			for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1),
					Vector2(0, 1), Vector2(1, 0), Vector2(1, 1)]:
				var x: float = lerpf(-extent, extent, (float(col) + corner.x) / 16.0)
				tool.set_normal(Vector3.DOWN)
				tool.add_vertex(Vector3(x, -0.502, z + 0.017 * sin(x * 36.0) + corner.y * 0.014))
	tool.set_material(_mat(Color("cda67e")))
	tool.commit(mesh)

static func _ring(rx: float, rz: float, center_z: float, y: float) -> PackedVector3Array:
	var points := PackedVector3Array()
	for i in SIDES:
		var a := TAU * float(i) / SIDES
		# A slightly wider toe gives the shoe its familiar outline.
		points.append(Vector3(cos(a) * rx * (0.94 + 0.06 * sin(a)), y, center_z + sin(a) * rz))
	return points

static func _surface(mesh: ArrayMesh, rings: Array, color: Color, bottom := false, canvas := false) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_smooth_group(0)
	for layer in range(rings.size() - 1):
		var low: PackedVector3Array = rings[layer]
		var high: PackedVector3Array = rings[layer + 1]
		for i in SIDES:
			var j := (i + 1) % SIDES
			for p: Vector3 in [low[i], low[j], high[j], low[i], high[j], high[i]]:
				tool.add_vertex(p)
	if bottom:
		var base: PackedVector3Array = rings[0]
		for i in SIDES:
			for p: Vector3 in [Vector3(0, -0.50, 0), base[(i + 1) % SIDES], base[i]]:
				tool.add_vertex(p)
	tool.generate_normals()
	var finish := _mat(color)
	if canvas:
		finish.uv1_triplanar = true
		finish.uv1_scale = Vector3.ONE * 3.0
		finish.normal_enabled = true
		finish.normal_texture = _woven_normal()
		finish.normal_scale = 0.34
	tool.set_material(finish)
	tool.commit(mesh)

static func _woven_normal() -> Texture2D:
	if _canvas_normal:
		return _canvas_normal
	var image := Image.create_empty(64, 64, false, Image.FORMAT_RGB8)
	for y in 64:
		for x in 64:
			var u := TAU * float(x) / 8.0
			var v := TAU * float(y) / 8.0
			var across := cos(u) * (0.7 + 0.3 * sin(v * 0.5))
			var along := cos(v) * (0.7 - 0.3 * sin(u * 0.5))
			image.set_pixel(x, y, Color(0.5 + across * 0.16, 0.5 + along * 0.16, 1.0))
	image.generate_mipmaps()
	_canvas_normal = ImageTexture.create_from_image(image)
	return _canvas_normal

static func _mat(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.77
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat
