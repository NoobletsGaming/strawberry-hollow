extends Node3D
## A reversible exterior finish for the survey house. The original shell, doors,
## windows and physics remain in place. All repeated additions are batched.

const FINISH := preload("res://features/hollow/art/cottage/finish.gdshader")
const BATCHES := [&"oak", &"sage", &"terra", &"stone", &"iron", &"brass", &"glass", &"window", &"lamp", &"plaster", &"plants", &"linen"]
const CREAM := Color("edc9a5")
const HONEY := Color("ad7947")
const IRON := Color("414d4b")
const CLAY := [Color("61718e"), Color("687c99"), Color("71829c"), Color("566887"), Color("7c8ba6")]

var _changes: Array[Dictionary] = []
var _mesh_changes: Array[Dictionary] = []
var _content: Node3D
var _enabled := true
var _batches := {}
var _rng := RandomNumberGenerator.new()
var _box := BoxMesh.new()
var _cylinder := CylinderMesh.new()
var _round := CylinderMesh.new()
var _cone := CylinderMesh.new()
var _shade := CylinderMesh.new()
var _pot := CylinderMesh.new()
var _ring := TorusMesh.new()

func _init() -> void:
	_box.size = Vector3.ONE
	_cylinder.top_radius = .5
	_cylinder.bottom_radius = .5
	_cylinder.height = 1.
	_cylinder.radial_segments = 12
	_cylinder.rings = 1
	_round.top_radius = .5
	_round.bottom_radius = .5
	_round.height = 1.
	_round.radial_segments = 32
	_round.rings = 1
	_cone.top_radius = .12
	_cone.bottom_radius = .5
	_cone.height = 1.
	_cone.radial_segments = 8
	_cone.rings = 1
	_shade.top_radius = .32
	_shade.bottom_radius = .5
	_shade.height = 1.
	_shade.radial_segments = 20
	_shade.rings = 1
	_pot.top_radius = .5
	_pot.bottom_radius = .33
	_pot.height = 1.
	_pot.radial_segments = 16
	_pot.rings = 1
	_ring.inner_radius = .285
	_ring.outer_radius = .375
	_ring.rings = 32
	_ring.ring_segments = 8

func _material(kind: int, color: Color, vertices := false, shell := false) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = FINISH
	m.set_shader_parameter("kind", kind)
	m.set_shader_parameter("tint", color)
	m.set_shader_parameter("vertex_tint", vertices)
	m.set_shader_parameter("shell", shell)
	return m

func _replace(node: Node3D, material: Material = null, hide_node := false) -> void:
	if material is ShaderMaterial:
		material.set_shader_parameter("architecture", 1 if String(node.name) == "RoofBase" else 2)
		if node is MeshInstance3D:
			var previous: Material = node.get_active_material(0)
			var tint: Variant = null
			if previous is ShaderMaterial:
				tint = previous.get_shader_parameter("tint")
			elif previous is StandardMaterial3D:
				tint = previous.albedo_color
			if tint is Color:
				material.set_shader_parameter("preserve_interior", true)
				material.set_shader_parameter("interior_tint", tint)
	var change := {"node": node, "visible": node.visible, "material": null,
		"new_material": material, "hide": hide_node}
	if node is MeshInstance3D:
		change.material = node.material_override
	_changes.append(change)
	_apply(change, true)

func _apply(change: Dictionary, on: bool) -> void:
	var node: Node3D = change.node
	if not is_instance_valid(node):
		return
	if node is MeshInstance3D:
		node.material_override = change.new_material if on and change.new_material else change.material
	if change.hide:
		node.visible = false if on else change.visible

func set_finish_enabled(on: bool) -> void:
	_enabled = on
	for change in _changes:
		_apply(change, on)
	for change in _mesh_changes:
		if is_instance_valid(change.node):
			change.node.mesh = change.after if on else change.before
	if is_instance_valid(_content):
		_content.visible = on

func clear() -> void:
	set_finish_enabled(false)
	_changes.clear()
	_mesh_changes.clear()
	if is_instance_valid(_content):
		_content.free()
	_content = null
	_batches.clear()

func _exit_tree() -> void:
	# Removing this layer also restores the imported materials and visibility.
	for change in _changes:
		_apply(change, false)
	for change in _mesh_changes:
		if is_instance_valid(change.node):
			change.node.mesh = change.before

func _old_dressing(p: Vector3, chimney: bool) -> bool:
	if chimney:
		return p.x > 4.70 and p.x < 6.30 and p.z > -5.6 and p.z < -3.4 \
			and (p.y > 6. or (p.x > 4.97 and p.y > .30))
	return absf(p.x - .15) < 2.20 and p.z > -3.75 and p.z < .70 and p.y > 5.99

func _surface_material(replacement: ArrayMesh, original: Mesh, part: MeshInstance3D) -> void:
	# ArrayMesh does not copy the source surface material when arrays are rebuilt.
	# Keep a strong material reference even while the instance override is off.
	var material := original.surface_get_material(0)
	if not material:
		material = part.material_override
	if not material:
		material = StandardMaterial3D.new()
	replacement.surface_set_material(0, material)

func _store_mesh(part: MeshInstance3D, replacement: Mesh) -> void:
	for change in _mesh_changes:
		if change.node == part:
			change.after = replacement
			part.mesh = replacement
			return
	_mesh_changes.append({"node": part, "before": part.mesh, "after": replacement})
	part.mesh = replacement

func _old_porch(p: Vector3, baked: bool) -> bool:
	if p.x < -5.43 or p.x > 5.43: return false
	if p.z > -.14 and p.z < 2.48 and p.y > 2.44 and p.y < 3.18 and p.z > .16:
		return true
	if p.y > .10 and p.y < 2.69 and p.z > 1.66 and p.z < 2.18:
		if baked or p.x < 1.30:
			return true
		if p.y < 1.17 and absf(p.x - 1.61) > .17 and absf(p.x - 4.75) > .17:
			return true
	# Side balustrades on the old full-width veranda.
	return p.y > .10 and p.y < 1.16 and p.z > .17 and p.z < 1.78 and absf(p.x) > 4.65

func _old_hanging_basket(p: Vector3) -> bool:
	# The two baskets and their wires hung from the removed veranda.
	return absf(p.x) > 3.43 and absf(p.x) < 4.58 and p.z > 1.15 and p.z < 2.04 \
		and p.y > 1.34 and p.y < 2.76

func _trim_baked(opening: Node) -> void:
	# The older painted gable and wall chimney are part of Homestead's large
	# combined meshes. Remove just those triangles in an instance copy.
	for name: String in ["Joinery", "Tin", "Firebrick", "Geraniums"]:
		var part := opening.get_node_or_null("Survey/Homestead/" + name) as MeshInstance3D
		if not part or not part.mesh or part.mesh.get_surface_count() != 1:
			continue
		var arrays := part.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		if indices.is_empty(): continue
		var keep := PackedInt32Array()
		keep.resize(indices.size())
		var written := 0
		for i in range(0, indices.size(), 3):
			var a := indices[i]
			var b := indices[i + 1]
			var c := indices[i + 2]
			var center := (vertices[a] + vertices[b] + vertices[c]) / 3.
			if _old_hanging_basket(center) or _old_dressing(center, name == "Firebrick") \
					or (name in ["Joinery", "Tin"] and _old_porch(center, true)):
				continue
			keep[written] = a
			keep[written + 1] = b
			keep[written + 2] = c
			written += 3
		if written == indices.size(): continue
		keep.resize(written)
		arrays[Mesh.ARRAY_INDEX] = keep
		var replacement := ArrayMesh.new()
		replacement.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		_surface_material(replacement, part.mesh, part)
		_store_mesh(part, replacement)

