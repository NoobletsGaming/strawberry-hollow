extends Node3D
## A light crossing set for the walk before the woodland dressing is ready.

func build(saddle: Vector3, across: Vector3) -> void:
	global_transform = Transform3D(Basis(Vector3.UP, atan2(across.x, across.z)), saddle)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 48
	var sides := 48
	for i in rings + 1:
		var z := lerpf(-2.30, 2.70, float(i) / rings)
		var end := smoothstep(0.42, 2.20, absf(z))
		for j in sides + 1:
			var a := TAU * float(j) / sides
			var groove := pow(0.5 + 0.5 * cos(a * 13.0 + 0.7 * sin(z * 6.0 + a * 3.0)), 3.0)
			var wear := (1.0 - smoothstep(0.22, 0.62, absf(z))) * smoothstep(0.45, 0.95, cos(a))
			var ripple := (0.012 * sin(a * 5.0 + z * 3.0) - 0.038 * groove) * (1.0 - wear * 0.9)
			var width := 0.265 + end * 0.08 + ripple
			var height := 0.28 + end * 0.07 + ripple
			var x := 0.024 * sin(z * 2.4) * end + width * sin(a)
			var y := 0.28 + end * 0.055 + height * cos(a)
			st.set_normal(Vector3(sin(a), cos(a), 0).normalized())
			st.set_uv(Vector2(z, float(j) / sides))
			st.set_uv2(Vector2.ZERO)
			st.set_color(Color(groove, wear, 0, 1))
			st.add_vertex(Vector3(x, y, z + end * 0.025 * sin(a * 7.0)))
			if i > 0 and j > 0:
				var k := i * (sides + 1) + j
				for v in [k - sides - 2, k - sides - 1, k, k - sides - 2, k, k - 1]:
					st.add_index(v)
	for end_sign: float in [-1.0, 1.0]:
		var z := -2.30 if end_sign < 0 else 2.70
		var centre := Vector3(0, 0.335, z)
		for j in sides:
			var a := TAU * float(j) / sides
			var b := TAU * float(j + 1) / sides
			for corner in 3:
				var middle := corner == 0
				var angle: float = a if corner == 1 else b
				var p := centre if middle else centre + Vector3(0.345 * sin(angle), 0.35 * cos(angle), 0.025 * sin(angle * 7.0))
				st.set_normal(Vector3.BACK * end_sign)
				st.set_uv(Vector2.ZERO if middle else Vector2(sin(angle), cos(angle)))
				st.set_uv2(Vector2.RIGHT)
				st.set_color(Color.WHITE)
				st.add_vertex(p)
	var mesh := MeshInstance3D.new()
	mesh.name = "BarkAndEndGrain"
	mesh.mesh = st.commit()
	var material := ShaderMaterial.new()
	material.shader = Shader.new()
	material.shader.code = """shader_type spatial;
render_mode cull_disabled;
float hash(vec2 p){return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);}
float noise(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);
 return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+1.),f.x),f.y);}
void fragment(){
 if(UV2.x>.5){
  float r=length(UV+vec2(.035,-.023));
  float ring=.5+.5*sin(r*91.+2.8*noise(UV*5.));
  ALBEDO=mix(vec3(.27,.12,.044),vec3(.55,.29,.105),.35+.43*ring);
 }else{
  vec2 p=UV;
  float w=noise(p*vec2(2.1,18.));
  float fine=noise(p*vec2(17.,170.));
  float line=abs(fract(p.y*46.+w*.93+.19*sin(p.x*18.))-.5);
  float crack=(1.-smoothstep(.025,.13,line))*(1.-COLOR.g*.83);
  vec3 bark=mix(vec3(.15,.058,.023),vec3(.43,.205,.079),.27+.47*w+.18*fine);
  bark*=1.-.42*COLOR.r-.30*crack;
  bark=mix(bark,vec3(.49,.244,.094)*(.81+.24*fine),COLOR.g*.72);
  ALBEDO=bark;
 }
 ROUGHNESS=.87;
}"""
	mesh.material_override = material
	add_child(mesh)
	_moss_and_litter()

func _moss_and_litter() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4018
	var moss := SphereMesh.new()
	moss.radius = 0.5
	moss.height = 1.0
	moss.radial_segments = 9
	moss.rings = 5
	var palette := [Color("52672e"), Color("71883b"), Color("829449")]
	for col: Color in palette:
		var transforms: Array[Transform3D] = []
		for side: float in [-1.0, 1.0]:
			for _i in 34:
				var z := side * rng.randf_range(0.78, 2.55)
				var x := rng.randf_range(-0.24, 0.24)
				var y := 0.34 + 0.35 * sqrt(maxf(0.0, 1.0 - pow(x / 0.36, 2.0)))
				var size := rng.randf_range(0.05, 0.13)
				transforms.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(size, size * 0.46, size * 1.3)),
					Vector3(x, y, z)))
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = moss
		batch.instance_count = transforms.size()
		for i in transforms.size():
			batch.set_instance_transform(i, transforms[i])
		var plants := MultiMeshInstance3D.new()
		plants.multimesh = batch
		var mat := StandardMaterial3D.new()
		mat.albedo_color = col
		mat.roughness = 0.96
		plants.material_override = mat
		add_child(plants)
