extends RefCounted
## A folded, rain-caught leaf beside the trail. All coordinates below are in
## the rooted plant's space, so the leaf, petioles and hanging drop move together.

var root: Node3D
var drop_joint: Node3D
var vessels: SurfaceTool
var blade_mat: StandardMaterial3D
var drop_mat: StandardMaterial3D
var spark_mat: StandardMaterial3D
var bead_mesh: SphereMesh
var last_time := -1.0
var inspect_weight := 0.0

func _curve(c: PackedVector3Array, t: float) -> Vector3:
	var s := 1.0 - t
	return c[0]*s*s*s + c[1]*3.0*s*s*t + c[2]*3.0*s*t*t + c[3]*t*t*t

func _side(c: PackedVector3Array) -> Vector3:
	var d := c[3] - c[0]
	return Vector3(-d.z, 0.0, d.x).normalized()

func _leaf_point(c: PackedVector3Array, side: Vector3, width: float, t: float, v: float, teeth: float) -> Vector3:
	var envelope := pow(maxf(0.0, sin(PI*t)), 0.72)
	var sign_side := -1.0 if v < 0.0 else 1.0
	# Unequal teeth and broad lobes alternate across the two sides.
	var tooth_phase := fposmod(t*teeth + (0.11 if v < 0.0 else 0.57), 1.0)
	var tooth := tooth_phase / 0.71 if tooth_phase < 0.71 else (1.0-tooth_phase)/0.29
	var lobes := 1.0 + 0.065*sin(TAU*5.0*t + sign_side*0.6) - 0.115*(1.0-tooth)
	var spread := width*envelope*(1.08-0.19*t)*lobes
	var av := absf(v)
	var rib := exp(-av*11.0)
	var vein := pow(0.5+0.5*cos(TAU*(t*8.0-av*0.72)), 5.0)
	var cup := width*envelope*(0.23*av*av + 0.19*rib + 0.068*vein*av)
	var twist := width*envelope*0.105*v*sin(PI*t + 0.65)
	return _curve(c,t) + side*(v*spread) + Vector3.UP*(cup+twist)

func _leaf_normal(c: PackedVector3Array, side: Vector3, width: float, t: float, v: float, teeth: float) -> Vector3:
	var e := 0.0015
	var tt := clampf(t, 0.001, 0.999)
	var du := _leaf_point(c,side,width,minf(1.0,tt+e),v,teeth) - _leaf_point(c,side,width,maxf(0.0,tt-e),v,teeth)
	var dv := _leaf_point(c,side,width,tt,minf(1.0,v+e),teeth) - _leaf_point(c,side,width,tt,maxf(-1.0,v-e),teeth)
	return dv.cross(du).normalized()

func _emit_vertex(p: Vector3, n: Vector3, col: Color) -> void:
	vessels.set_normal(n)
	vessels.set_color(col)
	vessels.add_vertex(p)

func _tube(points: PackedVector3Array, radii: PackedFloat32Array, start_col: Color, end_col: Color, sides: int = 7) -> void:
	var rings: Array = []
	var normals: Array = []
	var axis := (points[1]-points[0]).normalized()
	var ref := Vector3.RIGHT if absf(axis.dot(Vector3.UP)) > 0.82 else Vector3.UP
	for i in points.size():
		var tangent := (points[mini(i+1,points.size()-1)]-points[maxi(i-1,0)]).normalized()
		var u := tangent.cross(ref).normalized()
		var v := tangent.cross(u).normalized()
		var ring := PackedVector3Array()
		var ns := PackedVector3Array()
		for j in sides:
			var a := TAU*float(j)/float(sides)
			var n := (u*cos(a)+v*sin(a)).normalized()
			ring.append(points[i]+n*radii[i])
			ns.append(n)
		rings.append(ring)
		normals.append(ns)
	for i in points.size()-1:
		var ca := start_col.lerp(end_col, float(i)/float(points.size()-1))
		var cb := start_col.lerp(end_col, float(i+1)/float(points.size()-1))
		for j in sides:
			var k := (j+1)%sides
			_emit_vertex(rings[i][j],normals[i][j],ca)
			_emit_vertex(rings[i+1][j],normals[i+1][j],cb)
			_emit_vertex(rings[i][k],normals[i][k],ca)
			_emit_vertex(rings[i+1][j],normals[i+1][j],cb)
			_emit_vertex(rings[i+1][k],normals[i+1][k],cb)
			_emit_vertex(rings[i][k],normals[i][k],ca)

