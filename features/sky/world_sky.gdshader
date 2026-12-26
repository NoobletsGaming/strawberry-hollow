shader_type sky;
render_mode disable_fog;

// The full sky. WorldSky swaps in world_sky_light.gdshader on lower qualities.
#include "res://features/sky/world_sky.gdshaderinc"
