// Rounded gravel belongs to the floor, so a moving eye sees the bottom
// through the ripples. The warm colours below are in linear space.
// Only four neighbouring cells can reach the shaded point. The jitter
// plus each stone's longest radius is smaller than one cell.
vec3 creek_floor(vec2 point, float coverage) {
	vec2 grid = mat2(vec2(0.94868,0.31623),vec2(-0.31623,0.94868))*point;
	// Silt settles in sheltered bands. Warp the bed without moving it
	// under the boat and leave occasional gaps between the larger stones.
	float silt = grain_noise(grid*vec2(6.8,3.2)-1.04);
	// Coarser and finer fans settle along the two turns. Vary the
	// displacement, not the cell count, so nothing stretches at a boundary.
	float fan = grain_noise(grid*vec2(4.2,2.1)+vec2(1.4,-3.6));
	grid *= vec2(17.6,22.9);
	grid += vec2(.65*grain_noise(grid*.44),.64*grain_noise(grid*.33+3.0));
	grid += (silt-.5)*vec2(1.36,-.46);
	vec2 tile = floor(grid);
	vec2 f = fract(grid);
	float nearest = 3.0;
	vec2 arch = vec2(0.0);
	float seed = 0.0;
	float stone_hue = 0.0;
	float lichen = 0.0;
	for (int i=0; i<4; i++) {
		vec2 index = vec2(float(i%2),float(i/2));
		vec2 q = tile+index;
		float s = grain_hash(q+vec2(1.7,-0.8));
		float u = grain_hash(q+vec2(-16.4,2.3));
		float v = grain_hash(q+vec2(2.4,19.8));
		vec2 delta = f-index-0.58*(vec2(u,v)-0.5);
		// Vary the axis in every pocket. Fallen gravel has a longer face
		// along the current, interrupted here and there by a round seed.
		vec2 axis = normalize(vec2(1.0-2.0*u,0.095+v));
		vec2 lens = vec2(dot(delta,axis),dot(delta,vec2(-axis.y,axis.x)));
		// Radius .62 plus the asymmetric rim and .29 jitter is under one.
		float scale = (.48+.76*s)*(.65+.35*smoothstep(.19,.68,silt));
		lens /= vec2(.499,.29+.197*v)*scale;
		float rim = dot(lens,lens);
		// Break the egg-shaped profiles with worn, flatter shoulders.
		vec2 contour = min(abs(lens),vec2(1.0));
		float slab = dot(contour*contour,contour*contour);
		rim = mix(rim,max(.5*rim,slab),.21*u);
		rim *= 1.0 + clamp(.18*lens.x*lens.y+.10*lens.x*contour.y+.067*lens.y,-.137,.23);
		if (rim<nearest) {
			nearest = rim;
			arch = delta;
			seed = s;
			stone_hue = u;
			lichen = grain_hash(q+3.2);
		}
	}
	float aa = min(0.49,max(0.015,0.77*length(fwidth(grid))));
	float dome = sqrt(max(.0,1.-nearest));
	float towards = clamp(dot(arch,vec2(-0.56,1.3)), -0.55,0.55);
	float crown = smoothstep(.49,.94,dome-.29*towards);
	float light = clamp(.25+.68*dome+.64*towards+.18*crown,.15,1.31);
	vec3 pebble = mix(vec3(0.062,0.104,0.191),vec3(0.356,0.164,0.082),smoothstep(0.18,0.76,stone_hue));
	pebble = mix(pebble,vec3(0.513,0.324,0.122),smoothstep(0.71,0.96,seed));
	pebble = mix(pebble,vec3(0.094,0.201,0.105),.67*smoothstep(.75,.83,lichen));
	pebble *= light*(0.68+0.52*seed);
	pebble += vec3(.10,.07,.047)*crown*smoothstep(.42,.91,lichen);
	float facet = 1.0-smoothstep(0.71-aa,1.02+aa,nearest);
	// Fines cover the lower pieces and gather under the ledge. Leave
	// patches of quiet sand between the occasional larger stones.
	float raised = smoothstep(.32,.66,.59*fan+.28*silt+.24*seed);
	facet *= .26+.74*raised;
	float sand_grit = grain_noise(grid*1.9);
	float fleck = smoothstep(.72,.93,sand_grit)*coverage;
	// Warmer fines in the shallow scoops and a cooler receding channel.
	vec3 sand = mix(vec3(.041,.072,.080),vec3(.192,.164,.095),sand_grit);
	sand *= .67+.38*silt+.35*fan;
	sand += vec3(.083,.045,.013)*(1.-smoothstep(.27,.7,silt));
	sand += vec3(.154,.123,.079)*fleck;
	sand *= 1.0 - .34*(1.0-smoothstep(.8,1.65,nearest))*(1.0-facet)*raised;
	pebble *= .83+.37*sand_grit;
	return mix(vec3(0.19,0.17,0.13),mix(sand,pebble,facet),coverage);
}

// Short, spatially scattered catchlights from the narrow break between
// the canopies. Integrated falloff leaves the thin points steady in motion.
float catch_light(vec2 p, float movement, vec2 grad, float glare, float view_gate) {
	vec2 wave = mat2(vec2(0.984,0.179),vec2(-0.179,0.984))*p;
	vec2 g = wave*vec2(13.2,30.8);
	g += 0.67*vec2(grain_noise(g*.44),grain_noise(g*.53+2.3));
	vec2 tile = floor(g);
	float random = grain_hash(tile+vec2(13.2,-22.3));
	float pulse = 0.5+0.5*sin(movement*(1.75+1.4*random)+6.28*grain_hash(tile));
	vec2 xy = fract(g)-0.5+vec2(sin(random*47.0),cos(random*39.0))*0.18;
	xy.x += clamp(grad.x,-0.06,0.06);
	float pix = min(0.64,0.29*length(fwidth(g)));
	float flare = -0.82+1.61*grain_hash(tile+vec2(73.53,2.48));
	float r = length(vec2(xy.x + flare*xy.y,xy.y)*(vec2(0.72,1.19)+vec2(0.42,-0.14)*random));
	float size = .061+.12*random;
	float glint = 1.0-smoothstep(max(0.0,size*0.20-pix),size+pix,r);
	float bloom = 1.0-smoothstep(0.005,0.35+0.4*pix,r);
	float high = pow(glare,2.1);
	return (glint*size/(size+pix)+0.11*bloom)*smoothstep(0.56,0.94,pulse)
			*smoothstep(0.22,0.88,random)*high*view_gate;
}
