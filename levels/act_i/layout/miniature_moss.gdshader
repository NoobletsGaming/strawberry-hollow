shader_type spatial;
render_mode diffuse_burley;
varying vec3 local_position;
float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}
float noise21(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(hash21(i),hash21(i+vec2(1,0)),f.x),
		mix(hash21(i+vec2(0,1)),hash21(i+vec2(1,1)),f.x),f.y);
}
void vertex() {
	local_position = VERTEX;
}
void fragment() {
	vec2 p = local_position.xz;
	float broad = noise21(p*22.0);
	float mid = noise21(p*110.0);
	float fine = noise21(p*720.0);
	vec3 dark = vec3(0.035,0.075,0.012);
	vec3 light = vec3(0.15,0.25,0.045);
	ALBEDO = mix(dark, light, clamp(broad*0.46+mid*0.32+fine*0.22,0.0,1.0));
	float edge = min(1.55-abs(p.x), 1.0-abs(p.y));
	ALPHA = smoothstep(0.0,0.18,edge + (broad-0.5)*0.04);
	ROUGHNESS = 0.98;
}