func _trim_aerial(exterior: Node) -> void:
	# The imported aerial used to stand beside the east stack. Its fine rods
	# project as loose slivers against the sky at a distance.
	for name: String in ["Dark", "MetalEdge"]:
		var part := exterior.find_child(name, true, false) as MeshInstance3D
		if not part or not part.mesh or part.mesh.get_surface_count() != 1:
			continue
		var arrays := part.mesh.surface_get_arrays(0)
		if arrays[Mesh.ARRAY_INDEX] == null: continue
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var keep := PackedInt32Array()
		keep.resize(indices.size())
		var written := 0
		for i in range(0, indices.size(), 3):
			var a := indices[i]
			var b := indices[i + 1]
			var c := indices[i + 2]
			var p := (vertices[a] + vertices[b] + vertices[c]) / 3.
			if p.x > 2.88 and p.x < 3.72 and p.z > -5.3 and p.z < -4.1 and p.y > 7.25:
				continue
			keep[written] = a
			keep[written + 1] = b
			keep[written + 2] = c
			written += 3
		if written == indices.size() or written == 0: continue
		keep.resize(written)
		arrays[Mesh.ARRAY_INDEX] = keep
		var replacement := ArrayMesh.new()
		replacement.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		_surface_material(replacement, part.mesh, part)
		_store_mesh(part, replacement)

func _trim_porch(exterior: Node) -> void:
	# Keep the two entry posts and the deck. The earlier veranda roof and its
	# balustrades are replaced by the smaller tiled entry canopy.
	for name: String in ["Ivory", "IvoryShade", "MetalEdge", "Timber", "TimberDark", "TimberLight"]:
		var part := exterior.find_child(name, true, false) as MeshInstance3D
		if not part or not part.mesh or part.mesh.get_surface_count() != 1: continue
		var arrays := part.mesh.surface_get_arrays(0)
		if arrays[Mesh.ARRAY_INDEX] == null: continue
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var keep := PackedInt32Array()
		keep.resize(indices.size())
		var written := 0
		for i in range(0, indices.size(), 3):
			var a := indices[i]
			var b := indices[i + 1]
			var c := indices[i + 2]
			if _old_porch((vertices[a] + vertices[b] + vertices[c]) / 3., false): continue
			keep[written] = a
			keep[written + 1] = b
			keep[written + 2] = c
			written += 3
		if written == indices.size() or written == 0: continue
		keep.resize(written)
		arrays[Mesh.ARRAY_INDEX] = keep
		var replacement := ArrayMesh.new()
		replacement.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		_surface_material(replacement, part.mesh, part)
		_store_mesh(part, replacement)

func _chimney() -> void:
	# The other chimney is supplied by the imported shell. This plaster stack
	# replaces the old brick chimney against the east wall.
	var p := Vector3(3.30, 8.85, -4.53)
	# Lime render over the west stack's individual imported bricks.
	_block(&"plaster", Vector3(-3.10, 8.92, -4.20), Vector3(.73, 1.52, .76))
	_block(&"plaster", p, Vector3(.82, 1.44, .91))
	_block(&"plaster", p + Vector3(0, .65, 0), Vector3(.91, .12, 1.01))
	_block(&"terra", p + Vector3(0, .76, 0), Vector3(1.05, .13, 1.13))
	_block(&"iron", p + Vector3(0, .88, 0), Vector3(.52, .15, .59))
	for x in [-.30, .30]:
		_block(&"terra", p + Vector3(x, .99, 0), Vector3(.12, .085, .76))
	for z in [-.33, .33]:
		_block(&"terra", p + Vector3(0, .99, z), Vector3(.52, .085, .10))

func build(opening: Node) -> void:
	if not _changes.is_empty() or is_instance_valid(_content):
		clear()
	var house := opening.get_node_or_null("Survey/House") as Node3D
	if not house or not house.has_node("Exterior"):
		return
	var exterior := house.get_node("Exterior")
	_content = Node3D.new()
	_content.name = "CottageFinish"
	add_child(_content)
	if is_inside_tree() and house.is_inside_tree():
		_content.global_transform = house.global_transform
	else:
		_content.transform = house.transform
	_enabled = true
	_rng.seed = 48177
	_trim_baked(opening)
	_trim_aerial(exterior)
	_trim_porch(exterior)
	for child in exterior.find_children("*", "MeshInstance3D", true, false):
		var node := child as MeshInstance3D
		var key := String(node.name)
		match key:
			"Shingle", "Shingle2", "Shingle3":
				_replace(node, null, true)
			"Butter", "ButterLight", "Plaster":
				_replace(node, _material(0, CREAM))
			"Ivory":
				_replace(node, _material(1, HONEY.lightened(.15)))
			"IvoryShade":
				_replace(node, _material(1, HONEY.darkened(.12)))
			"Timber", "TimberDark", "TimberLight":
				_replace(node, _material(1, {"Timber": HONEY, "TimberDark": HONEY.darkened(.24),
					"TimberLight": HONEY.lightened(.09)}[key]))
			"Brick", "Brick2", "Brick3", "Mortar":
				_replace(node, _material(2, {"Brick": Color("c4a77a"), "Brick2": Color("d0b58a"),
					"Brick3": Color("b89c73"), "Mortar": Color("b9a487")}[key]))
			"Metal":
				_replace(node, null, true)
			"MetalEdge", "Dark":
				_replace(node, _material(3, IRON))
			"RoofBase":
				_replace(node, _material(4, Color("374b5b")))
			"Sage", "SageShade":
				_replace(node, _material(1, Color("668568") if key == "Sage" else Color("45664f")))
	if house.has_node("Lantern"):
		_replace(house.get_node("Lantern") as Node3D, null, true)
	for name: String in ["Swing", "Fern"]:
		if house.has_node(name): _replace(house.get_node(name) as Node3D, null, true)
	var plaster := exterior.find_child("Plaster", true, false) as MeshInstance3D
	if plaster:
		var skin := MeshInstance3D.new()
		skin.name = "Limewash"
		skin.mesh = plaster.mesh
		skin.material_override = _material(0, CREAM, false, true)
		_content.add_child(skin)
		if house.is_inside_tree() and plaster.is_inside_tree():
			skin.transform = house.global_transform.affine_inverse() * plaster.global_transform
		else:
			skin.transform = plaster.transform
	_roof()
	for key in BATCHES:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_batches[key] = st
	_joinery()
	_dormer()
	_porch_joinery()
	_stone_details()
	_window_life()
	_window_boxes()
	_stair_window()
	_chimney()
	_lantern(Vector3(1.96, 1.73, .16))
	_lantern(Vector3(4.04, 1.73, .16))
	_vines()
	_porch_training()
	_gate_crown()
	_commit_batches()

func _append(key: StringName, mesh: Mesh, at: Vector3, basis := Basis.IDENTITY) -> void:
	(_batches[key] as SurfaceTool).append_from(mesh, 0, Transform3D(basis, at))

func _block(key: StringName, at: Vector3, size: Vector3) -> void:
	_append(key, _box, at, Basis.IDENTITY.scaled_local(size))

func _beam(key: StringName, a: Vector3, b: Vector3, width: float, depth: float) -> void:
	var axis := b - a
	if axis.length_squared() < .000001:
		return
	var basis := Basis(Quaternion(Vector3.UP, axis.normalized())).scaled_local(Vector3(width, axis.length(), depth))
	_append(key, _box, (a + b) * .5, basis)

func _pipe(key: StringName, a: Vector3, b: Vector3, diameter: float) -> void:
	var axis := b - a
	if axis.length_squared() < .000001:
		return
	var basis := Basis(Quaternion(Vector3.UP, axis.normalized())).scaled_local(Vector3(diameter, axis.length(), diameter))
	_append(key, _cylinder, (a + b) * .5, basis)

