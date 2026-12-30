extends RefCounted
## The pocket map is the same printed sheet and the same drawing used at lunch
## and on the bank. Its folded edges sit behind the exposed printed panel.

const PANEL := preload("res://features/houses/family_house/details/brochure_1.glb")
const STOCK := preload("res://features/hollow/bank/paper.gdshader")
const DRAWING := preload("res://features/hollow/bank/house_and_clock.gd")
const INK := Color("#386b68")

static func build(map: Node3D) -> void:
	if map == null or map.has_node("PrintedSheet"): return
	var panel := PANEL.instantiate() as Node3D
	if panel == null: return
	panel.name = "PrintedSheet"
	map.add_child(panel)
	# The page's local X/Z plane faces out from the back of her hip.
	var page_basis := Basis(Vector3.LEFT * 1.05, Vector3.FORWARD, Vector3.DOWN * (.17 / .21))
	panel.transform = Transform3D(page_basis, Vector3(.052, 0., -.012))
	for name: String in ["BrochureBack", "MapPaper"]:
		var hidden := panel.find_child(name, true, false) as Node3D
		if hidden: hidden.hide()
	var front := panel.find_child("BrochureFront", true, false) as MeshInstance3D
	if front:
		var paper := front.get_active_material(0) as StandardMaterial3D
		if paper and paper.albedo_texture:
			var stock := ShaderMaterial.new()
			stock.shader = STOCK
			stock.set_shader_parameter(&"print_art", paper.albedo_texture)
			stock.set_shader_parameter(&"panel", 1.)
			front.material_override = stock
	# These are the actual strokes Mum draws, including the hands of the clock.
	var drawing := DRAWING.new()
	drawing.build(panel, INK)
	_make_edges(map)

static func _make_edges(map: Node3D) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for layer in 3:
		var outline := _outline(layer)
		var front := -.0118 + float(layer) * .00265
		var back := front + .0019
		var face_color := Color("#ead8ad").lerp(Color("#d6bc88"), float(layer) * .14)
		var edge_color := Color("#d6c094").lerp(Color("#af9567"), float(layer) * .10)
		for i in outline.size():
			var a: Vector2 = outline[i]
			var b: Vector2 = outline[(i + 1) % outline.size()]
			var af := _point(a, front, layer)
			var bf := _point(b, front, layer)
			var ab := _point(a, back, layer)
			var bb := _point(b, back, layer)
			var c := _point(Vector2.ZERO, front, layer)
			var d := _point(Vector2.ZERO, back, layer)
			for p: Vector3 in [c, bf, af]: _vertex(surface, p, Vector3.FORWARD, face_color)
			for p: Vector3 in [d, ab, bb]: _vertex(surface, p, Vector3.BACK, face_color)
			var na := Vector3(a.x / .052, a.y / .085, 0.).normalized()
			var nb := Vector3(b.x / .052, b.y / .085, 0.).normalized()
			for p: Vector3 in [af, bf, bb, af, bb, ab]:
				_vertex(surface, p, na if p == af or p == ab else nb, edge_color)
	var paper := StandardMaterial3D.new()
	paper.resource_name = "Folded map paper edges"
	paper.vertex_color_use_as_albedo = true
	paper.vertex_color_is_srgb = true
	paper.roughness = .92
	paper.metallic_specular = .15
	paper.cull_mode = BaseMaterial3D.CULL_DISABLED
	surface.set_material(paper)
	var edges := MeshInstance3D.new()
	edges.name = "FoldedEdges"
	edges.mesh = surface.commit()
	map.add_child(edges)

static func _outline(layer: int) -> Array[Vector2]:
	var points: Array[Vector2] = []
	var rx := .0518 - float(layer) * .00022
	var ry := .0847 - float(layer) * .00018
	var radius := .0038
	for corner in 4:
		var sign_x := 1. if corner in [0, 3] else -1.
		var sign_y := 1. if corner in [0, 1] else -1.
		var centre := Vector2(sign_x * (rx - radius), sign_y * (ry - radius))
		for step in 6:
			var angle := (float(corner) + float(step) / 5.) * PI * .5
			var p := centre + Vector2.from_angle(angle) * radius
			p.x += p.y * .009 + float(layer) * .00018
			points.append(p)
	return points

static func _point(p: Vector2, z: float, layer: int) -> Vector3:
	# A shallow bow and a slightly different cut edge keep the stack tactile.
	var bow := .00022 * sin(p.y * 30. + float(layer) * .7) + .00013 * cos(p.x * 51.)
	return Vector3(p.x, p.y, z + bow)

static func _vertex(surface: SurfaceTool, point: Vector3, normal: Vector3, colour: Color) -> void:
	surface.set_normal(normal)
	surface.set_color(colour)
	surface.add_vertex(point)
