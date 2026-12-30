shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform float tucked = 0.0;
uniform float breath = 0.0;

vec2 quilting(vec2 uv) {
	vec2 q = vec2(uv.x + uv.y, uv.y - uv.x) * 5.0;
	return q + 0.025 * sin(q.yx * 2.7 + vec2(0.3, 1.8));
}

vec3 cloth_shape(vec2 uv, vec2 hem) {
	float side = 2.0 * uv.x - 1.0;
	float along = uv.y;
	vec3 p = vec3((uv.x - 0.5) * 1.18, 0.46, 0.96 - 1.21 * uv.y);
	// Three layers rest on the foot of the bed. They open in sequence as
	// Chibi draws the cover up, keeping the stitched surface continuous.
	float fold = 0.5 - 0.5 * cos(along * 9.42477796);
	float folded_z = 0.955 - 0.47 * fold;
	float flat_z = 0.955 - 1.215 * along + 0.012 * sin(4.2 * side + 1.7 * along) * along;
	p.z = mix(folded_z, flat_z, tucked);
	// The cloth clears the mattress piping before it falls over the edge.
	float edge = smoothstep(0.895, 1.0, abs(side));
	float hang = smoothstep(0.900, 0.955, p.z);
	vec2 cell_uv = fract(quilting(uv));
	float stuffing = sin(3.14159265 * cell_uv.x) * sin(3.14159265 * cell_uv.y);
	stuffing = smoothstep(0.0, 0.76, stuffing);
	float broad = 0.005 * sin(4.3 * side + 2.4 * along + 0.4 * sin(5.0 * along));
	float gather = 0.009 * sin(12.4 * side + 2.2 * along + 1.1 * sin(4.0 * along))
		* smoothstep(0.34, 0.90, abs(side));
	float rise = (1.0 - smoothstep(0.21, 0.86, abs(side))) * smoothstep(0.265, 0.68, along);
	p.y = 0.460 + broad + gather + 0.029 * 3.0 * along * (1.0 - tucked)
		+ 0.010 * stuffing - 0.165 * edge - 0.153 * hang;
	// Leave a little tent in the fabric over the tips of both shoes.
	float toebox = smoothstep(0.16, 0.40, along) * (1.0 - smoothstep(0.55, 0.74, along));
	toebox *= 1.0 - smoothstep(0.21, 0.85, abs(side));
	p.y += tucked * (0.105 * toebox + rise * (0.24 + breath * 0.009));
	p.y += 0.029 * smoothstep(0.914, 1.0, along) + sin(tucked * 3.14159) * 0.23 * along;
	// The edge binding rolls around the cut fabric.
	p.y += hem.x;
	if (abs(side) > 0.999) {
		p.x += sign(side) * hem.y;
	} else {
		p.z += (along < 0.5 ? 1.0 : -1.0) * hem.y;
	}
	return p;
}

void vertex() {
	VERTEX = cloth_shape(UV, UV2);
	// A continuous normal follows the changing folds across the quilt's
	// triangles. The rolled hem is shaded from its own surface below.
	float e = 0.001;
	vec3 du = cloth_shape(UV + vec2(e, 0.0), UV2) - cloth_shape(UV - vec2(e, 0.0), UV2);
	vec3 dv = cloth_shape(UV + vec2(0.0, e), UV2) - cloth_shape(UV - vec2(0.0, e), UV2);
	NORMAL = normalize(cross(du, dv));
}

void fragment() {
	if (abs(UV2.x) + abs(UV2.y) > 0.0001) {
		vec3 n = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
		NORMAL = dot(n, VIEW) > 0.0 ? n : -n;
	} else if (dot(NORMAL, VIEW) < 0.0) {
		NORMAL = -NORMAL;
	}
	vec2 xy = quilting(UV);
	vec2 cell_uv = fract(xy);
	vec2 tile = floor(xy);
	float choice = fract(sin(dot(tile, vec2(37.21, 19.74))) * 43758.5453);
	vec2 dist = min(cell_uv, 1.0 - cell_uv);
	float d = min(dist.x, dist.y);
	float aa = clamp(fwidth(d), 0.001, 0.075);
	float seam = 1.0 - smoothstep(0.012, 0.040 + aa, d);
	float tangent = dist.x < dist.y ? xy.y : xy.x;
	float dash = fract(tangent * 7.0);
	float stitch = (1.0 - smoothstep(0.008, 0.024 + aa, abs(d - 0.040)))
		* smoothstep(0.12, 0.25, dash) * (1.0 - smoothstep(0.64, 0.81, dash));
	// The red dye keeps a little of its grey wool tone in the lamp light.
	vec3 berry = mix(vec3(0.32, 0.068, 0.080), vec3(0.49, 0.116, 0.112), 0.23 + 0.53 * choice);
	vec3 trim = vec3(0.54, 0.295, 0.125);
	vec3 fabric = berry * (1.0 - 0.25 * seam);
	fabric = mix(fabric, trim, stitch * 0.25);
	float edge = min(min(UV.x, 1.0 - UV.x) * 1.18, min(UV.y, 1.0 - UV.y) * 1.215);
	float binding = 1.0 - smoothstep(0.020, 0.027, edge);
	fabric = mix(fabric, trim, binding);
	float dash_edge = fract((UV.x + UV.y) * 43.0);
	float thread_line = (1.0 - smoothstep(0.001, 0.004, abs(edge - 0.014)))
		* smoothstep(0.34, 0.46, dash_edge) * (1.0 - smoothstep(0.83, 0.98, dash_edge));
	fabric *= 1.0 - 0.27 * thread_line;
	float fibre = sin(UV.x * 1099.6) * sin(UV.y * 1382.3);
	float fine = 1.0 - smoothstep(0.002, 0.010, length(fwidth(UV)));
	fabric *= 1.0 + 0.045 * fibre * fine;
	ALBEDO = fabric;
	float height = -0.0011 * seam + 0.00065 * stitch + 0.00010 * fibre * fine;
	// The rolled binding is already shaped in the mesh. Fading the tiny
	// surface relief here prevents unstable glints along its narrow edge.
	height *= smoothstep(0.012, 0.047, edge);
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec3 r1 = cross(dy, NORMAL);
	vec3 r2 = cross(NORMAL, dx);
	float det = dot(dx, r1);
	vec3 grad = sign(det) * (dFdx(height) * r1 + dFdy(height) * r2);
	grad *= min(1.0, abs(det) * 0.32 / max(length(grad), 0.00000001));
	NORMAL = normalize(NORMAL - grad / max(abs(det), 0.00000001));
	ROUGHNESS = 0.94;
	SPECULAR = 0.09;
}
