shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// The iris and pupil live on the same curved eye surface. The local +Z
// hemisphere faces out of the socket, so the pupil never floats off the eye.
instance uniform vec2 gaze = vec2(0.0);
uniform vec4 iris_gold : source_color = vec4(0.76, 0.57, 0.29, 1.0);
uniform vec4 iris_edge : source_color = vec4(0.36, 0.30, 0.17, 1.0);
uniform vec4 ink : source_color = vec4(0.075, 0.090, 0.055, 1.0);
varying vec3 eye_p;

void vertex() {
	eye_p = VERTEX;
}

void fragment() {
	vec3 p = normalize(eye_p);
	vec2 q = p.xy - gaze;
	float r = length(q);
	float angle = atan(q.y, q.x + 0.000001);
	float fibre = 0.5 + 0.5 * sin(angle * 33.0 + sin(angle * 11.0) * 2.0);
	float fine = 1.0 - smoothstep(0.08, 0.40, fwidth(angle));
	float soft = 1.0 - smoothstep(0.69, 1.02, length(p.xy));
	vec3 iris = mix(iris_edge.rgb, iris_gold.rgb, 0.28 + 0.68 * soft);
	iris *= 0.98 + 0.08 * fibre * soft * fine;
	iris *= 1.0 + 0.12 * soft * (1.0 - smoothstep(-0.55, 0.20, p.y));
	float pupil_r = length(q / vec2(0.68, 0.32));
	float aa = max(fwidth(pupil_r), 0.02);
	float pupil = (1.0 - smoothstep(0.91, 0.91 + aa, pupil_r)) * smoothstep(0.0, 0.22, p.z);
	vec3 colour = mix(iris, ink.rgb, pupil);
	// A soft, small reflection follows the curved surface, not a bead.
	float glint_r = length((p.xy - vec2(-0.29, 0.35)) / vec2(0.23, 0.18));
	float glint = (1.0 - smoothstep(0.30, 1.0, glint_r)) * smoothstep(0.0, 0.3, p.z);
	ALBEDO = mix(colour, vec3(0.83, 0.78, 0.57), 0.78 * glint);
	EMISSION = vec3(0.35, 0.28, 0.12) * glint * 0.030;
	ROUGHNESS = 0.25;
	SPECULAR = 0.38;
}
