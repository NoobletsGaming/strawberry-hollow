shader_type spatial;
render_mode cull_front, unshaded, shadows_disabled, fog_disabled;

uniform sampler2D cumulus : filter_linear_mipmap, repeat_enable;
uniform vec3 cover = vec3(.094,.0,.0);
uniform vec3 sweep = vec3(1.,0.,.0);
uniform vec3 sunlight = vec3(-.55,.7,.48);

float star(vec2 q) {
	vec2 p=fract(q)-.5;
	float h=fract(sin(dot(floor(q),vec2(7.263,37.731)))*2284.701);
	return smoothstep(.888,.99,h)*(1.-smoothstep(.013,.13,length(p)));
}
void fragment() {
	vec3 ray=normalize(mat3(INV_VIEW_MATRIX)*-VIEW);
	float t=asin(clamp(ray.y,-1.,1.));
	vec2 xy=vec2(atan(ray.z,ray.x)*.1591549431+.014,clamp((t+.06)/1.15,.001,.999));
	float high=smoothstep(.09,.95,t);
	float lit=max(.0,dot(ray,sunlight));
	vec3 air=mix(vec3(.081,.111,.21),vec3(.0078,.017,.077),high);
	vec2 field=vec2(xy.x,t)*vec2(294.,57.);
	float dust=(star(field)+.61*star(field*vec2(1.721,1.57)+12.)) * smoothstep(.04,.22,t);
	air+=vec3(.87,.935,1.04)*dust;
	vec3 sunset=mix(vec3(.97,.458,.288),vec3(.26,.276,.528),smoothstep(.03,.75,t));
	sunset+=vec3(.6,.21,.075)*pow(lit,5.);
	vec3 noon=mix(vec3(.78,.861,.668),vec3(.142,.44,.89),smoothstep(.0,.73,t));
	noon=mix(noon,vec3(.111,.271,.72),high);
	air=mix(air,noon,sweep.x);
	air=mix(air,sunset,sweep.y);
	air+=vec3(.78,.547,.225)*sweep.z*pow(lit,4.);
	vec3 layer=texture(cumulus,xy).rgb;
	// The sun and the holes between clouds lose contrast together. Keep
	// cloud edges over the horizon and the zenith free of hard seams.
	float rain=clamp(cover.x*.70+cover.z*.30,0.,1.);
	float pall=rain*smoothstep(.055,.27,t)*(1.-smoothstep(.74,1.19,t));
	layer.r=mix(layer.r,1.,pall*.61);
	air=mix(air,mix(vec3(.038,.060,.138),vec3(.53,.675,.736),sweep.x),.49*rain);
	air=mix(air,vec3(.94,.842,.734),cover.y*(1.-smoothstep(.0,.56,t))*.43*sweep.x);
	vec3 shadow=mix(vec3(.061,.075,.157),vec3(.58,.711,.802),sweep.x);
	shadow=mix(shadow,vec3(.484,.305,.414),sweep.y);
	vec3 light=mix(vec3(.132,.166,.32),vec3(1.066,1.01,.922),sweep.x);
	light=mix(light,vec3(1.104,.644,.392),sweep.y);
	vec3 cloud=mix(shadow,light,smoothstep(.18,.84,layer.g));
	cloud+=.21*layer.b*light;
	air=mix(air,cloud,layer.r*.84*(1.-smoothstep(.78,1.05,t)));
	air+=vec3(1.12,.76,.36)*pow(lit,32.)*(sweep.x+sweep.y);
	air+=vec3(1.8,1.22,.77)*pow(lit,698.)*(sweep.x+sweep.y);
	air=mix(air,shadow,.28*rain);
	vec3 low=mix(vec3(.027,.041,.08),vec3(.115,.225,.188),sweep.x);
	ALBEDO=mix(low,air,smoothstep(-.09,.195,t));
}
