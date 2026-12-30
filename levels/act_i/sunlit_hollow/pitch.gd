extends RefCounted

const BALL_MOTION := preload("res://features/act_opening/ball_motion.gd")
const FOOTBALL_SKIN := preload("res://features/act_opening/football_skin.gd")
const ENTRANCE_X := 42.0
const ENTRANCE_Z := 3.0
const ENTRANCE_HALF_WIDTH := 1.45
## Survey-aligned pitch, timber rail, goals and the loose ball.

var ball: Node3D
var practice: Node3D
var root: Node3D
var wood: ShaderMaterial
var net_goals: Array[Node3D] = []
var net_motion: Array[float] = [0.0, 0.0]
var _grade: Callable
var low_grass: ShaderMaterial

func ground(x: float, z: float) -> float:
	return float(_grade.call(x, z)) if _grade.is_valid() else 0.0

func material(code: String) -> ShaderMaterial:
	var m = ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = code
	return m

func solid(c: Color, rough: float) -> StandardMaterial3D:
	var m = StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m

func mesh_at(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	var n = MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = mat
	parent.add_child(n)
	n.position = pos
	return n

func build(park) -> void:
	_grade = Callable(park, "height")
	root = Node3D.new()
	root.name = "Pitch"
	park.add_child(root)
	wood = material("""
shader_type spatial;
render_mode cull_disabled, diffuse_burley;
float hash(vec2 p) { return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453); }
float noise(vec2 p) {
	vec2 i=floor(p), f=fract(p); f=f*f*(3.-2.*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),
		mix(hash(i+vec2(0,1)),hash(i+vec2(1)),f.x),f.y);
}
varying vec3 point;
void vertex(){point=VERTEX;}
void fragment() {
	float seed=COLOR.r*27.;
	vec2 p=UV+vec2(seed,seed*.73);
	float cloud=noise(p*vec2(1.7,18.));
	float warp=3.4*noise(p*vec2(2.1,8.5))+1.3*noise(p*vec2(4.,19.));
	float ring=.5+.5*sin(p.y*255.+warp*2.);
	float fibre=noise(p*vec2(9.,160.));
	float fade=1.-smoothstep(.012,.045,fwidth(UV.y));
	float grain=mix(.5,ring,fade*.58)+.16*(fibre-.5);
	if (UV2.x>.5) {
		float r=length(UV+vec2(.029,.053)+vec2(.005*noise(UV*35.)));
		grain=.5+.32*sin(r*340.)*(1.-smoothstep(.007,.026,fwidth(r)));
		cloud=noise(UV*30.+seed);
	}
	float streak=smoothstep(.69,.91,noise(p*vec2(2.5,83.)));
	vec3 amber=mix(vec3(.19,.071,.022),vec3(.47,.22,.065),
		clamp(.34+cloud*.40+grain*.27-streak*.32,0.,1.));
	// Fibres sweep around irregular eyes in the timber. Darken the
	// wet post feet and soften the pores into the grain at a distance.
	vec2 cell=vec2(p.x*.66,p.y*4.8);
	vec2 eye=fract(cell)-.28-.43*vec2(hash(floor(cell)),hash(floor(cell)+7.));
	float d=length(eye*vec2(3.1,1.));
	float knot=(1.-smoothstep(.033,.142,d))*(1.-smoothstep(.01,.092,fwidth(d)));
	float bands=.5+.5*sin(d*190.+warp);
	amber*=mix(.78,1.07,COLOR.g)*(1.-knot*(.31+.32*bands));
	float stain=1.-smoothstep(.022,.188,point.y+.083*(cloud-.5));
	amber=mix(amber,amber*vec3(.36,.49,.28),stain);
	amber*=.83+.25*cloud+.11*fibre;
	ALBEDO=amber;
	ROUGHNESS=.76+.16*grain;
}
""")
	var turf = material("""
shader_type spatial;
render_mode diffuse_burley;
varying vec3 wp;
float hash(vec2 p) { return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453); }
float noise(vec2 p) {
	vec2 i=floor(p), f=fract(p); f=f*f*(3.-2.*f);
	return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),
		mix(hash(i+vec2(0,1)),hash(i+vec2(1)),f.x),f.y);
}
float line(vec2 p,vec2 a,vec2 b) {
	vec2 d=b-a;
	return length(p-a-clamp(dot(p-a,d)/dot(d,d),0.,1.)*d);
}
void vertex() { wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz; }
void fragment() {
	vec2 p=vec2(wp.x,-wp.z);
	float low=noise(p*.58)*.53+noise(p*2.4)*.30+noise(p*7.7)*.17;
	float pixel=max(fwidth(p.x),fwidth(p.y));
	float micro=mix(.5,noise(p*vec2(35.,53.)),1.-smoothstep(.015,.06,pixel));
	// Fine blades lean with the mower. Their contrast fades into the broader
	// patches before the pattern becomes smaller than a screen pixel.
	float blades=mix(.5,noise(p*vec2(61.,17.)+vec2(low*3.,0.)),
		1.-smoothstep(.009,.036,pixel));
	float tuft=noise(p*vec2(4.2,3.1)+vec2(low*.8));
	// Patches of shorter grass catch light in different directions.
	// Several scales survive the view through the east window.
	float turn=noise(p*.24+vec2(low*.39,-low*.29));
	float rise=noise(p*vec2(3.9,5.1)+vec2(2.18*turn,2.03*tuft));
	float ripple=noise(p*vec2(13.53,19.81)+vec2(1.52*rise,1.26*turn));
	ripple=mix(.5,ripple,1.-smoothstep(.06,.27,pixel));
	float stripe=cos((p.x-16.)*3.14159265/6.5);
	vec3 grass=mix(vec3(.044,.132,.025),vec3(.139,.268,.052),
		clamp(low*.69+micro*.19+tuft*.13,0.,1.));
	grass*=(.941+.056*stripe)*(.82+.36*blades);
	grass*=.531+.34*turn+.28*rise+.293*ripple;
	grass+=vec3(.027,.026,.002)*smoothstep(.38,.72,rise)*(.44+.8*ripple);
	// Scattered shade close to the two long edges softens the mower lines.
	float edge=1.-smoothstep(-3.,6.3,p.y-.72*sin(p.x*.9));
	edge+=smoothstep(24.,32.,p.y+1.4*sin(p.x*.59));
	float sky=noise(p*vec2(.83,1.09)+vec2(rise*.18));
	float shoulder=clamp(edge+smoothstep(24.,31.,abs(p.x-42.)),0.,1.);
	float cover=.41*sky+.59*noise(p*.239+vec2(.27*sky,.18*low));
	float shade=shoulder*smoothstep(.46,.695,-.037+.78*cover+.28*sky);
	grass*=mix(vec3(1.),vec3(.39,.52,.80),shade);
	grass*=mix(vec3(1.),vec3(.95,1.026,.92),shoulder);
	// A little of the dark canopy pools under the rails and posts.
	float slat=min(31.-abs(p.x-42.),min(34.-p.y,3.+p.y));
	grass*=1.-.39*(1.-smoothstep(.0,.43+.22*rise,slat));
	// A few tiny sunlit seed tips break up the close turf. Filter them out
	// before they become single, sparkling pixels at the far end of the field.
	float tips=smoothstep(.78,.95,noise(p*vec2(28.,39.)+low*2.));
	tips*=1.-smoothstep(.012,.042,pixel);
	grass=mix(grass,vec3(.31,.36,.095),tips*.50);
	// Larger clover heads read between the real tufts as they recede.
	vec2 cell=p*2.05;
	vec2 seed=floor(cell);
	float colour=hash(seed+vec2(132.5,7.1));
	vec2 pt=fract(cell)-.225-vec2(hash(seed+43.2),hash(seed+138.1))*.55;
	float r=.048+.066*hash(seed+23.7)+.025*shoulder;
	float fw=max(.012,length(fwidth(cell))*.43);
	float clover=(1.-smoothstep(r-fw,r+fw,length(pt)))*r/max(fw,r);
	clover*=smoothstep(.476,.69,colour)*(1.-smoothstep(.24,.88,fw));
	grass=mix(grass,mix(vec3(.535,.334,.014),vec3(.69,.66,.512),smoothstep(.646,.825,colour)),clover*(.76-.39*shade));
	float d=min(min(line(p,vec2(16,2),vec2(68,2)),line(p,vec2(16,32),vec2(68,32))),
		min(line(p,vec2(16,2),vec2(16,32)),line(p,vec2(68,2),vec2(68,32))));
	d=min(d,line(p,vec2(42,2),vec2(42,32)));
	d=min(d,abs(length(p-vec2(42,17))-4.));
	for(int i=0;i<2;i++) {
		float x=i==0?16.:68.;
		float s=i==0?1.:-1.;
		d=min(d,line(p,vec2(x,10),vec2(x+s*5.,10)));
		d=min(d,line(p,vec2(x+s*5.,10),vec2(x+s*5.,24)));
		d=min(d,line(p,vec2(x+s*5.,24),vec2(x,24)));
		d=min(d,line(p,vec2(x,13),vec2(x+s*2.,13)));
		d=min(d,line(p,vec2(x+s*2.,13),vec2(x+s*2.,21)));
		d=min(d,line(p,vec2(x+s*2.,21),vec2(x,21)));
		if((p.x-x)*s>5.) d=min(d,abs(length(p-vec2(x+s*3.5,17))-3.));
		d=min(d,max(0.,length(p-vec2(x+s*3.5,17))-.09));
	}
	d=min(d,max(0.,length(p-vec2(42,17))-.14));
	for(int i=0;i<4;i++) {
		vec2 c=vec2(i<2?16.:68.,mod(float(i),2.)<.5?2.:32.);
		if (p.x>=16. && p.x<=68. && p.y>=2. && p.y<=32.) d=min(d,abs(length(p-c)-1.));
	}
	float aa=max(.002,min(1.,fwidth(d)*.70));
	float paint=clamp(smoothstep(-aa,aa,d+.062)-smoothstep(-aa,aa,d-.062),0.,1.);
	paint*=.718+.116*micro+.066*blades+.152*ripple;
	paint*=1.-.126*smoothstep(.59,.92,rise);
	ALBEDO=mix(grass,vec3(.78,.78,.58)*(.86+.14*low),paint);
	ROUGHNESS=.94;
}
""")
	var field := mesh_at(root, _graded_turf(), turf, Vector3(42,0,-17))
	field.name = "Mown turf and paint"
	field.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	build_grass()
	build_field_clover()
	build_rail()
	build_goals()
	build_ball(park)

## The paint follows the same surveyed grade as the ball and the surrounding
## ground. Subdivision keeps the turf clear of the coarser ground triangles.
func _graded_turf() -> ArrayMesh:
	var plane := PlaneMesh.new()
	# Carry the same grass up to the timber on all four sides. The paint
	# stays at the survey marks. A half-metre lattice lines up with the
	# old patch exactly so blades and rolling contact keep their grade.
	plane.size = Vector2(62, 37)
	plane.subdivide_width = 123
	plane.subdivide_depth = 73
	var arrays := plane.get_mesh_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in vertices.size():
		var v := vertices[i]
		v.z += 1.5
		v.y = ground(42.0 + v.x, -17.0 + v.z) + 0.016
		vertices[i] = v
	arrays[Mesh.ARRAY_VERTEX] = vertices
	# Smooth the surveyed slope across the two triangles of each tile. This
	# avoids a visible diagonal when the sun grazes a shallow change of grade.
	var lookup: Dictionary = {}
	for i in vertices.size():
		var v := vertices[i]
		lookup[Vector2i(roundi(v.x * 2.0), roundi(v.z * 2.0))] = i
	var normals := PackedVector3Array()
	normals.resize(vertices.size())
	for i in vertices.size():
		var v := vertices[i]
		var k := Vector2i(roundi(v.x * 2.0), roundi(v.z * 2.0))
		var left: Vector3 = vertices[lookup.get(k + Vector2i.LEFT, i)]
		var right: Vector3 = vertices[lookup.get(k + Vector2i.RIGHT, i)]
		var back: Vector3 = vertices[lookup.get(k + Vector2i.UP, i)]
		var front: Vector3 = vertices[lookup.get(k + Vector2i.DOWN, i)]
		var dx := right - left
		var dz := front - back
		normals[i] = dz.cross(dx).normalized()
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

## Short, curved blades break the silhouette of the turf near the rail.
## Spatial groups keep the far half of the field out of the draw list.
func build_grass() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 46718
	var grass := material("""
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;
uniform vec4 heel=vec4(0.);
void vertex() {
	float breeze=sin(TIME*1.6+MODEL_MATRIX[3].x*.7+MODEL_MATRIX[3].z*.9);
	vec3 gap=MODEL_MATRIX[3].xyz-heel.xyz;
	float press=heel.w*(1.-smoothstep(.08,.45,length(gap)));
	vec2 outward=gap.xz*inversesqrt(dot(gap.xz,gap.xz)+.003);
	vec3 gust=vec3(outward.x,-.36,outward.y);
	VERTEX+=transpose(mat3(MODEL_MATRIX))*gust*VERTEX.y*press*.84;
	VERTEX.x+=VERTEX.y*.075*breeze;
}
void fragment() {
	ALBEDO=COLOR.rgb;
	// Mown leaves catch the same broad light as the turf beneath them.
	NORMAL=normalize((VIEW_MATRIX*vec4(0.,1.,0.,0.)).xyz);
	ROUGHNESS=1.;
}
""")
	low_grass = grass
	var variants: Array[ArrayMesh] = []
	for i in 3:
		variants.append(_grass_tuft(i))
	var groups: Dictionary = {}
	for i in 13600:
		var verge := i >= 10400
		var x := rng.randf_range(11.0, 73.0) if verge else rng.randf_range(16.0, 68.0)
		var z := rng.randf_range(-1.9, 2.7) if verge else rng.randf_range(-32.0, -2.0)
		# Clumps vary in density, with more blades near the undisturbed sideline.
		var patch := .63 + .18 * sin(x * 1.7 + z * .9) + .19 * cos(x * .74 - z * 1.9)
		if rng.randf() > patch:
			continue
		var y := ground(x, z) + .009
		var size := rng.randf_range(.70, 1.27)
		var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled_local(
			Vector3(size, size * rng.randf_range(.75, 1.18), size))
		var key := Vector3i(floori((x - 11.0) / 13.0), floori((z + 34.0) / 13.0), i % 3)
		if not groups.has(key):
			groups[key] = []
		groups[key].append(Transform3D(basis, Vector3(x, y, z)))
	for key: Vector3i in groups:
		var transforms: Array = groups[key]
		var center := Vector3(11.0 + (key.x + .5) * 13.0, 0, -34.0 + (key.y + .5) * 13.0)
		var instances := MultiMesh.new()
		instances.transform_format = MultiMesh.TRANSFORM_3D
		instances.mesh = variants[key.z]
		instances.instance_count = transforms.size()
		for i in transforms.size():
			var transform: Transform3D = transforms[i]
			transform.origin -= center
			instances.set_instance_transform(i, transform)
		var batch := MultiMeshInstance3D.new()
		batch.name = "Mown blades"
		batch.multimesh = instances
		batch.material_override = grass
		batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		batch.visibility_range_end = 27.0
		batch.visibility_range_end_margin = 4.0
		batch.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		root.add_child(batch)
		batch.position = center

## Small white clover survives the mowing along the edge of the playing field.
## Keep the marked lines clear and group the flowers into natural drifts.
func build_field_clover() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 21149
	var petals := material("""
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;
void fragment() { ALBEDO=COLOR.rgb; ROUGHNESS=1.; }
""")
	var variants: Array[ArrayMesh] = []
	for i in 3:
		variants.append(_field_clover_mesh(i))
	var groups: Dictionary = {}
	for patch in 704:
		var margin := patch >= 435
		var x := rng.randf_range(11.5,72.5) if margin else rng.randf_range(16.4,67.6)
		var z := rng.randf_range(-4.9, -3.2) if patch < 177 else rng.randf_range(-31.6, -4.5)
		if margin:
			z = lerpf(.12,2.67,pow(rng.randf(),.40)) if patch%3 else rng.randf_range(-1.78,-.18)
			if absf(x-ENTRANCE_X)<ENTRANCE_HALF_WIDTH and z>.8: continue
		for j in rng.randi_range(2, 4):
			var px := x + rng.randfn(0.0, 0.17)
			var pz := z + rng.randfn(0.0, 0.13)
			if px<11.20 or px>72.80 or pz< -31.7 or pz>2.84 or _field_painted(px,pz):
				continue
			var size := rng.randf_range(0.74, 1.20) * (1.36 if margin else 1.0)
			var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * size)
			var key := Vector3i(floori((px - 16.0) / 13.0), floori((pz + 32.0) / 10.0), j % 3)
			if not groups.has(key):
				groups[key] = []
			groups[key].append(Transform3D(basis, Vector3(px, ground(px, pz) + 0.017, pz)))
	for key: Vector3i in groups:
		var transforms: Array = groups[key]
		var center := Vector3(16.0 + (key.x + 0.5) * 13.0, 0.0, -32.0 + (key.y + 0.5) * 10.0)
		var instances := MultiMesh.new()
		instances.transform_format = MultiMesh.TRANSFORM_3D
		instances.mesh = variants[key.z]
		instances.instance_count = transforms.size()
		for i in transforms.size():
			var tr: Transform3D = transforms[i]
			tr.origin -= center
			instances.set_instance_transform(i, tr)
		var batch := MultiMeshInstance3D.new()
		batch.name = "Low field clover"
		batch.multimesh = instances
		batch.material_override = petals
		batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		batch.visibility_range_end = 42.0
		batch.visibility_range_end_margin = 3.0
		batch.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		root.add_child(batch)
		batch.position = center

