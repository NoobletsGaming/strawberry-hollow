---
name: godot-performance-optimization
description: "Expert blueprint for performance profiling and optimization (frame drops, memory leaks, draw calls) using Godot Profiler, object pooling, visibility culling, and bottleneck identification. Use when diagnosing lag, optimizing for target FPS, or reducing memory usage. Keywords profiling, Godot Profiler, bottleneck, object pooling, VisibleOnScreenNotifier, draw calls, MultiMesh."
---
## NEVER Do in Performance Optimization

- **NEVER optimize without profiling first** — "I think physics is slow" without data? Premature optimization. ALWAYS use Debug → Profiler (F3) to identify actual bottleneck [20].
- **NEVER use `print()` in release builds** — `print()` every frame = file I/O bottleneck + log spam. Use `@warning_ignore` or conditional `if OS.is_debug_build():` [21].
- **NEVER ignore `VisibleOnScreenNotifier2D` for off-screen entities** — Enemies processing logic off-screen = wasted CPU. Disable `set_process(false)` when `screen_exited` [22].
- **NEVER instantiate nodes in hot loops** — `for i in 1000: var bullet = Bullet.new()` = 1000 allocations. Use object pools, reuse instances [23].
- **NEVER use `get_node()` in `_process()`** — Calling `get_node("Player")` 60x/sec = tree traversal spam. Cache in `@onready var player := $Player` [24].
- **NEVER forget to batch draw calls** — 1000 unique sprites = 1000 draw calls. Use TextureAtlas (sprite sheets) + MultiMesh for instanced rendering [25].
- **NEVER block the main thread for heavy operations** — Avoid `OS.delay_msec()` or long synchronous data processing. Use `WorkerThreadPool` to keep framerates steady.
- **NEVER use complex collision shapes for physics queries** — High-poly convex shapes are expensive to resolve. Prefer simplified primitives (Circle, Rectangle, Box).
- **NEVER forget to disconnect local lambda signals** — Anonymous lambdas connected to global signals can cause memory leaks if the capturing object is freed.
- **NEVER use large textures without VRAM compression** — VRAM is limited. Use **S3TC/BPTC** for desktop (DirectX/Vulkan) and **ETC2** for mobile. Note: Disable compression for Pixel Art to avoid artifacts [13].
- **NEVER perform tree modifications during physics steps** — Adding/removing nodes during `_inter_ray` or `_physics_process` can lock the physics server. Use `call_deferred`.
- **NEVER diagnose a hitch from its shape alone** — Measure CPU/script work, render-thread and GPU frame time, resource loading, and pipeline compilation on the target build before choosing a fix.

---

**Debug → Profiler** (F3)

Tabs:
- **Time**: Function call times
- **Memory**: RAM usage
- **Network**: RPCs, bandwidth
- **Physics**: Collision checks

## Hitch diagnosis: CPU work vs rendering pipelines

GDScript does not use a tracing garbage collector that periodically pauses gameplay. Ref-counted objects are released when their references are released; allocation churn can still cost CPU time, but a recurring hitch needs evidence before it is attributed to allocation or any other cause. Check the Godot Profiler and platform profiler together:

- **Script / main-thread CPU spike:** inspect hot functions, per-frame work, synchronous resource loads, navigation updates, mesh/resource readbacks, and allocations. Time the suspected operation around the hitch. Chibi's Fold5 Rooftop stall was a synchronous mesh-array readback during facial transitions: transitions took 229–257 ms before the fix and 1.26–3.59 ms after preparing/reusing CPU-side meshes.
- **Rendering pipeline event:** record the renderer, driver, GPU, and Godot version; compare pipeline-compilation monitor counts and renderer logs at the hitch. Surface compilation can occur when a scene is instanced, even while hidden. Draw compilation is on demand when content is drawn; Forward+/Mobile Ubershaders reduce many stalls but do not prove every specialization or unsupported pipeline path is hitch-free.
- **GPU-bound frame:** use the Visual Profiler briefly, then turn it off for timing runs. Reduce pixel, overdraw, shadow, lighting, or bandwidth cost only when GPU timing supports that diagnosis.
- **No matching app CPU/GPU event:** inspect presentation timing, OS scheduling, thermal state, and driver traces. A display gap alone does not identify a game-code cause.

### Warmup policy

Instantiate representative scenes during loading to expose mesh/surface variants. To exercise first-draw paths, render the actual materials and effects in the same viewport, camera, renderer, and graphics context while an opaque loading cover is visible, then wait for `RenderingServer.frame_post_draw` before revealing gameplay. Instantiation while hidden can help Forward+/Mobile surface discovery, but it does not guarantee that draw-time variants have been exercised. Compatibility requires visible rendering for the legacy warmup path. Compare pipeline counters/logs and hitch timings with fresh caches; warmup trades loading time and memory for fewer first-use events, and can miss variants absent from the warmup view.

