shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled, shadows_disabled;
#include "res://features/hollow/glen/land/field.gdshaderinc"

// Route-local centre and signed travel axis of the floating leaf or reeds.
uniform vec4 hull = vec4(0.0);
varying vec3 water_at;
varying vec3 across_world;
varying vec3 along_world;

// Intersect the reflected eye ray with small approximations of the *existing*
// trees. Distances use the stream's nearby route-space origin, so the reflection
// stays attached to the bank as the viewer moves. The soft edge also represents
// the finite width of a rippled reflection.
vec2 nearer(vec2 a, vec2 b) {
	return b.y > 0.0 && (a.y <= 0.0 || b.x < a.x) ? b : a;
}

// A tapered branch, with a soft silhouette. The first component is the
// distance along the ray and the second is coverage.
vec2 branch_hit(vec3 o, vec3 d, vec3 a, vec3 b, float ra, float rb) {
	vec3 v = b - a;
	vec3 w = o - a;
	float vd = dot(v, d);
	float wd = dot(w, d);
	float u = clamp((dot(v, w) - vd * wd) / max(dot(v, v) - vd * vd, 0.0001), 0.0, 1.0);
	float t = dot(v * u - w, d);
	vec3 gap = w + d * t - v * u;
	float r = mix(ra, rb, u);
	float cover = (1.0 - smoothstep(0.72, 1.16, dot(gap, gap) / (r * r))) * step(0.02, t);
	return cover > 0.0 ? vec2(t, cover) : vec2(10000.0, 0.0);
}

// A canopy clump. Its ellipsoidal envelope is broken into leaves at the hit
// point below, rather than appearing as a solid ball in the water.
vec2 crown_hit(vec3 o, vec3 d, vec3 centre, vec3 size) {
	vec3 q = (o - centre) / size;
	vec3 v = d / size;
	float a = dot(v, v);
	float t = -dot(q, v) / a;
	vec3 gap = q + v * t;
	float d2 = dot(gap, gap);
	float cover = (1.0 - smoothstep(0.72, 1.18, d2)) * step(0.02, t);
	float entry = t - sqrt(max(0.0, 1.0 - d2) / a);
	return cover > 0.0 ? vec2(entry, cover) : vec2(10000.0, 0.0);
}

vec2 bough_hit(vec3 o, vec3 d, vec3 base, vec3 tip) {
	float j = (tip.y - 6.7) / 0.48;
	vec3 radial = normalize(vec3(tip.x, 0.0, tip.z));
	vec3 elbow = base + tip - radial * 0.65 - vec3(0.0, 0.5, 0.0);
	vec3 start = base + vec3(0.0, 4.5 + 0.45 * j, 0.0);
	return nearer(branch_hit(o, d, start, elbow, 0.34, 0.20),
		branch_hit(o, d, elbow, base + tip, 0.20, 0.035));
}

// The trunk, fork positions and crown heights follow woodland_clearing.gd.
// A coarse bound keeps the detailed tests out of most water fragments.
vec4 tree_mirror(vec3 o, vec3 d, vec3 base, vec2 lean, vec3 a, vec3 b, vec3 c) {
	vec4 miss = vec4(10000.0, 0.0, 10000.0, 0.0);
	vec3 delta = base + vec3(0.0, 4.6, 0.0) - o;
	float along = dot(delta, d);
	if (along < 0.0 || dot(delta, delta) - along * along > 39.0) {
		return miss;
	}
	vec3 middle = base + vec3(lean.x * 0.7, 5.5, lean.y * 0.7);
	vec3 top = base + vec3(lean.x * 1.7, 9.0, lean.y * 1.7);
	vec2 wood = nearer(branch_hit(o, d, base, middle, 1.16, 0.57),
		branch_hit(o, d, middle, top, 0.57, 0.09));
	wood = nearer(wood, bough_hit(o, d, base, a));
	wood = nearer(wood, bough_hit(o, d, base, b));
	wood = nearer(wood, bough_hit(o, d, base, c));
	vec2 leaf = crown_hit(o, d, top + vec3(0.0, 0.16, 0.0), vec3(1.05, 0.54, 1.05));
	leaf = nearer(leaf, crown_hit(o, d, base + vec3(0.2, 7.9, 0.15), vec3(2.05, 0.68, 2.05)));
	leaf = nearer(leaf, crown_hit(o, d, base + a + vec3(0.0, 0.15, 0.0), vec3(1.08, 0.46, 1.08)));
	leaf = nearer(leaf, crown_hit(o, d, base + b + vec3(0.0, 0.15, 0.0), vec3(1.08, 0.46, 1.08)));
	leaf = nearer(leaf, crown_hit(o, d, base + c + vec3(0.0, 0.15, 0.0), vec3(1.08, 0.46, 1.08)));
	return vec4(wood, leaf);
}

