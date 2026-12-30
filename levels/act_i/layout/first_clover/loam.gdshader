shader_type spatial;
render_mode cull_disabled;
#include "res://levels/act_i/layout/first_clover/wood.gdshaderinc"
#include "res://features/hollow/bank/soil.gdshaderinc"
varying vec3 pos;
void vertex() { pos = VERTEX*100.; TANGENT=vec3(1.,0.,0.); BINORMAL=vec3(0.,0.,1.); }
void fragment() {
	vec2 p = pos.xz;
	float sun = break_light(pos,TIME);
	float broad = tuft(p*.224);
	float vein = tuft(p*.82);
	float soil = tuft(p*2.74);
	float close = 1.-smoothstep(.04,.124,length(fwidth(p)));
	float grain = (tuft(p*9.6)-.5)*close;
	float chips = tuft(p*4.8+vein*.19);
	float crumbs = smoothstep(.67,.9,chips)*(.39+.61*close);
	float lane = .4*min(p.x,112.)+.069*max(0.,p.x-112.)+1.65*sin(.08*p.x);
	float gap = abs(lane+p.y);
	float wear = 1.-smoothstep(2.,8.9,gap+4.7*(broad-.48)+1.75*(vein-.5));
	wear *= smoothstep(2.,18.,p.x)*(1.-smoothstep(174.,213.,p.x));
	float shade = .47*broad+.29*vein+.24*soil;
	vec3 moss = mix(vec3(.034,.062,.009),vec3(.237,.329,.042),shade);
	vec3 dirt = mix(vec3(.132,.058,.028),vec3(.43,.249,.096),shade);
	float clay = smoothstep(.23,.77,wear*.77+.48*(.5-vein)+.36*(.5-soil));
	vec3 floor_color = mix(moss,dirt,clay*.88);
	floor_color *= .94+.52*grain+.31*(soil-.5)+.32*crumbs+.17*(chips-.5);
	vec2 patch_foot = (p-foot.xz)*vec2(.7,.93);
	float contact = (1.-smoothstep(.44,2.21,length(patch_foot)))*(1.-smoothstep(.24,2.8,foot.y));
	float shelter = (1.-smoothstep(1.,7.3,length(p-vec2(56,-17))))*.32;
	float western = smoothstep(-2.05,10.2,p.x+(broad-.5)*2.66);
	vec3 join_color = bank_soil(p*.01);
	ALBEDO = mix(join_color,underwood(floor_color,sun),western);
	ROUGHNESS = .96;
	SPECULAR = .08;
	NORMAL_MAP = normalize(vec3(.55*(soil-.5)+.42*grain,.4*(chips-.5)-.45*grain,1.))*.5+.5;
	NORMAL_MAP_DEPTH = .82*western;
	vec2 join_pos = pos.xz * .01;
	float join = bank_join_weight(join_pos);
	if (join > .0001) {
		ALBEDO = mix(ALBEDO, bank_join_turf(join_pos), join);
		NORMAL = normalize(mix(NORMAL, VIEW_MATRIX[1].xyz, join));
		NORMAL_MAP_DEPTH *= 1. - join;
		ROUGHNESS = mix(ROUGHNESS, .98, join);
	}
	ALBEDO *= 1. - .41 * contact - shelter;
}