> Open **Debug → Profiler** first. **MANDATORY** load only the script for the hot tab/symptom.
>
> **Do NOT Load** every perf script for a single hitch.

| Profiler / symptom | Likely cause | Script |
|--------------------|--------------|--------|
| **Time** — same script hot | Alloc / get_node / process | [object_pool_system.gd](../scripts/performance_optimization_object_pool_system.gd), cache `@onready`; [custom_monitor_profiler.gd](../scripts/performance_optimization_custom_monitor_profiler.gd) |
| **Time** — off-screen AI/VFX | Process while invisible | **MANDATORY** [manual_culling_logic.gd](../scripts/performance_optimization_manual_culling_logic.gd) |
| **Memory** — climbs over time | Leaks / unique resources | [shared_resource_strategy.gd](../scripts/performance_optimization_shared_resource_strategy.gd); pair with debugging orphan tools |
| **Physics** — collision spikes | Query/node RayCast spam | **MANDATORY** [low_level_physics_query.gd](../scripts/performance_optimization_low_level_physics_query.gd) |
| **GPU / draw calls** | Unique sprites/meshes | **MANDATORY** [multimesh_optimizer.gd](../scripts/performance_optimization_multimesh_optimizer.gd) / [multimesh_foliage_manager.gd](../scripts/performance_optimization_multimesh_foliage_manager.gd) / [texture_array_batching.gd](../scripts/performance_optimization_texture_array_batching.gd) |
| SceneTree overhead at scale | Canvas/mesh item spam | **MANDATORY** [rendering_server_direct.gd](../scripts/performance_optimization_rendering_server_direct.gd) |
| Main-thread hitch (gen/parse) | Sync heavy work | **MANDATORY** [worker_thread_pool_manager.gd](../scripts/performance_optimization_worker_thread_pool_manager.gd) |
| Crowd path spikes | Nav agents same frame | [navigation_agent_optimization.gd](../scripts/performance_optimization_navigation_agent_optimization.gd) |
| Custom game metrics | Missing monitors | [custom_performance_monitor.gd](../scripts/performance_optimization_custom_performance_monitor.gd) |

## Available Scripts

### [object_pool_system.gd](../scripts/performance_optimization_object_pool_system.gd)
**MANDATORY** for hot-path spawn/despawn — reuse, do not invent Array pop pools inline.

### [manual_culling_logic.gd](../scripts/performance_optimization_manual_culling_logic.gd)
VisibilityNotifier-driven process disable for CPU-heavy off-screen entities.

### [rendering_server_direct.gd](../scripts/performance_optimization_rendering_server_direct.gd)
RenderingServer canvas/mesh path when SceneTree overhead dominates.

### [low_level_physics_query.gd](../scripts/performance_optimization_low_level_physics_query.gd)
Direct space-state queries vs hundreds of RayCast nodes.

### [worker_thread_pool_manager.gd](../scripts/performance_optimization_worker_thread_pool_manager.gd)
WorkerThreadPool offload for heavy jobs.

### [multimesh_optimizer.gd](../scripts/performance_optimization_multimesh_optimizer.gd) / [multimesh_foliage_manager.gd](../scripts/performance_optimization_multimesh_foliage_manager.gd)
Hardware instancing for dense meshes/foliage.

### [texture_array_batching.gd](../scripts/performance_optimization_texture_array_batching.gd)
Texture2DArray batching to cut material switches.

### [shared_resource_strategy.gd](../scripts/performance_optimization_shared_resource_strategy.gd)
Shared vs local-to-scene memory tradeoffs.

### [navigation_agent_optimization.gd](../scripts/performance_optimization_navigation_agent_optimization.gd)
Staggered path updates for crowds.

### [custom_monitor_profiler.gd](../scripts/performance_optimization_custom_monitor_profiler.gd) / [custom_performance_monitor.gd](../scripts/performance_optimization_custom_performance_monitor.gd)
`Performance.get_monitor` / custom monitors for game-specific spikes.

## Expert Pointers (keep short)

