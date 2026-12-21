shader_type spatial;

uniform vec4 base_color : source_color = vec4(1.0);
uniform bool use_vertex_color = true;
uniform float grain_strength : hint_range(0.0, 1.0) = 0.55;
uniform float relief_m : hint_range(0.0, 0.003, 0.00005) = 0.0012;
uniform float roughness : hint_range(0.0, 1.0) = 0.91;

varying vec3 local_position;
varying float model_scale;

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float noise31(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(hash31(i), hash31(i + vec3(1,0,0)), f.x),
			mix(hash31(i + vec3(0,1,0)), hash31(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(hash31(i + vec3(0,0,1)), hash31(i + vec3(1,0,1)), f.x),
			mix(hash31(i + vec3(0,1,1)), hash31(i + vec3(1,1,1)), f.x), f.y), f.z);
}

void vertex() {
	local_position = VERTEX;
	model_scale = length(MODEL_MATRIX[0].xyz);
}

void fragment() {
	// The crossing runs along local Z. Fade the fine grain before it aliases
	// at the human camera distance, retaining the painted vertex palette.
	vec3 p = local_position;
	float footprint = max(length(dFdx(p)), length(dFdy(p)));
	float detail = 1.0 - smoothstep(0.006, 0.022, footprint);
	float fine_detail = 1.0 - smoothstep(0.0015, 0.006, footprint);
	float warp = noise31(p * vec3(12.0, 12.0, 3.0));
	float grain = noise31(p * vec3(65.0, 65.0, 8.0) + vec3(warp * 1.8, warp * 1.8, 0.0));
	float fine_grain = noise31(p * vec3(190.0, 190.0, 28.0) + vec3(warp * 1.5));
	float ridge = smoothstep(0.27, 0.55, grain);
	float fine_ridge = smoothstep(0.25, 0.61, fine_grain);
	float tone = mix(1.0, mix(0.63, 1.12, ridge), grain_strength * detail);
	tone *= mix(1.0, mix(0.86, 1.04, fine_ridge), grain_strength * fine_detail);
	vec3 color = base_color.rgb;
	if (use_vertex_color) {
		color *= COLOR.rgb;
	}
	ALBEDO = color * tone;
	ROUGHNESS = clamp(roughness + (1.0 - ridge) * 0.05 * detail, 0.0, 1.0);

	// Screen-space surface gradient in view space. Scale the relief with the
	// instance so the enlarged miniature frame has the same visual grain.
	float height = (ridge * detail + 0.22 * fine_ridge * fine_detail) * relief_m * model_scale;
	vec3 dpdx = dFdx(VERTEX);
	vec3 dpdy = dFdy(VERTEX);
	vec3 r1 = cross(dpdy, NORMAL);
	vec3 r2 = cross(NORMAL, dpdx);
	float det = dot(dpdx, r1);
	vec3 grad = dFdx(height) * r1 + dFdy(height) * r2;
	if (abs(det) > 0.00000001) {
		NORMAL = normalize(abs(det) * NORMAL - sign(det) * grad);
	}
}
