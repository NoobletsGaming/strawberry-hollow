shader_type spatial;
render_mode cull_disabled;
varying vec3 local_position;
float hash31(vec3 p) {
	return fract(sin(dot(p,vec3(127.1,311.7,74.7)))*43758.5453);
}
float noise31(vec3 p) {
	vec3 i=floor(p), f=fract(p);
	f=f*f*(3.0-2.0*f);
	return mix(mix(mix(hash31(i),hash31(i+vec3(1,0,0)),f.x),
		mix(hash31(i+vec3(0,1,0)),hash31(i+vec3(1,1,0)),f.x),f.y),
		mix(mix(hash31(i+vec3(0,0,1)),hash31(i+vec3(1,0,1)),f.x),
		mix(hash31(i+vec3(0,1,1)),hash31(i+vec3(1,1,1)),f.x),f.y),f.z);
}
void vertex() { local_position=VERTEX; }
void fragment() {
	vec3 p=local_position;
	float bend=noise31(p*vec3(8.0,8.0,4.0));
	float grain=noise31(p*vec3(150.0,170.0,7.0)+bend*2.0);
	float fissure=smoothstep(0.24,0.58,grain);
	float speck=noise31(p*vec3(350.0,350.0,65.0));
	ALBEDO=mix(vec3(0.085,0.052,0.027),vec3(0.29,0.16,0.072),
		clamp(fissure*0.7+speck*0.18+bend*0.12,0.0,1.0));
	ROUGHNESS=0.95;
}