func _commit_batches() -> void:
	var materials := {&"oak": _material(1, HONEY), &"sage": _material(1, Color("668568")),
		&"terra": _material(4, Color("b96842")),
		&"stone": _material(2, Color.WHITE, true),
		&"iron": _material(3, IRON), &"brass": _material(3, Color("bc914a")),
		&"plaster": _material(0, CREAM), &"plants": _material(5, Color.WHITE, true),
		&"linen": _material(6, Color("f1d9b9"))}
	for key in BATCHES:
		var st: SurfaceTool = _batches[key]
		var mesh := st.commit()
		if not mesh or mesh.get_surface_count() == 0:
			continue
		var node := MeshInstance3D.new()
		node.name = String(key).capitalize()
		node.mesh = mesh
		if key in materials:
			node.material_override = materials[key]
		else:
			var m := StandardMaterial3D.new()
			m.albedo_color = {&"glass": Color("416273"), &"window": Color("725d48"), &"lamp": Color("ffd18a")}[key]
			m.roughness = .22 if key == &"glass" else (.30 if key == &"window" else .42)
			m.metallic = .20 if key == &"glass" else (.10 if key == &"window" else 0.)
			if key == &"lamp":
				m.emission_enabled = true
				m.emission = Color("ffbd64")
				m.emission_energy_multiplier = 1.15
			node.material_override = m
		_content.add_child(node)

func _joinery() -> void:
	# Fine corner boards and the floor band sit on the existing plaster.
	for x in [-5.055, 5.055]:
		for z in [.075, -8.075]:
			_block(&"oak", Vector3(x, 3., z), Vector3(.13, 5.91, .13))
	_block(&"oak", Vector3(0, 3.10, .115), Vector3(10.1, .095, .085))
	_block(&"oak", Vector3(0, 3.10, -8.115), Vector3(10.1, .095, .085))
	for x in [-5.115, 5.115]:
		_block(&"oak", Vector3(x, 3.10, -4.), Vector3(.085, .095, 8.1))
	# Small end brackets echo the porch's existing timberwork.
	for x in [1.61, 4.74]:
		_beam(&"oak", Vector3(x, 2.30, 1.98), Vector3(x + (.28 if x < 0. else -.28), 2.65, 1.98), .065, .09)
	# Segmented rainwater pipes follow the eave and the porch gutter.
	for x in [-4.98, 4.98]:
		var path := [Vector3(x, 5.88, .42), Vector3(x, 5.65, .42), Vector3(x, 5.42, .22),
			Vector3(x, .28, .22), Vector3(x, .04, .45)]
		for i in path.size() - 1:
			_pipe(&"iron", path[i], path[i + 1], .085)
		for y in [1.0, 2.2, 3.65, 5.05]:
			_pipe(&"iron", Vector3(x, y - .022, .22), Vector3(x, y + .022, .22), .115)

func _porch_joinery() -> void:
	var cx := 3.175
	var z := 2.53
	var left := Vector3(cx - 1.58, 2.96, z)
	var peak := Vector3(cx, 3.61, z)
	var right := Vector3(cx + 1.58, 2.96, z)
	for x in [1.61, 4.74]:
		_block(&"oak", Vector3(x, 1.53, 1.88), Vector3(.245, 2.92, .245))
		_block(&"oak", Vector3(x, 2.83, 1.88), Vector3(.31, .13, .31))
	for edge in [left, right]:
		_beam(&"oak", edge, peak, .12, .15)
		var rear_edge := Vector3(edge.x, 2.96, .02)
		var rear_peak := Vector3(cx, 3.60, .02)
		_quad(_batches[&"oak"], edge - Vector3.UP * .045, rear_edge - Vector3.UP * .045,
			rear_peak - Vector3.UP * .045, peak - Vector3.UP * .045, Vector3.DOWN, HONEY)
	_beam(&"oak", left + Vector3.UP * .025, right + Vector3.UP * .025, .105, .12)
	_beam(&"oak", Vector3(cx, 3.03, z), peak, .095, .11)
	for side in [-1., 1.]:
		var foot: Vector3 = Vector3(cx + side * 1.49, 2.95, z)
		var shoulder: Vector3 = Vector3(cx + side * .59, 3.37, z)
		_beam(&"oak", foot, shoulder, .078, .10)
		_beam(&"oak", Vector3(cx + side * 1.49, 2.42, 1.98), foot, .10, .11)
		_append(&"brass", _cylinder, foot + Vector3(0, .01, .075),
			Basis(Vector3.RIGHT, PI * .5).scaled_local(Vector3(.052, .025, .052)))
	# A broad, curved brace joins the posts beneath the gable.
	var wood: SurfaceTool = _batches[&"oak"]
	for x in [1.61, 4.74]:
		_beam(&"oak", Vector3(x, 2.34, 1.98), Vector3(x, 2.34, 2.49), .105, .11)
	for i in 24:
		var a0 := i * PI / 24.
		var a1 := (i + 1) * PI / 24.
		var outer0 := Vector3(cx + cos(a0) * 1.58, 2.42 + sin(a0) * .57, 2.49)
		var outer1 := Vector3(cx + cos(a1) * 1.58, 2.42 + sin(a1) * .57, 2.49)
		var inner0 := Vector3(cx + cos(a0) * 1.40, 2.20 + sin(a0) * .57, 2.49)
		var inner1 := Vector3(cx + cos(a1) * 1.40, 2.20 + sin(a1) * .57, 2.49)
		var back := Vector3.FORWARD * .17
		var radial := Vector3(cos((a0 + a1) * .5) * .36, sin((a0 + a1) * .5), 0).normalized()
		_quad(wood, outer0, outer1, inner1, inner0, Vector3.BACK, HONEY)
		_quad(wood, outer0 + back, inner0 + back, inner1 + back, outer1 + back, Vector3.FORWARD, HONEY)
		_quad(wood, outer0, outer0 + back, outer1 + back, outer1, radial, HONEY)
		_quad(wood, inner0, inner1, inner1 + back, inner0 + back, -radial, HONEY)

func _bevel_stone(at: Vector3, size: Vector3, radius: float, color: Color) -> void:
	var st: SurfaceTool = _batches[&"stone"]
	var half := size * .5
	var r := minf(radius, minf(half.x, minf(half.y, half.z)) * .90)
	var inner := half - Vector3.ONE * r
	for axis in 3:
		var u := (axis + 1) % 3
		var v := (axis + 2) % 3
		var us := [-half[u], -half[u] + r * .30, -inner[u], inner[u], half[u] - r * .30, half[u]]
		var vs := [-half[v], -half[v] + r * .30, -inner[v], inner[v], half[v] - r * .30, half[v]]
		for sign_ in [-1., 1.]:
			for i in 5:
				for j in 5:
					var points: Array[Vector3] = []
					var normals: Array[Vector3] = []
					for corner in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
						var p := Vector3.ZERO
						p[axis] = sign_ * half[axis]
						p[u] = us[i + corner.x]
						p[v] = vs[j + corner.y]
						var nearest := p.clamp(-inner, inner)
						var n := (p - nearest).normalized()
						points.append(at + nearest + n * r)
						normals.append(n)
					for k in ([0, 2, 1, 0, 3, 2] if sign_ > 0. else [0, 1, 2, 0, 2, 3]):
						_vertex(st, points[k], normals[k], color)

