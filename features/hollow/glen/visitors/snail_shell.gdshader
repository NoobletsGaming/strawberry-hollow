shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

varying vec3 p;
void vertex() { p = VERTEX; }

void fragment() {
	vec3 q = normalize(p);
	float r = length(q.xy);
	float theta = atan(q.y, q.x);
	float t = 1.0 - pow(clamp((r - 0.015) / 0.91, 0.0, 1.0), 1.0 / 0.91);
	float phase = theta - (-0.9 + 12.5663706 * t);
	float side = smoothstep(0.10, 0.38, q.z) * smoothstep(0.05, 0.17, r);
	side *= 1.0 - smoothstep(0.90, 0.98, r);
	float groove = pow(max(0.0, cos(phase)), 22.0) * side;
	float lip = pow(max(0.0, cos(phase - 0.24)), 12.0) * side;
	float h = clamp(0.48 + 0.36 * q.y + 0.18 * abs(q.z), 0.0, 1.0);
	vec3 shell = mix(vec3(0.16, 0.047, 0.018), vec3(0.46, 0.17, 0.055), smoothstep(0.0, 0.68, h));
	shell = mix(shell, vec3(0.68, 0.32, 0.11), 0.60 * smoothstep(0.50, 1.0, h));
	float detail = 1.0 - smoothstep(0.04, 0.13, fwidth(r));
	float growth = sin(91.0 * r + 2.1 * sin(5.0 * theta) + 0.8 * sin(13.0 * theta));
	ALBEDO = shell * (1.0 - 0.25 * groove + 0.09 * lip) * (1.0 + 0.025 * growth * detail);
	ROUGHNESS = 0.32 + 0.11 * groove;
	SPECULAR = 0.42;
	RIM = 0.13;
	RIM_TINT = 0.30;
}
