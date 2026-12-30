shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;
#include "res://features/hollow/glen/land/field.gdshaderinc"

uniform int season = 0;
uniform vec2 tide = vec2(.13);
uniform float sunshine = .84;

uniform sampler2D grounding : hint_default_black, filter_linear, repeat_disable;
varying vec3 local_p;
varying vec3 world_p;
varying vec2 surface_masks;
varying vec2 soil_info;
varying vec3 object_n;

void vertex() {
	object_n = NORMAL;
	local_p = VERTEX;
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	surface_masks = COLOR.rg;
	soil_info = COLOR.ba;
}

// Isotropic, local-space value noise. Unlike a folded UV projection this
// retains the same scale on the face, shoulder and top of the earth skirt.
float soil_hash(vec3 p) {
	p = fract(p * vec3(.1031,.1030,.0973));
	p += vec3(dot(p,p.yxz+33.33));
	return fract((p.x+p.y)*p.z);
}

float soil_noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f*f*(3.0-2.0*f);
	float a = mix(mix(soil_hash(i),soil_hash(i+vec3(1,0,0)),f.x),
		mix(soil_hash(i+vec3(0,1,0)),soil_hash(i+vec3(1,1,0)),f.x),f.y);
	float b = mix(mix(soil_hash(i+vec3(0,0,1)),soil_hash(i+vec3(1,0,1)),f.x),
		mix(soil_hash(i+vec3(0,1,1)),soil_hash(i+vec3(1,1,1)),f.x),f.y);
	return mix(a,b,f.z);
}

// Fold the bark grain up the sides of the bowl, at the same scale as
// the lines on the top of the bank. Folded UVs avoid stretched poles.
float bark_noise(vec2 uv){
	float bend = grain_noise(uv * vec2(3.4,2.0));
	float rough = grain_noise(uv * vec2(9.4,5.3) + vec2(bend,0.0));
	uv.x += 0.071*bend+0.014*rough;
	float strand = grain_noise(uv*vec2(46.0,5.2));
	float thread = grain_noise(uv*vec2(108.0,13.4));
	return .28*bend+.25*rough+.27*strand+.2*thread;
}

// Carry the same ridges through the colour and the normal. Limit the
// slope at the silhouette, where a tiny change in position spans a
// large patch of bark. Heights below are in local length units.
vec3 relief_normal(vec3 n, vec3 eye, vec2 gradient, float detail) {
	vec3 x = dFdx(eye);
	vec3 y = dFdy(eye);
	vec3 u = cross(y,n);
	vec3 v = cross(n,x);
	float det = dot(x,u);
	vec3 tangent = (u*gradient.x+v*gradient.y)*sign(det)/max(.000000001,abs(det));
	return normalize(n-tangent*detail*min(1.0,.32/max(.001,length(tangent))));
}

