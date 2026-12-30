extends RefCounted
## Surface treatment for the survey street. All collision and staging stay in the survey.

const STREETS := [
	Vector2(-145,-123), Vector2(-110,-80), Vector2(-85,-50),
	Vector2(-67,-37), Vector2(-60,-20), Vector2(-60,0),
	Vector2(-55,11), Vector2(-45,14), Vector2(-15,14),
	Vector2(-8,12), Vector2(-8,5)
]
const SURFACE := preload("res://features/hollow/art/setts.gdshader")
# The driveway flares just before the family changes gear.
const APRON := Vector2(-11.77,11.78)
const CURVE := Vector2(4.88,3.64)
const LAYBY := Vector2(-21.5,10.5)

const HEAD := Vector3(1.70,.177,7.60)
const FOOT := Vector3(2.83,-.441,5.40)

# The same planes carry the wood trolley, the moving crew and Chibi herself.
# The landing spans the kerb where the circular street meets the sunken path.
static func approach() -> Array:
	var slope := FOOT.direction_to(HEAD)
	var t := Vector3(slope.x,0.,slope.z).normalized()
	var x := Vector3.UP.cross(t)
	var n := slope.cross(x)
	return [
		[Transform3D(Basis(x,n,slope),HEAD.lerp(FOOT,.5)-n*.085),Vector3(1.704,.17,FOOT.distance_to(HEAD)+.018)],
		[Transform3D(Basis(x,Vector3.UP,t),HEAD+Vector3.DOWN*.105+t*.55),Vector3(1.733,.21,1.13)]
	]

static func support(body: StaticBody3D) -> void:
	for part in approach():
		var floor_shape := BoxShape3D.new()
		floor_shape.size = part[1]
		var landing := CollisionShape3D.new()
		landing.shape = floor_shape
		landing.transform = part[0]
		body.add_child(landing)

var shader: Shader