func _stone_details() -> void:
	var tones := [Color("c6a77f"), Color("d0b18a"), Color("c9ac86")]
	# Cut sandstone treads lie over the existing shallow entry steps.
	for step in 2:
		for slab in 3:
			var p := Vector3(3. - .97 + (slab + .5) * (1.94 / 3.), -.3725 + step * .15, 2.475 - step * .33)
			_bevel_stone(p, Vector3(1.94 / 3. - .006, .175, .35), .018, tones[(slab + step) % 3])
	_bevel_stone(Vector3(3., -.055, 1.96), Vector3(1.94, .13, .25), .016, tones[1])
	# The timber posts rise from low stone bases beside the entry.
	for x in [1.61, 4.74]:
		_bevel_stone(Vector3(x, .105, 1.88), Vector3(.44, .21, .44), .025, tones[0])
		_bevel_stone(Vector3(x, .31, 1.88), Vector3(.36, .27, .36), .018, tones[2])
		_bevel_stone(Vector3(x, .465, 1.88), Vector3(.44, .09, .44), .018, tones[1])
	# Jamb stones and the curved lintel surround the original moving door.
	for side in [-1., 1.]:
		for i in 7:
			var p: Vector3 = Vector3(3. + side * .765, (i + .5) * (1.59 / 7.), .225)
			_bevel_stone(p, Vector3(.145, 1.59 / 7. - .006, .16), .013, tones[(i + 1) % 3])
		_beam(&"oak", Vector3(3. + side * .68, .08, .29), Vector3(3. + side * .68, 1.59, .29), .055, .08)
	var stone: SurfaceTool = _batches[&"stone"]
	for i in 13:
		var a0 := i * PI / 13. + .004
		var a1 := (i + 1) * PI / 13. - .004
		var dir0 := Vector3(cos(a0), sin(a0), 0)
		var dir1 := Vector3(cos(a1), sin(a1), 0)
		var c := Vector3(3., 1.59, .305)
		var a := c + dir0 * .702
		var b := c + dir1 * .702
		var d := c + dir0 * .84
		var e := c + dir1 * .84
		var color: Color = tones[i % 3]
		_quad(stone, a, b, e, d, Vector3.BACK, color)
		_quad(stone, d, e, e - Vector3.BACK * .16, d - Vector3.BACK * .16, (dir0 + dir1).normalized(), color)
		_beam(&"oak", Vector3(3., 1.59, .29) + dir0 * .68,
			Vector3(3., 1.59, .29) + dir1 * .68, .055, .08)
	_bevel_stone(Vector3(3., 2.405, .25), Vector3(.16, .18, .18), .014, tones[1])

func _warm_light(at: Vector3, energy: float, reach: float) -> void:
	var light := OmniLight3D.new()
	light.position = at
	light.light_color = Color("ffca85")
	light.light_energy = energy
	light.omni_range = reach
	light.shadow_enabled = false
	_content.add_child(light)

func _window_life() -> void:
	# A shaded lamp on the lounge sill is visible through the original glass.
	_sill_lamp(Vector3(-2.65, 1.16, -.17), .38)
	# The open upper casements frame a second, smaller lamp inside the room.
	_sill_lamp(Vector3(3.05, 3.78, -.20), .25)
	# Two small pots on the upstairs sill, clear of the opening and curtains.
	var st: SurfaceTool = _batches[&"plants"]
	for x in [-2.85, -1.77]:
		var q: Vector3 = Vector3(x, 3.76, -.17)
		_append(&"terra", _pot, q + Vector3.UP * .09, Basis.IDENTITY.scaled_local(Vector3(.18, .18, .18)))
		for i in 5:
			var tip := q + Vector3(cos(i * TAU / 5.) * .085, .25 + (i % 2) * .045, sin(i * TAU / 5.) * .05)
			_tube(st, q + Vector3.UP * .16, tip, .006, Color("52703d"))
			_rose(st, tip, (Vector3.BACK + Vector3.UP * .5).normalized(), .047, Color("ffe2b7") if i % 2 else Color("f4a09a"))
	# Gathered linen sits just inside the front casements, behind the sash.
	for spec in [[-3.13, -1.47, 1.15, 2.49], [-3.13, -1.47, 3.75, 5.10],
		[2.25, 3.75, 3.75, 5.10]]:
		var left: float = spec[0]
		var right: float = spec[1]
		var bottom: float = spec[2]
		var top: float = spec[3]
		_pipe(&"brass", Vector3(left, top, -.14), Vector3(right, top, -.14), .025)
		_curtain(Vector3(left, top - .025, -.15), 1., .34, top - bottom - .05)
		_curtain(Vector3(right, top - .025, -.15), -1., .48 if left > 0. else .34,
			top - bottom - .05, .32 if left > 0. else 0.)

func _sill_lamp(p: Vector3, energy: float) -> void:
	_append(&"brass", _cylinder, p + Vector3.UP * .018, Basis.IDENTITY.scaled_local(Vector3(.18, .036, .18)))
	_pipe(&"brass", p + Vector3.UP * .03, p + Vector3.UP * .30, .035)
	_append(&"lamp", _shade, p + Vector3.UP * .37, Basis.IDENTITY.scaled_local(Vector3(.34, .22, .34)))
	_append(&"brass", _cylinder, p + Vector3.UP * .49, Basis.IDENTITY.scaled_local(Vector3(.04, .035, .04)))
	_warm_light(p + Vector3(0, .34, .04), energy, 1.25)

func _curtain(anchor: Vector3, direction: float, width: float, height: float, breeze := 0.) -> void:
	var st: SurfaceTool = _batches[&"linen"]
	for row in 12:
		for col in 20:
			for index in ([0, 1, 2, 0, 2, 3] if direction > 0. else [0, 2, 1, 0, 3, 2]):
				var uv := [Vector2(col / 20., row / 12.), Vector2((col + 1) / 20., row / 12.),
					Vector2((col + 1) / 20., (row + 1) / 12.), Vector2(col / 20., (row + 1) / 12.)]
				var q: Vector2 = uv[index]
				var pinch := exp(-pow((q.y - .66) / .20, 2.))
				var span := width * (1. - .50 * pinch + .06 * q.y)
				var wave := q.x * TAU * 4.
				var p := anchor + Vector3(direction * (q.x * span + .016 * sin(q.y * PI)),
					-height * q.y + .010 * cos(wave) * pow(q.y, 8.),
					.028 * sin(wave) + breeze * sin(q.y * PI) * smoothstep(.25, .95, q.x))
				var n := Vector3(-direction * .028 * TAU * 4. * cos(wave) / span, 0, 1).normalized()
				_vertex(st, p, n, Color.WHITE)
	var tie := anchor + Vector3(direction * width * .30, -height * .66, .022)
	_pipe(&"brass", tie - Vector3.RIGHT * width * .16, tie + Vector3.RIGHT * width * .16, .018)

func _planter(wall: Vector3, normal: Vector3, side: Vector3, width: float) -> void:
	var basis := Basis(side, Vector3.UP, normal)
	var p := wall + normal * .27 - Vector3.UP * .075
	_append(&"oak", _box, p, basis.scaled_local(Vector3(width, .19, .35)))
	_append(&"oak", _box, p + normal * .19 + Vector3.UP * .075,
		basis.scaled_local(Vector3(width + .055, .065, .06)))
	_append(&"oak", _box, p - normal * .18 + Vector3.UP * .075,
		basis.scaled_local(Vector3(width + .055, .055, .055)))
	for s in [-.36, .36]:
		var at: Vector3 = p + side * width * s
		_append(&"iron", _box, at + normal * .205, basis.scaled_local(Vector3(.036, .18, .028)))
		_beam(&"oak", at - normal * .20 - Vector3.UP * .20, at + normal * .10 - Vector3.UP * .10, .055, .06)
	var soil := p + Vector3.UP * .102
	_quad(_batches[&"plants"], soil - side * width * .48 - normal * .16,
		soil + side * width * .48 - normal * .16, soil + side * width * .48 + normal * .16,
		soil - side * width * .48 + normal * .16, Vector3.UP, Color("5a432c"))
	var st: SurfaceTool = _batches[&"plants"]
	var greens := [Color("577b3e"), Color("789749"), Color("496d37"), Color("8da557")]
	var blooms := [Color("ffe3bf"), Color("f2a1a0"), Color("ffcab2"), Color("d97883"), Color("fff0d1")]
	var count := maxi(4, roundi(width / .15))
	for i in count:
		var base := soil + side * (width * ((i + .5) / count - .5)) + normal * _rng.randf_range(-.10, .10)
		var tip := base + Vector3.UP * _rng.randf_range(.18, .35) + normal * _rng.randf_range(.02, .10)
		_tube(st, base, tip, .009, Color("55723c"))
		for s in [-1., 1.]:
			var leaf_tip: Vector3 = base.lerp(tip, .48) + side * s * .12 + normal * .07 + Vector3.UP * .055
			_leaf(st, base.lerp(tip, .38), leaf_tip, (normal + Vector3.UP * .5).normalized(), .050,
				greens[_rng.randi_range(0, 3)])
		_rose(st, tip, (normal + Vector3.UP * .6).normalized(), _rng.randf_range(.065, .095),
			blooms[_rng.randi_range(0, 4)])
		if i % 2 == 0:
			var bud := tip + side * .083 - Vector3.UP * .065 + normal * .045
			_rose(st, bud, (normal + Vector3.UP * .35).normalized(), .055, blooms[_rng.randi_range(0, 4)])