vec3 rough_surface(vec3 n, vec3 eye, float height, float detail) {
	return relief_normal(n,eye,vec2(dFdx(height),dFdy(height)),detail);
}

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	vec3 geometric_normal = NORMAL;
	vec3 q = local_p;
	vec3 w = abs(object_n);
	w *= w;
	w *= w;
	w /= max(dot(w,vec3(1.0)),0.001);
	float grain = dot(w, vec3(bark_noise(q.yz), bark_noise(q.xz), bark_noise(q.yx)));
	vec2 speck = q.xz + vec2(.62,-.88)*q.y;
	float velvet = grain_noise(speck*vec2(8.2,6.4) + grain*.7);
	float leaflets = grain_noise(speck*vec2(63.0,47.0) + velvet*.81);
	float footprint = length(fwidth(speck));
	float close_grain = 1.0-smoothstep(.003,.017,footprint);
	float dew = smoothstep(.69,.86,leaflets) * smoothstep(.40,.71,velvet)*close_grain;
	// A raised lip of minute leaflets catches a warmer light than the
	// moist recesses. Attenuate the grain before it breaks into single pixels.
	float nap = grain_noise(speck*vec2(206.,123.)+.6*leaflets);
	float tip = smoothstep(.47,.90,nap)*close_grain;
	float bite = smoothstep(0.18,0.41,grain);
	vec3 wood = mix(vec3(.12,.036,.014),vec3(.53,.234,.084),smoothstep(.16,.90,grain));
	wood *= .67+.33*bite;
	float tuft = smoothstep(.09,.44, surface_masks.x + (velvet - .50)*.32 + .12*(leaflets-.53));
	// The two pools wear a damp, uneven moss collar. Keep the cuts
	// into the bark open at the low edge under the boat.
	float basin = 1.0 - smoothstep(-4.82,-4.32,q.z);
	float ledge = smoothstep(.16,.33,q.y) * (1.0-smoothstep(.35,.44,q.y));
	float lobe = smoothstep(.25,.69,.63*velvet+.29*leaflets+.08*grain);
	tuft = mix(tuft,1.0,basin*ledge*(.22+.71*lobe));
	float mat = smoothstep(.07,.93,velvet*.45 + .37*leaflets + grain*.18);
	vec3 moss = mix(vec3(.041,.083,.015),vec3(.394,.477,.084),mat);
	moss += vec3(.25,.16,.035)*dew + vec3(.11,.086,.012)*tip;
	moss *= .91+.15*leaflets;
	float cushion = .0021*velvet+.0016*leaflets+nap*.00028;
	float relief = mix(.0046*grain,cushion,tuft);
	float grain_fade = 1.-smoothstep(.010,.043,length(fwidth(q)));
	NORMAL = rough_surface(NORMAL,VERTEX,relief,grain_fade);
	float fuzz = pow(1.0-clamp(abs(dot(NORMAL,VIEW)),.0,1.),2.1);
	moss += vec3(.084,.058,.007)*fuzz*(.54+.46*sunshine);
	vec3 bark = mix(wood,moss,tuft);
	// Warm top ledges against a cool, damp foot.
	float foot = smoothstep(.015,.29,local_p.y);
	float sunward = .77+.23*abs(object_n.y);
	float damp = surface_masks.y*(.61-.46*tuft);
	vec3 tint = mix(vec3(.52,.64,.68),vec3(1.0),foot) * sunward;
	if (season == 1) { tint *= vec3(1.04, .99, .87); }
	if (season == 2) { tint *= vec3(1.16, .87, .69); }
	if (season == 3) { tint *= vec3(.81, .92, .98); }
	vec2 shadow_uv = (q.xz+vec2(2.15,7.4))/vec2(4.3,7.4);
	vec2 bound = abs(shadow_uv-.5);
	float stone_foot = texture(grounding, shadow_uv).a*(1.-smoothstep(.49,.50,max(bound.x,bound.y)));
	// Follow the actual water level at each pool. The wetted bark is
	// richer below a broken meniscus. Exclude the outer skirt of the mound.
	vec2 radius = (q.xz-vec2(q.x<0.0 ? -1.13:1.13,-5.75))/vec2(.83,1.12);
	float a = atan(radius.y,radius.x);
	float shape = 1.+.035*sin(3.*a+sign(q.x))+.022*cos(5.*a);
	float fold = basin*(1.0-smoothstep(.945,1.015,length(radius)/shape));
	float y = q.y-(q.x<0.0 ? tide.x:tide.y)+.005*(velvet-.5);
	float film = (1.0-smoothstep(.002,.033,y))*fold;
	float aa = min(.013,.42*fwidth(y));
	float rim = (1.-smoothstep(.001,.006+aa,abs(y-.002))) * fold;
	rim *= smoothstep(.22,.73,.57*leaflets+.43*velvet);
	vec3 base = bark*tint;
	vec3 lit = mix(in_canopy(base,world_p),base,.17*basin);
	lit *= mix(vec3(1.0),vec3(.80,.85,.91),damp);
	lit *= mix(vec3(1.),vec3(.62,.84,.93),film);
	float bounce = basin*tuft*(.48+.52*sunshine);
	vec3 final_color = (1.-.43*stone_foot)*(lit+vec3(.035,.034,.006)*bounce);
	vec3 final_glow = vec3(.115,.125,.081)*rim*(.33+.67*sunshine);
	vec3 final_back = base*(.09+.14*fuzz)*tuft;
	float final_rough = mix(.93,.64,max(film,.63*damp));

	// The projection of the moss flattens against steep faces. Continue
	// the same three-dimensional grain up from the earth below the lip.
	// Vertex alpha selects the new skirt, never transparency. Derive the
	// shoulder from the geometric normal so that its falloff meets the turf.
	float shoulder = (1.0-smoothstep(.25,.86,abs(object_n.y)))
		* (1.0-smoothstep(-4.1,-3.3,q.z));
	float weight = max(soil_info.x>.5 ? soil_info.y : .0, .92*shoulder);
	if (weight > .0001) {
		float pixel = length(fwidth(q));
		float clod_detail = 1.0-smoothstep(.030,.120,pixel);
		float lobe_detail = 1.0-smoothstep(.010,.040,pixel);
		float crumb_detail = 1.0-smoothstep(.004,.016,pixel);
		float dust_detail = 1.0-smoothstep(.0015,.006,pixel);
		// Broad, interlocking clods carry the silhouette colour. Smaller grains
		// settle into their recesses and disappear before becoming pixel noise.
		float raw_clod = soil_noise(q*5.7+vec3(2.17,9.13,-4.69));
		float raw_lobe = soil_noise(q*17.0+vec3(.31,-.19,.25)*raw_clod);
		float raw_crumb = .5;
		float raw_dust = .5;
		if (pixel < .016) {
			raw_crumb = soil_noise(q*46.0+vec3(.41,.73,-.29)*raw_lobe);
		}
		if (pixel < .006) {
			raw_dust = soil_noise(q*119.0+vec3(.27,-.38,.61)*raw_crumb);
		}
		float clod = mix(.5,raw_clod,clod_detail);
		float lobe = mix(.5,raw_lobe,lobe_detail);
		float crumb = mix(.5,raw_crumb,crumb_detail);
		float dust = mix(.5,raw_dust,dust_detail);
		float value = .58*clod+.27*lobe+.15*crumb;
		vec3 earth = mix(vec3(.145,.058,.025),vec3(.43,.213,.088),
			smoothstep(.13,.88,value));
		float fleck = smoothstep(.66,.88,crumb)*crumb_detail;
		float grit = smoothstep(.71,.91,dust)*smoothstep(.41,.70,lobe)*dust_detail;
		float bark_chip = smoothstep(.59,.82,crumb)*smoothstep(.48,.72,lobe)*crumb_detail;
		earth = mix(earth,vec3(.49,.251,.092),.46*bark_chip);
		earth = mix(earth,vec3(.51,.30,.14),.34*grit);
		// Moss follows the high shoulder in irregular, overlapping patches.
		// Keeping the foot earthy gives the sunlit lip a soft value transition.
		float lip = smoothstep(.125,.305,q.y+.118*(clod-.5)+.058*(lobe-.5));
		float moss_cover = lip*smoothstep(.17,.62,.64*clod+.36*lobe);
		vec3 velvet_soil = mix(vec3(.065,.103,.020),vec3(.366,.416,.076),
			smoothstep(.17,.83,.62*clod+.38*lobe));
		velvet_soil += vec3(.105,.073,.014)*fleck*(.45+.55*sunshine);
		vec3 soil_base = mix(earth,velvet_soil,moss_cover)*tint;
		soil_base *= .84+.19*clod+.18*lobe+.11*(crumb-.5);
		// Differentiate the physical grains before applying the pixel filters.
		vec4 grains = vec4(raw_clod,raw_lobe,raw_crumb,raw_dust);
		vec4 amps = vec4(.008*clod_detail,.0035*lobe_detail,.0015*crumb_detail,.00045*dust_detail);
		vec2 gradient = vec2(dot(dFdx(grains),amps),dot(dFdy(grains),amps));
		vec3 soil_n = relief_normal(geometric_normal,VERTEX,gradient,1.0);
		vec3 soil_lit = mix(in_canopy(soil_base,world_p),soil_base,.17*basin);
		soil_lit *= mix(vec3(1.0),vec3(.80,.85,.91),surface_masks.y*(1.0-.65*moss_cover));
		soil_lit *= mix(vec3(1.0),vec3(.62,.84,.93),film);
		vec3 soil_albedo = (1.0-.43*stone_foot)*(soil_lit+vec3(.035,.034,.006)
			*basin*moss_cover*(.48+.52*sunshine));
		final_color = mix(final_color,soil_albedo,weight);
		NORMAL = normalize(mix(NORMAL,soil_n,weight));
		final_back = mix(final_back,soil_base*.12*moss_cover,weight);
		final_glow *= 1.0-weight;
		final_rough = mix(final_rough,.93,weight);
	}
	ALBEDO = final_color;
	EMISSION = final_glow;
	BACKLIGHT = final_back;
	ROUGHNESS = final_rough;
	SPECULAR = 0.0;
}
