shader_type sky;
render_mode disable_fog;

// Layers are baked in angle space. The crown keeps its original forest
// lighting as the park's depth grade closes over the path.
uniform sampler2D banks : filter_linear_mipmap, repeat_enable;
uniform float clearing : hint_range(0.,1.) = 1.0;
uniform vec3 woodland = vec3(.72,.80,.73);
uniform float azimuth = .014;

float h(float x){
	return fract(sin(x*7.7131)*3675.84);
}
float rolling(float a,float n){
	float x = a*n;
	float f = fract(x);
	return mix(h(mod(floor(x),n)),h(mod(floor(x)+1.,n)),f*f*(3.-2.*f));
}
float hill(float a){
	return rolling(a,19.)*.52+rolling(a,44.)*.27+rolling(a,93.)*.15+rolling(a,213.)*.06;
}
void sky(){
	vec3 ray = EYEDIR;
	float u=atan(ray.z,ray.x)*.1591549431+azimuth;
	float t=asin(clamp(ray.y,-1.,1.));
	float v=max(t,0.);
	vec3 low=vec3(.934,.832,.845);
	vec3 high=vec3(.096,.255,.515);
	vec3 col=mix(low,vec3(.232,.465,.745),smoothstep(.0,.19,v));
	col=mix(col,high,smoothstep(.09,.64,v));
	float late = max(0., dot(ray,normalize(vec3(-.46,.62,.65))));
	col+=vec3(.43,.22,.082)*pow(late,6.);
	col+=vec3(1.,.83,.62)*pow(late,280.);
	vec3 layer=texture(banks,vec2(u,clamp((t+.06)/1.15,.001,.999))).rgb;
	float direct=smoothstep(.235,.99,layer.g);
	vec3 cloud=mix(vec3(.495,.505,.828),vec3(.932,.782,.884),smoothstep(.04,.68,direct));
	cloud=mix(cloud,vec3(1.06,.966,.931),smoothstep(.55,1.,direct));
	cloud+=vec3(.157,.117,.094)*layer.b;
	col=mix(col,cloud,layer.r*.895*(1.-smoothstep(.78,1.025,v)));
	// Three distant foothills soften the line between sky and treetops.
	float a=fract(u);
	float ridge=.079+.084*hill(a+.3);
	col=mix(col,mix(vec3(.72,.66,1.),vec3(1.04,.82,1.06),smoothstep(.12,.18,ridge)),1.-smoothstep(ridge-.004,ridge+.004,t));
	ridge=.036+.108*hill(a+.051);
	col=mix(col,mix(vec3(.55,.61,.94),vec3(.73,.72,1.08),hill(a+.001)),1.-smoothstep(ridge-.003,ridge+.003,t));
	ridge=.009+.088*hill(a+.64);
	col=mix(col,mix(vec3(.36,.59,.75),vec3(.54,.73,.81),hill(a+.61)),1.-smoothstep(ridge-.002,ridge+.002,t));
	COLOR=mix(woodland,col,clearing);
}
