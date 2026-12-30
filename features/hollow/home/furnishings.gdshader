shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://levels/act_i/layout/first_clover/wood.gdshaderinc"

varying vec3 local;

void vertex() {
	local = VERTEX;
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	// Indoor surfaces receive the room's light directly. Fine fibres catch
	// it on the bedding, wood and woven mat without an outdoor shadow pattern.
	vec2 p = local.xz + local.y * vec2(0.66, 1.13);
	float fabric = 1.0 - smoothstep(0.39, 0.79, COLOR.a);
	float wash = tuft(p * 8.4 + vec2(1.9, 2.7));
	float grain = tuft(vec2(p.x * 137.0, p.y * 191.0));
	float fine = 1.0 - smoothstep(0.002, 0.012, length(fwidth(p)));
	// The rails follow the length of the bed. The posts and woven headboard
	// are stood on end, so their grain turns with the wood.
	float posts = (1.0 - smoothstep(0.067, 0.13, abs(abs(local.x) - 0.503)))
		* (1.0 - smoothstep(0.075, 0.14, abs(abs(local.z) - 0.884)));
	float splints = (1.0 - smoothstep(0.025, 0.056, abs(local.z + 0.916)))
		* (1.0 - smoothstep(0.45, 0.52, abs(local.x))) * smoothstep(0.23, 0.31, local.y);
	float vertical = max(posts, splints);
	vec2 q = mix(vec2(local.z, local.x + local.y * 0.69),
		vec2(local.y, local.x + local.z * 0.37), vertical);
	float bend = tuft(q * vec2(2.7, 5.1));
	float stripe = tuft(vec2(q.x * 3.2, (q.y + bend * 0.018) * 41.0));
	// The window's bent hazel follows the curve of the ring. Its grain turns
	// with the timber, fading into the surrounding frame at the edges.
	vec2 ring = local.xy - vec2(-0.60, 1.504);
	float r = length(ring);
	float frame = smoothstep(0.385, 0.415, r) * (1.0 - smoothstep(0.53, 0.58, r))
		* (1.0 - smoothstep(0.075, 0.15, abs(local.z + 3.767)));
	if (frame > 0.0) {
		float angle = atan(ring.y, ring.x);
		float bend_r = r + 0.0016 * sin(5.0 * angle + 0.7) + 0.0009 * sin(9.0 * angle);
		float curved = tuft(vec2(bend_r * 92.0, cos(angle) * 2.1 + sin(angle) * 3.3));
		stripe = mix(stripe, curved, frame);
	}
	float wood = 0.89 + 0.19 * stripe + (grain - 0.5) * 0.10 * fine;
	float weave = sin(p.x * 690.0 + wash) * sin(p.y * 770.0);
	float weave_aa = 1.0 - smoothstep(0.001, 0.004, length(fwidth(p)));
	// The oval mat is cut from a flat weave. Alternating warp and weft pass
	// over one another in straight rows, including across the centre.
	float rug = smoothstep(0.47, 0.52, COLOR.a) * (1.0 - smoothstep(0.60, 0.66, COLOR.a));
	float thread = 0.55;
	float yarn_aa = 0.0;
	if (rug > 0.0) {
		vec2 yarn = (local.xz - vec2(0.176, -1.81)) * vec2(21.0, 24.0);
		yarn += 0.045 * sin(yarn.yx * vec2(1.2, 0.9) + vec2(0.3, 2.1));
		float warp = pow(max(0.0, 0.5 + 0.5 * cos(6.2831853 * yarn.x)), 0.65);
		float weft = pow(max(0.0, 0.5 + 0.5 * cos(6.2831853 * yarn.y)), 0.65);
		float over = cos(3.14159265 * yarn.x) * cos(3.14159265 * yarn.y);
		thread = max(warp * (0.77 + 0.23 * over), weft * (0.77 - 0.23 * over));
		yarn_aa = 1.0 - smoothstep(0.20, 0.85, length(fwidth(yarn)));
	}
	float cloth = 0.94 + 0.12 * wash + (grain - 0.5) * 0.13 * fine + 0.035 * weave * weave_aa;
	vec3 dye = COLOR.rgb * mix(wood, cloth, fabric);
	dye *= 1.0 + rug * yarn_aa * (thread - 0.55) * 0.23;
	// Warm light reflected by the linen keeps the shaded pillow legible.
	float pillow = (1.0 - smoothstep(0.36, 0.43, abs(local.x)))
		* smoothstep(-0.94, -0.86, local.z) * (1.0 - smoothstep(-0.36, -0.31, local.z))
		* smoothstep(0.42, 0.47, local.y) * (1.0 - smoothstep(0.57, 0.60, local.y));
	dye *= mix(vec3(1.0), vec3(1.11, 1.04, 0.93), pillow);
	ALBEDO = dye;
	EMISSION = dye * (vec3(0.035, 0.024, 0.012) + pillow * vec3(0.16, 0.105, 0.052));
	float height = mix(0.0010 * stripe + 0.0002 * grain * fine,
		0.0006 * wash + 0.00025 * grain * fine + 0.00012 * weave * weave_aa, fabric);
	height += rug * yarn_aa * thread * 0.0015;
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec3 r1 = cross(dy, NORMAL);
	vec3 r2 = cross(NORMAL, dx);
	float det = dot(dx, r1);
	vec3 grad = sign(det) * (dFdx(height) * r1 + dFdy(height) * r2);
	NORMAL = normalize(abs(det) * NORMAL - grad);
	ROUGHNESS = mix(0.82, 0.96, fabric);
	SPECULAR = mix(0.15, 0.08, fabric);
}
