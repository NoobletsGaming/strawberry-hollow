shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform float tucked = 0.0;
uniform float breath = 0.0;

void vertex() {
	float side = 2.0 * UV.x - 1.0;
	float along = UV.y;
	float edge = smoothstep(0.84, 1.0, abs(side));
	float hang = 1.0 - smoothstep(0.0, 0.115, along);
	VERTEX.z = 0.955 - along * mix(0.47, 1.215, tucked) + 0.022 * sin(side * 5.2) * along;
	float fold = 0.031 * (0.5 + 0.5 * cos(along * 18.85)) * (1.0 - tucked);
	float gather = sin(19.0 * side + 2.6 * along) * (0.012 + 0.005 * cos(11.0 * along));
	float rise = (1.0 - smoothstep(0.21, 0.86, abs(side))) * smoothstep(0.265, 0.68, along);
	VERTEX.y = 0.465 + gather + fold - 0.176 * edge - 0.158 * hang;
	// Leave a little tent in the fabric over the tips of both shoes.
	float toebox = smoothstep(0.16, 0.40, along) * (1.0 - smoothstep(0.55, 0.74, along));
	toebox *= 1.0 - smoothstep(0.21, 0.85, abs(side));
	VERTEX.y += tucked * (0.105 * toebox + rise * (0.24 + breath * 0.009));
	VERTEX.y += 0.029 * smoothstep(0.914, 1.0, along) + sin(tucked * 3.14159) * 0.23 * along;
}

void fragment() {
	vec3 n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	NORMAL = dot(n, VIEW) > 0.0 ? n : -n;
	vec2 xy = vec2(UV.x + UV.y, UV.y - UV.x) * 5.0;
	vec2 cell = abs(fract(xy) - vec2(0.5));
	vec2 tile = floor(xy);
	float choice = mod(3.0 * tile.x + 2.0 * tile.y, 5.0);
	float d = max(cell.x, cell.y);
	vec3 berry = mix(vec3(0.51, 0.082, 0.102), vec3(0.77, 0.22, 0.19), choice * 0.25);
	berry *= 1.0 - smoothstep(0.30, 0.5, d) * 0.24;
	float thread = step(0.46, d) * step(0.40, fract(7.0 * min(cell.x,cell.y)));
	vec3 trim = vec3(0.97,0.59,0.236);
	vec3 fabric = mix(berry, trim, thread * 0.8);
	float edge = min(min(UV.x, 1.0-UV.x), min(UV.y,1.0-UV.y));
	if (edge < 0.038) { fabric = trim; }
	if (UV.y > 0.924) { fabric = vec3(0.92,0.68,0.42); }
	if (UV.y > 0.938 && UV.y < 0.961 && fract(UV.x * 31.0) < 0.68) { fabric = vec3(0.46,0.12,0.087); }
	ALBEDO = fabric;
	ROUGHNESS = 0.94;
	SPECULAR = 0.09;
}