- For renderer-specific pipeline behavior and metrics, follow [pipeline compilation guidance](https://docs.godotengine.org/en/4.7/tutorials/performance/pipeline_compilations.html) and the **Warmup policy** above; never assume a hidden instance covers a first-draw hitch.
- VRAM: S3TC/BPTC desktop, ETC2 mobile; skip compression for pixel art.
- AStar/path budgets belong in [navigation_agent_optimization.gd](../scripts/performance_optimization_navigation_agent_optimization.gd) — do not paste thrashy queue snippets as the golden path.

## Deep dives (on demand)

- Path time-slicing, Compatibility shader pre-warm, VRAM codec table → [profiler-budgets-and-prewarm.md](performance-optimization-profiler-budgets-and-prewarm.md)

## Reference

> Progressive disclosure: open Official Documentation links only when researching a specific API; load Related Skills when routing to a peer domain — do not preload the whole lattice.

### Official Documentation
- [General optimization](https://docs.godotengine.org/en/stable/tutorials/performance/general_optimization.html) — profiler-first workflow so you measure Time/Memory/Physics before changing code.
- [CPU optimization](https://docs.godotengine.org/en/stable/tutorials/performance/cpu_optimization.html) — process cost, node lookups, allocations, and why hot-path patterns dominate frame time.
- [GPU optimization](https://docs.godotengine.org/en/stable/tutorials/performance/gpu_optimization.html) — draw calls, overdraw, and VRAM compression choices that cut render cost.
- [Using MultiMesh](https://docs.godotengine.org/en/stable/tutorials/performance/using_multimesh.html) — hardware instancing for thousands of meshes and why spatial splits restore culling.
- [Using Servers and Resources](https://docs.godotengine.org/en/stable/tutorials/performance/using_servers.html) — RenderingServer/PhysicsServer direct APIs when SceneTree overhead is the bottleneck.
- [Using multiple threads](https://docs.godotengine.org/en/stable/tutorials/performance/using_multiple_threads.html) — WorkerThreadPool task model for heavy work off the main thread.
- [Thread-safe APIs](https://docs.godotengine.org/en/stable/tutorials/performance/thread_safe_apis.html) — which engine APIs are safe from worker tasks versus SceneTree-only calls.
- [Pipeline compilations](https://docs.godotengine.org/en/4.7/tutorials/performance/pipeline_compilations.html) — shader/pipeline hitch causes and pre-warm strategies per renderer.
- [Optimizing 3D performance](https://docs.godotengine.org/en/stable/tutorials/performance/optimizing_3d_performance.html) — LOD, cull distances, and mesh complexity budgets for 3D scenes.
- [Occlusion culling](https://docs.godotengine.org/en/stable/tutorials/3d/occlusion_culling.html) — OccluderInstance3D tradeoffs when frustum culling alone is not enough.
- [Performance](https://docs.godotengine.org/en/stable/classes/class_performance.html) — built-in monitors plus custom metrics for game-specific bottleneck dashboards.
- [Optimizing Navigation Performance](https://docs.godotengine.org/en/stable/tutorials/navigation/navigation_optimizing_performance.html) — agent update budgets and bake costs for large crowds.

### Related Skills

#### Prerequisites
- [godot-project-foundations](project-foundations.md) — scene tree, resources, and import basics required before profiling or pooling patterns make sense.
- [godot-gdscript-mastery](gdscript-mastery.md) — typed hot paths, callables, and @onready caching that keep optimization scripts correct.
- [godot-resource-data-patterns](resource-data-patterns.md) — shared vs local-to-scene resource ownership that drives memory and unique-instance tradeoffs.

#### Complements
- [godot-2d-physics](2d-physics.md) — collision layers, queries, and body counts that show up as Physics profiler spikes.
- [godot-physics-3d](physics-3d.md) — 3D shape cost and RigidBody budgets when optimizing simulation-heavy scenes.
- [godot-raycasting-queries](raycasting-queries.md) — direct space-state query patterns that replace heavy RayCast node stacks.
- [godot-shaders-basics](shaders-basics.md) — material/shader complexity and Texture2DArray batching that reduce GPU state changes.
- [godot-scene-management](scene-management.md) — threaded loads and scene packing that prevent hitch spikes during streaming.
- [godot-navigation-pathfinding](navigation-pathfinding.md) — agent path budgets and async bake that pair with staggered AI updates.
- [godot-3d-world-building](3d-world-building.md) — GridMap/LOD/occlusion level layout that sets the ceiling for draw-call budgets.

#### Downstream / consumers
- [godot-adapt-desktop-to-mobile](adapt-desktop-to-mobile.md) — resolution/shader fallbacks and battery modes that apply these budgets on weaker GPUs.
- [godot-export-builds](export-builds.md) — export presets and renderer choices where compression and Compatibility pre-warm matter.
- [godot-genre-open-world](genre-open-world.md) — chunk streaming and HLOD systems that consume MultiMesh, culling, and thread-pool patterns at scale.

#### Master
- [godot-master](../SKILL.md) — library router and mirrored module entry for cross-skill discovery.