func _window_boxes() -> void:
	for spec in [[Vector3(-2.295, 1.035, .12), Vector3.BACK, Vector3.RIGHT, 1.80],
		[Vector3(-2.295, 3.635, .12), Vector3.BACK, Vector3.RIGHT, 1.80],
		[Vector3(3., 3.635, .12), Vector3.BACK, Vector3.RIGHT, 1.52],
		[Vector3(5.12, 1.035, -6.405), Vector3.RIGHT, Vector3.FORWARD, 1.04]]:
		_planter(spec[0], spec[1], spec[2], spec[3])

func _stair_window() -> void:
	# A small, closed exterior light on the broad wall between the casements.
	# It sits entirely outside the original wall and does not alter the room.
	var p := Vector3(.35, 4.46, .17)
	_block(&"window", p + Vector3(0, 0, .035), Vector3(.98, 1.19, .045))
	for x in [-.52, .52]:
		_block(&"oak", p + Vector3(x, 0, .065), Vector3(.085, 1.33, .13))
	for y in [-.625, .625]:
		_block(&"oak", p + Vector3(0, y, .065), Vector3(1.12, .085, .13))
	_block(&"oak", p + Vector3(0, 0, .085), Vector3(.035, 1.19, .08))
	_block(&"oak", p + Vector3(0, .04, .085), Vector3(1.0, .038, .08))
	_block(&"oak", p + Vector3(0, -.70, .085), Vector3(1.30, .10, .27))
	_block(&"oak", p + Vector3(0, .70, .07), Vector3(1.25, .085, .16))
	for side in [-1., 1.]:
		var s: Vector3 = p + Vector3(side * .72, 0, .025)
		_block(&"sage", s, Vector3(.30, 1.25, .065))
		for i in 10:
			_append(&"sage", _box, s + Vector3(0, -.52 + i * .115, .047),
				Basis(Vector3.RIGHT, -.18).scaled_local(Vector3(.245, .075, .032)))
		# Gathered linen is set behind the wood glazing bars.
		var linen: SurfaceTool = _batches[&"plaster"]
		for fold in 4:
			var f0 := fold / 4.
			var f1 := (fold + 1) / 4.
			var z0 := .238 + .007 * (fold % 2)
			var z1 := .238 + .007 * ((fold + 1) % 2)
			var a := Vector3(p.x + side * (.44 - .12 * f0), 3.92, z0)
			var b := Vector3(p.x + side * (.44 - .12 * f1), 3.92, z1)
			var c := Vector3(p.x + side * (.44 - .27 * f1), 5.02, z1)
			var d := Vector3(p.x + side * (.44 - .27 * f0), 5.02, z0)
			_quad(linen, a, b, c, d, Vector3(side * (.26 if fold % 2 else -.26), 0, 1), CREAM)

func _vertex(st: SurfaceTool, p: Vector3, n: Vector3, c: Color) -> void:
	st.set_normal(n.normalized())
	st.set_color(c.srgb_to_linear())
	st.add_vertex(p)

func _triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3, color: Color) -> void:
	# Godot uses clockwise winding for the front of a triangle.
	if (b - a).cross(c - a).dot(n) > 0.:
		_vertex(st, a, n, color)
		_vertex(st, c, n, color)
		_vertex(st, b, n, color)
	else:
		_vertex(st, a, n, color)
		_vertex(st, b, n, color)
		_vertex(st, c, n, color)

func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		n: Vector3, color: Color) -> void:
	_triangle(st, a, b, c, n, color)
	_triangle(st, a, c, d, n, color)

func _tile_point(x: float, d: float, u: float, v: float, front: bool) -> Vector3:
	var z := .3246 - d if front else -8.3246 + d
	var crown := .075 * (1. - u * u) + .012 * (1. - v)
	return Vector3(x, 5.953 + d * .5625 + .017 + crown, z)

func _roof() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var step := 10.7 / 24.
	for front in [true, false]:
		for row in 13:
			var d0: float = row * .33
			var d1 := minf(d0 + .39, 4.32)
			for col in 24:
				var x0 := -5.35 + col * step + .002
				var x1 := -5.35 + (col + 1.) * step - .002
				if x1 - x0 < .025:
					continue
				var color: Color = CLAY[_rng.randi_range(0, CLAY.size() - 1)]
				for j in 3:
					for i in 6:
						var uv := [Vector2(i / 6., j / 3.), Vector2((i + 1) / 6., j / 3.),
							Vector2((i + 1) / 6., (j + 1) / 3.), Vector2(i / 6., (j + 1) / 3.)]
						for index in ([0, 2, 1, 0, 3, 2] if front else [0, 1, 2, 0, 2, 3]):
							var q: Vector2 = uv[index]
							var u := q.x * 2. - 1.
							var d := lerpf(d0 + .050 * u * u, d1, q.y)
							var p := _tile_point(lerpf(x0, x1, q.x), d, u, q.y, front)
							var n := Vector3(.15 * u / ((x1 - x0) * .5), 1., .52 if front else -.52)
							_vertex(st, p, n, color)
				# The rounded lower lip gives each course a readable scalloped edge.
				for i in 6:
					var u0 := i / 3. - 1.
					var u1 := (i + 1) / 3. - 1.
					var a := _tile_point(lerpf(x0, x1, i / 6.), d0 + .050 * u0 * u0, u0, 0., front)
					var b := _tile_point(lerpf(x0, x1, (i + 1) / 6.), d0 + .050 * u1 * u1, u1, 0., front)
					_quad(st, a, b, b - Vector3.UP * .045, a - Vector3.UP * .045,
						Vector3(0, .15, 1. if front else -1.), color.darkened(.15))
	# Barrel ridge caps follow the east-west roof line.
	for i in 24:
		var x0 := -5.36 + i * (10.72 / 24.)
		var x1 := x0 + 10.72 / 24. - .005
		for j in 10:
			var t0 := j * PI / 10.
			var t1 := (j + 1) * PI / 10.
			var a := Vector3(x0, 8.38 + sin(t0) * .115, -4. + cos(t0) * .115)
			var b := Vector3(x1, a.y, a.z)
			var c := Vector3(x1, 8.38 + sin(t1) * .115, -4. + cos(t1) * .115)
			var d := Vector3(x0, c.y, c.z)
			_quad(st, a, b, c, d, Vector3(0, sin((t0 + t1) * .5), cos((t0 + t1) * .5)), CLAY[i % CLAY.size()])
	_dormer_tiles(st)
	_porch_tiles(st)
	var roof := MeshInstance3D.new()
	roof.name = "ScallopedClay"
	roof.mesh = st.commit()
	roof.material_override = _material(4, Color.WHITE, true)
	_content.add_child(roof)

