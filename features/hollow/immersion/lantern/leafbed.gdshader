shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform float wet = 0.0;
uniform float edge_frost = 0.0;
uniform float sunshine = 1.0;
uniform vec3 visitor = vec3(0.0);
uniform float glow = 0.0;
varying vec3 leaf_point;

float leaf_hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float leaf_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.0 - 2.0*f);
	return mix(mix(leaf_hash(i), leaf_hash(i + vec2(1.0, 0.0)), f.x),
		mix(leaf_hash(i + vec2(0.0, 1.0)), leaf_hash(i + vec2(1.0)), f.x), f.y);
}

// A soft midrib with fine, curving side veins. Filter by the area each
// pixel covers so the veins disappear gradually on the walk home.
vec2 branchwork(vec2 uv, vec2 span) {
	float side = abs(uv.y);
	float taper = 1.0 - smoothstep(0.35, 0.94, uv.x);
	float width = mix(0.005, 0.019, taper);
	float radius = max(width, span.y*0.85);
	float stem = (1.0-smoothstep(0.0,radius,side))*min(1.0,width/radius);
	float indent = (1.0-smoothstep(0.0,radius,abs(uv.y+width)))*min(1.0,width/radius);
	float sweep = uv.x - (0.32*side-0.11*side*side) + 0.034*uv.y;
	float row = floor((sweep-0.15)*5.56+0.5);
	float centre = 0.15+row*0.18 + (row-1.8)*side*0.014;
	float crosswise = abs(sweep-centre);
	float gate = smoothstep(0.095,0.16,sweep)*(1.0-smoothstep(0.68,0.79,sweep));
	float breadth = mix(0.003,0.007,taper)*(1.0-0.4*side);
	float cover = max(breadth,0.83*span.x+0.23*span.y);
	float vein = (1.0-smoothstep(0.0,cover,crosswise))*min(1.0,breadth/cover);
	// The small terminal fork starts about one third of the way out.
	float fork = abs(sweep-centre - (side-0.33)*0.16);
	float lace = (1.0-smoothstep(0.0,cover,fork))*min(1.0,0.60*breadth/cover);
	float branch = max(vein,lace*smoothstep(0.31,0.37,side))*gate*(1.0-smoothstep(0.39,0.88,side));
	return vec2(max(stem*taper,branch*0.76),indent*taper);
}

void vertex() {
	leaf_point = VERTEX;
}

void fragment() {
	// Vertex pigment is authored in sRGB, with a quiet, warm green underside.
	vec3 pigment = mix(COLOR.rgb / 12.92, pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)),
		step(vec3(0.04045), COLOR.rgb));
	vec2 p = vec2(leaf_point.x + 0.38*leaf_point.y, leaf_point.z + 0.71*leaf_point.y);
	float footprint = max(length(dFdx(p)), length(dFdy(p)));
	float broad = 1.0 - smoothstep(0.012, 0.040, footprint);
	float fine = 1.0 - smoothstep(0.0019, 0.0076, footprint);
	float mottle = 0.0;
	if (broad > 0.001) { mottle += (leaf_noise(p*24.0) - 0.5)*0.10*broad; }
	if (fine > 0.001) { mottle += (leaf_noise(p*135.0) - 0.5)*0.09*fine; }
	// Follow the midrib out to the thinner, curled lip. Use the same
	// material on the folded edge and the back to keep the rim continuous.
	float sheet = step(0.0, UV.x);
	float near_edge = min(1.0-UV.x, (1.0-abs(UV.y))*0.58);
	float bevel = (1.0-smoothstep(0.0, 0.225, near_edge))*smoothstep(0.01, 0.24, UV.x);
	float heart = sheet * (1.0-smoothstep(0.0, 0.31, abs(UV.y))) * (1.0-UV.x);
	vec2 span = fwidth(UV);
	vec2 veins = vec2(0.0);
	float velvet = 0.0;
	if (sheet > 0.5 && broad > 0.001) {
		veins = branchwork(UV,span)*broad;
	}
	if (sheet > 0.5 && fine > 0.001) {
		vec2 comb = vec2(UV.x * 32.0, (abs(UV.y) - 1.56*UV.x + 0.17*UV.y*UV.y) * 78.0);
		velvet = (leaf_noise(comb+vec2(mottle*2.0))-0.5) * fine;
	}
	pigment *= vec3(1.0, 1.0, 1.0) - vec3(0.30, 0.21, 0.10)*heart;
	pigment *= mix(vec3(1.0), vec3(1.13, 1.026, 0.88), bevel);
	pigment *= 1.0-0.12*veins.y;
	pigment += vec3(0.068,0.066,0.008)*veins.x;
	vec3 delta = leaf_point - visitor;
	float spill = glow*exp(-50.0*dot(delta, delta));
	float grazing = 1.0-clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fine_edge = bevel*bevel;
	float through = sunshine * (0.091*bevel + fine_edge*(0.118+1.17*grazing*grazing));
	// Soft shade where the three petioles meet. Keep the fold cool even
	// on hazy mornings, with a golden highlight only on the turning lip.
	pigment *= mix(vec3(0.55,0.66,0.65), vec3(1.0), smoothstep(0.0,0.42, UV.x)*sheet+(1.0-sheet));
	// The silvering follows the turned lip, thins in the sun and picks
	// out the last branches of a vein. Follow the blade in local space.
	// Use its existing two scales of grain to keep the crystals quiet at
	// gameplay distance. The vein, stem and touch points stay intact.
	float crystal = 0.0;
	if (edge_frost>0.0 && sheet>0.0) {
		float shelter = 0.50 + 0.50*smoothstep(-0.33,0.29,-leaf_point.x-0.19*leaf_point.z);
		float cold = edge_frost * shelter;
		// Fine crystals retreat before the broad milky light at a distance.
		// Both textures and their footprints are already used by the leaf.
		float lace = 0.50*mottle+0.020*velvet;
		float band = max(0.004,0.013+0.060*cold+lace);
		float reach = 0.034+0.82*max(span.x,span.y*0.58);
		float rim_frost = (1.0-smoothstep(band-reach,band+reach,near_edge));
		float hairs = smoothstep(0.10,0.74,bevel) * veins.x;
		float clear = smoothstep(0.06,0.33,UV.x);
		float flank = 0.18*bevel*bevel;
		crystal = cold*(0.80*rim_frost + 0.48*hairs + flank)*clear;
		crystal = clamp(crystal,0.0,0.79)*(1.0-0.86*wet);
		pigment = mix(pigment,vec3(0.46,0.57,0.63),0.61*crystal);
		through *= 1.0-0.68*crystal;
	}
	ALBEDO = pigment*(1.0 + 1.33*mottle + 0.062*velvet) + vec3(0.14, 0.075, 0.018)*spill;
	ROUGHNESS = mix(0.69, 0.49, wet) + 0.12*velvet - 0.085*crystal;
	SPECULAR = mix(0.15, 0.29, wet) + 0.16*crystal;
	BACKLIGHT = pigment * (vec3(0.38, 0.43, 0.16) + bevel*vec3(0.62, 0.41, 0.04));
	EMISSION = vec3(1.0, 0.56, 0.12)*spill*0.41 + 0.04*pigment
		+ vec3(0.49, 0.213, 0.008)*through*(1.0-0.37*wet);
	RIM = 0.09;
	RIM_TINT = 0.92;
}
