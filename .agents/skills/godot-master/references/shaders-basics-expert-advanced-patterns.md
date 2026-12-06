# Expert advanced shader patterns

## Deferred fog volume

```glsl
shader_type fog;
uniform float base_density : hint_range(0.0, 10.0) = 1.0;
uniform vec3 edge_color : source_color = vec3(0.1, 0.5, 0.8);

void fog() {
    float distance_factor = clamp(-SDF, 0.0, 1.0);
    float edge_fade = pow(distance_factor, 2.0);
    DENSITY = base_density * edge_fade;
    ALBEDO = edge_color;
}
```

## Compute particle sim (RenderingDevice overview)

See Official Docs: Compute shaders. Pattern: local `RenderingDevice`, storage buffer, `compute_pipeline_create`, dispatch workgroups — for boids/fluids beyond fragment shaders.

## Shader debug visualizer

Depth / normal / UV modes on a full-screen spatial quad using `hint_depth_texture` and `hint_normal_roughness_texture`. Production depth work: [depth_world_reconstruction.gdshader](../scripts/shaders_basics_depth_world_reconstruction.gdshader).

## VisualShaderNodeCustom

Extend `VisualShaderNodeCustom` in GDScript to expose reusable math nodes in the visual editor (`_get_code` returns GLSL snippet).

## Pipeline warmup

Do not promise a zero-hitch result. During loading, instantiate representative scenes to trigger mesh/surface discovery. If a first-draw hitch is measured, render the actual scene/material variants in the gameplay viewport and camera while an opaque loading cover remains visible, then await `RenderingServer.frame_post_draw` before revealing gameplay. Hidden instances may trigger surface work in Forward+/Mobile, but do not guarantee that draw-time variants have been exercised. Compatibility needs a visible draw behind the cover. Compare fresh-cache pipeline-monitor deltas and frame timings on the target renderer and driver. See [Godot's pipeline compilation stages](https://docs.godotengine.org/en/4.7/tutorials/performance/pipeline_compilations.html).
