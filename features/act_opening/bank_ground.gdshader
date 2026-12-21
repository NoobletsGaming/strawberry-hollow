shader_type spatial;
render_mode cull_disabled;
varying vec3 local_pos;

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}
float noise21(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(hash21(i), hash21(i+vec2(1,0)), f.x),
		mix(hash21(i+vec2(0,1)), hash21(i+vec2(1,1)), f.x), f.y);
}
void vertex() {
	local_pos = VERTEX;
}
void fragment() {
	vec2 p = local_pos.xz;
	float broad = noise21(p*2.5);
	float mid = noise21(p*15.0);
	float fine = noise21(p*95.0);
	float value = broad*0.48 + mid*0.32 + fine*0.20;
	vec3 soil = mix(vec3(0.095,0.058,0.026), vec3(0.29,0.18,0.075), value);
	vec3 moss = mix(vec3(0.035,0.073,0.014), vec3(0.15,0.24,0.044), value);
	float cover = smoothstep(-0.25,0.05,p.x + (broad-0.5)*0.3);
	cover = max(cover, smoothstep(0.59,0.8,broad*0.7+mid*0.3)*0.8);
	ALBEDO = mix(soil,moss,cover);
	ROUGHNESS = 0.98;
}
