shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// One finish for the golden hairs, coffee-coloured eyes and the lacquer
// across the back. The curved marks follow the shape of the abdomen.
// The last two face shapes share one material and the ordinary head
// draw. The hinge sits inside the cheek, back from the two feelers.
instance uniform vec4 taste_pose = vec4(1.0,0.0,0.0,0.0);
varying vec3 point;
varying vec3 pigment;
varying float layer;

void vertex() {
	if (UV.y < -1.5) {
		mat2 hinge = mat2(taste_pose.xy, vec2(-taste_pose.y,taste_pose.x));
		float reach = length(taste_pose.xy);
		VERTEX = vec3(VERTEX.x * reach, hinge * VERTEX.yz + taste_pose.zw);
		NORMAL = vec3(NORMAL.x, hinge * NORMAL.yz / max(reach,0.01));
	}
	point = VERTEX;
	pigment = COLOR.rgb;
	layer = UV.x;
}

float pollen(vec2 uv) {
	vec3 p = fract(vec3(uv.xyx) * vec3(.1133,.1531,.1037));
	p += dot(p, p.zxy + 13.34);
	return fract((p.x+p.z)*p.y);
}

void fragment() {
	vec3 n = normalize(NORMAL);
	float edge = 1.0 - clamp(dot(VIEW,n), 0.0, 1.0);
	float rim = edge*edge;
	float pixel = max(length(dFdx(point)),length(dFdy(point)));
	float close = 1.0 - smoothstep(.00022,.003,pixel);
	float grit = 0.0;
	if (close>.01) {
		vec2 grain = vec2(point.x - point.z*.25,point.y + point.z*.46);
		grit = (pollen(floor(grain*525.0))-.5)*close;
	}
	vec3 c = pigment;
	vec3 sheen = vec3(.0);
	float rough = .72;
	float spec = .17;
	if (layer > 2.5) {
		// The domed eye catches one broad patch of sky. Two smaller
		// glints are part of the reflection, never light sources.
		float high = smoothstep(-.68,.58,n.y);
		vec3 source = normalize(vec3(-.35,.41,.84));
		float pin = pow(max(0.,dot(source,n)),52.);
		float second = pow(max(0.,dot(normalize(vec3(.36,.13,.93)),n)),92.);
		c *= .95 - .49*high;
		sheen = vec3(.014,.024,.037)*high + vec3(.036,.021,.007)*(1.-high)
			+ vec3(.86,.94,.96)*(pin*.86+second*.32) + vec3(.044,.059,.059)*rim;
		rough = .30;
		spec = .42;
	} else if (layer > 1.5) {
		float side = clamp(abs(point.x)*22.,.0,1.);
		float lengthwise = (point.z-.030)*8.0;
		// The yellow bands bend around the sides. Thin sections merge
		// into one amber note when the whole visitor is a few pixels wide.
		float phase = lengthwise*3.05 - .15*side + .032;
		float mark = cos(6.2831853*phase);
		float band = smoothstep(-.42,.29,mark);
		float shade = 1.-smoothstep(.84,1.0,lengthwise);
		float amber = mix(.56,band,1.-smoothstep(.009,.026,pixel))*shade;
		c = mix(vec3(.060,.025,.012), c, amber);
		c += vec3(.080,.034,.004)*rim;
		rough = .53;
		spec = .28;
	} else if (layer > .5) {
		float nap = (.23 + .28*grit)*rim;
		c *= 1.+.16*grit;
		sheen = vec3(.79,.43,.093)*nap;
	}
	ALBEDO = c;
	ROUGHNESS = rough;
	SPECULAR = spec;
	BACKLIGHT = c * vec3(.30,.27,.18);
	EMISSION = c*.087 + sheen;
}
