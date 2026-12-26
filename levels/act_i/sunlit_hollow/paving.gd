extends RefCounted
## Surface treatment for the survey street. All collision and staging stay in the survey.

const STREETS := [
	Vector2(-145,-123), Vector2(-110,-80), Vector2(-85,-50),
	Vector2(-67,-37), Vector2(-60,-20), Vector2(-60,0),
	Vector2(-55,11), Vector2(-45,14), Vector2(-15,14),
	Vector2(-8,12), Vector2(-8,5)
]
const SURFACE := """
shader_type spatial;
uniform bool border = false;
uniform bool kerbstone = false;
uniform vec4 stone_a : source_color = vec4(0.47,0.43,0.42,1.);
uniform vec4 stone_b : source_color = vec4(0.64,0.55,0.49,1.);
uniform vec4 joint : source_color = vec4(0.32,0.29,0.26,1.);
varying vec3 world;
varying vec3 up_normal;
varying float variation;
float hash21(vec2 p) {
	vec3 q=fract(vec3(p.xyx)*.1031);
	q+=dot(q,q.yzx+33.33);
	return fract((q.x+q.y)*q.z);
}
float grain(vec2 p) {
	vec2 i=floor(p), f=fract(p);
	f=f*f*(3.-2.*f);
	return mix(mix(hash21(i),hash21(i+vec2(1,0)),f.x),
		mix(hash21(i+vec2(0,1)),hash21(i+vec2(1,1)),f.x),f.y);
}
void vertex() {
	world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	up_normal=normalize(MODEL_NORMAL_MATRIX*NORMAL);
	variation=INSTANCE_CUSTOM.r;
}
void fragment() {
	vec2 pos=world.xz;
	float fine=grain(pos*32.);
	float mottled=grain(pos*3.1);
	float fade_fine=1.-smoothstep(.018,.065,max(fwidth(pos.x),fwidth(pos.y)));
	float seam=0.;
	float tone=variation;
	vec2 uv=pos/vec2(.38,.235);
	if (border) uv=pos/vec2(.78,.46);
	float footprint=max(fwidth(uv.x),fwidth(uv.y));
	float clarity=1.-smoothstep(.10,.68,footprint);
	if (!kerbstone) {
		float row=floor(uv.y);
		uv.x+=mod(row,2.)*.5;
		vec2 id=floor(uv), q=fract(uv);
		tone=hash21(id);
		vec2 d=min(q,1.-q);
		float edge=min(d.x,d.y);
		float aa=max(footprint*.45,.008);
		seam=(1.-smoothstep(.025-aa,.025+aa,edge))*clarity;
	}
	vec3 rock=mix(stone_a.rgb,stone_b.rgb,mix(.5,tone,kerbstone?1.:clarity));
	rock*=.94+.09*mottled+.07*(fine-.5)*fade_fine;
	ALBEDO=mix(rock,joint.rgb,seam*.83);
	ROUGHNESS=.84+.09*mottled;
	if (up_normal.y>.7) {
		vec2 delta=vec2(grain(pos*9.+vec2(.06,0))-grain(pos*9.-vec2(.06,0)),
			grain(pos*9.+vec2(0,.06))-grain(pos*9.-vec2(0,.06)));
		vec3 perturb=(VIEW_MATRIX*vec4(delta.x,0.,delta.y,0.)).xyz;
		NORMAL=normalize(NORMAL-perturb*.42*fade_fine);
	}
}
"""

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
	shader=Shader.new()
	shader.code=SURFACE
	var road := material(Color("77706a"),Color("a18b7f"),Color("544d43"),false,false)
	var edge := material(Color("ae9c80"),Color("c4b39a"),Color("746953"),true,false)
	for item in opening.get_node("Survey/Street").get_children():
		if item is MeshInstance3D and item.material_override is StandardMaterial3D:
			var col: Color=item.material_override.albedo_color
			if col.is_equal_approx(Color(.4667,.4784,.4392)):
				item.material_override=road
			elif col.is_equal_approx(Color(.6980,.6431,.5451)):
				item.material_override=edge
	kerbs(opening)

func ellipse_dist(p: Vector2, center: Vector2, radii: Vector2) -> float:
	return ((p-center)/radii).length()*minf(radii.x,radii.y)-minf(radii.x,radii.y)

func road_dist(p: Vector2) -> float:
	var d := INF
	for i in range(STREETS.size()-1):
		var q := Geometry2D.get_closest_point_to_segment(p,STREETS[i],STREETS[i+1])
		d=minf(d,p.distance_to(q)-2.5)
	var q := Geometry2D.get_closest_point_to_segment(p,Vector2(-8,9),Vector2(-1,10))
	d=minf(d,p.distance_to(q)-2.2)
	d=minf(d,ellipse_dist(p,Vector2(-8,6),Vector2(5.4,4.9)))
	d=minf(d,ellipse_dist(p,Vector2(-1,10),Vector2(3.25,3.25)))
	return d

func candidate(p: Vector2, dir: Vector2, spots: Array) -> void:
	var d := road_dist(p)
	if d<.07 or d>.48:return
	# Leave the pedestrian path to the porch clear.
	if p.x > -8.85 and p.x < -5.15 and p.y > -1.3 and p.y < 5.4:return
	for spot in spots:
		if p.distance_squared_to(spot[0])<.438:return
	spots.append([p,dir])

func kerbs(opening: Node) -> void:
	var spots := []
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
	for oval in [[Vector2(-8,6),Vector2(5.72,5.22)],[Vector2(-1,10),Vector2(3.43,3.43)]]:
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