func _dormer() -> void:
	# A small round light under a barrel roof. Its back disappears into the
	# original roof, leaving the attic and its interior entirely unchanged.
	var wall: SurfaceTool = _batches[&"plaster"]
	var cx := .15
	var z := -.64
	var y := 7.18
	var radius := .65
	var outline: Array[Vector3] = [Vector3(cx - radius, 6.57, z), Vector3(cx + radius, 6.57, z)]
	for i in 17:
		var a := i * PI / 16.
		outline.append(Vector3(cx + cos(a) * radius, y + sin(a) * radius, z))
	for i in outline.size():
		var a: Vector3 = outline[i]
		var b: Vector3 = outline[(i + 1) % outline.size()]
		var back := Vector3(0, 0, -2.65)
		var side_normal := (b - a).cross(back).normalized()
		_quad(wall, a, a + back, b + back, b, side_normal, CREAM)
	# Solid plaster cheeks frame the porthole, with a rounded head.
	var face := Basis(Vector3.RIGHT, PI * .5)
	_block(&"plaster", Vector3(cx, 6.875, z - .06), Vector3(1.30, .61, .12))
	_append(&"plaster", _round, Vector3(cx, y, z - .0615), face.scaled_local(Vector3(1.29, .12, 1.29)))
	# A thin sill, the curved oak casing and four-pane glazing.
	_block(&"oak", Vector3(cx, 6.75, z + .045), Vector3(1.35, .085, .17))
	for i in 16:
		var a0 := i * PI / 16.
		var a1 := (i + 1) * PI / 16.
		_beam(&"oak", Vector3(cx + cos(a0) * .645, y + sin(a0) * .645, z + .025),
			Vector3(cx + cos(a1) * .645, y + sin(a1) * .645, z + .025), .04, .055)
	_append(&"glass", _cylinder, Vector3(cx, y, z + .038), face.scaled_local(Vector3(.70, .036, .70)))
	_append(&"oak", _ring, Vector3(cx, y, z + .065), face.scaled_local(Vector3.ONE * 1.17))
	_block(&"oak", Vector3(cx, y, z + .082), Vector3(.032, .70, .038))
	_block(&"oak", Vector3(cx, y, z + .083), Vector3(.70, .032, .038))
	_append(&"brass", _cylinder, Vector3(cx, y, z + .106), face.scaled_local(Vector3(.05, .025, .05)))

func _dormer_tiles(st: SurfaceTool) -> void:
	var cx := .15
	var cy := 7.18
	for row in 11:
		var z0 := -.50 - row * .25
		var z1 := z0 - .279
		for tile in 8:
			var a0 := maxf(0., (tile - (.5 if row % 2 else 0.)) * PI / 7. + .003)
			var a1 := minf(PI, (tile + 1. - (.5 if row % 2 else 0.)) * PI / 7. - .003)
			if a1 <= a0: continue
			var color: Color = CLAY[_rng.randi_range(0, CLAY.size() - 1)]
			for j in 2:
				for i in 4:
					var t0 := lerpf(a0, a1, i / 4.)
					var t1 := lerpf(a0, a1, (i + 1) / 4.)
					var za := lerpf(z0, z1, j / 2.)
					var zb := lerpf(z0, z1, (j + 1) / 2.)
					var r0 := .75 + .026 * sin(i * PI / 4.) - j * .006
					var r1 := .75 + .026 * sin((i + 1) * PI / 4.) - j * .006
					var a := Vector3(cx + cos(t0) * r0, cy + sin(t0) * r0, za)
					var b := Vector3(cx + cos(t1) * r1, cy + sin(t1) * r1, za)
					var c := Vector3(b.x, b.y, zb)
					var d := Vector3(a.x, a.y, zb)
					_quad(st, a, b, c, d, Vector3(cos((t0 + t1) * .5), sin((t0 + t1) * .5), .05), color)
			var a := Vector3(cx + cos(a0) * .75, cy + sin(a0) * .75, z0)
			var b := Vector3(cx + cos(a1) * .75, cy + sin(a1) * .75, z0)
			var c := Vector3(cx + cos(a1) * .69, cy + sin(a1) * .69, z0)
			var d := Vector3(cx + cos(a0) * .69, cy + sin(a0) * .69, z0)
			_quad(st, a, b, c, d, Vector3.BACK, color.darkened(.18))

func _porch_tile(z: float, d: float, u: float, v: float, side: float) -> Vector3:
	return Vector3(3.175 + side * (1.565 - d),
		2.99 + d * .395 + .025 + .048 * (1. - u * u) + .012 * (1. - v) + .025 * z / 2.55, z)

func _porch_tiles(st: SurfaceTool) -> void:
	# The entry canopy is tiled separately over the original porch roof.
	for side in [-1., 1.]:
		for row in 6:
			var d0 := row * .26
			var d1 := minf(d0 + .30, 1.565)
			for col in 10:
				var z0 := maxf(.02, .02 + (col - (.5 if row % 2 else 0.)) * (2.53 / 9.) + .002)
				var z1 := minf(2.55, .02 + (col + 1. - (.5 if row % 2 else 0.)) * (2.53 / 9.) - .002)
				if z1 - z0 < .02:
					continue
				var color: Color = CLAY[_rng.randi_range(0, CLAY.size() - 1)]
				for j in 3:
					for i in 6:
						var uv := [Vector2(i / 6., j / 3.), Vector2((i + 1) / 6., j / 3.),
							Vector2((i + 1) / 6., (j + 1) / 3.), Vector2(i / 6., (j + 1) / 3.)]
						for index in ([0, 1, 2, 0, 2, 3] if side > 0. else [0, 2, 1, 0, 3, 2]):
							var q: Vector2 = uv[index]
							var u := q.x * 2. - 1.
							var d := lerpf(d0 + .045 * u * u, d1, q.y)
							var p := _porch_tile(lerpf(z0, z1, q.x), d, u, q.y, side)
							_vertex(st, p, Vector3(side * .395, 1., .096 * u / ((z1 - z0) * .5)), color)
				for i in 6:
					var u0 := i / 3. - 1.
					var u1 := (i + 1) / 3. - 1.
					var a := _porch_tile(lerpf(z0, z1, i / 6.), d0 + .045 * u0 * u0, u0, 0., side)
					var b := _porch_tile(lerpf(z0, z1, (i + 1) / 6.), d0 + .045 * u1 * u1, u1, 0., side)
					_quad(st, a, b, b - Vector3.UP * .04, a - Vector3.UP * .04,
						Vector3(side, .15, 0), color.darkened(.16))
	for i in 9:
		var z0 := .02 + i * 2.53 / 9.
		var z1 := z0 + 2.53 / 9. - .004
		for j in 10:
			var a0 := j * PI / 10.
			var a1 := (j + 1) * PI / 10.
			var a := Vector3(3.175 + cos(a0) * .105, 3.62 + sin(a0) * .105, z0)
			var b := Vector3(3.175 + cos(a1) * .105, 3.62 + sin(a1) * .105, z0)
			var c := Vector3(b.x, b.y, z1)
			var d := Vector3(a.x, a.y, z1)
			_quad(st, a, b, c, d, Vector3(cos((a0 + a1) * .5), sin((a0 + a1) * .5), 0), CLAY[i % CLAY.size()])

