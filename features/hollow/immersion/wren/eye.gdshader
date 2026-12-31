shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Each UV stores a rest-space point along the closed lid. Keep the
// reflection round in screen space until the lid shades it.
instance uniform float closing = 0.0;
uniform vec3 socket_radius = vec3(.025,.069,.063);
varying vec2 eye_uv;
varying vec2 key_in_view;

void vertex() {
	if (closing > 0.) {
		// Follow the curvature of the lid as the vertical aperture
		// flattens. Using the open normal here makes a glint hang in air.
		float corner = VERTEX.z * .84375;
		float slope = .024 * corner / (.063 * .063);
		float ny = mix(NORMAL.y * socket_radius.y, UV2.x * .0055, closing)
				/ mix(socket_radius.y, .0055, closing);
		float nz = mix(NORMAL.z, .84375 * (UV2.y + slope * (UV2.x - ny)), closing)
				/ mix(1., .84375, closing);
		NORMAL = normalize(vec3(NORMAL.x, ny, nz));
		VERTEX = mix(VERTEX, vec3(UV, corner), closing);
	}
	vec3 ax = (MODELVIEW_MATRIX * vec4(socket_radius.x, 0.0, 0.0, 0.0)).xyz;
	vec3 ay = (MODELVIEW_MATRIX * vec4(0.0, socket_radius.y, 0.0, 0.0)).xyz;
	vec3 az = (MODELVIEW_MATRIX * vec4(0.0, 0.0, socket_radius.z, 0.0)).xyz;
	vec3 dx = vec3(ax.x, ay.x, az.x);
	vec3 dy = vec3(ax.y, ay.y, az.y);
	float xx = max(dot(dx, dx), 0.0000000001);
	float xy = dot(dx, dy);
	float yy = max(dot(dy, dy) - xy * xy / xx, 0.0000000001);
	vec2 p = (MODELVIEW_MATRIX * vec4(VERTEX, 0.0)).xy;
	eye_uv = vec2(p.x * inversesqrt(xx), (p.y - xy * p.x / xx) * inversesqrt(yy));
	// The direction toward the clearing's sun, in view space.
	key_in_view = (VIEW_MATRIX * vec4(-0.385, 0.771, 0.507, 0.0)).xy;
}

float catchlight(vec2 p, vec2 centre, float radius, float footprint) {
	float blur = max(0.048, 0.55 * footprint);
	float d = length((p - centre) * vec2(0.95, 1.08));
	float edge = 1.0 - smoothstep(max(0.0, radius - blur), radius + blur, d);
	// Preserve approximately the area of the glint when it is subpixel.
	float coverage = radius * radius / (radius * radius + 0.45 * blur * blur);
	return edge * coverage;
}

void fragment() {
	float r = length(eye_uv);
	float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float lower = 1.0 - smoothstep(-0.62, 0.15, eye_uv.y);
	float iris = smoothstep(0.29, 0.70, r) * (1.0 - smoothstep(0.84, 1.10, r));
	float warmth = iris * (0.23 + 0.77 * lower);
	vec3 dark = vec3(0.011, 0.0045, 0.0020);
	vec3 amber = vec3(0.169, 0.076, 0.027);
	ALBEDO = mix(dark, amber, 0.80 * warmth) * (0.80 + 0.20 * facing);

	float footprint = max(length(dFdx(eye_uv)), length(dFdy(eye_uv)));
	vec2 main_glint = key_in_view * 0.32 + vec2(-0.025, 0.07);
	float primary = catchlight(eye_uv, main_glint, 0.198, footprint);
	float secondary = catchlight(eye_uv, main_glint + vec2(0.30, -0.245), 0.072, footprint);
	float sky = (1.0 - smoothstep(0.12, 0.92, length(eye_uv - main_glint))) * 0.035;
	EMISSION = vec3(0.0035, 0.0017, 0.0007) + vec3(0.013, 0.0055, 0.0018) * warmth
		+ vec3(0.78, 0.74, 0.69) * primary + vec3(0.47, 0.54, 0.58) * secondary
		+ vec3(0.38, 0.45, 0.50) * sky;
	// One diffuse reflection of the gap between leaves. Let its lower
	// edge follow the globe rather than printing a straight horizon.
	vec2 crown = eye_uv - key_in_view * .11;
	float canopy = smoothstep(.035,.43,crown.y+.34*crown.x*crown.x);
	EMISSION += vec3(.049,.061,.077)*canopy*(1.-smoothstep(.50,1.,r));
	float shade = smoothstep(.08,.86,closing);
	EMISSION *= 1.-shade;
	ALBEDO *= (1.-.42*shade)*(1.-.09*smoothstep(.40,.90,COLOR.r));
	ROUGHNESS = .27+.38*shade;
	SPECULAR = .40*(1.-shade);
}