func material(a: Color, b: Color, mortar: Color, border: bool, kerb: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader=shader
	m.set_shader_parameter("stone_a",a)
	m.set_shader_parameter("stone_b",b)
	m.set_shader_parameter("joint",mortar)
	m.set_shader_parameter("border",border)
	m.set_shader_parameter("kerbstone",kerb)
	return m

func build(opening: Node) -> void:
	shader=SURFACE
	var road := material(Color("665b68"),Color("b08b77"),Color("544138"),false,false)
	var edge := material(Color("ae9c80"),Color("c4b39a"),Color("746953"),true,false)
	for item in opening.get_node("Survey/Street").get_children():
		if item is MeshInstance3D and item.material_override is StandardMaterial3D:
			var col: Color=item.material_override.albedo_color
			if col.is_equal_approx(Color(.4667,.4784,.4392)):
				item.material_override=road
			elif col.is_equal_approx(Color(.6980,.6431,.5451)):
				item.material_override=edge
	# Join the existing road crown. A matching support hull lives with the
	# two surveyed parking shapes so headless movement sees the same curve.
	var rim := CylinderMesh.new()
	rim.height = .088
	rim.radial_segments = 64
	rim.top_radius = 1.0
	rim.bottom_radius = 1.0
	var area := MeshInstance3D.new()
	area.name = "TurningCircle"
	area.mesh = rim
	area.material_override = road
	area.position = Vector3(APRON.x,.098,APRON.y)
	area.scale = Vector3(CURVE.x,1.,CURVE.y)
	opening.get_node("Survey/Street").add_child(area)
	var bay := MeshInstance3D.new()
	var drive := BoxMesh.new()
	drive.size = Vector3(7.25,.173,3.312)
	bay.mesh = drive
	bay.name = "VanBay"
	bay.position = Vector3(LAYBY.x,.0465,LAYBY.y)
	bay.material_override = road
	opening.get_node("Survey/Street").add_child(bay)
	for part in approach():
		var step := MeshInstance3D.new()
		var board := BoxMesh.new()
		board.size = part[1]
		step.mesh = board
		step.transform = part[0]
		step.material_override = edge
		opening.get_node("Survey/Street").add_child(step)
	kerbs(opening)
	ground_edge(opening)

func ellipse_dist(p: Vector2, center: Vector2, radii: Vector2) -> float:
	return ((p-center)/radii).length()*minf(radii.x,radii.y)-minf(radii.x,radii.y)

func road_dist(p: Vector2) -> float:
	var wall := (p-LAYBY).abs()-Vector2(3.625,1.656)
	var d := minf(ellipse_dist(p,APRON,CURVE),maxf(wall.x,wall.y))
	for i in range(STREETS.size()-1):
		var q := Geometry2D.get_closest_point_to_segment(p,STREETS[i],STREETS[i+1])
		d=minf(d,p.distance_to(q)-2.5)
	var q := Geometry2D.get_closest_point_to_segment(p,Vector2(-8,9),Vector2(-1,10))
	d=minf(d,p.distance_to(q)-2.2)
	d=minf(d,ellipse_dist(p,Vector2(-8,6),Vector2(5.4,4.9)))
	d=minf(d,ellipse_dist(p,Vector2(-1,10),Vector2(3.25,3.25)))
	return d

func candidate(p: Vector2, dir: Vector2, spots: Array) -> void:
	if p.distance_to(Geometry2D.get_closest_point_to_segment(p,Vector2(1.21,8.69),Vector2(2.83,5.4)))<1.14:
		return
	var d := road_dist(p)
	if d<.07 or d>.48:return
	# Leave the pedestrian path to the porch clear.
	if p.x > -8.85 and p.x < -5.15 and p.y > -1.3 and p.y < 5.4:return
	for spot in spots:
		if p.distance_squared_to(spot[0])<.438:return
	spots.append([p,dir])

func kerbs(opening: Node) -> void:
	var spots := []
	for j in 10:
		candidate(LAYBY+Vector2((j-4.5)*.742,-1.844),Vector2.RIGHT,spots)
	for j in 4:
		for side in [-1.,1.]:
			candidate(LAYBY+Vector2(side*3.822,-1.478+j*.754),Vector2.DOWN,spots)
	for i in range(STREETS.size()-1):
		var a: Vector2=STREETS[i]
		var b: Vector2=STREETS[i+1]
		var dir := a.direction_to(b)
		var side := Vector2(-dir.y,dir.x)
		var count := maxi(1,int(a.distance_to(b)/.76))
		for j in count:
			var p := a.lerp(b,(j+.5)/count)
			for sign_ in [-1.,1.]:
				candidate(p+side*2.74*sign_,dir,spots)
	var dir := Vector2(-8,9).direction_to(Vector2(-1,10))
	var side := Vector2(-dir.y,dir.x)
	for i in 9:
		var p := Vector2(-8,9).lerp(Vector2(-1,10),(i+.5)/9.)
		for sign_ in [-1.,1.]:
			candidate(p+side*2.42*sign_,dir,spots)
	for oval in [[APRON,CURVE+Vector2.ONE*.225],[Vector2(-8,6),Vector2(5.72,5.22)],[Vector2(-1,10),Vector2(3.43,3.43)]]:
		var center: Vector2=oval[0]
		var radius: Vector2=oval[1]
		var count := int(TAU*radius.length()/sqrt(2.)/.74)
		for i in count:
			var ang := TAU*(i+.5)/count
			var p := center+radius*Vector2(cos(ang),sin(ang))
			var tangent := Vector2(-radius.x*sin(ang),radius.y*cos(ang)).normalized()
			candidate(p,tangent,spots)
	var mesh := bevel_stone()
	var mm := MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_custom_data=true
	mm.mesh=mesh
	mm.instance_count=spots.size()
	var rng := RandomNumberGenerator.new()
	rng.seed=19804
	for i in spots.size():
		var p: Vector2=spots[i][0]
		var v: Vector2=spots[i][1]
		var basis := Basis(Vector3.UP,atan2(-v.y,v.x))
		basis=basis.scaled_local(Vector3(rng.randf_range(.92,1.02),1.,1.))
		mm.set_instance_transform(i,Transform3D(basis,Vector3(p.x,.15,p.y)))
		mm.set_instance_custom_data(i,Color(rng.randf_range(.2,.84),0,0,1))
	var instance := MultiMeshInstance3D.new()
	instance.name="StreetKerbs"
	instance.multimesh=mm
	instance.material_override=material(Color("b2a088"),Color("d0bfa5"),Color("756953"),true,true)
	opening.get_node("Survey/Street").add_child(instance)

# The surveyed crowns sit above the garden ground. Only their vertical
# foundations are added here, leaving the road, kerb and walking surface intact.
func wall_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		ca: Color, cb: Color, cc: Color, cd: Color) -> void:
	var normal := -(b - a).cross(c - a).normalized()
	for pair in [[a, ca], [b, cb], [c, cc], [a, ca], [c, cc], [d, cd]]:
		st.set_normal(normal)
		st.set_color(pair[1])
		st.add_vertex(pair[0])

