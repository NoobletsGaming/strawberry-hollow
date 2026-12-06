shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, specular_schlick_ggx, world_vertex_coords;

#define REACTIVE_GRASS_TINT
#define FILTER_TYPE filter_linear_mipmap
#include "res://features/vegetation/reactive_grass/reactive_grass_tint.gdshaderinc"
#include "res://addons/simplegrasstextured/shaders/grass.gdshaderinc"
