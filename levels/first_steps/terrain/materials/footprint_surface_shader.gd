extends RefCounted

## Adds temporary shoe depressions and their surface shading to Terrain3D's
## generated surface shader. Native vertex dips are included only when the
## valley enabled Terrain3D subdivision; the fragment shading also works on
## the unsubdivided mobile mesh.

const FRAGMENT_MARKER := "// FIRST_STEPS_FOOTPRINT_FRAGMENT_PATCH"
const GEOMETRY_MARKER := "// FIRST_STEPS_FOOTPRINT_GEOMETRY_PATCH"
const SHADER_TYPE_ANCHOR := "shader_type spatial;"
const ALBEDO_OUTPUT_ANCHOR := "\tALBEDO = mat.albedo_height.rgb * color_map.rgb;"
const VERTEX_OUTPUT_ANCHOR := "\tVERTEX = (VIEW_MATRIX * vec4(v_vertex + displacement, 1.0)).xyz;"
const FOOTPRINT_INCLUDE := "\n#include \"res://features/footprints/shaders/footprint_stamps.gdshaderinc\"\n"
const FOOTPRINT_INCLUDE_PATH := "#include \"res://features/footprints/shaders/footprint_stamps.gdshaderinc\""
const RIPPLE_UNIFORMS := "\nuniform int moss_ripple_count = 0;\nuniform vec4 moss_ripple_events[4]; // World XZ, age in seconds, strength\n"
const RIPPLE_UNIFORM_MARKER := "uniform int moss_ripple_count = 0;"
const BREEZE_UNIFORMS := "\nglobal uniform float first_steps_breeze_strength;\nglobal uniform float first_steps_breeze_phase;\n"
const BREEZE_UNIFORM_MARKER := "global uniform float first_steps_breeze_strength;"

