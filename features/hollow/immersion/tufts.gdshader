shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform float wind = 0.0;
uniform float elapsed = 0.0;
uniform vec3 season = vec3(1.);
uniform vec3 bloom = vec3(1.);
uniform float rime = 0.;
varying vec3 pigment;
varying float pollen;
void vertex() {
	float flex = UV.x;
	float air = sin(elapsed*1.45 + VERTEX.x*2.1 + VERTEX.z*1.7);
	float roll = cos(elapsed*1.28 - VERTEX.z*1.42 + VERTEX.x*.77);
	VERTEX += vec3(.073*air,-.014*air*air,.035*roll)*flex*wind;
	pollen = UV.y;
	pigment = COLOR.rgb*mix(season,bloom,pollen);
	float tip=smoothstep(.44,.99,flex);
	pigment = mix(pigment,vec3(.52,.62,.76),rime*tip*.64);
}
void fragment(){
	if(!FRONT_FACING){NORMAL = -NORMAL;}
	ALBEDO = pigment;
	ROUGHNESS = .79;
	SPECULAR = .18;
	BACKLIGHT = pigment*vec3(.36,.37,.21);
	EMISSION = pigment*(.032 + pollen*.058);
	RIM = .13;
	RIM_TINT = .88;
}
