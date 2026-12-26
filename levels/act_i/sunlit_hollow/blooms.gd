extends RefCounted
# Small woodland flowers for the adjoining trail. Each clump is rooted at its
# supplied ground position. The three forms share a material and local wind.

var surface: SurfaceTool
var vertices := 0
var random := RandomNumberGenerator.new()

func _point(p: Vector3, c: Color, u: float, v: float) -> void:
	surface.set_smooth_group(0)
	surface.set_color(c.srgb_to_linear())
	surface.set_uv(Vector2(u, v))
	surface.add_vertex(p)
	vertices += 1

func _quad(a: int, b: int, c: int, d: int) -> void:
	for index in [a, b, c, a, c, d]:
		surface.add_index(index)

func _grid(start: int, rows: int, columns: int, wrap := false) -> void:
	var stride := columns if wrap else columns + 1
	for row in rows:
		for col in columns:
			var a := start + row * stride + col
			var b := start + row * stride + (col + 1) % stride
			_quad(a, a + stride, b + stride, b)

func _stem(a: Vector3, b: Vector3, c: Vector3, d: Vector3, radius: float) -> void:
	var start := vertices
	var green := Color("#62983d")
	for row in 7:
		var t := float(row) / 6.0
		var p := a.bezier_interpolate(b, c, d, t)
		var tangent := (a.bezier_interpolate(b, c, d, minf(1.0, t + 0.01)) - a.bezier_interpolate(b, c, d, maxf(0.0, t - 0.01))).normalized()
		var side := tangent.cross(Vector3.RIGHT).normalized()
		var other := tangent.cross(side).normalized()
		var r := radius * lerpf(1.0, 0.54, t)
		for col in 5:
			var angle := TAU * float(col) / 5.0
			_point(p + (side * cos(angle) + other * sin(angle)) * r, green.darkened(0.26 * (1.0 - t)), 0.5, t)
	_grid(start, 6, 5, true)

func _leaf(root: Vector3, angle: float, length: float, width: float, rise: float, tone: Color) -> void:
	var dir := Vector3(cos(angle), 0.0, sin(angle))
	var side := Vector3.UP.cross(dir)
	var start := vertices
	for row in 6:
		var t := float(row) / 5.0
		var fullness := 0.012 + pow(maxf(0.0, sin(PI * t)), 0.68)
		var middle := root + dir * (length * t) + Vector3.UP * (rise * sin(t * PI * 0.68))
		for col in 5:
			var s := float(col) * 0.5 - 1.0
			var ridge := (1.0 - absf(s)) * width * 0.21 * fullness
			var edge := width * 0.055 * sin(t * 12.0 + angle) * absf(s) * fullness
			var p := middle + side * (s * width * fullness) + Vector3.UP * (ridge + edge)
			var colour := tone.darkened(0.24 * (1.0 - t)).lightened(0.08 * (1.0 - absf(s)))
			_point(p, colour, 2.5 + s * 0.5, t)
	_grid(start, 5, 4)

func _petal(center: Vector3, frame: Basis, angle: float, length: float, width: float, pink: bool, shade: float) -> void:
	var dir := Vector3(cos(angle), 0.0, sin(angle))
	var side := Vector3.UP.cross(dir)
	var start := vertices
	var base := Color("#e989a8") if pink else Color("#e8c497")
	var tip := Color("#ffc2d2") if pink else Color("#fff8e8")
	for row in 7:
		var t := float(row) / 6.0
		var fullness := 0.008 + pow(maxf(0.0, sin(PI * pow(t, 1.32 if pink else 1.08))), 0.53)
		for col in 5:
			var s := float(col) * 0.5 - 1.0
			var notch := (0.055 if pink else 0.0) * smoothstep(0.78, 1.0, t) * (1.0 - absf(s))
			var reach := 0.006 + length * (t - notch)
			var cup := length * (0.17 * t * t - 0.08 * sin(PI * t) + 0.08 * s * s * fullness + shade * s * t * 0.05)
			var p := dir * reach + side * (s * width * fullness) + Vector3.UP * cup
			_point(center + frame * p, base.lerp(tip, smoothstep(0.0, 0.73, t)).darkened(0.06 * absf(s)), 4.5 + s * 0.5, t)
	_grid(start, 6, 4)

func _orb(center: Vector3, frame: Basis, radii: Vector3, colour: Color) -> void:
	var start := vertices
	for row in 5:
		var t := 0.0001 + 0.9998 * float(row) / 4.0
		var theta := PI * t
		for col in 9:
			var angle := TAU * float(col) / 9.0
			var p := Vector3(sin(theta) * cos(angle), -cos(theta), sin(theta) * sin(angle)) * radii
			_point(center + frame * p, colour.darkened(0.18 * (1.0 - t)), 8.5, t)
	_grid(start, 4, 9, true)