func edge_point(center: Vector2, radius: Vector2, angle: float, y: float) -> Vector3:
	return Vector3(center.x + radius.x * cos(angle), y, center.y + radius.y * sin(angle))

func ground_edge(opening: Node) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var mortar := Color("796951")
	var base := Color("66523a")
	var rng := RandomNumberGenerator.new()
	rng.seed = 48912
	# Keep the support just inside the existing outer edge, with two offset
	# courses of weathered stone. The plain wall closes the shallow joints.
	for oval in [[Vector2(-8., 6.), Vector2(5.986, 5.486), .065],
			[Vector2(-1., 10.), Vector2(3.238, 3.238), .115]]:
		var center: Vector2 = oval[0]
		var radius: Vector2 = oval[1]
		var top: float = oval[2]
		for i in 64:
			var a := TAU * i / 64.
			var b := TAU * (i + 1) / 64.
			wall_quad(st, edge_point(center, radius, a, -.64), edge_point(center, radius, b, -.64),
				edge_point(center, radius, b, top), edge_point(center, radius, a, top),
				base, base, mortar, mortar)
		var count := 54 if radius.x > 4. else 31
		for row in 2:
			for i in count:
				var a := TAU * (i + row * .5 + .014) / count
				var b := TAU * (i + row * .5 + .986) / count
				var bottom := -.625 if row == 0 else -.29
				var upper := -.304 if row == 0 else top - .008
				var r := radius + Vector2.ONE * .022
				var tone := Color("a68e70").lerp(Color("c4a989"), rng.randf_range(.12, .74))
				var low := tone.darkened(.19)
				wall_quad(st, edge_point(center, r, a, bottom), edge_point(center, r, b, bottom),
					edge_point(center, r, b, upper), edge_point(center, r, a, upper),
					low, low, tone, tone)
	# The short ramp to the east footpath rises from the turning circle. Fill
	# only the exposed underside, with a slightly splayed soil shoulder.
	var ramp := opening.get_node_or_null("Survey/Walk/Part003") as Node3D
	if is_instance_valid(ramp):
		var corners: Array[Vector3] = []
		var bottoms: Array[Vector3] = []
		for corner in [Vector3(-.495, 0., -.495), Vector3(-.495, 0., .495),
				Vector3(.495, 0., .495), Vector3(.495, 0., -.495)]:
			var p: Vector3 = ramp.transform * corner
			var upper_y: float = (ramp.transform * Vector3(corner.x, -.47, corner.z)).y
			corners.append(Vector3(p.x, upper_y, p.z))
			var splay := Vector3(0., 0., signf(corner.z) * .16)
			bottoms.append(Vector3(p.x, -.64, p.z) + splay)
		for i in 4:
			var j := (i + 1) % 4
			wall_quad(st, bottoms[j], bottoms[i], corners[i], corners[j],
				Color("6c5135"), Color("6c5135"), Color("98784e"), Color("98784e"))
	var mesh := MeshInstance3D.new()
	mesh.name = "StreetGroundedEdges"
	mesh.mesh = st.commit()
	var finish := StandardMaterial3D.new()
	finish.vertex_color_use_as_albedo = true
	finish.roughness = .94
	finish.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.material_override = finish
	opening.get_node("Survey/Street").add_child(mesh)

func ring(x: float, z: float, cut: float, y: float) -> Array:
	return [Vector3(-x+cut,y,-z),Vector3(-x,y,-z+cut),
		Vector3(-x,y,z-cut),Vector3(-x+cut,y,z),
		Vector3(x-cut,y,z),Vector3(x,y,z-cut),
		Vector3(x,y,-z+cut),Vector3(x-cut,y,-z)]

func tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var n := -(b-a).cross(c-a).normalized()
	for v in [a,b,c]:
		st.set_normal(n)
		st.add_vertex(v)

func bevel_stone() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := [ring(.35,.17,.032,-.08),ring(.35,.17,.032,.052),
		ring(.329,.149,.026,.08)]
	for j in range(2):
		for i in 8:
			var n := (i+1)%8
			tri(st,rings[j][i],rings[j+1][i],rings[j+1][n])
			tri(st,rings[j][i],rings[j+1][n],rings[j][n])
	for i in 8:
		tri(st,Vector3(0,.08,0),rings[2][(i+1)%8],rings[2][i])
	return st.commit()