func _lantern(p: Vector3) -> void:
	# Wall plate, bracket, glazed cage and a small hood share the house batches.
	_block(&"iron", p + Vector3(0, .02, .014), Vector3(.12, .30, .045))
	_beam(&"iron", p + Vector3(0, .11, .025), p + Vector3(0, .11, .31), .035, .035)
	_beam(&"iron", p + Vector3(0, -.075, .03), p + Vector3(0, .11, .27), .024, .024)
	var q := p + Vector3(0, -.075, .32)
	_block(&"lamp", q, Vector3(.135, .20, .135))
	_block(&"iron", q + Vector3(0, -.115, 0), Vector3(.20, .035, .20))
	_block(&"iron", q + Vector3(0, .113, 0), Vector3(.21, .032, .21))
	for x in [-.078, .078]:
		for z in [-.078, .078]:
			_block(&"iron", q + Vector3(x, 0, z), Vector3(.018, .22, .018))
	_append(&"iron", _cone, q + Vector3(0, .17, 0), Basis.IDENTITY.scaled_local(Vector3(.27, .105, .27)))
	_append(&"brass", _cylinder, q + Vector3(0, -.152, 0), Basis.IDENTITY.scaled_local(Vector3(.045, .055, .045)))
	var light := OmniLight3D.new()
	light.name = "PorchLight"
	light.position = q + Vector3(0, 0, .08)
	light.light_color = Color("ffc37b")
	light.light_energy = .32
	light.omni_range = 1.5
	light.shadow_enabled = false
	_content.add_child(light)

func _tube(st: SurfaceTool, a: Vector3, b: Vector3, radius: float, color: Color) -> void:
	var axis := (b - a).normalized()
	var side := axis.cross(Vector3.RIGHT if absf(axis.x) < .8 else Vector3.BACK).normalized()
	var up := axis.cross(side).normalized()
	for i in 6:
		var n0 := side * cos(i * TAU / 6.) + up * sin(i * TAU / 6.)
		var n1 := side * cos((i + 1) * TAU / 6.) + up * sin((i + 1) * TAU / 6.)
		_quad(st, a + n0 * radius, b + n0 * radius * .92, b + n1 * radius * .92,
			a + n1 * radius, (n0 + n1).normalized(), color)

func _leaf(st: SurfaceTool, base: Vector3, tip: Vector3, normal: Vector3, width: float, color: Color) -> void:
	var axis := tip - base
	var side := axis.cross(normal).normalized() * width
	var l := base + axis * .44 - side
	var r := base + axis * .44 + side
	var mid := base + axis * .52 + normal * width * .40
	for tri in [[base, l, mid], [l, tip, mid], [tip, r, mid], [r, base, mid]]:
		var n: Vector3 = (tri[1] - tri[0]).cross(tri[2] - tri[0]).normalized()
		if n.dot(normal) < 0.: n = -n
		_triangle(st, tri[0], tri[1], tri[2], n, color)

func _rose(st: SurfaceTool, p: Vector3, n: Vector3, radius: float, color: Color) -> void:
	var side := n.cross(Vector3.UP).normalized()
	var up := side.cross(n).normalized()
	for layer in 2:
		var count := 5 if layer == 0 else 4
		var r := radius * (1. if layer == 0 else .58)
		for i in count:
			var a := (i + layer * .45) * TAU / count
			var d := side * cos(a) + up * sin(a)
			var s := -side * sin(a) + up * cos(a)
			var root := p + d * r * .11 + n * r * layer * .26
			var l := p + d * r * .65 - s * r * .46 + n * r * .15
			var right := p + d * r * .65 + s * r * .46 + n * r * .15
			var tip := p + d * r + n * r * .30
			var mid := p + d * r * .59 + n * r * .38
			for tri in [[root, l, mid], [l, tip, mid], [tip, right, mid], [right, root, mid]]:
				var tn: Vector3 = (tri[1] - tri[0]).cross(tri[2] - tri[0]).normalized()
				if tn.dot(n) < 0.: tn = -tn
				_triangle(st, tri[0], tri[1], tri[2], tn, color.lightened(.07 * layer))

func _vines() -> void:
	var st: SurfaceTool = _batches[&"plants"]
	var greens := [Color("4b713e"), Color("668647"), Color("78994d"), Color("3e6338")]
	var pinks := [Color("da7980"), Color("e99a93"), Color("f4b2a2"), Color("c86676")]
	# The climbers follow corners, leaving shutters and the doorway clear.
	for spec in [[Vector3(-4.82, -.18, .17), Vector3.BACK, Vector3.RIGHT],
		[Vector3(4.82, -.18, .17), Vector3.BACK, Vector3.RIGHT],
		[Vector3(5.17, -.18, -7.72), Vector3.RIGHT, Vector3.BACK]]:
		var base: Vector3 = spec[0]
		var n: Vector3 = spec[1]
		var lateral: Vector3 = spec[2]
		var last := base
		for i in 37:
			var h := (i + 1) * .145
			var q := base + Vector3.UP * h + lateral * (.07 * sin(h * 4.2)) + n * (.025 * cos(h * 5.))
			_tube(st, last, q, .017 * (1. - i / 55.), Color("695238"))
			for side in [-1., 1.]:
				var end: Vector3 = q + lateral * side * _rng.randf_range(.11, .21) + Vector3.UP * _rng.randf_range(.04, .13) + n * .045
				_leaf(st, q, end, n, _rng.randf_range(.035, .060), greens[_rng.randi_range(0, 3)])
			if i % 5 == 2:
				var tip := q + n * .09 + lateral * _rng.randf_range(-.14, .14) + Vector3.UP * .06
				_tube(st, q, tip, .008, Color("52713e"))
				_rose(st, tip, (n + Vector3.UP * .22).normalized(), _rng.randf_range(.085, .12), pinks[_rng.randi_range(0, 3)])
			last = q
	# Side shoots spread across the plaster between the windows and the entry.
	# Keep the opening and the sill of each casement clear.
	_rose_branch(Vector3(-1.10, -.18, .17), Vector3(-.95, 2.92, .19), .11)
	for branch in [[Vector3(-1.04, .78, .18), Vector3(-.46, 1.49, .20)],
		[Vector3(-1.01, 1.60, .18), Vector3(-.48, 2.40, .20)],
		[Vector3(-1.00, 2.23, .18), Vector3(-1.48, 2.93, .20)],
		[Vector3(1.72, 2.62, .20), Vector3(.80, 3.36, .20)],
		[Vector3(1.72, 3.70, .20), Vector3(1.18, 4.57, .20)],
		[Vector3(-4.82, 2.75, .18), Vector3(-3.68, 3.55, .20)],
		[Vector3(-4.82, 3.68, .18), Vector3(-4.01, 4.52, .20)]]:
		_rose_branch(branch[0], branch[1], .085)

	# The climbing rose between the upstairs lights fans out into the blank wall.
	var front_last := Vector3(1.72, -.3, .18)
	for i in 42:
		var h := (i + 1) * .13
		var q := Vector3(1.72 + .13 * sin(h * 3.6), -.3 + h, .20 + .02 * cos(h * 4.))
		_tube(st, front_last, q, .018 * (1. - i / 58.), Color("75583b"))
		for side in [-1., 1.]:
			var tip: Vector3 = q + Vector3(side * _rng.randf_range(.13, .24), .08, .05)
			_leaf(st, q, tip, Vector3.BACK, .061, greens[_rng.randi_range(0, 3)])
		if i % 3 == 1:
			var tip := q + Vector3(_rng.randf_range(-.16, .16), .045, .14)
			_tube(st, q, tip, .008, Color("52713e"))
			_rose(st, tip, (Vector3.BACK + Vector3.UP * .25).normalized(),
				_rng.randf_range(.095, .14), pinks[_rng.randi_range(0, 3)])
		front_last = q
	# A loose espalier climbs the sunny east wall below the bedroom window.
	# Its flowers sit forward of the plaster, leaving the window openings clear.
	for z in [-.45, -1.23, -3.47, -4.54]:
		var last := Vector3(5.22, -.38, z)
		for i in 23:
			var h := (i + 1) * .135
			var q := Vector3(5.24 + .025 * cos(h * 4.), -.38 + h,
				z + .19 * sin(h * 3.1 + z) + .13 * h * sin(z * 2.))
			_tube(st, last, q, .019 * (1. - i / 34.), Color("75583b"))
			for side in [-1., 1.]:
				var tip: Vector3 = q + Vector3(.055, .07 + _rng.randf() * .05, side * _rng.randf_range(.11, .23))
				_leaf(st, q, tip, Vector3.RIGHT, .064, greens[_rng.randi_range(0, 3)])
			if i % 3 == 1:
				var tip := q + Vector3(.13, .04, _rng.randf_range(-.09, .09))
				_tube(st, q, tip, .008, Color("58703d"))
				_rose(st, tip, (Vector3.RIGHT + Vector3.UP * .28).normalized(),
					_rng.randf_range(.09, .14), [Color("ffe2bd"), Color("f5a49e"), Color("efbd9f")][_rng.randi_range(0, 2)])
			last = q

