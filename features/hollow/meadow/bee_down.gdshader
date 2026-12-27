shader_type spatial;
render_mode unshaded, cull_disabled;

varying vec3 p;
void vertex() {
	p = VERTEX;
}

void fragment() {
	vec3 n = normalize(NORMAL);
	if (!FRONT_FACING) { n = -n; }
	// Wrap the bands around the round of the abdomen. The last pale
	// stripe turns up under the rump as the little feet fold away.
	float at = p.z + 0.43 * p.y - 1.36 * p.x * p.x;
	float feather = 0.0025 + 0.42 * fwidth(at);
	float band = smoothstep(-0.053 - feather, -0.053 + feather, at);
	band *= 1.0 - smoothstep(0.005 - feather, 0.005 + feather, at);
	band += 1.0 - smoothstep(-0.094 - feather, -0.094 + feather, at);
	vec3 coat = mix(vec3(0.112,0.045,0.027), vec3(0.99,0.454,0.028), band);
	float nap = sin(p.y * 1400.0 + 48.0 * p.z + sin(408.0 * p.x));
	coat *= 1.0 + 0.067 * nap * (1.0 - smoothstep(0.4, 1.6, fwidth(p.y) * 1400.0));
	float soft = smoothstep(-0.62, 0.97, dot(n, vec3(-0.41,0.76,0.50)));
	float fuzz = pow(1.0 - clamp(dot(n,VIEW),0.0,1.0),2.2);
	vec3 honey = vec3(0.92,0.51,0.091) * fuzz * (0.10 + 0.47 * soft);
	ALBEDO = coat * mix(vec3(0.44,0.29,0.32),vec3(1.10,1.09,0.97),soft) + honey;
}
