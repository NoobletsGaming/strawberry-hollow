shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, depth_draw_never, blend_add;

uniform float beat = 0.;
varying vec4 gleam;
varying float star;
varying float angle;

void vertex() {
	// A coil gathers in the moss, rises as far as her fringe and
	// unravels into wind-borne pollen. Every speck has a fixed birth time.
	float id = UV2.x;
	float gold = UV2.y;
	float z = COLOR.b;
	float pink = COLOR.r;
	float hush = smoothstep(1.10,2.06,beat);
	float release = smoothstep(.095,.443,beat);
	float curl = smoothstep(.12,1.,beat);
	float linger = smoothstep(.0,.41,beat-.529*id) * (1.-smoothstep(1.06,1.98,beat+.25*z));
	float lift = clamp((beat*.97-id*.553)*1.311,0.,1.);
	float gap = .069+.035*gold+(.25+.18*z)*release+.245*hush;
	float a = 1.57*floor(gold*4.) + lift*7.62 + .65*id + .57*sin(id*8.61+curl*4.);
	angle = a;
	vec3 p = vec3(cos(a)*gap,(1.48*lift-.55*release)+(.19*id-.102*gold)*release,sin(a)*gap);
	p.xz += (vec2(gold,pink)-.5)*hush;
	p.y += .052+sin(13.*id+beat*7.)*.046*release-1.33*hush*(.76+.55*id);
	float twinkle = pow(.5+.5*sin(beat*(7.2+23.*gold)+id*25.),5.);
	float r = (.018+.034*z*z+.012*twinkle)*mix(.46,1.,release);
	float size = length(MODEL_MATRIX[0].xyz);
	vec3 eye = (MODELVIEW_MATRIX * vec4(p,1.)).xyz;
	eye.xy += (UV*2.-1.)*r*size;
	POSITION = PROJECTION_MATRIX * vec4(eye,1.);
	vec3 fire = mix(vec3(1.,.55,.132),vec3(.96,.235,.145),smoothstep(.63,.99,pink));
	star = step(.811,id)*twinkle;
	gleam = vec4(fire,linger*(.51+twinkle*.84));
}

void fragment() {
	vec2 xy = UV*2.-1.;
	float q = dot(xy,xy);
	float d = sqrt(q);
	float soft = (1.-smoothstep(.0,1.,d));
	float core = exp(-70.*q) + .13*soft*soft;
	vec2 p = abs(mat2(vec2(cos(angle),sin(angle)),vec2(-sin(angle),cos(angle)))*xy);
	float sparkle = star*exp(-69.*min(p.x,p.y))*soft;
	ALBEDO = gleam.rgb*(core+sparkle)+vec3(.57,.76,.61)*exp(-172.*q);
	ALPHA = gleam.a;
}