func _disk(center: Vector3, frame: Basis) -> void:
	_orb(center + frame * Vector3.UP * 0.004, frame, Vector3(0.013, 0.009, 0.013), Color("#eeb038"))
	for i in 8:
		var angle := float(i) * 2.39996
		var r := 0.010 * sqrt((float(i) + 0.5) / 8.0)
		var offset := Vector3(cos(angle) * r, 0.004 + 0.009 * sqrt(1.0 - pow(r / 0.013, 2.0)), sin(angle) * r)
		_orb(center + frame * offset, frame, Vector3(0.0023, 0.0022, 0.0023), Color("#ffcd51") if i % 3 else Color("#e49a23"))

func _bell(center: Vector3, frame: Basis, size: float) -> void:
	var start := vertices
	for row in 7:
		var t := float(row) / 6.0
		for col in 30:
			var angle := TAU * float(col) / 30.0
			var lobe := cos(5.0 * angle)
			var radius := size * (0.17 + 0.31 * sin(PI * t * 0.68) + 0.28 * pow(t, 4.0))
			radius *= 1.0 + 0.10 * lobe * pow(t, 3.0)
			var y := -size * (1.54 * t + 0.13 * lobe * pow(t, 6.0))
			var p := Vector3(radius * cos(angle), y, radius * sin(angle))
			var colour := Color("#7941a9").lerp(Color("#c39af1"), smoothstep(0.0, 1.0, t))
			_point(center + frame * p, colour, 6.0 + float(col) / 30.0, t)
	_grid(start, 6, 30, true)
	_orb(center, frame, Vector3(size * 0.18, size * 0.14, size * 0.18), Color("#9278ad"))
	_orb(center + frame * Vector3.DOWN * size * 1.24, frame, Vector3(size * 0.13, size * 0.24, size * 0.13), Color("#f8db87"))

func _model(kind: int, variant: int) -> ArrayMesh:
	random.seed = 8217 + kind * 317 + variant * 71
	surface = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	vertices = 0
	var count := 3 + variant
	var leaf_colour := Color("#558738") if kind != 2 else Color("#497d43")
	for i in 9:
		var angle := float(i) * 2.39996 + random.randf_range(-0.13, 0.13)
		var root := Vector3(cos(angle) * 0.027, -0.022, sin(angle) * 0.027)
		_leaf(root, angle, random.randf_range(0.057, 0.103), random.randf_range(0.012, 0.022), random.randf_range(0.035, 0.070), leaf_colour.lightened(random.randf_range(0.0, 0.12)))
	for i in count:
		var angle := float(i) * 2.39996 + float(variant) * 0.67 + random.randf_range(-0.18, 0.18)
		var dir := Vector3(cos(angle), 0.0, sin(angle))
		var side := Vector3.UP.cross(dir)
		var root := dir * random.randf_range(0.026, 0.071) + Vector3.DOWN * 0.020
		var height := random.randf_range(0.15, 0.27) + (0.045 if kind == 2 else 0.0)
		var lean := random.randf_range(0.037, 0.071)
		var head := root + dir * lean + Vector3.UP * (height + 0.020)
		if kind == 2:
			var peak := head + Vector3.UP * 0.020
			head += dir * 0.022
			_stem(root, root + Vector3.UP * height * 0.67, peak, head, 0.0035)
			var axis := (Vector3.DOWN + dir * 0.31).normalized()
			_bell(head, Basis(Quaternion(Vector3.DOWN, axis)), random.randf_range(0.023, 0.030))
		else:
			_stem(root, root + Vector3.UP * height * 0.43 - dir * 0.013, head - Vector3.UP * height * 0.23, head, 0.0033)
			var normal := (Vector3.UP + dir * random.randf_range(0.13, 0.44) + side * random.randf_range(-0.12, 0.12)).normalized()
			var frame := Basis(Quaternion(Vector3.UP, normal))
			var petals := 5 if kind == 1 else 8
			for petal in petals:
				var theta := TAU * float(petal) / float(petals) + angle
				_petal(head, frame, theta, random.randf_range(0.027, 0.034) if kind == 1 else random.randf_range(0.031, 0.038), 0.017 if kind == 1 else 0.0095, kind == 1, sin(theta * 2.7))
			_disk(head, frame)
		_leaf(root + Vector3.UP * (height * 0.28), angle + 0.8, 0.046, 0.012, 0.030, leaf_colour)
	surface.generate_normals()
	return surface.commit()