vec4 merge_trees(vec4 a, vec4 b) {
	return vec4(nearer(a.xy, b.xy), nearer(a.zw, b.zw));
}

vec4 woodland_mirror(vec3 o, vec3 ray) {
	// Bases and the three most visible forks come from the real trees. The
	// opposite bank is included for views from the other shore and crossings.
	// Subtract (83, 7.5, -36) from the tree bases as well as the water
	// position. The small frame retains the original mobile ripple precision.
	vec4 trees = tree_mirror(o, ray, vec3(20.000, 0.629, -1.200), vec2(0.8576, 0.5143),
		vec3(-2.584, 7.660, 0.228), vec3(-1.128, 8.140, -2.651), vec3(-0.562, 7.180, 2.446));
	trees = merge_trees(trees, tree_mirror(o, ray, vec3(13.000, 0.428, 7.600), vec2(-0.3682, -0.9298),
		vec3(-2.605, 8.620, 0.164), vec3(-1.056, 6.700, -2.668), vec3(-0.621, 8.140, 2.418)));
	trees = merge_trees(trees, tree_mirror(o, ray, vec3(14.000, 0.617, -9.800), vec2(1.0000, 0.0093),
		vec3(-2.375, 8.140, -1.760), vec3(-1.912, 7.660, 1.362), vec3(0.850, 7.180, 2.703)));
	trees = merge_trees(trees, tree_mirror(o, ray, vec3(5.000, 0.719, -10.400), vec2(0.9354, -0.3537),
		vec3(-2.713, 8.140, -0.742), vec3(-1.293, 7.660, 1.970), vec3(-0.127, 8.620, -2.677)));
	trees = merge_trees(trees, tree_mirror(o, ray, vec3(-6.700, 0.665, 9.000), vec2(-0.9998, 0.0179),
		vec3(-2.638, 6.700, 0.047), vec3(-0.928, 7.180, -2.692), vec3(-0.722, 8.620, 2.364)));
	trees = merge_trees(trees, tree_mirror(o, ray, vec3(-10.200, 0.569, -9.500), vec2(0.0489, 0.9988),
		vec3(0.131, 6.700, 2.678), vec3(-2.279, 7.180, 0.866), vec3(2.714, 8.620, 0.737)));
	return trees;
}

// The moss shoulder can hide the more distant boughs. Approximate the
// sculpted bank's inner face, following the same stream centre as reach_map.
vec2 bank_hit(vec3 o, vec3 d) {
	if (abs(d.x) < 0.08) { return vec2(10000.0, 0.0); }
	float side = sign(d.x);
	float t = (side * 1.20 - o.x) / d.x;
	vec3 h = o + d * t;
	float mid = 0.55 * sin((h.z + 2.0) * 0.33);
	float width = 0.82 + 0.08 * sin((h.z - 36.0) * 1.2) + 0.06 * cos((h.z - 36.0) * 0.54);
	t = (mid + side * (width + 0.38) - o.x) / d.x;
	h = o + d * t;
	float water_y = 0.15 - 0.012 * (h.z + 12.0);
	float top = water_y + 0.72 + 0.09 * sin((h.z - 36.0) * 0.7);
	float cover = (1.0 - smoothstep(top - 0.10, top + 0.16, h.y)) * step(0.02, t);
	cover *= step(-11.4, h.z) * step(h.z, 10.5);
	return vec2(t, cover);
}