func _stem(c: PackedVector3Array, r: float) -> void:
	var points := PackedVector3Array()
	var radii := PackedFloat32Array()
	for i in 17:
		var t := float(i)/16.0
		points.append(_curve(c,t))
		radii.append(r*lerpf(1.0,0.46,t))
	_tube(points,radii,Color("79522c"),Color("9eb84e"),9)

func _blade(c: PackedVector3Array, width: float, teeth: float, low: Color, high: Color) -> void:
	var side := _side(c)
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()
	var rows := 64
	var cols := 16
	for i in rows+1:
		var t := float(i)/float(rows)
		for j in cols+1:
			var v := 2.0*float(j)/float(cols)-1.0
			vertices.append(_leaf_point(c,side,width,t,v,teeth))
			normals.append(_leaf_normal(c,side,width,t,v,teeth))
			var vein := pow(0.5+0.5*cos(TAU*(t*8.0-absf(v)*0.72)), 5.0)
			var mid := exp(-absf(v)*11.0)
			var variation := 0.18*sin(t*17.0+v*5.0) + 0.10*sin(t*38.0-v*9.0)
			var mix_value := clampf(0.20+0.43*t+0.14*absf(v)+0.17*vein+0.21*mid+variation,0.0,1.0)
			colors.append(low.lerp(high,mix_value))
			uv.append(Vector2(t,0.5+v*0.5))
	for i in rows:
		for j in cols:
			var a := i*(cols+1)+j
			var b := a+cols+1
			indices.append_array(PackedInt32Array([a,b,a+1,b,b+1,a+1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_COLOR]=colors
	arrays[Mesh.ARRAY_TEX_UV]=uv
	arrays[Mesh.ARRAY_INDEX]=indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	mesh.surface_set_material(0,blade_mat)
	var node := MeshInstance3D.new()
	node.mesh=mesh
	root.add_child(node)
	# The midrib and paired side veins sit just above the folded lamina.
	var p := PackedVector3Array()
	var r := PackedFloat32Array()
	for i in 31:
		var t := 0.02+0.96*float(i)/30.0
		p.append(_leaf_point(c,side,width,t,0.0,teeth)+Vector3.UP*0.0018)
		r.append(width*lerpf(0.041,0.008,t))
	_tube(p,r,Color("98b354"),Color("c9cd75"))
	for n in range(1,7):
		for s in [-1.0,1.0]:
			p = PackedVector3Array()
			r = PackedFloat32Array()
			for i in 10:
				var q := float(i)/9.0
				var v: float = s*(0.045+q*0.86)
				var t := float(n)/8.0+absf(v)*0.09
				p.append(_leaf_point(c,side,width,t,v,teeth)+Vector3.UP*0.0015)
				r.append(width*lerpf(0.015,0.0035,q))
			_tube(p,r,Color("94ad4b"),Color("a6b75c"),5)

func _sphere(parent: Node3D, at: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh=bead_mesh
	node.material_override=material
	parent.add_child(node)
	node.position=at
	node.scale=size
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node

func _hanging_drop(tip: Vector3) -> void:
	drop_joint=Node3D.new()
	root.add_child(drop_joint)
	drop_joint.position=tip+Vector3.UP*.009
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	var rings := 24
	var segments := 28
	var length := 0.105
	var radius := 0.035
	for i in rings+1:
		var t := float(i)/float(rings)
		var tc := clampf(t,0.0001,0.9999)
		var wave := sin(PI*tc)
		var rad := radius*pow(wave,0.70)*(0.57+0.64*tc)
		var slope := radius*(0.70*pow(wave,-0.30)*PI*cos(PI*tc)*(0.57+0.64*tc)+0.64*pow(wave,0.70))/length
		for j in segments:
			var a := TAU*float(j)/float(segments)
			vertices.append(Vector3(rad*cos(a),-length*t,rad*sin(a)))
			normals.append(Vector3(cos(a),slope,sin(a)).normalized())
	for i in rings:
		for j in segments:
			var a := i*segments+j
			var b := i*segments+(j+1)%segments
			indices.append_array(PackedInt32Array([a,a+segments,b,a+segments,b+segments,b]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=vertices
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_INDEX]=indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	var jewel:=ShaderMaterial.new()
	jewel.shader=Shader.new()
	jewel.shader.code="""shader_type spatial;
render_mode unshaded, cull_back;
void fragment(){
	float edge=pow(1.-max(0.,dot(NORMAL,VIEW)),1.42);
	vec3 n=NORMAL;
	float glint=pow(max(0.,dot(n,normalize(vec3(-.4,.51,.75)))),44.);
	float fire=pow(max(0.,dot(n,normalize(vec3(.4,-.6,.58)))),12.);
	vec3 glass=mix(vec3(.018,.167,.135),vec3(.51,.93,.86),smoothstep(-.47,.26,n.y));
	ALBEDO=mix(glass,vec3(.87,1.,.96),edge)+vec3(1.,.89,.54)*fire*.87+vec3(2.4)*glint;
	ALPHA=.78+.2*edge;
}"""
	mesh.surface_set_material(0,jewel)
	var water := MeshInstance3D.new()
	water.mesh=mesh
	water.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	drop_joint.add_child(water)
	# A soft reflected sliver and a smaller opposite glint stay on the drop.
	var glint := _sphere(drop_joint,Vector3(-0.017,-0.043,-0.015),Vector3(0.0045,0.013,0.0045),spark_mat)
	glint.rotation.z=-0.28
	_sphere(drop_joint,Vector3(0.015,-0.077,0.013),Vector3(0.004,0.004,0.004),spark_mat)

func build(host: Node3D) -> void:
	root=Node3D.new()
	root.name="DewLeaf"
	host.add_child(root)
	root.global_position=Vector3(162.82,0.03,-48.08)
	blade_mat=StandardMaterial3D.new()
	blade_mat.albedo_color=Color.WHITE
	blade_mat.vertex_color_use_as_albedo=true
	blade_mat.vertex_color_is_srgb=true
	blade_mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	blade_mat.roughness=0.43
	blade_mat.backlight_enabled=true
	blade_mat.backlight=Color("426e27")
	drop_mat=StandardMaterial3D.new()
	drop_mat.albedo_color=Color(0.58,0.88,0.77,0.68)
	drop_mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	drop_mat.roughness=0.10
	drop_mat.metallic=0.12
	drop_mat.metallic_specular=0.85
	spark_mat=StandardMaterial3D.new()
	spark_mat.albedo_color=Color("e4f4c9")
	spark_mat.emission_enabled=true
	spark_mat.emission=Color("c6e9bd")
	spark_mat.emission_energy_multiplier=0.15
	bead_mesh=SphereMesh.new()
	bead_mesh.radius=1.0
	bead_mesh.height=2.0
	bead_mesh.radial_segments=16
	bead_mesh.rings=9
	vessels=SurfaceTool.new()
	vessels.begin(Mesh.PRIMITIVE_TRIANGLES)
	var main := PackedVector3Array([Vector3(-0.01,0.405,-0.04),Vector3(-0.06,0.69,-0.13),Vector3(-0.20,0.91,-0.30),Vector3(-0.32,0.752,-0.42)])
	_stem(PackedVector3Array([Vector3(0,-0.065,0),Vector3(0.065,0.13,0.055),Vector3(0.015,0.28,0.01),main[0]]),0.027)
	_blade(main,0.17,13.0,Color("17452a"),Color("91b63e"))
	var others := [
		[Vector3(0.045,0.19,0.02),Vector3(0.13,0.43,0.06),Vector3(0.29,0.49,0.10),Vector3(0.42,0.42,0.08),0.13],
		[Vector3(0.02,0.16,0.04),Vector3(0.05,0.39,0.15),Vector3(0.10,0.42,0.33),Vector3(0.15,0.34,0.46),0.115],
		[Vector3(-0.045,0.15,0.025),Vector3(-0.13,0.34,0.06),Vector3(-0.28,0.37,0.12),Vector3(-0.38,0.30,0.16),0.12],
		[Vector3(0.04,0.23,-0.03),Vector3(0.09,0.46,-0.13),Vector3(0.15,0.54,-0.25),Vector3(0.18,0.48,-0.35),0.105]
	]
	for o in others:
		var c := PackedVector3Array([o[0],o[1],o[2],o[3]])
		_stem(PackedVector3Array([Vector3(0,-0.055,0),Vector3(0,0.06,0.015),o[0]*0.74,o[0]]),0.016)
		_blade(c,o[4],9.0,Color("204d2c"),Color("78a541"))
	# The short roots tuck into the soil and anchor the plant in reverse views.
	for i in 5:
		var a := float(i)*TAU/5.0+0.32
		var d := Vector3(cos(a),0,sin(a))
		_stem(PackedVector3Array([Vector3(0,0.015,0),d*0.035+Vector3.UP*0.008,d*0.085-Vector3.UP*0.014,d*0.13-Vector3.UP*0.04]),0.012)
	var vessel_node := MeshInstance3D.new()
	vessel_node.mesh=vessels.commit()
	var vein_mat := StandardMaterial3D.new()
	vein_mat.vertex_color_use_as_albedo=true
	vein_mat.vertex_color_is_srgb=true
	vein_mat.roughness=0.61
	vein_mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	vessel_node.material_override=vein_mat
	root.add_child(vessel_node)
	_hanging_drop(main[3])
	var side := _side(main)
	for bead in [[0.33,-0.38,0.010],[0.47,0.61,0.008],[0.59,-0.72,0.011],[0.72,0.31,0.008],[0.83,-0.48,0.006]]:
		var t: float = bead[0]
		var v: float = bead[1]
		var r: float = bead[2]
		var at := _leaf_point(main,side,0.17,t,v,13.0)+Vector3.UP*r*0.52
		_sphere(root,at,Vector3(r,r*0.66,r),drop_mat)

func step(time: float, runner_pos: Vector3, inspecting: bool) -> void:
	if not is_instance_valid(root): return
	var dt := 0.0 if last_time < 0.0 else clampf(time-last_time,0.0,0.08)
	last_time=time
	var close := 1.0-smoothstep(0.55,1.55,runner_pos.distance_to(Vector3(162.5,0.7,-48.5)))
	var target := close if inspecting else 0.0
	inspect_weight=lerpf(inspect_weight,target,1.0-exp(-6.0*dt))
	var breeze := 0.65*sin(time*1.35+0.7)+0.35*sin(time*2.18+1.8)
	root.rotation.x=0.010*breeze+0.012*inspect_weight
	root.rotation.z=0.012*sin(time*1.19+0.4)-0.008*inspect_weight
	root.rotation.y=0.004*sin(time*1.35+0.7)
	if is_instance_valid(drop_joint):
		drop_joint.rotation.x=0.013*sin(time*1.35+0.25)+0.016*inspect_weight
		drop_joint.rotation.z=0.015*sin(time*1.19-0.05)-0.012*inspect_weight