const FOOTPRINT_FRAGMENT := """

// FIRST_STEPS_FOOTPRINT_FRAGMENT_PATCH
if ((footprint_count > 0 || moss_ripple_count > 0) && !isnan(v_vertex.x) && !isnan(v_vertex.z)) {
    // Mask each impression against the existing Terrain3D paint blend.
    float __first_steps_grass_weight = 0.0;
    float __first_steps_dirt_weight = 0.0;
    float __first_steps_moss_weight = 0.0;
    for (int __first_steps_corner = 0; __first_steps_corner < 4; __first_steps_corner++) {
        ivec2 __first_steps_ids = texture_ids[__first_steps_corner];
        vec2 __first_steps_weights = t_weights[__first_steps_corner];
        __first_steps_grass_weight += (__first_steps_ids.x == 0 ? __first_steps_weights.x : 0.0)
            + (__first_steps_ids.y == 0 ? __first_steps_weights.y : 0.0);
        __first_steps_dirt_weight += ((__first_steps_ids.x == 1 || __first_steps_ids.x == 2) ? __first_steps_weights.x : 0.0)
            + ((__first_steps_ids.y == 1 || __first_steps_ids.y == 2) ? __first_steps_weights.y : 0.0);
        __first_steps_moss_weight += (__first_steps_ids.x == 3 ? __first_steps_weights.x : 0.0)
            + (__first_steps_ids.y == 3 ? __first_steps_weights.y : 0.0);
    }

    float __first_steps_grass_print = 0.0;
    float __first_steps_dirt_print = 0.0;
    float __first_steps_moss_print = 0.0;
    float __first_steps_lit_edge = 0.0;
    float __first_steps_shaded_edge = 0.0;
    float __first_steps_moss_ripple = 0.0;
    float __first_steps_ripple_lighting = 0.0;
    vec2 __first_steps_light = _light_direction.xz / max(length(_light_direction.xz), 0.001);
    for (int __first_steps_index = 0; __first_steps_index < 16; __first_steps_index++) {
        if (__first_steps_index >= footprint_count) {
            break;
        }
        vec4 __first_steps_style = footprint_style[__first_steps_index];
        vec4 __first_steps_pose = footprint_pose[__first_steps_index];
        bool __first_steps_is_moss = __first_steps_style.w == FOOTPRINT_MOSS;
        float __first_steps_shape = __first_steps_is_moss
            ? footprint_moss_mask(v_vertex.xz, __first_steps_pose, __first_steps_style.z)
            : footprint_mask(v_vertex.xz, __first_steps_pose, __first_steps_style.z);
        if (__first_steps_shape <= 0.0) {
            continue;
        }
        float __first_steps_surface_weight = __first_steps_is_moss ? __first_steps_moss_weight
            : (__first_steps_style.w > 0.5 ? __first_steps_grass_weight : __first_steps_dirt_weight);
        float __first_steps_strength = clamp(__first_steps_style.x, 0.0, 1.0)
            * smoothstep(0.02, 0.60, __first_steps_surface_weight);
        float __first_steps_print = __first_steps_shape * __first_steps_strength;
        // Light the inside edge of the depression from the same direction as the terrain relief.
        vec2 __first_steps_inward = __first_steps_pose.xy - __first_steps_pose.zw * 0.025 - v_vertex.xz;
        float __first_steps_facing = dot(__first_steps_inward, __first_steps_light)
            / max(length(__first_steps_inward), 0.001);
        float __first_steps_edge = 4.0 * (1.0 - __first_steps_shape) * __first_steps_print;
        __first_steps_lit_edge = max(__first_steps_lit_edge, __first_steps_edge * __first_steps_facing);
        __first_steps_shaded_edge = max(__first_steps_shaded_edge, -__first_steps_edge * __first_steps_facing);
        if (__first_steps_is_moss) {
            __first_steps_moss_print = max(__first_steps_moss_print, __first_steps_print);
        } else if (__first_steps_style.w > 0.5) {
            __first_steps_grass_print = max(__first_steps_grass_print, __first_steps_print);
        } else {
            __first_steps_dirt_print = max(__first_steps_dirt_print, __first_steps_print);
        }
    }

    // Each planted step sends one soft ring outward through the painted moss.
    // Its center and age are supplied independently from the shoe depression,
    // so unsubdivided terrain gets the same visible pulse.
    float __first_steps_moss_coverage = smoothstep(0.02, 0.60, __first_steps_moss_weight);
    for (int __first_steps_ripple_index = 0; __first_steps_ripple_index < 4; __first_steps_ripple_index++) {
        if (__first_steps_ripple_index >= moss_ripple_count) {
            break;
        }
        vec4 __first_steps_ripple_event = moss_ripple_events[__first_steps_ripple_index];
        float __first_steps_ripple_age = __first_steps_ripple_event.z;
        if (__first_steps_ripple_age < 0.0 || __first_steps_ripple_age >= 0.4) {
            continue;
        }

        vec2 __first_steps_ripple_delta = v_vertex.xz - __first_steps_ripple_event.xy;
        float __first_steps_ripple_distance = length(__first_steps_ripple_delta);
        if (__first_steps_ripple_distance <= 0.019 || __first_steps_ripple_distance >= 0.34) {
            continue;
        }
        float __first_steps_ripple_angle = atan(__first_steps_ripple_delta.y, __first_steps_ripple_delta.x);
        float __first_steps_ripple_progress = clamp(__first_steps_ripple_age / 0.4, 0.0, 1.0);
        float __first_steps_ripple_radius = 0.05 + 0.25 * pow(__first_steps_ripple_progress, 0.65);
        float __first_steps_ripple_irregularity =
            0.0035 * sin(__first_steps_ripple_angle * 3.0 + __first_steps_ripple_event.x * 1.7 + __first_steps_ripple_event.y * 2.1)
            + 0.0015 * sin(__first_steps_ripple_angle * 6.0 - __first_steps_ripple_event.y * 1.3 + __first_steps_ripple_event.x * 0.9);
        float __first_steps_ripple_offset = __first_steps_ripple_distance
            - __first_steps_ripple_radius - __first_steps_ripple_irregularity;
        float __first_steps_ripple_band = smoothstep(-0.030, -0.010, __first_steps_ripple_offset)
            * (1.0 - smoothstep(0.010, 0.030, __first_steps_ripple_offset));
        float __first_steps_ripple_envelope = smoothstep(0.0, 0.035, __first_steps_ripple_age)
            * (1.0 - smoothstep(0.34, 0.40, __first_steps_ripple_age));
        float __first_steps_ripple_strength = clamp(__first_steps_ripple_event.w, 0.0, 1.0);
        float __first_steps_ripple_weight = __first_steps_ripple_band * __first_steps_ripple_envelope
            * __first_steps_ripple_strength * __first_steps_moss_coverage;
        if (__first_steps_ripple_weight > __first_steps_moss_ripple) {
            __first_steps_moss_ripple = __first_steps_ripple_weight;
            // Shade the slopes on either side of the crest from the valley light.
            vec2 __first_steps_radial = __first_steps_ripple_delta / __first_steps_ripple_distance;
            float __first_steps_ripple_slope = clamp(__first_steps_ripple_offset / 0.025, -1.0, 1.0);
            __first_steps_ripple_lighting = __first_steps_ripple_weight * __first_steps_ripple_slope
                * dot(__first_steps_radial, __first_steps_light);
        }
    }

    // A darker, slightly warmer earth mark and a cooler green flattened-grass
    // mark match the geometry dip and remain visible when subdivision is off.
    ALBEDO *= vec3(
        1.0 - 0.46 * __first_steps_dirt_print - 0.47 * __first_steps_grass_print,
        1.0 - 0.40 * __first_steps_dirt_print - 0.33 * __first_steps_grass_print,
        1.0 - 0.35 * __first_steps_dirt_print - 0.41 * __first_steps_grass_print
    );
    ALBEDO *= mix(vec3(1.0), vec3(0.74, 0.80, 0.70), __first_steps_moss_print);
    ALBEDO *= 1.0 + 0.36 * __first_steps_lit_edge - 0.22 * __first_steps_shaded_edge;
    // A slight green lift changes the reflected light on the moving band while
    // leaving every non-moss texel and the existing footprint shading intact.
    ALBEDO *= vec3(
        1.0 + 0.055 * __first_steps_moss_ripple,
        1.0 + 0.075 * __first_steps_moss_ripple,
        1.0 + 0.045 * __first_steps_moss_ripple
    ) * (1.0 + 0.045 * __first_steps_ripple_lighting);
}

// FIRST_STEPS_MOSS_WIND_FRAGMENT_PATCH
// Terrain keeps its stock physical relief. This fragment-only band moves over
// painted Mossy Stone so mobile, unsubdivided terrain gets a wind cue without
// changing collision or terrain vertex support.
if (first_steps_breeze_strength > 0.001 && !isnan(v_vertex.x) && !isnan(v_vertex.z)) {
    float __first_steps_moss_wind_weight = 0.0;
    for (int __first_steps_wind_corner = 0; __first_steps_wind_corner < 4; __first_steps_wind_corner++) {
        ivec2 __first_steps_wind_ids = texture_ids[__first_steps_wind_corner];
        vec2 __first_steps_wind_weights = t_weights[__first_steps_wind_corner];
        __first_steps_moss_wind_weight += (__first_steps_wind_ids.x == 3 ? __first_steps_wind_weights.x : 0.0)
            + (__first_steps_wind_ids.y == 3 ? __first_steps_wind_weights.y : 0.0);
    }
    float __first_steps_moss_wind_coverage = smoothstep(0.02, 0.60, __first_steps_moss_wind_weight);
    if (__first_steps_moss_wind_coverage > 0.0) {
        float __first_steps_moss_wind_phase = first_steps_breeze_phase
            + dot(v_vertex.xz, vec2(1.15, 0.72));
        float __first_steps_moss_wind_band = sin(
            dot(v_vertex.xz, vec2(-0.72, 1.15)) * 1.7 - __first_steps_moss_wind_phase * 0.68
        );
        float __first_steps_moss_wind = __first_steps_moss_wind_band
            * first_steps_breeze_strength * __first_steps_moss_wind_coverage;
        ALBEDO *= vec3(
            1.0 + 0.020 * __first_steps_moss_wind,
            1.0 + 0.045 * __first_steps_moss_wind,
            1.0 + 0.014 * __first_steps_moss_wind
        );
    }
}
"""

