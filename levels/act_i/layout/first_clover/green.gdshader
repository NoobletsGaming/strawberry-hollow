shader_type spatial;
render_mode cull_disabled, diffuse_burley;
#include "res://levels/act_i/layout/first_clover/wood.gdshaderinc"
uniform vec3 origin;
uniform float cm = 100.0;
varying vec3 pos;
varying float kind;

void vertex() {
	kind = UV2.x;
	vec3 p = ((MODEL_MATRIX * vec4(VERTEX,1.0)).xyz - origin) * cm;
	pos = p;
	float flex = UV2.y;
	if (abs(kind-5.5) < .1) {
		// One rooted pivot per flower family. Rotate the heads, anthers and
		// stems together, even when the foot passes between two petals.
		vec3 root = ((MODEL_MATRIX*vec4(UV.x*.01,0.,UV.y*.01,1.)).xyz-origin)*cm;
		vec3 stem = p-root;
		vec2 away = root.xz-foot.xz;
		float pressure = 1.-smoothstep(.4,3.9,length(away));
		float wind = sin(dot(root.xz,vec2(.16,.09))-TIME*1.85);
		vec2 lean = away/max(.94,length(away))*.71*pressure + vec2(.054,.027)*wind;
		float angle = length(lean);
		vec3 axis = vec3(lean.y,0.,-lean.x)/max(.00001,angle);
		vec3 turn = stem*cos(angle)+cross(axis,stem)*sin(angle)+axis*dot(axis,stem)*(1.-cos(angle));
		float anchor = smoothstep(.04,.72,stem.y);
		VERTEX += inverse(mat3(MODEL_MATRIX))*((turn-stem)*anchor/cm);
	} else if (flex > .001) {
		float height = max(0.0,p.y-.1);
		float stiffness = smoothstep(0.0,1.1,height);
		float wave = p.x*.13+p.z*.085;
		float gust = sin(wave-TIME*1.86) + .45*sin(.59*wave-TIME*2.66+.14*p.y);
		vec3 shift = vec3(.041,-.004,.017)*height*gust;
		vec2 v = p.xz-foot.xz;
		float brush = (1.0-smoothstep(.65,3.45,length(v)))*(1.0-smoothstep(3.1,7.0,height));
		shift.xz += v/max(.45,length(v))*min(1.64,height*.63)*brush;
		shift.y -= min(height*.41,1.12)*brush;
		// Release leaves and grass gently between the follow lens and Chibi.
		vec3 eye = (CAMERA_POSITION_WORLD-origin)*cm;
		vec3 aim = foot+vec3(0,3.6,0);
		vec3 line = aim-eye;
		float k = clamp(dot(p-eye,line)/max(.1,dot(line,line)),0.0,1.0);
		vec3 delta_to_view = p-(eye+k*line);
		float distance_to_view = length(delta_to_view*vec3(1.,.3,1.));
		float part = (1.0-smoothstep(1.15,5.7,distance_to_view))*(1.0-smoothstep(15.,22.,length(line)));
		shift.y -= min(height*.92,9.0)*part*smoothstep(2.2,4.6,height);
		VERTEX += inverse(mat3(MODEL_MATRIX))*(shift*stiffness*flex/cm);
	}
}
void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	float sun = break_light(pos,TIME);
	vec2 q = pos.xz + pos.y*vec2(.44,.72);
	float close = 1.0-smoothstep(.045,.17,length(fwidth(q)));
	float grain = (tuft(q*7.3)-.5)*close;
	float field = tuft(q*1.9);
	vec3 dye = COLOR.rgb;
	float facing = clamp(dot(NORMAL,VIEW),0.,1.);
	float fresnel = pow(1.0-facing,3.0);
	vec3 rim = vec3(.0);
	float transmission = .12;
	SPECULAR = .18;
	ROUGHNESS = .77;
	if (abs(kind-2.0)<.25) {
		float u = abs(UV.x);
		float t = UV.y;
		float edge = smoothstep(.83,1.,u)+.54*smoothstep(.925,1.,t);
		float groove = (1.-smoothstep(.02,.32,u))*(1.-t*.5);
		float arch = abs(t-.42-.14*u+.022*sin(7.*u));
		float crescent = (1.-smoothstep(.014,.091,arch))*(1.-u*u);
		float strands = t*7.15 - 2.14*u - .18*sin(u*4.8+t*7.3);
		float thin = 1.-smoothstep(.012,.051+fwidth(strands),abs(fract(strands)-.5));
		thin *= smoothstep(.14,.33,u)*(1.-smoothstep(.66,.95,u))*(1.-smoothstep(.12,.38,fwidth(strands)));
		dye *= (.63+.38*t-.29*groove+.32*edge+.30*crescent+.105*thin+.14*grain+.12*field);
		dye += vec3(.064,.051,.007)*edge;
		rim = vec3(.089,.073,.008)*(fresnel+.52*edge);
		transmission = .49;
		ROUGHNESS = .51;
		SPECULAR = .27;
	} else if (abs(kind-4.)<.25) {
		float mid = 1.-smoothstep(0.,.14,abs(UV.x));
		dye *= vec3(.61,.83,1.07)*(.91+.10*mid+.041*cos(UV.x*21.)+.12*field);
		transmission = .37;
		rim = vec3(.033,.037,.004)*fresnel;
	} else if (abs(kind-6.)<.25) {
		dye *= .82 + .26*field + .18*grain;
		transmission = 0.;
	} else if (kind>8.5) {
		dye *= .98 + .13*grain;
		transmission = .08;
	} else if (kind>7.5) {
		dye *= .59 + .55*field + .63*grain;
		dye += vec3(.043,.045,.011)*fresnel;
		transmission = 0.;
		ROUGHNESS = .96;
	} else if (kind < 3.5) {
		dye *= .89 + .16*field + .085*grain;
		if (kind>2.5) { rim = vec3(.055,.065,.018); }
		transmission = .24;
	}
	float contact = .61+.39*smoothstep(.08,1.1,pos.y);
	float treeline = smoothstep(24.,63.,length((CAMERA_POSITION_WORLD-origin)*cm-pos));
	dye = underwood(dye,sun)*contact;
	dye = mix(dye,dye*vec3(.65,.84,1.12)+vec3(.008,.021,.034),treeline*.83);
	ALBEDO = dye;
	BACKLIGHT = dye*vec3(1.,.91,.54)*transmission;
	EMISSION = rim*(.52+.48*sun) + dye*.038;
}
