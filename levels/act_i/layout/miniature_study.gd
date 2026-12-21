extends Node3D
## Disposable framing study. All authored coordinates below are centimetres
## from the landing, east/north/up. Conversion occurs once in point().

const M := 0.01
var rng := RandomNumberGenerator.new()
var mats := {}
var sphere := SphereMesh.new()
var figure_parent: Node3D
var parts_parent: Node3D

func point(x: float, north: float, h: float) -> Vector3:
	return Vector3(x, h, -north) * M

func _ready() -> void:
	rng.seed = 280
	sphere.radial_segments = 14
	sphere.rings = 8
	for entry in [
		["bark", "705039"], ["ridge", "967453"], ["dark", "493b2a"],
		["moss", "648844"], ["leaf", "588d49"], ["light", "8fb45c"],
		["deep", "396b43"], ["vein", "b2c77b"], ["pink", "d67899"],
		["silk", "f0a4b4"], ["soil", "76854e"], ["gold", "e8bd60"],
		["skin", "d69972"], ["hair", "583b35"], ["plum", "795071"],
		["cloth", "d48b43"], ["wing", "b9d3a1"], ["twig", "866044"],
		["web", "d3d9b4"], ["beetle", "395d42"]
	]:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(str(entry[1]))
		mat.roughness = 0.86
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mats[entry[0]] = mat
	_make_root()
	_make_floor()
	_make_plants()
	_make_moss()
	parts_parent = Node3D.new()
	parts_parent.name = "WalkLeaf"
	add_child(parts_parent)
	var stem := [point(55,20,0.2), point(55,20,4), point(57,20,8)]
	tube(stem,[0.6,0.45,0.2],"deep")
	_leaf(stem[1],point(48,20,9),5.5,"leaf")
	_leaf(stem[1],point(62,22,9),5.5,"light")
	_leaf(stem[2],point(57,27,10),5,"leaf")
	var drop := ball(point(48,20,8.8),Vector3(0.8,1.0,0.8),"vein")
	drop.name = "Drop"
	parts_parent = Node3D.new()
	parts_parent.name = "MeetingProps"
	add_child(parts_parent)
	_make_upright_leaf()
	_make_meeting()
	parts_parent = null
	_figure("LandingChibi", point(0, 0, 0.1), 5.0, false, false)
	_figure("SeatChibi", point(220, 55, 0.1), 5.0, false, true)
	_figure("SeatPip", point(232, 55, 0.1), 4.0, true, true)
	_human_contact()
	get_node("HumanContact").visible = false
	figure_parent = null

func ball(pos: Vector3, size: Vector3, color: String) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = sphere
	n.material_override = mats[color]
	n.position = pos
	n.scale = size * M
	(figure_parent if figure_parent != null else parts_parent if parts_parent != null else self).add_child(n)
	return n

func surface(vertices: PackedVector3Array, indices: PackedInt32Array, color: String) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in indices:
		st.add_vertex(vertices[i])
	st.generate_normals()
	var n := MeshInstance3D.new()
	n.mesh = st.commit()
	n.material_override = mats[color]
	(parts_parent if parts_parent != null else self).add_child(n)
	return n

