shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://levels/act_i/layout/first_clover/wood.gdshaderinc"

uniform float cut = 0.0;
uniform float morning = 0.0;
uniform float grain = 1.0;
uniform bool porch = false;
varying vec3 p;

void vertex() {
	p = VERTEX;
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	// Peel the near structure away from the doorway out. Neither glass
	// blending nor a moving body can interfere with the player's movement.
	float seam = abs(p.x) * 0.13 + abs(p.z) * 0.086 + p.y * 0.041;
	if (cut > 0.0 && seam < cut * 1.21) { discard; }
	float side = smoothstep(2.20, 2.38, abs(p.x)) * smoothstep(0.08, 0.27, -p.z);
	float floor_mask = 1.0 - smoothstep(0.045, 0.13, p.y);
	vec2 q = mix(vec2(p.x, p.y), vec2(p.z, p.y), side);
	q = mix(q, vec2(p.x, p.z), floor_mask);
	float board_coord = mix(q.y / 0.23, (q.y + 0.027) / 0.238, floor_mask);
	float board = floor(board_coord);
	float cut_at = 1.30 * sin(-board * 2.23 + 0.47);
	float section = step(cut_at, q.x) * floor_mask;
	float seed = hash2(vec2(board, 4.1 + 7.0 * section));
	float cell = floor((q.x + 2.8 * seed) / 2.8);
	float at = (cell + 0.22 + 0.57 * hash2(vec2(board + 8.0, cell))) * 2.8 - 2.8 * seed;
	vec2 knot_q = vec2((q.x - at) / 0.21, (fract(board_coord) - 0.5) * 7.0);
	float knot = exp(-dot(knot_q, knot_q));
	float drift = tuft(q * vec2(2.2, 3.1) + vec2(seed * 9.0, 1.2));
	float flow = q.y + 0.021 * drift + 0.029 * knot;
	float stripe = tuft(vec2(q.x * 2.3 + seed * 8.0, flow * 35.0));
	float tooth = tuft(vec2(q.x * 11.0, flow * 172.0));
	float fine = 1.0 - smoothstep(0.002, 0.016, length(fwidth(q)));
	float wood = 0.92 + 0.17 * stripe - 0.12 * knot + (tooth - 0.5) * 0.13 * fine;
	// The split hazel on the front is stood on end. Grain runs up its
	// jambs, while the lintel and the floor keep their long horizontal fibres.
	float upright = (porch ? 1.0 : 0.0) * smoothstep(0.82, 1.03, abs(p.x));
	upright *= (1.0 - smoothstep(1.77, 2.10, p.y)) * smoothstep(0.10, 0.29, p.y);
	upright *= 1.0 - smoothstep(0.18, 0.28, abs(p.z - 0.05));
	upright *= smoothstep(1.12, 1.45, COLOR.r / max(COLOR.g, 0.001));
	vec2 v = vec2(p.y, p.x + p.z * 0.62);
	float bend = tuft(v * vec2(2.9, 8.1));
	float vflow = v.y + 0.018 * bend + 0.007 * sin(v.x * 4.7 + v.y * 9.0);
	float vstripe = tuft(vec2(v.x * 2.6, vflow * 36.0));
	float vtooth = tuft(vec2(v.x * 12.0, vflow * 165.0));
	float vwood = 0.92 + 0.20 * vstripe + (vtooth - 0.5) * 0.12 * fine;
	// The posts inside the room are upright lengths too. Their fibres turn
	// with the timber rather than continuing across the adjacent clay panel.
	float post_line = min(abs(p.z + 1.13), abs(p.z + 2.62));
	float side_post = (1.0 - smoothstep(0.065, 0.15, post_line))
		* (1.0 - smoothstep(0.10, 0.22, abs(abs(p.x) - 2.27)));
	float back_post = (1.0 - smoothstep(0.11, 0.24, abs(p.z + 3.82)))
		* (1.0 - smoothstep(0.10, 0.24, abs(abs(p.x) - 2.22)));
	float front_post = (1.0 - smoothstep(0.15, 0.30, abs(p.z + 0.02)))
		* (1.0 - smoothstep(0.13, 0.27, abs(abs(p.x) - 2.39)));
	float stud = (porch ? 0.0 : 1.0) * max(max(side_post, back_post), front_post);
	stud *= smoothstep(0.09, 0.23, p.y) * (1.0 - smoothstep(1.94, 2.19, p.y));
	vec2 sv = vec2(p.y, mix(p.x, p.z, side) + 0.24 * p.x);
	float sflow = sv.y + 0.014 * tuft(sv * vec2(2.6, 7.3)) + 0.006 * sin(5.0 * sv.x + sv.y * 8.0);
	float sstripe = tuft(vec2(sv.x * 2.8, sflow * 37.0));
	float stooth = tuft(vec2(sv.x * 11.0, sflow * 171.0));
	wood = mix(wood, 0.92 + 0.19 * sstripe + (stooth - 0.5) * 0.12 * fine, stud);
	wood = mix(wood, vwood, upright);
	vec3 colour = COLOR.rgb * mix(0.97 + 0.06 * drift, wood, grain);
	// The wall infill is pale clay over a woven frame. The frame and floor
	// retain their lengthwise grain, while the infill has a finer stipple.
	float clay = 1.0 - smoothstep(0.40, 0.86, COLOR.a);
	vec2 plaster_p = vec2(p.x + p.z * 0.81, p.y);
	float wash = tuft(plaster_p * 1.83 + vec2(0.63, 2.1));
	float plaster = 0.61 * tuft(plaster_p * 6.4) + 0.39 * tuft(plaster_p * 23.7);
	float trowel = tuft(vec2(plaster_p.x * 4.9 + plaster_p.y * 2.7, plaster_p.y * 15.3 + wash));
	float fibre = tuft(vec2(plaster_p.x * 49.0 + plaster_p.y * 18.0, plaster_p.y * 121.0));
	float fibre_aa = 1.0 - smoothstep(0.002, 0.012, length(fwidth(plaster_p)));
	float plaster_value = 0.86 + 0.13 * wash + 0.11 * plaster + 0.07 * trowel
		- 0.07 * smoothstep(0.76, 0.93, fibre) * fibre_aa;
	colour = mix(colour, COLOR.rgb * vec3(1.075, 0.99, 0.96) * plaster_value, clay);
	// Warm lamplight washes the clay around the two wall lights. The lower
	// corners retain their cooler colour, like the reflected light on the bed.
	float back = 1.0 - smoothstep(0.12, 0.31, abs(p.z + 4.0));
	float lamp_wash = exp(-length((p.xy - vec2(0.53, 1.90)) * vec2(1.45, 1.24)));
	lamp_wash += 0.64 * exp(-length((p.xy - vec2(1.43, 1.66)) * vec2(2.8, 2.0)));
	float wall_edge = (1.0 - smoothstep(0.22, 0.73, p.y)) * 0.18;
	colour *= mix(vec3(1.0), vec3(1.24, 1.08, 0.91), clay * back * min(1.0, lamp_wash));
	// Warm light returned by the linen and pale bedding opens the clay at the
	// rear of the room. The post joints and the edge beneath the eaves stay deep.
	float bed_bounce = exp(-length((p.xz - vec2(-1.55, -3.45)) * vec2(0.69, 0.81)));
	float desk_bounce = exp(-length((p.xz - vec2(1.55, -3.15)) * vec2(0.91, 0.78)));
	float corner = smoothstep(1.89, 2.37, abs(p.x)) * smoothstep(3.30, 3.95, -p.z);
	float eave = smoothstep(2.02, 2.24, p.y);
	float contact = exp(-abs(p.y - 0.32) * 24.0) + exp(-abs(p.y - 2.17) * 22.0);
	contact += side * (exp(-post_line * 21.0) + exp(-abs(p.z + 3.82) * 21.0));
	colour *= mix(vec3(0.977, 0.986, 1.012), vec3(1.028, 1.007, 0.979), clay * wash);
	colour *= 1.0 - clay * 0.12 * min(contact, 1.0);
	colour *= mix(vec3(1.0), vec3(1.18, 1.095, 1.025), clay * min(1.0, 0.29 + bed_bounce * 0.70 + desk_bounce * 0.46));
	colour *= 1.0 - clay * (0.15 * corner + 0.075 * eave);
	colour *= 1.0 - clay * wall_edge;
	float light = smoothstep(-2.7, 0.7, p.z);
	vec3 room_shade = mix(vec3(0.90, 0.81, 0.74), vec3(1.0), min(1.0, light + 0.42 * morning));
	vec3 clay_shade = mix(vec3(0.98, 0.95, 0.90), vec3(1.0), min(1.0, light + 0.42 * morning));
	colour *= mix(room_shade, clay_shade, clay);
	// Reflected daylight falls through the round window onto the floor.
	vec2 beam = (p.xz - vec2(-0.15, -2.43)) / vec2(0.69, 1.02);
	float window_pool = (1.0 - smoothstep(0.79, 1.12, length(beam))) * floor_mask;
	float leaves = tuft(p.xz * 8.7 + vec2(2.1, 4.9));
	float broken = 0.74 + 0.26 * smoothstep(0.24, 0.65, leaves);
	colour *= 1.0 + 0.72 * morning * window_pool * broken;
	ALBEDO = colour;
	float floor_wood = floor_mask * smoothstep(-0.003, 0.009, p.y) * (1.0 - clay);
	float floor_bounce = exp(-length((p.xz - vec2(0.20, -2.70)) * vec2(0.43, 0.59)));
	EMISSION = colour * (vec3(0.072, 0.049, 0.025) + clay * vec3(0.15, 0.135, 0.105)
		+ floor_wood * (0.5 + 0.5 * floor_bounce) * vec3(0.070, 0.052, 0.033));
	// Shallow grain and trowel marks catch a little light at grazing angles.
	// Screen-space derivatives give the same relief on curved posts and boards.
	float wood_height = mix(stripe * 0.0011 + tooth * 0.00028 * fine,
		sstripe * 0.0011 + stooth * 0.00028 * fine, stud);
	wood_height = mix(wood_height, vstripe * 0.0011 + vtooth * 0.00028 * fine, upright);
	float height = mix(wood_height, plaster * 0.0013 + trowel * 0.0008 + fibre * 0.0003 * fibre_aa, clay);
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	vec3 r1 = cross(dy, NORMAL);
	vec3 r2 = cross(NORMAL, dx);
	float det = dot(dx, r1);
	vec3 grad = sign(det) * (dFdx(height) * r1 + dFdy(height) * r2);
	NORMAL = normalize(abs(det) * NORMAL - grad);
	ROUGHNESS = mix(0.88, 0.98, clay);
	SPECULAR = 0.14;
}
