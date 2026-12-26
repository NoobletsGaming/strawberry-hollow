shader_type sky;
render_mode disable_fog, use_quarter_res_pass;

// The same sky with its clouds drawn at a quarter of the width and height.
#define SMALL_CLOUD_PASS AT_QUARTER_RES_PASS
#define SMALL_CLOUD_COLOR QUARTER_RES_COLOR
#include "res://features/sky/world_sky.gdshaderinc"