func tube(points: Array, radii: Array, color: String, sides := 9, rough := 0.0) -> MeshInstance3D:
	var verts := PackedVector3Array()
	var idx := PackedInt32Array()
	for i in points.size():
		var tangent: Vector3 = (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized()
		var axis := Vector3.UP if absf(tangent.dot(Vector3.UP)) < 0.92 else Vector3.RIGHT
		var u := tangent.cross(axis).normalized()
		var v := tangent.cross(u).normalized()
		for j in sides:
			var angle := TAU * j / sides
			var r: float = radii[i] * M * (1.0 + rough * sin(j * 2.3 + i * 0.7))
			verts.append(points[i] + (u * cos(angle) + v * sin(angle)) * r)
			if i > 0:
				var a := (i - 1) * sides + j
				var b := (i - 1) * sides + (j + 1) % sides
				var c := i * sides + j
				var d := i * sides + (j + 1) % sides
				idx.append_array(PackedInt32Array([a, b, c, b, d, c]))
	return surface(verts, idx, color)

func _make_root() -> void:
	# Root crosses the bank, with the ribbon at the surveyed bark mark.
	var spine := [point(-121,-110,36), point(-123,-75,57), point(-119,-40,53),
		point(-126,0,52), point(-124,34,52), point(-132,72,59), point(-142,115,43)]
	var bark_mesh := tube(spine, [3,8,11,9,11,8,2], "bark", 18, 0.19)
	var bark_mat := ShaderMaterial.new()
	bark_mat.shader = preload("res://levels/act_i/layout/miniature_bark.gdshader")
	bark_mesh.material_override = bark_mat
	var root_body := StaticBody3D.new()
	root_body.name = "CatchingRoot"
	add_child(root_body)
	var radii := [3,8,11,9,11,8,2]
	for i in spine.size() - 1:
		var a: Vector3 = spine[i]
		var b: Vector3 = spine[i+1]
		var collider := CollisionShape3D.new()
		var cylinder := CylinderShape3D.new()
		cylinder.radius = (radii[i] + radii[i+1]) * 0.5 * M
		cylinder.height = a.distance_to(b)
		collider.shape = cylinder
		collider.position = (a+b)*0.5
		collider.basis = Basis(Quaternion(Vector3.UP, (b-a).normalized()))
		root_body.add_child(collider)
	for side in [-1, 1]:
		var branch := [point(-121,side*19,51), point(-111,side*40,44),
			point(-101,side*64,35), point(-90,side*83,27)]
		tube(branch, [6,5,3,0.6], "bark", 10, 0.2)
	# Thin two-sided cloth strips with a tied loop and uneven free tip.
	_ribbon([point(-120,0,58), point(-115,-3,60), point(-111,-5,58),
		point(-113,-4,56), point(-120,0,58)], 1.5, "pink")
	_ribbon([point(-120,0,58), point(-115,-2,57), point(-110,-4,53),
		point(-112,-6,50), point(-117,-5,49), point(-120,0,52)], 2.6, "silk")
	ball(point(-120,0,58), Vector3(2.5,2.5,2.2), "pink")
	# The sigil is a shallow carved ring, with no persistent light.
	var ring := []
	for j in 25:
		var a := TAU*j/24.0
		ring.append(point(-60+21*cos(a), 21*sin(a), (60-21*cos(a))/3.0 + 0.6))
	var widths := []
	for _j in ring.size():
		widths.append(0.18)
	var carving := tube(ring, widths, "dark", 6)
	carving.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _ribbon(path: Array, width: float, color: String) -> void:
	var v := PackedVector3Array()
	var ix := PackedInt32Array()
	for i in path.size():
		v.append(path[i] + Vector3(0, width*M/2, 0))
		v.append(path[i] - Vector3(0, width*M/2, 0))
		if i:
			var a := 2*(i-1)
			ix.append_array(PackedInt32Array([a,a+1,a+2,a+1,a+3,a+2]))
	surface(v, ix, color)

func _make_floor() -> void:
	# A thin shared moss plane follows the surveyed level landing.
	var floor_mesh := BoxMesh.new()
	floor_mesh.size = Vector3(3.1, 0.001, 2.0)
	var floor_node := MeshInstance3D.new()
	floor_node.mesh = floor_mesh
	var moss := ShaderMaterial.new()
	moss.shader = preload("res://levels/act_i/layout/miniature_moss.gdshader")
	floor_node.material_override = moss
	floor_node.position = point(135, 30, 0.05)
	add_child(floor_node)
	var body := StaticBody3D.new()
	body.name = "MossFloor"
	body.position = point(135,30,-0.05)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(3.1, 0.003, 2.0)
	shape.shape = box
	body.add_child(shape)
	add_child(body)

func _leaf(base: Vector3, tip: Vector3, width: float, color: String) -> void:
	var axis := (tip-base).normalized()
	var side := axis.cross(Vector3.UP).normalized()
	if side.length_squared() < 0.1:
		side = Vector3.RIGHT
	var v := PackedVector3Array()
	var ix := PackedInt32Array()
	for i in 7:
		var t := i / 6.0
		var mid: Vector3 = base.lerp(tip,t) + Vector3.UP * (sin(PI*t)*width*M*0.2)
		var w := maxf(0.015, sin(PI*t)) * width * M * 0.5
		v.append(mid-side*w-Vector3.UP*w*0.22)
		v.append(mid)
		v.append(mid+side*w-Vector3.UP*w*0.22)
		if i:
			var a := (i-1)*3
			ix.append_array(PackedInt32Array([a,a+1,a+3,a+1,a+4,a+3,a+1,a+2,a+4,a+2,a+5,a+4]))
	surface(v, ix, color)

func _make_plants() -> void:
	# Clusters leave a generous continuous corridor along the walking line.
	for j in 100:
		var x := rng.randf_range(-5, 290)
		var north := rng.randf_range(-65, 125)
		var route_n := 0.25 * x if x < 180 else 50.0
		if absf(north-route_n) < 13:
			continue
		# Keep the low reverse lens clear between the landing and the ribbon.
		if x < 30 and north > -45 and north < 15:
			continue
		var p := point(x,north,0.2)
		var h := rng.randf_range(5, 23)
		for k in 3:
			var a := rng.randf_range(0,TAU)
			var tip := p + Vector3(cos(a)*h*0.4, h, sin(a)*h*0.4)*M
			_leaf(p, tip, rng.randf_range(0.7,2.3), ["leaf","light","deep"][k])
	# Four stems support a broad, folded clover roof.
	for a in [0.0, PI/2, PI, PI*1.5]:
		var x := 220 + cos(a)*25
		var n := 55 + sin(a)*22
		var top := point(x,n,15+sin(a)*1.5)
		tube([point(x+3,n,0.2),point(x+2,n,7),top],[0.8,0.65,0.35],"deep")
		var tip := point(220+cos(a)*41,55+sin(a)*37,12.5)
		_leaf(top,tip,19,"leaf")
		tube([top,top.lerp(tip,0.5)+Vector3.UP*0.005,tip],[0.30,0.23,0.05],"vein",5)
		_leaf(top,point(220,55,16),13,"light")

func _make_upright_leaf() -> void:
	# The meeting may replace this leaf without removing the overhead canopy.
	var stem := [point(245,77,0.2), point(246,78,5), point(245,79,9)]
	tube(stem,[0.5,0.4,0.2],"deep")
	_leaf(stem[1],point(242,80,16),7,"leaf")

func _make_moss() -> void:
	# Batch small shoots into a few meshes so the walk has foreground texture.
	var batches := {"moss": [PackedVector3Array(),PackedInt32Array()],
		"light": [PackedVector3Array(),PackedInt32Array()],
		"deep": [PackedVector3Array(),PackedInt32Array()]}
	for j in 12500:
		var x := rng.randf_range(-15,285)
		var n := rng.randf_range(-65,125)
		var route_n := minf(x*0.36,55.0)
		var h := rng.randf_range(0.12,0.65)
		if absf(n-route_n) < 4.0:
			h *= 0.28
		var base := point(x,n,0.10)
		for k in 3:
			var col: String = ["moss","light","deep"][rng.randi_range(0,2)]
			var batch: Array = batches[col]
			var verts: PackedVector3Array = batch[0]
			var inds: PackedInt32Array = batch[1]
			var a := rng.randf_range(0,TAU)
			var side := Vector3(cos(a),0,sin(a))*rng.randf_range(0.035,0.09)*M
			var tip := base + Vector3(cos(a)*h*0.35,h,sin(a)*h*0.35)*M
			var start := verts.size()
			verts.append(base-side)
			verts.append(base+side)
			verts.append(tip)
			inds.append_array(PackedInt32Array([start,start+1,start+2]))
			batch[0] = verts
			batch[1] = inds
	for col: String in batches:
		surface(batches[col][0],batches[col][1],col)

func _limb(a: Vector3, b: Vector3, width: float, color: String) -> void:
	var n := ball((a+b)*0.5, Vector3(width,a.distance_to(b)*100.0+width,width), color)
	n.quaternion = Quaternion(Vector3.UP,(b-a).normalized())

func _human_contact() -> void:
	figure_parent = Node3D.new()
	figure_parent.name = "HumanContact"
	add_child(figure_parent)
	# A prone pose, with overlapping joints and a hand at the bark mark.
	ball(point(-91,-9,35),Vector3(20,20,20),"skin")
	ball(point(-94,-9,41),Vector3(21,13,21),"hair")
	_limb(point(-83,-11,31),point(-58,-12,22),20,"gold")
	ball(point(-55,-12,21),Vector3(17,16,18),"cloth")
	for side in [-1,1]:
		var n: float = -12+side*5
		_limb(point(-56,n,20),point(-43,n,14),8,"deep")
		_limb(point(-43,n,14),point(-34,n,9),7,"deep")
		ball(point(-31,n,8),Vector3(12,6,7),"bark")
	_limb(point(-85,-11,34),point(-103,-6,45),7,"skin")
	_limb(point(-103,-6,45),point(-117,-1,56),6,"skin")
	ball(point(-120,0,58),Vector3(5,5,5),"skin")
	_limb(point(-80,-19,30),point(-69,-23,25),7,"skin")
	_limb(point(-69,-23,25),point(-60,-20,21),6,"skin")
	ball(point(-59,-20,21),Vector3(5,5,5),"skin")
	figure_parent = null

func _figure(label: String, feet: Vector3, height: float, pip: bool, seated: bool) -> void:
	figure_parent = Node3D.new()
	figure_parent.name = label
	add_child(figure_parent)
	var scale_h := height/5.0
	var head_y := 3.55*scale_h if seated else 3.95*scale_h
	var torso_y := 2.35*scale_h if seated else 2.55*scale_h
	var head := feet + Vector3.UP*head_y*M
	var torso := feet + Vector3.UP*torso_y*M
	ball(torso, Vector3(1.7,1.65,1.25)*scale_h, "cloth" if pip else "gold")
	ball(head, Vector3(2.1,2.1,1.9)*scale_h, "skin").name = "Head"
	ball(head+Vector3(0,0.67,-0.1)*M*scale_h,Vector3(2.17,1.0,2.0)*scale_h,"plum" if pip else "hair")
	for s in [-1,1]:
		ball(head+Vector3(s*0.42,0.12,0.86)*M*scale_h,Vector3(0.27,0.38,0.20)*scale_h,"dark")
		ball(head+Vector3(s*0.69,-0.22,0.78)*M*scale_h,Vector3(0.34,0.18,0.16)*scale_h,"pink")
		if seated:
			ball(feet+Vector3(s*0.48,1.28,0.65)*M*scale_h,Vector3(0.65,0.75,1.55)*scale_h,"deep")
			ball(feet+Vector3(s*0.48,0.65,1.24)*M*scale_h,Vector3(0.56,1.1,0.55)*scale_h,"deep")
			ball(feet+Vector3(s*0.48,0.2,1.5)*M*scale_h,Vector3(0.62,0.4,0.95)*scale_h,"bark").name = "LeftShoe" if s < 0 else "RightShoe"
		else:
			ball(feet+Vector3(s*0.43,0.92,0)*M*scale_h,Vector3(0.62,1.75,0.68)*scale_h,"deep")
			ball(feet+Vector3(s*0.43,0.2,0.18)*M*scale_h,Vector3(0.65,0.4,1.0)*scale_h,"bark").name = "LeftShoe" if s < 0 else "RightShoe"
		ball(torso+Vector3(s*0.98,-0.18,0.30)*M*scale_h,Vector3(0.55,1.22,0.58)*scale_h,"skin")
		if pip:
			for y in [0.0,0.7]:
				ball(torso+Vector3(s*0.72,y,-0.65)*M*scale_h,Vector3(0.65,1.95,0.35)*scale_h,"wing").rotation.z = -s*0.5
	if pip:
		ball(head+Vector3(-0.75,1.05,0.1)*M*scale_h,Vector3(0.55,0.55,0.55)*scale_h,"gold")
	figure_parent = null

func _make_meeting() -> void:
	for x in [220,232]:
		ball(point(x,55,0.65),Vector3(3.7,1.3,3.7),"moss")
	tube([point(221,49,0.45),point(226,49,0.55),point(231,49,0.45)],[0.32,0.3,0.15],"twig")
	ball(point(226,49,1.0),Vector3(0.9,0.7,0.7),"beetle")
	# Web on the far side, with radial supports and rings.
	tube([point(232,67,0.2),point(233,66,5),point(231,66,10)],[0.5,0.4,0.15],"deep")
	tube([point(242,67,0.2),point(241,66,5),point(243,66,10)],[0.5,0.4,0.15],"deep")
	var c := point(237,66,5)
	var ends := []
	for j in 8:
		var a := TAU*j/8
		var e := point(237+3.5*cos(a),66,5+3.5*sin(a))
		ends.append(e)
		var anchor := point(231,66,10) if cos(a) < 0 else point(243,66,10)
		tube([e,anchor],[0.035,0.035],"web",4)
		tube([c,e],[0.035,0.035],"web",4)
	for r in [0.35,0.65,1.0]:
		for j in 8:
			tube([c.lerp(ends[j],r),c.lerp(ends[(j+1)%8],r)],[0.035,0.035],"web",4)
