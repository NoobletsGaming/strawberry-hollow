shader_type spatial;
render_mode cull_disabled;
#include "res://features/hollow/bank/soil.gdshaderinc"
varying vec3 local_pos;

void vertex() {
	local_pos = VERTEX;
}
void fragment() {
	ALBEDO = bank_soil(local_pos.xz);
	ROUGHNESS = .96;
	SPECULAR = .08;
	float join = bank_join_weight(local_pos.xz);
	if (join > .0001) {
		ALBEDO = mix(ALBEDO, bank_join_turf(local_pos.xz), join);
		NORMAL = normalize(mix(NORMAL, VIEW_MATRIX[1].xyz, join));
		ROUGHNESS = mix(ROUGHNESS, .98, join);
	}
}