const FOOTPRINT_GEOMETRY := """

// FIRST_STEPS_FOOTPRINT_GEOMETRY_PATCH
if (footprint_count > 0 && !isnan(v_vertex.x) && !isnan(v_vertex.z)) {
    int __first_steps_base_id = DECODE_BASE(control);
    int __first_steps_over_id = DECODE_OVER(control);
    float __first_steps_base_weight = 1.0 - DECODE_BLEND(control);
    float __first_steps_over_weight = 1.0 - __first_steps_base_weight;
    float __first_steps_grass_weight =
        (__first_steps_base_id == 0 ? __first_steps_base_weight : 0.0)
        + (__first_steps_over_id == 0 ? __first_steps_over_weight : 0.0);
    float __first_steps_dirt_weight =
        ((__first_steps_base_id == 1 || __first_steps_base_id == 2) ? __first_steps_base_weight : 0.0)
        + ((__first_steps_over_id == 1 || __first_steps_over_id == 2) ? __first_steps_over_weight : 0.0);
    float __first_steps_max_depth = 0.0;
    float __first_steps_detail_fade = 1.0 - smoothstep(
        3.0,
        6.0,
        length(v_vertex.xz - _target_pos.xz)
    );
    for (int __first_steps_index = 0; __first_steps_index < 16; __first_steps_index++) {
        if (__first_steps_index >= footprint_count) {
            break;
        }
        vec4 __first_steps_style = footprint_style[__first_steps_index];
        if (__first_steps_style.w == FOOTPRINT_MOSS) {
            continue; // Moss removal is composed in the displacement buffer.
        }
        float __first_steps_surface_weight = mix(
            __first_steps_dirt_weight,
            __first_steps_grass_weight,
            step(0.5, __first_steps_style.w)
        );
        float __first_steps_shape = footprint_mask(
            v_vertex.xz,
            footprint_pose[__first_steps_index],
            __first_steps_style.z
        );
        float __first_steps_depth = __first_steps_shape
            * clamp(__first_steps_style.x, 0.0, 1.0)
            * clamp(__first_steps_surface_weight, 0.0, 1.0)
            * __first_steps_detail_fade
            * clamp(__first_steps_style.y, 0.0, 0.03);
        __first_steps_max_depth = max(__first_steps_max_depth, __first_steps_depth);
    }
    // The cached Terrain3D displacement remains intact; the temporary foot dip
    // is composed into its world-space vector immediately before projection.
    displacement.y -= __first_steps_max_depth;
}
"""


