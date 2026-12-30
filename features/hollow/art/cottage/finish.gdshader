shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// The same finish is used on the imported fittings and the batched additions.
uniform vec4 tint : source_color = vec4(1.0);
uniform int kind = 0; // limewash, oak, stone, iron, clay, foliage
uniform bool vertex_tint = false;
uniform bool shell = false;
uniform int architecture = 0;
uniform bool preserve_interior = false;
uniform vec4 interior_tint : source_color = vec4(1.0);
varying vec3 point;
varying vec3 local_normal;

float hash(vec2 p) {
	vec3 q = fract(p.xyx * .1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1., 0.)), f.x),
		mix(hash(i + vec2(0., 1.)), hash(i + 1.), f.x), f.y);
}

void vertex() {
	point = VERTEX;
	local_normal = NORMAL;
	if (architecture == 1) {
		// Lift the roof plane around the unchanged eaves.
		VERTEX.y += max(0., VERTEX.y - 5.953) * .5;
	} else if (architecture == 2) {
		float x = abs(VERTEX.x), y = VERTEX.y, z = VERTEX.z;
		if (x > 2.25 && x < 4.3 && abs(z + 4.3) < 1.15 && y > 6.9) {
			// Chimneys follow the ridge without moving the interior.
			VERTEX.y += .65 * smoothstep(6.9, 7.4, y);
		} else if (x > 4.93 && y > 5.953 && y < 7.8) {
			// The end gables, rakes and vents follow the raised roof.
			VERTEX.y += (y - 5.953) * .5;
		}
	}
	if (shell) {
		// Move the copy of the exterior plaster just past the old clapboards.
		// Its openings retain the shape of the imported wall.
		if (VERTEX.z > -.25) VERTEX.z += .185;
		else if (VERTEX.z < -7.75) VERTEX.z -= .185;
		else if (VERTEX.x > 4.75) VERTEX.x += .185;
		else if (VERTEX.x < -4.75) VERTEX.x -= .185;
	}
}

void fragment() {
	vec3 base = vertex_tint ? COLOR.rgb : tint.rgb;
	vec2 p = vec2(point.x + point.z * .83, point.y + point.z * .19);
	float broad = noise(p * 1.7);
	float detail = noise(p * 31.);
	float fade = 1. - smoothstep(.012, .07, length(fwidth(p)));
	float relief = 0.;
	float value = 1.;
	float rough = .78;
	float metal = 0.;
	if (kind == 0) {
		// Overlapping trowel marks sit beneath the fine lime aggregate.
		vec2 stroke_uv = p * vec2(3.8, 7.6);
		stroke_uv += vec2(noise(p * 2.4), noise(p * 2.4 + 17.)) * 1.5;
		float stroke = noise(stroke_uv);
		float edge = (1. - smoothstep(.018, .095, abs(stroke - .5)))
			* smoothstep(.34, .72, noise(p * 2.7 + 8.));
		float grit = noise(p * 114.);
		value = .88 + .14 * broad + .045 * stroke - .055 * edge * fade
			+ .045 * fade * (grit - .5);
		relief = fade * (stroke * .0018 + edge * .0022 + detail * .0008 + grit * .00025);
		rough = .88;
	} else if (kind == 1) {
		vec2 grain = point.y < .12 ? vec2(point.z, point.x + point.y) : vec2(point.x + point.z, point.y);
		float ring = noise(grain * vec2(2.4, 19.) + noise(grain * 2.) * 1.5);
		float fibre = noise(grain * vec2(8., 108.) + ring * 1.6);
		value = .85 + .19 * ring + .10 * fade * (fibre - .5);
		relief = fade * fibre * .00055;
		rough = .59 + .12 * ring;
	} else if (kind == 2) {
		if (point.y > 6.5) {
			base = mix(vec3(.64, .46, .25), vec3(.34, .12, .052), smoothstep(8.79, 8.92, point.y));
		}
		value = .83 + .23 * broad + .09 * detail;
		relief = fade * detail * .0012;
		rough = .85;
	} else if (kind == 3) {
		value = .91 + .12 * broad;
		rough = .38 + .09 * detail;
		metal = .62;
	} else if (kind == 4) {
		value = .93 + .085 * broad + .045 * fade * (detail - .5);
		rough = .35 + .11 * detail;
		relief = fade * detail * .00045;
	} else if (kind == 6) {
		// A fine woven surface, filtered away at a distance to avoid moiré.
		float weave = sin(point.x * 1250.) * sin(point.y * 980.);
		float thread_fade = 1. - smoothstep(.001, .005, length(fwidth(p)));
		value = .96 + .045 * broad + .018 * thread_fade * weave;
		relief = thread_fade * weave * .000045;
		rough = .92;
		BACKLIGHT = base * .12;
	} else {
		value = .91 + .10 * broad;
		rough = .74;
		BACKLIGHT = base * .09;
	}
	bool inside = (point.x > 4.65 && point.x < 5.23 && local_normal.x < -.35)
		|| (point.x < -4.65 && point.x > -5.23 && local_normal.x > .35)
		|| (point.z > -.35 && point.z < .80 && local_normal.z < -.35)
		|| (point.z < -7.65 && point.z > -8.30 && local_normal.z > .35);
	if (preserve_interior && inside) {
		// Keep the inward-facing reveals and frames in their original finish.
		vec2 uv = vec2(point.x + point.z, point.y + point.z * .13);
		float n = noise(uv * vec2(2., 19.));
		float grain = noise(uv * vec2(5., 114.) + n * 1.8);
		base = interior_tint.rgb;
		value = .86 + .20 * n + .14 * fade * (grain - .5);
		rough = .77;
		metal = 0.;
		relief = 0.;
	}
	ALBEDO = base * value;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = .36;
	// Surface-gradient bump stays in view space and follows the real geometry.
	vec3 dx = dFdx(VERTEX), dy = dFdy(VERTEX);
	vec3 a = cross(dy, NORMAL), b = cross(NORMAL, dx);
	float det = dot(dx, a);
	if (abs(det) > .0000001) {
		NORMAL = normalize(abs(det) * NORMAL - sign(det) * (dFdx(relief) * a + dFdy(relief) * b));
	}
}
