shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;
#include "res://features/hollow/glen/land/field.gdshaderinc"

uniform int season = 0;
varying vec3 local_p;
varying vec3 world_p;
varying vec2 surface_masks;
varying vec3 object_n;

void vertex() {
	object_n = NORMAL;
	local_p = VERTEX;
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	surface_masks = COLOR.rg;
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

void fragment() {
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	vec3 q = local_p;
	vec3 w = abs(object_n);
	w *= w;
	w *= w;
	w /= max(dot(w,vec3(1.0)),0.001);
	float grain = dot(w, vec3(bark_noise(q.yz), bark_noise(q.xz), bark_noise(q.yx)));
	vec2 speck = q.xz + vec2(.62,-.88)*q.y;
	float velvet = grain_noise(speck*vec2(8.2,6.4) + grain*.7);
	float leaflets = grain_noise(speck*vec2(63.0,47.0) + velvet*.81);
	float dew = smoothstep(.69,.86,leaflets) * smoothstep(.40,.71,velvet);
	float bite = smoothstep(0.18,0.41,grain);
	vec3 wood = mix(vec3(.12,.036,.014),vec3(.53,.234,.084),smoothstep(.16,.90,grain));
	wood *= .67+.33*bite;
	float tuft = smoothstep(.09,.44, surface_masks.x + (velvet - .50)*.32 + .12*(leaflets-.53));
	float mat = smoothstep(.07,.93,velvet*.45 + .37*leaflets + grain*.18);
	vec3 moss = mix(vec3(.020,.064,.012),vec3(.367,.457,.074),mat);
	moss += vec3(.23,.14,.05)*dew;
	vec3 bark = mix(wood,moss,tuft);
	// Warm top ledges against a cool, damp foot.
	float foot = smoothstep(.015,.29,local_p.y);
	float sunward = .77+.23*abs(object_n.y);
	float damp = surface_masks.y*(.61-.46*tuft);
	vec3 tint = mix(vec3(.52,.64,.68),vec3(1.0),foot) * sunward;
	if (season == 1) { tint *= vec3(1.04, .99, .87); }
	if (season == 2) { tint *= vec3(1.16, .87, .69); }
	if (season == 3) { tint *= vec3(.81, .92, .98); }
	ALBEDO = in_canopy(bark*tint,world_p)*mix(vec3(1.0),vec3(.80,.85,.91),damp);
	ROUGHNESS = mix(.93,.78,damp);
	SPECULAR = 0.0;
}