## Installs the footprint patch over Terrain3D's generated default shader.
## geometry_enabled must match whether the level enabled native subdivision.
static func install(terrain_material: Terrain3DMaterial, geometry_enabled: bool) -> bool:
    if terrain_material == null:
        return false

    terrain_material.shader_override_enabled = true
    var shader := terrain_material.shader_override as Shader
    if shader == null:
        push_error("Terrain3D did not provide a generated surface shader override for footprints.")
        return false

    var shader_code := shader.code
    if not shader_code.contains(SHADER_TYPE_ANCHOR):
        push_error("Terrain3D's generated surface shader no longer matches the First Steps footprint patch.")
        return false

    if not shader_code.contains(FOOTPRINT_INCLUDE_PATH):
        shader_code = _insert_shared_include(shader_code)
        if not shader_code.contains(FOOTPRINT_INCLUDE_PATH):
            push_error("Could not add the shared footprint stamp include to Terrain3D's surface shader.")
            return false

    if not shader_code.contains(RIPPLE_UNIFORM_MARKER):
        shader_code = _insert_ripple_uniforms(shader_code)
        if not shader_code.contains(RIPPLE_UNIFORM_MARKER):
            push_error("Could not add the Mossy Stone ripple uniforms to Terrain3D's surface shader.")
            return false

    if not shader_code.contains(BREEZE_UNIFORM_MARKER):
        shader_code = _insert_breeze_uniforms(shader_code)
        if not shader_code.contains(BREEZE_UNIFORM_MARKER):
            push_error("Could not add the shared breeze uniforms to Terrain3D's surface shader.")
            return false

    if not shader_code.contains(FRAGMENT_MARKER):
        if not shader_code.contains(ALBEDO_OUTPUT_ANCHOR):
            push_error("Terrain3D's generated surface shader no longer matches the First Steps footprint fragment anchor.")
            return false
        shader_code = shader_code.replace(ALBEDO_OUTPUT_ANCHOR, ALBEDO_OUTPUT_ANCHOR + FOOTPRINT_FRAGMENT)

    if geometry_enabled and not shader_code.contains(GEOMETRY_MARKER):
        if not shader_code.contains(VERTEX_OUTPUT_ANCHOR):
            push_error("Terrain3D's subdivided surface shader no longer exposes the cached displacement vertex anchor.")
            return false
        shader_code = shader_code.replace(VERTEX_OUTPUT_ANCHOR, FOOTPRINT_GEOMETRY + VERTEX_OUTPUT_ANCHOR)

    shader.code = shader_code
    return true


static func _insert_shared_include(shader_code: String) -> String:
    var insertion_offset := 0
    for line in shader_code.split("\n", true):
        if line.strip_edges().begins_with("render_mode "):
            return shader_code.insert(insertion_offset + line.length() + 1, FOOTPRINT_INCLUDE)
        insertion_offset += line.length() + 1

    var shader_type_offset := shader_code.find(SHADER_TYPE_ANCHOR)
    if shader_type_offset >= 0:
        var line_end := shader_code.find("\n", shader_type_offset)
        if line_end >= 0:
            return shader_code.insert(line_end + 1, FOOTPRINT_INCLUDE)
    return shader_code


static func _insert_ripple_uniforms(shader_code: String) -> String:
    var include_offset := shader_code.find(FOOTPRINT_INCLUDE_PATH)
    if include_offset < 0:
        return shader_code
    var line_end := shader_code.find("\n", include_offset)
    if line_end >= 0:
        return shader_code.insert(line_end + 1, RIPPLE_UNIFORMS)
    return shader_code + RIPPLE_UNIFORMS


static func _insert_breeze_uniforms(shader_code: String) -> String:
    var include_offset := shader_code.find(FOOTPRINT_INCLUDE_PATH)
    if include_offset < 0:
        return shader_code
    var line_end := shader_code.find("\n", include_offset)
    if line_end >= 0:
        return shader_code.insert(line_end + 1, BREEZE_UNIFORMS)
    return shader_code + BREEZE_UNIFORMS
