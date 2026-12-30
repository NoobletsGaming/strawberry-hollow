// The slope and the miniature woodland meet at x=-.039 in the same
// metre-space. Sample the same moss, loam and flecks on both sides.
float bank_hash(vec2 bank_uv) {
	vec3 v = fract(bank_uv.xyx * vec3(.1031, .1030, .0973));
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}

float bank_noise(vec2 bank_uv) {
	vec2 a = floor(bank_uv);
	vec2 f = fract(bank_uv);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(bank_hash(a), bank_hash(a + vec2(1.,0.)), f.x),
		mix(bank_hash(a + vec2(0.,1.)), bank_hash(a + vec2(1.)), f.x), f.y);
}

vec3 bank_soil(vec2 bank_uv) {
	float footprint = max(length(dFdx(bank_uv)), length(dFdy(bank_uv)));
	float broad = bank_noise(bank_uv * vec2(2.55, 3.53));
	float mid = bank_noise(bank_uv * 17. + 2.36 * broad);
	float grain = bank_noise(bank_uv * 108. + 2.31 * mid) - .5;
	grain *= 1. - smoothstep(.004, .016, footprint);
	float clay = clamp(.49 * broad + .36 * mid + .15 * (.5 + grain), 0., 1.);
	vec3 loam = mix(vec3(.090,.045,.025), vec3(.33,.186,.088), clay);
	vec3 cushion = mix(vec3(.037,.066,.013), vec3(.162,.234,.049), clay);
	// Islands of moss on the skid. Broken margins leave fine patches of
	// loose earth around the landing where the two surfaces overlap.
	float breaks = .69 * (broad - .5) + .29 * (mid - .5) + .15 * grain;
	float fringe = smoothstep(.16, .83, abs(bank_uv.y) + breaks);
	float bed = smoothstep(-1.08, -.084, bank_uv.x + .83 * breaks);
	float islands = smoothstep(.108, .31, breaks + .11 * fringe);
	float cover = max(.91 * bed, .85 * islands + .09 * fringe);
	float grit = 1. + grain * (.29 + .18 * cover) + .19 * smoothstep(.30, .46, grain);
	return mix(loam, cushion, cover) * grit;
}

// Both the sloping bank and the flat woodland skin use this patch at their
// intersection. q is the shared BankSlope/MiniatureRoute local position in
// metres, before their common 20x transform. The surfaces cross at x=-.039.
float bank_join_weight(vec2 q) {
	float drift = .016 * (bank_noise(q * 32. + vec2(14.2, 2.1)) - .5);
	float uphill = smoothstep(-.22, -.051, q.x + drift);
	float downhill = 1. - smoothstep(-.024, .052, q.x + drift);
	float side = 1. - smoothstep(1.10, 1.52, abs(q.y + .29) + drift);
	return uphill * downhill * side;
}

vec3 bank_join_turf(vec2 q) {
	// Limit the smallest fibres at a distance so the shared pigment stays quiet
	// as the camera moves across the join.
	float footprint = max(length(dFdx(q)), length(dFdy(q)));
	float broad = bank_noise(q * vec2(17., 23.) + vec2(4.4, 8.2));
	float grain = mix(.5, bank_noise(q * 103. + 2. * broad),
		1. - smoothstep(.003, .016, footprint));
	float fibre = mix(.5, bank_noise(q * 418. + 1.2 * grain),
		1. - smoothstep(.0007, .0035, footprint));
	float close_fibres = 1. - smoothstep(.00037,.0016,footprint);
	float tufts = mix(.5, bank_noise(q * vec2(1262., 874.) + 2.24*fibre), close_fibres);
	float gold = smoothstep(.66,.91,tufts + .32*(fibre-.5));
	float nap = .4 * broad + .27 * grain + .23 * fibre + .1*tufts;
	float dry = smoothstep(.51,.75,.66*(1.-broad)+.21*grain+.13*fibre);
	float wool = smoothstep(.21,.78,nap);
	vec3 turf = mix(vec3(.028,.052,.009),vec3(.193,.246,.039),wool);
	turf = mix(turf,vec3(.22,.106,.039)*(.51+.83*grain),dry*.66);
	return turf * (.54 + .41*fibre + .16*grain + .36*tufts) + vec3(.033,.026,.007)*gold;
}
