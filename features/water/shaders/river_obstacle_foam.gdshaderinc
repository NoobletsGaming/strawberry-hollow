// World-space contact foam and authored obstacle footprints for river surfaces.
// Marker arrays share an index:
//   obstacle_foam_markers[i] = vec4(center_world_x, center_world_z, rim_radius, wake_length)
//   obstacle_foam_flows[i]   = vec4(direction_x, direction_z, speed_mps, marker_strength)
// Directions point downstream and are normalized by this include. Distances are in Godot units.
uniform float obstacle_foam_strength : hint_range(0.0, 2.0) = 0.0;
uniform float obstacle_foam_decay : hint_range(0.0, 3.0) = 1.15;
uniform float foam_detail_strength : hint_range(0.0, 1.0) = 0.0;
uniform vec4 obstacle_foam_markers[6];
uniform vec4 obstacle_foam_flows[6];
uniform int obstacle_foam_marker_count = 0;

float river_obstacle_foam_breakup(vec2 world_xz, float time_seconds, vec2 flow_direction, float flow_speed) {
	vec2 drift = flow_direction * time_seconds * min(flow_speed, 1.0) * 0.24;
	vec2 sample_xz = world_xz - drift;
	float phase = time_seconds * (0.18 + min(flow_speed, 1.0) * 0.22);
	float broad = sin(dot(sample_xz, vec2(6.7, 9.1)) + phase);
	float fine = sin(dot(sample_xz, vec2(-12.4, 7.3)) - phase * 0.73 + 1.7);
	float noise_value = 0.5 + broad * 0.34 + fine * 0.16;
	return mix(0.58, 1.0, smoothstep(0.08, 0.90, noise_value));
}

float river_obstacle_foam(vec2 world_xz, float thickness, float shore_by_geometry, float time_seconds) {
	if (obstacle_foam_strength <= 0.001) {
		return 0.0;
	}
	// The depth buffer is nearest the surface where opaque geometry approaches its
	// waterline. Restrict the contact band to shallow intersections; deeper water and
	// the cleared sky depth do not produce foam.
	float contact = 1.0 - smoothstep(0.035, 0.22, max(thickness, 0.0));
	float bank_fade = mix(0.72, 1.0, smoothstep(0.0, 0.62, clamp(shore_by_geometry, 0.0, 1.0)));
	float contact_noise = river_obstacle_foam_breakup(world_xz, time_seconds, vec2(0.0), 0.0);
	float legacy_contact_foam = contact * bank_fade * contact_noise * 0.36;
	float foam = legacy_contact_foam;
	float detail_strength = clamp(foam_detail_strength, 0.0, 1.0);
	if (detail_strength > 0.001) {
		// Keep the waterline core thin and nearly continuous, then break the wider
		// outer tail into soft patches using the same world-space breakup as before.
		float contact_thickness = max(thickness, 0.0);
		float core = 1.0 - smoothstep(0.015, 0.082, contact_thickness);
		float tail_band = smoothstep(0.045, 0.09, contact_thickness) *
			(1.0 - smoothstep(0.16, 0.34, contact_thickness));
		float tail_patches = smoothstep(0.64, 0.92, contact_noise);
		float detailed_contact_foam = bank_fade * max(
			core * mix(0.94, 1.0, contact_noise),
			tail_band * tail_patches * 0.52
		);
		foam = mix(legacy_contact_foam, detailed_contact_foam, detail_strength);
	}

	int marker_count = obstacle_foam_marker_count;
	for (int i = 0; i < 6; i++) {
		if (i >= marker_count) {
			break;
		}

		vec4 marker = obstacle_foam_markers[i];
		vec4 flow = obstacle_foam_flows[i];
		float radius = max(marker.z, 0.04);
		float wake_length = max(marker.w, 0.0);
		vec2 offset = world_xz - marker.xy;
		float distance_to_marker = length(offset);
		float influence_radius = radius + wake_length + 0.32;
		if (distance_to_marker > influence_radius) {
			continue;
		}

		float flow_speed = max(flow.z, 0.0);
		float flow_length_squared = dot(flow.xy, flow.xy);
		vec2 flow_direction = flow.xy / sqrt(max(flow_length_squared, 0.000001));
		float breakup = river_obstacle_foam_breakup(world_xz, time_seconds, flow_direction, flow_speed);

		// A narrow circular rim gives calm-water markers a stable footprint even
		// when their authored flow speed is zero.
		float rim_width = clamp(radius * 0.19, 0.06, 0.14);
		float uneven_radius = radius * (1.0 + 0.06 * sin(dot(offset, vec2(9.0, 13.0))));
		float rim_distance = abs(distance_to_marker - uneven_radius);
		float rim = 1.0 - smoothstep(rim_width * 0.38, rim_width, rim_distance);
		float marker_strength = clamp(flow.w, 0.0, 1.0);
		foam = max(foam, rim * breakup * marker_strength * 0.92);

		// Flow vectors point downstream. The wake begins just beyond the marker's
		// downstream edge and narrows and fades over its authored length.
		if (flow_speed > 0.001 && flow_length_squared > 0.0001 && wake_length > 0.01) {
			float downstream = dot(offset, flow_direction) - radius * 0.62;
			if (downstream > 0.0) {
				float wake_position = clamp(downstream / wake_length, 0.0, 1.0);
				float lateral = abs(offset.x * flow_direction.y - offset.y * flow_direction.x);
				float wake_half_width = max(radius * 0.52, 0.07) * (1.0 - 0.68 * wake_position);
				float lateral_fade = 1.0 - smoothstep(wake_half_width * 0.32, wake_half_width, lateral);
				float start_fade = smoothstep(0.0, max(radius * 0.16, 0.035), downstream);
				float end_fade = 1.0 - smoothstep(0.84, 1.0, wake_position);
				float decay = exp(-obstacle_foam_decay * wake_position);
				float speed_fade = smoothstep(0.025, 0.18, flow_speed);
				float wake = lateral_fade * start_fade * end_fade * decay * speed_fade;
				foam = max(foam, wake * breakup * marker_strength * 0.78);
			}
		}
	}

	return clamp(foam * max(obstacle_foam_strength, 0.0), 0.0, 1.0);
}