func _field_painted(x: float, z: float) -> bool:
	var y := -z
	if absf(x - 42.0) < 0.23 or absf(y - 2.0) < 0.23 or absf(y - 32.0) < 0.23:
		return true
	if absf(Vector2(x - 42.0, y - 17.0).length() - 4.0) < 0.23:
		return true
	for end in 2:
		var edge := 16.0 if end == 0 else 68.0
		var s := 1.0 if end == 0 else -1.0
		var u := (x - edge) * s
		if u < 5.23 and u > -0.23 and (absf(y - 10.0) < 0.23 or absf(y - 24.0) < 0.23):
			return true
		if absf(u - 5.0) < 0.23 and y > 9.8 and y < 24.2:
			return true
		if u < 2.23 and u > -0.23 and (absf(y - 13.0) < 0.23 or absf(y - 21.0) < 0.23):
			return true
		if absf(u - 2.0) < 0.23 and y > 12.8 and y < 21.2:
			return true
		if u > 5.0 and absf(Vector2(u - 3.5, y - 17.0).length() - 3.0) < 0.23:
			return true
	return false

func _field_clover_mesh(variant: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var h := 0.041 + 0.006 * variant
	var stem := Color(0.079, 0.18, 0.029)
	var leaf := Color(0.11, 0.22, 0.035)
	var cream := Color(0.68, 0.65, 0.42)
	var gold := Color(0.57, 0.32, 0.035)
	var head := Vector3(0.004 * (variant - 1), h, 0.0)
	for i in 2:
		var side := Vector3.RIGHT * 0.0015 if i == 0 else Vector3.BACK * 0.0015
		_clover_face(st, [Vector3.ZERO - side, Vector3.ZERO + side, head + side, head - side], stem)
	for i in 3:
		var angle := TAU * float(i) / 3.0 + variant * 0.6
		var dir := Vector3(cos(angle), 0.0, sin(angle))
		var side := Vector3(-sin(angle), 0.0, cos(angle)) * 0.006
		var base := Vector3.UP * 0.008
		var mid := base + dir * 0.013 + Vector3.UP * 0.005
		_clover_face(st, [base, mid - side, base + dir * 0.022 + Vector3.UP * 0.004, mid + side], leaf)
	for i in 6:
		var a := TAU * float(i) / 6.0 + variant * 0.23
		var dir := Vector3(cos(a), 0.0, sin(a))
		var side := Vector3(-sin(a), 0.0, cos(a)) * 0.006
		var mid := head + dir * 0.018 + Vector3.UP * 0.003
		var tip := head + dir * 0.027 + Vector3.UP * 0.005
		_clover_face(st, [head + dir * 0.005, mid - side, tip, mid + side], cream)
	for i in 8:
		var a := TAU * float(i) / 8.0
		var b := TAU * float(i + 1) / 8.0
		_clover_face(st, [head + Vector3.UP * 0.006,
			head + Vector3(cos(a), 0.0, sin(a)) * 0.008,
			head + Vector3(cos(b), 0.0, sin(b)) * 0.008], gold)
	return st.commit()

func _clover_face(st: SurfaceTool, points: Array, color: Color) -> void:
	for i: int in ([0, 1, 2, 0, 2, 3] if points.size() == 4 else [0, 1, 2]):
		st.set_normal(Vector3.UP)
		st.set_color(color)
		st.add_vertex(points[i])

func _grass_tuft(variant: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3711 + variant * 113
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 5:
		var angle := TAU * (float(i) + rng.randf_range(-.32, .32)) / 5.0
		var radial := Vector3(cos(angle), 0, sin(angle))
		var side := Vector3(-sin(angle), 0, cos(angle))
		var base := radial * rng.randf_range(.003, .018) - Vector3.UP * .004
		var h := rng.randf_range(.018, .037)
		var w := rng.randf_range(.0016, .0032)
		var bend := radial * rng.randf_range(.006, .015) + Vector3(.004, 0, 0)
		var middle := base + Vector3.UP * h * .56 + bend * .30
		var pts := [base - side*w, base + side*w, middle - side*w*.66,
			middle + side*w*.66, base + Vector3.UP*h + bend]
		var low := Color(.088, .177, .029)
		var high := Color(.132, .249, .043).lerp(Color(.172, .29, .056), rng.randf())
		var normal := (Vector3.UP + radial * .38).normalized()
		for corner: int in [0, 1, 3, 0, 3, 2, 2, 3, 4]:
			surface.set_normal(normal)
			surface.set_color(low if corner < 2 else (high if corner == 4 else low.lerp(high, .62)))
			surface.add_vertex(pts[corner])
	return surface.commit()

func vertex(st: SurfaceTool, p: Vector3, n: Vector3, uv: Vector2, uv2: Vector2, c: Color) -> void:
	st.set_normal(n)
	st.set_uv(uv)
	st.set_uv2(uv2)
	st.set_color(c)
	st.add_vertex(p)

func face(st: SurfaceTool, pts: Array, uv: Array, uv2: Vector2, c: Color, n: Vector3) -> void:
	var order = [0,1,2] if (pts[1]-pts[0]).cross(pts[2]-pts[0]).dot(n)<0. else [0,2,1]
	for i in order: vertex(st,pts[i],n,uv[i],uv2,c)
	if pts.size()==4:
		order = [0,2,3] if (pts[1]-pts[0]).cross(pts[2]-pts[0]).dot(n)<0. else [0,3,2]
		for i in order: vertex(st,pts[i],n,uv[i],uv2,c)

func timber(st: SurfaceTool, a: Vector3, b: Vector3, h: float, w: float, c: Color) -> void:
	var axis=(b-a).normalized()
	var side=axis.cross(Vector3.UP).normalized()
	if side.length_squared()<.1: side=Vector3.BACK
	var up=side.cross(axis).normalized()
	var length=a.distance_to(b)
	var bevel=minf(.024,minf(h,w)*.20)
	var rings=[]
	var distances=[0.,bevel,length-bevel,length]
	var perimeter=[]
	for j in 4:
		var inset=bevel*.72 if j==0 or j==3 else 0.
		var hy=h*.5-inset
		var hz=w*.5-inset
		var r=bevel*.65
		var yz=[Vector2(-hy+r,-hz),Vector2(hy-r,-hz),Vector2(hy,-hz+r),
			Vector2(hy,hz-r),Vector2(hy-r,hz),Vector2(-hy+r,hz),
			Vector2(-hy,hz-r),Vector2(-hy,-hz+r)]
		var row=[]
		for q in yz: row.append(a+axis*distances[j]+up*q.x+side*q.y)
		rings.append(row)
		if j==1:
			var v=0.
			for k in 8:
				perimeter.append(v)
				v+=yz[k].distance_to(yz[(k+1)%8])
			perimeter.append(v)
	for j in 3:
		for k in 8:
			var l=(k+1)%8
			var p0=rings[j][k]; var p1=rings[j+1][k]
			var p2=rings[j+1][l]; var p3=rings[j][l]
			var n=(p1-p0).cross(p3-p0).normalized()
			var radial=(p0+p3)*.5-(a+axis*distances[j])
			if n.dot(radial)<0.: n=-n
			face(st,[p0,p1,p2,p3],[Vector2(distances[j],perimeter[k]),
				Vector2(distances[j+1],perimeter[k]),Vector2(distances[j+1],perimeter[k+1]),
				Vector2(distances[j],perimeter[k+1])],Vector2.ZERO,c,n)
	for j in [0,3]:
		var center=a if j==0 else b
		var n=-axis if j==0 else axis
		for k in 8:
			var p0=rings[j][k]; var p1=rings[j][(k+1)%8]
			var t0=p0-center; var t1=p1-center
			face(st,[center,p0,p1],[Vector2.ZERO,Vector2(t0.dot(up),t0.dot(side)),
				Vector2(t1.dot(up),t1.dot(side))],Vector2(1,0),c,n)

func rod(rows: Array, a: Vector3, b: Vector3, r: float) -> void:
	var d=b-a
	if d.length()<.0001: return
	var basis=Basis(Quaternion(Vector3.UP,d.normalized())).scaled_local(Vector3(2*r,d.length(),2*r))
	rows.append(Transform3D(basis,(a+b)*.5))

func rods(parent: Node3D, rows: Array, mat: Material, sides: int, label: String) -> void:
	var cyl=CylinderMesh.new()
	cyl.top_radius=.5
	cyl.bottom_radius=.5
	cyl.height=1.
	cyl.radial_segments=sides
	cyl.rings=1
	var mm=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.mesh=cyl
	mm.instance_count=rows.size()
	for i in rows.size(): mm.set_instance_transform(i,rows[i])
	var node=MultiMeshInstance3D.new()
	node.name=label
	node.multimesh=mm
	node.material_override=mat
	parent.add_child(node)

func build_rail() -> void:
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var washers=[]; var heads=[]
	var rng=RandomNumberGenerator.new()
	rng.seed=4351
	var collision := StaticBody3D.new()
	collision.name = "Timber boundary"
	root.add_child(collision)
	var left := ENTRANCE_X - ENTRANCE_HALF_WIDTH
	var right := ENTRANCE_X + ENTRANCE_HALF_WIDTH
	var spans := [
		[Vector3(11,0,3), Vector3(left,0,3)], [Vector3(right,0,3), Vector3(73,0,3)],
		[Vector3(73,0,3), Vector3(73,0,-34)], [Vector3(73,0,-34), Vector3(11,0,-34)],
		[Vector3(11,0,-34), Vector3(11,0,3)]]
	for span in spans:
		var a: Vector3 = span[0]; var b: Vector3 = span[1]
		var count=ceili(a.distance_to(b)/3.)
		var side=(b-a).normalized().cross(Vector3.UP)
		for i in count:
			var p=a.lerp(b,float(i)/count)
			var q=a.lerp(b,float(i+1)/count)
			p.y=ground(p.x,p.z)
			q.y=ground(q.x,q.z)
			var c=Color(rng.randf(),rng.randf(),0)
			if absf(p.z - ENTRANCE_Z) > 0.01 or absf(p.x - right) > 0.01:
				timber(st,p+Vector3.DOWN*.10,p+Vector3.UP*.641,.167,.167,c)
			_rail_collision(collision, p + Vector3.UP * .305, p + side * .001 + Vector3.UP * .305, .67, .167)
			_rail_collision(collision, p + Vector3.UP * .305, q + Vector3.UP * .305, .56, .13)
			for h in [.182,.518]:
				timber(st,p+Vector3.UP*h,q+Vector3.UP*h,.121,.105,
					Color(rng.randf(),rng.randf(),0))
				for s in [-1.,1.]:
					var base=p+Vector3.UP*h+side*s*.084
					rod(washers,base,base+side*s*.01,.033)
					rod(heads,base+side*s*.009,base+side*s*.025,.022)
	# The entrance opens into the field, leaving the path to the ball clear.
	# The braced leaves rest against the inside of the boundary posts.
	for side: float in [-1.0, 1.0]:
		var x := left if side < 0.0 else right
		var p := Vector3(x, ground(x, ENTRANCE_Z), ENTRANCE_Z)
		var q := Vector3(x - side * .035, ground(x, ENTRANCE_Z - 1.36), ENTRANCE_Z - 1.36)
		timber(st, p + Vector3.DOWN * .12, p + Vector3.UP * .772, .216, .216, Color(.48,.72,0))
		_rail_collision(collision, p + Vector3.UP * .363, p + Vector3.BACK * .001 + Vector3.UP * .363, .817, .216)
		for h: float in [.182, .518]:
			timber(st, p + Vector3.UP * h, q + Vector3.UP * h, .121, .105, Color(.61,.72,0))
			small_hinge(washers, heads, p + Vector3.UP * h, side)
		timber(st, q + Vector3.UP * .118, q + Vector3.UP * .62, .122, .105, Color(.55,.65,0))
		timber(st, p + Vector3.UP * .22, q + Vector3.UP * .483, .081, .061, Color(.53,.66,0))
		_rail_collision(collision, p + Vector3.UP * .351, q + Vector3.UP * .351, .50, .13)
	mesh_at(root,st.commit(),wood,Vector3.ZERO).name="Chamfered timber"
	rods(root,washers,solid(Color("#665039"),.70),12,"Rail washers")
	rods(root,heads,solid(Color("#bd9c69"),.48),6,"Rail bolts")

func _rail_collision(body: StaticBody3D, a: Vector3, b: Vector3, height: float, width: float) -> void:
	var delta := b - a
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(maxf(width, delta.length()), height, width)
	shape.shape = box
	shape.transform = Transform3D(Basis(Quaternion(Vector3.RIGHT, delta.normalized())), (a + b) * .5)
	body.add_child(shape)

func small_hinge(washers: Array, heads: Array, p: Vector3, side: float) -> void:
	var axis := Vector3.RIGHT * side
	rod(washers, p + axis * .102, p + axis * .122, .038)
	rod(heads, p + axis * .121, p + axis * .141, .023)

func build_goals() -> void:
	var frames=[]; var braces=[]; var clips=[]
	for end in [0,1]:
		var first_frame: int = frames.size()
		var first_brace: int = braces.size()
		var first_clip: int = clips.size()
		var net=[]
		var x=16. if end==0 else 68.
		var s=1. if end==0 else -1.
		var back=x-s*1.65
		var front_top := 2.28
		# The near upright and the heel describe a wedge from the sideline.
		# A narrow top return holds the roof away from the white crossbar.
		var knee:float = x-s*.29
		var tied := 2.12
		for z:float in [-14.,-20.]:
			rod(frames,Vector3(x,-.045,z),Vector3(x,front_top,z),.077)
			rod(braces,Vector3(x,front_top,z),Vector3(knee,tied,z),.034)
			rod(braces,Vector3(knee,tied,z),Vector3(back,.045,z),.035)
			rod(braces,Vector3(x,.045,z),Vector3(back,.045,z),.034)
			for h:float in [.16,2.16]:
				rod(clips,Vector3(x,h-.025,z),Vector3(x,h+.025,z),.082)
		rod(frames,Vector3(x,front_top,-14),Vector3(x,front_top,-20),.077)
		rod(braces,Vector3(knee,tied,-14),Vector3(knee,tied,-20),.023)
		rod(braces,Vector3(back,.045,-14),Vector3(back,.045,-20),.031)
		# The cross cords sag between the supports. The side edges share
		# knots with the back, including the end of the small top return.
		var mesh_point := func(u:float,v:float)->Vector3:
			var pull:float=sin(u*PI)*sin(v*PI)
			return Vector3(lerpf(back,knee,v)-s*.12*pull,lerpf(.05,tied,v)-.064*pull,-14.-6.*u)
		for i in 37:
			var u:=float(i)/36.
			for j in 6:
				rod(net,mesh_point.call(u,j/6.),mesh_point.call(u,(j+1)/6.),.008)
			rod(net,Vector3(x,front_top,-14.-6.*u),mesh_point.call(u,1.),.008)
		for j in 13:
			var v:=float(j)/13.
			for i in 6:
				rod(net,mesh_point.call(i/6.,v),mesh_point.call((i+1)/6.,v),.008)
		for z:float in [-14.,-20.]:
			for i in range(1,11):
				var u:=float(i)/11.
				var t:=minf(1.,u*1.65/.29)
				var top:=lerpf(front_top,tied,t)
				if t>=1.:
					top=lerpf(tied,.05,(u*1.65-.29)/1.36)
				var xx:=lerpf(x,back,u)
				rod(net,Vector3(xx,.05,z),Vector3(xx,top,z),.008)
			for j in range(1,14):
				var v:=float(j)/13.
				rod(net,Vector3(x,lerpf(.05,tied,v),z),
					Vector3(lerpf(back,knee,v),lerpf(.05,tied,v),z),.009)
		# Keep the whole goal square while setting its feet into the local turf.
		var floor_y := ground(x, -17.0) + .012
		_lift_rods(frames, first_frame, floor_y)
		_lift_rods(braces, first_brace, floor_y)
		_lift_rods(clips, first_clip, floor_y)
		_lift_rods(net, 0, floor_y)
		# Each net swings about its crossbar when Chibi runs into it.
		var hinge := Node3D.new()
		hinge.name = "WestNet" if end == 0 else "EastNet"
		root.add_child(hinge)
		hinge.position = Vector3(x, front_top + floor_y, -17)
		var holder := Node3D.new()
		hinge.add_child(holder)
		holder.position = -hinge.position
		rods(holder,net,solid(Color("#f8f4e5"),.81),6,"Knotted goal net")
		net_goals.append(hinge)
	var paint := material("""
shader_type spatial;
render_mode diffuse_burley;
varying vec3 pos;
float fleck(vec3 p) { return fract(sin(dot(p,vec3(17.1,61.7,124.3)))*43758.5453); }
void vertex() { pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz; }
void fragment() {
	float pixel=max(max(fwidth(pos.x),fwidth(pos.y)),fwidth(pos.z));
	float fine=1.-smoothstep(.007,.045,pixel);
	float grain=fleck(floor(pos*140.));
	float soil=1.-smoothstep(.045,.35,pos.y);
	float chip=smoothstep(.91,.98,grain)*fine*(.20+.62*soil);
	ALBEDO=mix(vec3(.76,.77,.66)*(.98+.035*grain*fine),vec3(.23,.13,.065),chip);
	ROUGHNESS=.62+.20*chip;
}
""")
	rods(root,frames,paint,16,"Painted goal frames")
	rods(root,braces,solid(Color("#e8e4d9"),.71),10,"Goal supports")
	rods(root,clips,solid(Color("#978969"),.62),12,"Goal fittings")

func _lift_rods(rows: Array, start: int, height: float) -> void:
	for i in range(start, rows.size()):
		var rod_transform: Transform3D = rows[i]
		rod_transform.origin.y += height
		rows[i] = rod_transform

func advance_nets(delta: float, feet: Vector3, movement: Vector3) -> void:
	for i in net_goals.size():
		var x := 16.0 if i == 0 else 68.0
		var s := 1.0 if i == 0 else -1.0
		var at_back := absf(feet.x - (x - s * 0.9)) < 0.7
		var in_net := feet.z > -20.3 and feet.z < -13.7 and absf(feet.y) < 1.2
		if at_back and in_net and absf(movement.x) > 0.4:
			net_motion[i] = maxf(net_motion[i], minf(absf(movement.x) * 0.045, 0.22))
		var amount := net_motion[i]
		net_goals[i].rotation.z = -s * amount
		net_motion[i] = move_toward(amount, 0.0, delta * 0.27)


func build_ball(park) -> void:
	var old = park.wood.opening.get_node("Survey/Ball")
	ball = Node3D.new()
	ball.name = "Pitch football"
	old.add_child(ball)
	ball.position.y = park.height(42.0, 0.5) + BALL_MOTION.RADIUS + 0.005
	FOOTBALL_SKIN.new().build(ball, BALL_MOTION.RADIUS)
	practice=Node3D.new()
	practice.name="PracticeFootball"
	old.get_parent().add_child(practice)
	FOOTBALL_SKIN.new().build(practice, BALL_MOTION.RADIUS)
	show_practice(park.wood.opening.trail.kickabout)

func show_practice(play:RefCounted) -> void:
	var p:Vector3=play.spare.position
	practice.position=p+Vector3.UP*(ground(p.x,p.z)+BALL_MOTION.RADIUS+.005)
	practice.basis=play.spare.orientation
	for i in 2:
		if play.shake[i]>0.:
			net_motion[i]=maxf(net_motion[i],play.shake[i])
			play.shake[i]=0.