func _rose_branch(root: Vector3, tip: Vector3, bend: float) -> void:
	var st: SurfaceTool = _batches[&"plants"]
	var greens := [Color("547441"), Color("6d8948"), Color("829a51"), Color("496b3a")]
	var petals := [Color("f5aaa0"), Color("e9888a"), Color("ffcfaa"), Color("f4b5a0")]
	var last := root
	for i in 9:
		var t := (i + 1) / 9.
		var q := root.lerp(tip, t) + Vector3(0, bend * sin(PI * t), .018 * sin(PI * t))
		_tube(st, last, q, .012 * (1. - t * .47), Color("725538"))
		var side := -1. if i % 2 else 1.
		var end := q + Vector3(side * _rng.randf_range(.10, .17), .08, .035)
		_leaf(st, q, end, (Vector3.BACK + Vector3.UP * .3).normalized(), .047,
			greens[_rng.randi_range(0, greens.size() - 1)])
		if i in [3, 6, 8]:
			var blossom := q + Vector3(side * .035, .045, .055)
			_tube(st, q, blossom, .006, Color("58703d"))
			_rose(st, blossom, (Vector3.BACK + Vector3.UP * .28).normalized(),
				_rng.randf_range(.074, .095), petals[_rng.randi_range(0, petals.size() - 1)])
		last = q

func _porch_training() -> void:
	# The side rails sit on the porch edges. The middle steps remain open.
	for x in [1.61, 4.74]:
		for y in [.28, .94]:
			_beam(&"oak", Vector3(x, y, .22), Vector3(x, y, 1.88), .077, .085)
		for j in 5:
			var z := .38 + j * .30
			_block(&"oak", Vector3(x, .60, z), Vector3(.048, .63, .048))
			_append(&"oak", _cylinder, Vector3(x, .58, z),
				Basis.IDENTITY.scaled_local(Vector3(.079, .105, .079)))
	# Narrow wall-mounted trellises leave the lamps and door clear.
	for bounds in [Vector2(1.02, 1.52), Vector2(4.43, 4.97)]:
		var left: float = bounds.x
		var right: float = bounds.y
		var z := .245
		for x in [left, right]:
			_beam(&"oak", Vector3(x, .35, z), Vector3(x, 2.64, z), .042, .048)
		for y in [.35, 2.64]:
			_beam(&"oak", Vector3(left, y, z), Vector3(right, y, z), .046, .048)
		for j in 5:
			var y := .40 + j * .44
			_beam(&"oak", Vector3(left, y, z), Vector3(right, y + .44, z), .024, .026)
			_beam(&"oak", Vector3(right, y, z + .018), Vector3(left, y + .44, z + .018), .024, .026)
	# Rose canes spiral around the posts and turn along the arch.
	var plants: SurfaceTool = _batches[&"plants"]
	var greens := [Color("55763a"), Color("729343"), Color("829e51"), Color("486839")]
	var petals := [Color("f4aaa0"), Color("e18489"), Color("ffcfad"), Color("eaa095")]
	# A second cane winds over the lattice against the wall.
	for bounds in [Vector2(1.02, 1.52), Vector2(4.43, 4.97)]:
		var mid: float = (bounds.x + bounds.y) * .5
		var last := Vector3(mid, .08, .32)
		for j in 18:
			var t := float(j + 1) / 18.
			var q := Vector3(mid + .21 * sin(t * TAU * 2.), .08 + t * 2.57,
				.32 + .045 * cos(t * TAU * 2.))
			_tube(plants, last, q, .011 * (1. - t * .35), Color("715338"))
			_leaf(plants, q, q + Vector3(.12 * (-1. if j % 2 else 1.), .10, .05),
				Vector3.BACK, .05, greens[_rng.randi_range(0, 3)])
			if j % 5 == 2:
				var bloom := q + Vector3(0, .025, .085)
				_tube(plants, q, bloom, .006, Color("58703d"))
				_rose(plants, bloom, Vector3.BACK, .095, petals[_rng.randi_range(0, 3)])
			last = q
	for x in [1.61, 4.74]:
		var last := Vector3(x, .17, 2.04)
		for j in 22:
			var t := float(j + 1) / 22.
			var a := t * TAU * 2.1
			var q := Vector3(x + .135 * sin(a), .17 + t * 2.27, 1.88 + .16 * cos(a))
			_tube(plants, last, q, .014 * (1. - .45 * t), Color("715338"))
			for sign_ in [-1., 1.]:
				var tip: Vector3 = q + Vector3(sign_ * .15, .09, .055)
				_leaf(plants, q, tip, Vector3.BACK, .052, greens[_rng.randi_range(0, 3)])
			if j % 4 == 2:
				var flower := q + Vector3(.035 * sin(a), .055, .13)
				_tube(plants, q, flower, .007, Color("58703d"))
				_rose(plants, flower, (Vector3.BACK + Vector3.UP * .23).normalized(),
					_rng.randf_range(.09, .13), petals[_rng.randi_range(0, 3)])
			last = q
		var corner := Vector3(x, 2.45, 2.50)
		_tube(plants, last, corner, .012, Color("715338"))
		last = corner
		var direction := 1. if x < 3. else -1.
		for j in 10:
			var t := float(j + 1) / 10.
			var q := corner + Vector3(direction * t * .87, .37 * sin(t * PI * .5), .035 * sin(t * PI * 3.))
			_tube(plants, last, q, .011 * (1. - t * .4), Color("715338"))
			_leaf(plants, q, q + Vector3(direction * .14, .085, .06), Vector3.BACK, .056,
				greens[_rng.randi_range(0, 3)])
			if j % 3 == 1:
				_rose(plants, q + Vector3(0, .02, .05), Vector3.BACK, .10,
					petals[_rng.randi_range(0, 3)])
			last = q

func _gate_crown() -> void:
	# Dress the existing garden gate at the end of the side path. Its posts,
	# planks and collision remain the original ones.
	for x in [5.4, 7.8]:
		_block(&"oak", Vector3(x, 1.36, -6.), Vector3(.27, .075, .27))
		_append(&"oak", _cone, Vector3(x, 1.47, -6.),
			Basis.IDENTITY.scaled_local(Vector3(.22, .15, .22)))
	for j in 12:
		var t0 := float(j) / 12.
		var t1 := float(j + 1) / 12.
		var a := Vector3(5.53 + t0 * 2.14, .98 + .20 * sin(t0 * PI), -5.88)
		var b := Vector3(5.53 + t1 * 2.14, .98 + .20 * sin(t1 * PI), -5.88)
		_beam(&"oak", a, b, .065, .065)
	for x in [5.60, 7.58]:
		for y in [.38, .83]:
			_append(&"brass", _cylinder, Vector3(x, y, -5.86),
				Basis(Vector3.RIGHT, PI * .5).scaled_local(Vector3(.046, .028, .046)))