func _material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = """shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform float phase;
uniform float brush_strength = 1.0;
uniform vec3 body_pos;
uniform vec3 wake_pos;
uniform vec3 branch_lag;
uniform vec3 hand_a;
uniform vec3 hand_b;
uniform vec3 shoe_a;
uniform vec3 shoe_b;
uniform vec3 impact;
uniform float age;
vec2 direction(vec2 p){return p * inversesqrt(dot(p,p)+.022);}
float near_at(vec3 a, vec3 b, float radius){return 1.-smoothstep(.025,radius,distance(a,b));}
void vertex(){
	vec3 p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	float h=max(0.,VERTEX.y);
	float flex=smoothstep(.0,.29,h);
	vec2 q=p.xz-vec2(115.,-2.);
	float u=phase-dot(q,vec2(.43,.19))-.085*p.y;
	float gust=smoothstep(-.38,.88,sin(u*1.58)+.31*sin(u*2.7+.8));
	float wave=.13+.68*gust+(.18+.14*gust)*sin(3.9*u+.43*q.y)+.095*sin(6.2*u+q.x*.6);
	vec3 move=vec3(.91,-.09,.41)*wave*pow(h,1.65)*.32;
	if(distance(p,body_pos)<2.2){
		vec3 d=p-body_pos;
		float band=smoothstep(-.33,.09,d.y)*(1.-smoothstep(.76,1.22,d.y));
		vec2 push=direction(d.xz)*(.27*(1.-smoothstep(.08,.67,length(d.xz)))*band);
		push+=direction((p-wake_pos).xz)*.092*near_at(p,wake_pos,.73);
		push+=direction((p-branch_lag).xz)*.035*near_at(p,branch_lag,.59);
		push+=.084*(direction((p-hand_a).xz)*near_at(p,hand_a,.43)+direction((p-hand_b).xz)*near_at(p,hand_b,.43));
		push+=.104*(direction((p-shoe_a).xz)*near_at(p,shoe_a,.47)+direction((p-shoe_b).xz)*near_at(p,shoe_b,.47));
		vec2 rad=(p-impact).xz;
		float r=length(rad), v=age-r*.145;
		float ripple=smoothstep(.0,.10,v)*(1.-smoothstep(.10,.26,v))-.25*smoothstep(.15,.26,v)*(1.-smoothstep(.26,.39,v));
		push+=direction(rad)*.24*ripple*(1.-smoothstep(.38,1.56,r));
		push*=.43/(.43+length(push)*.64);
		move+=vec3(push.x,-.40*length(push),push.y)*flex*brush_strength;
	}
	VERTEX+=inverse(mat3(MODEL_MATRIX))*move;
}
void fragment(){
	vec3 c=COLOR.rgb;
	float family=floor(UV.x*.5);
	if(!FRONT_FACING){NORMAL=-NORMAL;}
	if(family>1.5 && family<2.5){
		float s=UV.x-4.5;
		float vein=exp(-abs(s)*27.);
		float lines=pow(.5+.5*cos(s*34.+sin(UV.y*6.)*.7),6.);
		float detail=1.-smoothstep(.035,.16,fwidth(s));
		c*=1.+detail*(.035*lines-.047*vein);
		ALBEDO=c;
		BACKLIGHT=c*vec3(.48,.36,.23);
		EMISSION=c*.025;
		ROUGHNESS=.61;
		SPECULAR=.25;
	}else if(family>2.5 && family<3.5){
		float ribs=cos((UV.x-6.)*31.4159);
		ALBEDO=c*(.96+.05*ribs);
		BACKLIGHT=c*vec3(.44,.31,.49);
		EMISSION=c*.023;
		ROUGHNESS=.55;
		SPECULAR=.27;
	}else if(family>0.5 && family<1.5){
		float s=UV.x-2.5;
		float rib=exp(-abs(s)*35.);
		float veins=pow(.5+.5*cos(30.*UV.y-abs(s)*9.),12.)*(1.-abs(s)*2.);
		float detail=1.-smoothstep(.035,.16,fwidth(s));
		ALBEDO=c+vec3(.055,.064,.018)*(rib+.38*veins)*detail;
		BACKLIGHT=c*vec3(.68,.66,.27);
		ROUGHNESS=.60;
		SPECULAR=.28;
	}else{
		ALBEDO=c;
		BACKLIGHT=c*vec3(.38,.31,.18);
		ROUGHNESS=.72;
		SPECULAR=.23;
	}
}"""
	return mat

func build(host, beds: Array) -> void:
	if beds.is_empty():
		return
	var material := _material()
	host.winds.append(material)
	var groups := []
	for i in 9:
		groups.append([])
	for i in beds.size():
		var bed: Array = beds[i]
		var kind := clampi(int(bed[2]), 0, 2)
		groups[kind * 3 + i % 3].append(bed)
	var inverse: Transform3D = host.global_transform.affine_inverse()
	for i in 9:
		if groups[i].is_empty():
			continue
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = _model(i / 3, i % 3)
		multimesh.instance_count = groups[i].size()
		for j in groups[i].size():
			var bed: Array = groups[i][j]
			var basis := Basis(Vector3.UP, float(bed[3])).scaled(Vector3.ONE * float(bed[1]))
			var placement := Transform3D(basis, Vector3(bed[0]))
			multimesh.set_instance_transform(j, inverse * placement)
		var holder := MultiMeshInstance3D.new()
		holder.name = "WoodlandBlooms%d_%d" % [i / 3, i % 3]
		holder.multimesh = multimesh
		holder.material_override = material
		host.add_child(holder)
