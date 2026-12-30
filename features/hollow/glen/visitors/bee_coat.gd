extends RefCounted
## The coat has short, swept nap, with a quiet silhouette. The underlying
## body, joints, mouth and brush locations remain on the original rig.

const COAT := preload("res://features/hollow/glen/visitors/bee_coat.gdshader")
const FACE := preload("res://features/hollow/glen/visitors/bee_face.gdshader")
const SHAPES := preload("res://features/hollow/glen/visitors/shapes.gd")
const HONEY := Color("d99b38")
const COCOA := Color("54301b")
const RADII := Vector3(0.075, 0.069, 0.101)

func dress(chest: Node3D, head: Node3D, eyes: Array) -> void:
	_dress_face(head, eyes)
	var body := chest.get_node_or_null("HoneyAndCocoa") as MeshInstance3D
	if not body:
		return
	var finish := ShaderMaterial.new()
	finish.shader = COAT
	finish.set_shader_parameter(&"honey", HONEY)
	finish.set_shader_parameter(&"cocoa", COCOA)
	body.material_override = finish
	var fibres := StandardMaterial3D.new()
	fibres.vertex_color_use_as_albedo = true
	fibres.cull_mode = BaseMaterial3D.CULL_DISABLED
	fibres.roughness = 0.96
	fibres.metallic_specular = 0.12
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(fibres)
	# These lie along the surface rather than sticking out as bright spikes.
	const STRANDS := 1800
	for i in STRANDS:
		var y := 1.0 - 2.0 * (float(i) + 0.5) / STRANDS
		var a := float(i) * 2.399963
		var horizontal := sqrt(maxf(0.0, 1.0 - y * y))
		var unit := Vector3(horizontal * cos(a), y, horizontal * sin(a))
		var p := unit * RADII
		var n := (unit / RADII).normalized()
		var tangent := (Vector3.BACK * -1.0 + Vector3.DOWN * 0.25).slide(n).normalized()
		var side := n.cross(tangent).normalized()
		var length := 0.00065 + 0.00045 * (0.5 + 0.5 * sin(7.13 * i))
		var at := p.z + 0.43 * p.y - 1.36 * p.x * p.x
		var band := smoothstep(-0.058, -0.048, at) * (1.0 - smoothstep(0.0, 0.010, at))
		band += 1.0 - smoothstep(-0.099, -0.089, at)
		var colour := COCOA.lerp(HONEY, clampf(band, 0.0, 1.0)).darkened(0.10).srgb_to_linear()
		var base := p + n * 0.00012
		var tip := base + n * 0.00008 + tangent * length
		for v: Vector3 in [base - side * 0.00012, base + side * 0.00012, tip]:
			surface.set_normal(n)
			surface.set_color(colour)
			surface.add_vertex(v)
	var node := MeshInstance3D.new()
	node.name = "VelvetFringe"
	node.mesh = surface.commit()
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chest.add_child(node)

func _dress_face(head: Node3D, eyes: Array) -> void:
	if not head:
		return
	var skin := head.get_node_or_null("A little smile") as MeshInstance3D
	if skin:
		var face := ShaderMaterial.new()
		face.shader = FACE
		skin.material_override = face
	var forms := SHAPES.new()
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color("301b16")
	glass.roughness = 0.17
	glass.metallic_specular = 0.8
	var glint := StandardMaterial3D.new()
	glint.albedo_color = Color("fff0c8")
	glint.emission_enabled = true
	glint.emission = Color("ffdf9b")
	glint.emission_energy_multiplier = 0.14
	for eye: Node3D in eyes:
		var side := -1.0 if eye.position.x < 0.0 else 1.0
		# Follow the curved cheek so both eyes read in three-quarter views.
		eye.position.x = side * 0.031
		eye.position.z = 0.047
		eye.position.y = 0.007
		eye.rotation.y = side * 0.67
		eye.scale.x = 1.18
		eye.scale.z = 1.18
		forms.oval(eye, Vector3(0, 0, -0.0025), Vector3(0.0114, 0.0120, 0.0084), Color("ae6834"), 0.64)
		var orb := eye.get_node_or_null("Chestnut") as MeshInstance3D
		if orb:
			orb.material_override = glass
		forms.oval(eye, Vector3(-0.0025, 0.0041, 0.0078), Vector3(0.0025, 0.0025, 0.0015), Color("fff0c8"), 0.25).material_override = glint
		forms.oval(eye, Vector3(0.0030, 0.0008, 0.0079), Vector3(0.0009, 0.0009, 0.0008), Color("ffe4a1"), 0.25).material_override = glint
