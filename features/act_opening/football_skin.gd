extends RefCounted
## A stitched football shared by the driveway and the playing field.

var _scale := 1.0
static var _core: SphereMesh
static var _panels: ArrayMesh
static var _core_material: Material
static var _panel_material: ShaderMaterial

func mesh_at(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = mat
	parent.add_child(n)
	n.position = pos
	n.scale = Vector3.ONE * _scale
	return n

func solid(c: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m

func material(code: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = code
	return m

func vertex(st: SurfaceTool, p: Vector3, n: Vector3, uv: Vector2, uv2: Vector2, c: Color) -> void:
	st.set_normal(n)
	st.set_uv(uv)
	st.set_uv2(uv2)
	st.set_color(c)
	st.add_vertex(p)

func build(parent: Node3D, radius: float) -> Node3D:
	_scale = radius / 0.2105
	var ball := Node3D.new()
	ball.name = "Leather ball"
	parent.add_child(ball)
	if _core and _panels:
		mesh_at(ball, _core, _core_material, Vector3.ZERO)
		mesh_at(ball, _panels, _panel_material, Vector3.ZERO).name = "Stitched panels"
		return ball
	var core=SphereMesh.new()
	core.radius=.2057
	core.height=.4114
	core.radial_segments=48
	core.rings=24
	_core = core
	_core_material = solid(Color("#51422e"),.9)
	mesh_at(ball,core,_core_material,Vector3.ZERO)
	var phi=(1.+sqrt(5.))*.5
	var verts=[]
	for a in [-1.,1.]:
		for b in [-phi,phi]:
			verts.append(Vector3(0,a,b).normalized())
			verts.append(Vector3(a,b,0).normalized())
			verts.append(Vector3(b,0,a).normalized())
	var edge=verts[0].distance_to(verts[1])
	for a in verts:
		for b in verts:
			if a.distance_to(b)>.01: edge=minf(edge,a.distance_to(b))
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in verts.size():
		var pent=[]
		for j in verts.size():
			if absf(verts[i].distance_to(verts[j])-edge)<.01:
				pent.append((verts[i]*2.+verts[j]).normalized())
		panel(st,pent,Color("#302d28"))
	for i in verts.size():
		for j in range(i+1,verts.size()):
			if absf(verts[i].distance_to(verts[j])-edge)>.01: continue
			for k in range(j+1,verts.size()):
				if absf(verts[i].distance_to(verts[k])-edge)>.01 or absf(verts[j].distance_to(verts[k])-edge)>.01: continue
				var tri=[verts[i],verts[j],verts[k]]
				var hex=[]
				for n in 3:
					var a=tri[n]; var b=tri[(n+1)%3]
					hex.append((a*2.+b).normalized())
					hex.append((b*2.+a).normalized())
				panel(st,hex,Color("#dfcaa0"))
	var leather=material("""
shader_type spatial;
render_mode diffuse_burley;
varying vec3 local_pos;
void vertex() { local_pos=VERTEX; }
float hash(vec3 p) { return fract(sin(dot(p,vec3(17.1,61.7,124.3)))*43758.5453); }
void fragment() {
	float pore=hash(floor(local_pos*950.));
	float wear=.5+.5*sin(local_pos.x*75.+sin(local_pos.z*56.)*3.)*sin(local_pos.y*68.+local_pos.z*28.);
	float dirt=(1.-smoothstep(-.19,.005,local_pos.y))*(.18+.28*wear);
	vec3 c=pow(COLOR.rgb,vec3(2.2))*(.94+.075*pore+.06*wear);
	c=mix(c,vec3(.23,.13,.055),dirt);
	float edge=smoothstep(.94,.985,UV.y);
	c*=1.-edge*.24;
	float stitch=(1.-smoothstep(.010,.025,abs(UV.y-.895)))*
		(1.-smoothstep(.29,.38,abs(fract(UV.x*5.)-.5)));
	ALBEDO=mix(c,c*1.22+vec3(.055,.036,.016),stitch*.48);
	ROUGHNESS=.67+.17*pore;
}
""")
	_panels = st.commit()
	_panel_material = leather
	mesh_at(ball,_panels,leather,Vector3.ZERO).name="Stitched panels"

	return ball

func sorted_ring(points: Array, normal: Vector3) -> Array:
	var u=normal.cross(Vector3.UP).normalized()
	if u.length_squared()<.1: u=normal.cross(Vector3.RIGHT).normalized()
	var v=normal.cross(u).normalized()
	points.sort_custom(func(a,b): return atan2(a.dot(v),a.dot(u))<atan2(b.dot(v),b.dot(u)))
	return points

func panel_tri(st: SurfaceTool, a: Vector3,b: Vector3,c: Vector3, u: Vector2,v: Vector2,w: Vector2, col: Color) -> void:
	var pts=[a,b,c]; var tex=[u,v,w]
	var order=[0,1,2] if (b-a).cross(c-a).dot(a+b+c)<0. else [0,2,1]
	for i in order: vertex(st,pts[i],pts[i].normalized(),tex[i],Vector2.ZERO,col)

func panel(st: SurfaceTool, pts: Array, col: Color) -> void:
	var center=Vector3.ZERO
	for p in pts: center+=p
	center=center.normalized()
	pts=sorted_ring(pts,center)
	var radii=[.50,.89,.965,.985]
	var heights=[.2105,.2103,.2095,.2058]
	for side in pts.size():
		var a=pts[side]; var b=pts[(side+1)%pts.size()]
		for k in 6:
			var t0=float(k)/6.; var t1=float(k+1)/6.
			var e0=a.lerp(b,t0).normalized(); var e1=a.lerp(b,t1).normalized()
			var u0=side+t0; var u1=side+t1
			var p0=center.lerp(e0,radii[0]).normalized()*heights[0]
			var p1=center.lerp(e1,radii[0]).normalized()*heights[0]
			panel_tri(st,center*.2105,p0,p1,Vector2((u0+u1)*.5,0),Vector2(u0,radii[0]),Vector2(u1,radii[0]),col)
			for j in range(1,4):
				var p2=center.lerp(e0,radii[j]).normalized()*heights[j]
				var p3=center.lerp(e1,radii[j]).normalized()*heights[j]
				panel_tri(st,p0,p2,p3,Vector2(u0,radii[j-1]),Vector2(u0,radii[j]),Vector2(u1,radii[j]),col)
				panel_tri(st,p0,p3,p1,Vector2(u0,radii[j-1]),Vector2(u1,radii[j]),Vector2(u1,radii[j-1]),col)
				p0=p2; p1=p3