void vertex() {
	// The forest is >1km from the scene origin. Interpolate a nearby frame
	// so mobile varyings keep the small ripples and stippling continuous.
	water_at = VERTEX - vec3(83.0, 7.5, -36.0);
	across_world = MODEL_MATRIX[0].xyz;
	along_world = MODEL_MATRIX[2].xyz;
}

void fragment() {
	vec2 p = water_at.xz;
	float t = TIME;
	float shore = min(UV.x, UV.y);
	float aa = 1.0 - smoothstep(0.035, 0.18, length(fwidth(p)));
	float deep = smoothstep(0.02, 0.60, shore);
	// Several scales of ripples. Only the wave crests catch the moving light.
	float drift = grain_noise(p * vec2(2.5, 1.6) + vec2(.04, -.16) * t);
	float ripple = grain_noise(p * vec2(5.1, 4.4) + vec2(-.09, -.25) * t + 1.4 * drift);
	float w1 = sin(p.y*6.4 + sin(p.x*5.2) + 3.2*drift - t*1.02);
	float w2 = sin(p.x*13.0 - p.y*2.3 - t*1.32 + 4.2*ripple);
	float w3 = sin(p.x*31.0 + p.y*3.8 + t*1.74 + 5.5*drift + w1) * aa;
	vec3 up = normalize(cross(along_world, across_world));
	vec3 world_n = normalize(up + across_world * (0.045*w1 + 0.034*w2 + 0.010*w3)
		+ along_world * (0.012 + 0.036*w1 - 0.023*w2));
	vec3 n = normalize(mat3(VIEW_MATRIX) * world_n);
	NORMAL = n;
	vec3 ray = normalize(mat3(INV_VIEW_MATRIX) * reflect(-VIEW, n));
	float fresnel = pow(1.0 - clamp(dot(n, VIEW), 0.0, 1.0), 3.0);

	// Bands of clear sky, fine branches and moss on the opposite bank.
	vec2 sky = ray.xz / max(ray.y + .40, .25) + .13*p;
	float leaves = grain_noise(sky*3.65 + vec2(1.6, 4.3));
	float tips = grain_noise(sky*10.1 + vec2(5.2, .7));
	float gap = smoothstep(.41, .72, .67*leaves + .33*tips);
	vec3 reflection = mix(vec3(.018,.064,.048), vec3(.207,.368,.387), gap);
	// Transform the reflected world ray into the same local frame used by the
	// stream mesh. No screen texture or additional render pass is needed.
	vec3 local_ray = normalize(vec3(dot(ray, normalize(across_world)), dot(ray, up),
		dot(ray, normalize(along_world))));
	vec3 origin = water_at;
	if (local_ray.y > 0.015) {
		vec4 wood = woodland_mirror(origin, local_ray);
		vec2 bank = bank_hit(origin, local_ray);
		if (bank.y > 0.0) {
			vec3 hit = origin + local_ray * bank.x;
			float water_y = 0.15 - 0.012 * (hit.z + 12.0);
			float height = clamp((hit.y - water_y) / 0.72, 0.0, 1.0);
			float moss = grain_noise(hit.xz * 3.7 + hit.y * vec2(1.2, 0.8));
			vec3 bank_colour = mix(vec3(0.080, 0.057, 0.025), vec3(0.16, 0.22, 0.043),
				smoothstep(0.08, 0.78, height));
			reflection = mix(reflection, bank_colour * (0.78 + 0.40 * moss), bank.y);
		}
		float wood_cover = wood.y * (bank.x < wood.x ? 1.0 - bank.y : 1.0);
		float leaf_cover = wood.w * (bank.x < wood.z ? 1.0 - bank.y : 1.0);
		if (wood.x < 9999.0 && wood.y > 0.0) {
			vec3 hit = origin + local_ray * wood.x;
			float bark = grain_noise(hit.xz * 5.0 + hit.y * vec2(0.42, 0.72));
			vec3 bark_colour = mix(vec3(0.053, 0.033, 0.017), vec3(0.19, 0.10, 0.041), bark);
			reflection = mix(reflection, bark_colour, wood_cover);
		}
		if (wood.z < 9999.0 && wood.w > 0.0) {
			vec3 hit = origin + local_ray * wood.z;
			float sprays = grain_noise(hit.xz * 2.65 + hit.y * vec2(0.79, -0.54));
			float leaflets = grain_noise(hit.xz * 7.4 + hit.y * vec2(-1.15, 0.63));
			float detail = 0.72 * sprays + 0.28 * leaflets;
			float cover = leaf_cover * mix(0.18, 1.0, smoothstep(0.28, 0.52, detail));
			// Keep a near branch visible through gaps in a more distant crown.
			if (wood.y > 0.0 && wood.x < wood.z) { cover *= 1.0 - wood_cover; }
			vec3 gold_leaf = mix(vec3(0.035, 0.092, 0.017), vec3(0.31, 0.37, 0.052),
				smoothstep(0.25, 0.80, detail));
			vec3 hit_light = hit * vec3(0.86, 1.0, 0.73) + vec3(2.85, 1.0, 4.26);
			gold_leaf = mix(gold_leaf, in_canopy(gold_leaf, hit_light), 0.55);
			reflection = mix(reflection, gold_leaf, cover);
		}
	}
	float grit = grain_noise(p*vec2(16.0,11.0) + .19*vec2(w1, w2));
	vec3 shallows = mix(vec3(.054,.073,.029),vec3(.17,.157,.067),.45*grit+.55*ripple);
	vec3 current = mix(vec3(.011,.068,.061),vec3(.036,.151,.140), drift);
	vec3 water = mix(shallows, current, deep);
	water = mix(water, reflection, .15 + .09*deep + .42*fresnel);

	// Patches of bent sunlight, a thread where the water meets the mud and
	// pinpricks on the higher facets. No texture scrolling over the bank.
	float arc = abs(.52*w1 + .32*w2 + .24*w3 - .16);
	float pools = (1.0-smoothstep(.006,.095,arc)) * smoothstep(.36,.84,ripple)*aa;
	float shore_line = abs(shore - .036 - .024*w2 - .011*w3);
	float lap = (1.0-smoothstep(.003,.022,shore_line)) * smoothstep(.30,.67,ripple) * aa;
	float glint = smoothstep(.61,.95,.49*w2 + .30*w3 + .21*w1) * smoothstep(.27,.81,tips) * aa;
	water += vec3(.041,.055,.035)*pools + vec3(.23,.27,.19)*lap + vec3(.25,.30,.23)*glint;
	water *= .62 + .38*smoothstep(-.026,.11,shore);
	float crossing = max(1.0 - smoothstep(.44, 1.25, abs(p.y + 1.32)),
		1.0 - smoothstep(.36,.96, abs(p.y - 6.28)));

	// Broad, feathered absorption beneath the load, and a moving pale rim.
	float width = length(hull.zw);
	vec2 axis = hull.zw / max(.01,width);
	vec2 offset = p - (hull.xy - vec2(83.0,-36.0));
	vec2 uv = vec2(dot(offset,vec2(axis.y,-axis.x))/max(.01,width), dot(offset,axis)/.81);
	float corner = smoothstep(.385,.44,width);
	float rim = mix(length(uv), length(max(abs(uv)-vec2(.77,.81),vec2(0.0)))+.20,corner);
	float contact = (1.0-smoothstep(.78,1.38,rim)) * step(.01,width);
	water *= (1.0 - .33*crossing) * (1.0 - .58*contact);
	float curl = (1.0 - smoothstep(.006,.041,abs(rim-1.08-.023*w2))) * step(.01,width);
	water += vec3(.082,.115,.092)*curl*aa*(.17+.83*ripple);
	// The world's 1.3 km offset amplifies round-off in the small dapple.
	// Use one continuous canopy tile in bank space for the whole stream.
	vec3 light_at = water_at * vec3(.86, 1.0, .73) + vec3(2.85, 1.0, 4.26);
	ALBEDO = mix(water, in_canopy(water,light_at), .64);
	EMISSION = water * .022;
	ROUGHNESS = .62;
	SPECULAR = .0;
}
