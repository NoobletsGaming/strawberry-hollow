shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec3 season = vec3(1.0);
uniform float rime = 0.0;
uniform float wet = 0.0;
varying vec3 pigment;
varying float tip;

void vertex() {
	tip = UV.x;
	pigment = COLOR.rgb * season;
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	vec3 col = pigment * mix(1.0, 0.86, wet);
	col = mix(col, vec3(0.55, 0.64, 0.68), rime * smoothstep(0.38, 1.0, tip) * 0.38);
	ALBEDO = col;
	ROUGHNESS = mix(0.87, 0.62, wet);
	SPECULAR = mix(0.16, 0.25, wet);
	BACKLIGHT = col * vec3(0.33, 0.30, 0.14);
	EMISSION = col * 0.022;
	RIM = 0.11;
	RIM_TINT = 0.87;
}
