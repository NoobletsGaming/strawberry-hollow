shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// The iris and pupil live on the same curved eye surface. The local +Z
// hemisphere faces out of the socket, so the pupil never floats off the eye.
instance uniform vec2 gaze = vec2(0.0);
uniform vec4 iris_gold : source_color = vec4(0.62, 0.49, 0.27, 1.0);
uniform vec4 iris_edge : source_color = vec4(0.29, 0.25, 0.15, 1.0);
uniform vec4 ink : source_color = vec4(0.115, 0.125, 0.085, 1.0);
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
	float soft = 1.0 - smoothstep(0.76, 1.02, length(p.xy));
	vec3 iris = mix(iris_edge.rgb, iris_gold.rgb, 0.24 + 0.64 * soft);
	iris *= 0.96 + 0.06 * fibre * soft;
	float pupil_r = length(q / vec2(0.68, 0.34));
	float aa = max(fwidth(pupil_r), 0.02);
	float pupil = (1.0 - smoothstep(0.91, 0.91 + aa, pupil_r)) * smoothstep(0.0, 0.22, p.z);
	vec3 colour = mix(iris, ink.rgb, pupil);
	// A soft, small reflection follows the curved surface, not a bead.
	float glint_r = length((p.xy - vec2(-0.30, 0.37)) / vec2(0.17, 0.14));
	float glint = (1.0 - smoothstep(0.30, 1.0, glint_r)) * smoothstep(0.0, 0.3, p.z);
	ALBEDO = mix(colour, vec3(0.77, 0.72, 0.48), 0.66 * glint);
	EMISSION = vec3(0.35, 0.28, 0.12) * glint * 0.025;
	ROUGHNESS = 0.30;
	SPECULAR = 0.34;
}
