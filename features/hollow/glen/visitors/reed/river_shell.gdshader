shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec4 low : source_color = vec4(0.04, 0.18, 0.29, 1.0);
uniform vec4 high : source_color = vec4(0.20, 0.60, 0.63, 1.0);
uniform float compound = 0.0;

void fragment() {
	float wash = 0.5 + 0.5 * cos(UV.y * 3.14159);
	vec3 pigment = mix(low.rgb, high.rgb, 0.12 + 0.70 * wash);
	if (compound > 0.5) {
		// Tiny overlapping facets dissolve at a distance.
		vec2 grid = UV * vec2(34.0, 22.0);
		float aa = 1.0 - smoothstep(0.55, 1.8, length(fwidth(grid)));
		grid.x += 0.5 * mod(floor(grid.y), 2.0);
		vec2 cell = abs(fract(grid) - 0.5);
		float hex = max(cell.y, dot(cell, vec2(0.866, 0.5)));
		float facet = 1.0 - smoothstep(0.29, 0.48, hex);
		pigment *= 1.0 + aa * (facet - 0.45) * 0.15;
	}
	ALBEDO = pigment;
	ROUGHNESS = mix(0.34, 0.22, compound);
	METALLIC = mix(0.18, 0.10, compound);
	SPECULAR = 0.46;
	RIM = 0.22;
}
