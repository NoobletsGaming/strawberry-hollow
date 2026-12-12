uniform int footprint_count = 0;
uniform vec4 footprint_pose[16]; // World XZ, forward XZ.
uniform vec4 footprint_style[16]; // Opacity, depth in meters, side, surface (0 dirt, 1 grass, 2 moss).

const float FOOTPRINT_MOSS = 2.0;

float footprint_sole_mask(vec2 sole, float side) {
	if (dot(sole, sole) > 0.020) {
		return 0.0;
	}
	// This outer edge measures about 15.6 cm across by 21.4 cm heel-to-toe.
	// The contact stays at the ball; the toe and heel extend on either side of it.
	vec2 toe = (sole - vec2(-side * 0.0045, 0.013)) / vec2(0.073, 0.069);
	vec2 heel = (sole - vec2(side * 0.0045, -0.077)) / vec2(0.071, 0.053);
	vec2 arch = (sole - vec2(-side * 0.004, -0.039)) / vec2(0.064, 0.066);
	float outline = min(length(arch), min(length(toe), length(heel)));
	return 1.0 - smoothstep(0.72, 1.02, outline);
}

float footprint_mask(vec2 world_xz, vec4 pose, float side, float width_scale) {
	vec2 offset = world_xz - pose.xy;
	vec2 right = vec2(-pose.w, pose.z);
	vec2 sole = vec2(dot(offset, right) / width_scale, dot(offset, pose.zw));
	return footprint_sole_mask(sole, side);
}

float footprint_mask(vec2 world_xz, vec4 pose, float side) {
	return footprint_mask(world_xz, pose, side, 1.0);
}

float footprint_moss_mask(vec2 world_xz, vec4 pose, float side) {
	// Deep moss yields a little beyond the sides of the shoe as it compresses.
	return footprint_mask(world_xz, pose, side, 1.18);
}
