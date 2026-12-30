shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform vec4 dye : source_color = vec4(0.32, 0.47, 0.20, 1.0);
uniform vec4 warm : source_color = vec4(0.56, 0.62, 0.31, 1.0);
uniform float wet = 0.0;
varying vec3 local_point;
varying float upness;

void vertex() {
	local_point = VERTEX;
	upness = normalize(MODEL_NORMAL_MATRIX * NORMAL).y;
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	float top = smoothstep(-0.80, 0.72, upness);
	float mottling = sin(local_point.x * 17.0 + local_point.z * 9.0)
		* sin(local_point.y * 13.0 - local_point.z * 11.0);
	vec3 color = mix(dye.rgb, warm.rgb, 0.12 + 0.26 * top + 0.045 * mottling);
	color *= mix(0.55, 1.08, top);
	ALBEDO = color;
	ROUGHNESS = mix(0.68, 0.25, wet);
	SPECULAR = mix(0.22, 0.52, wet);
	RIM = 0.19;
}
