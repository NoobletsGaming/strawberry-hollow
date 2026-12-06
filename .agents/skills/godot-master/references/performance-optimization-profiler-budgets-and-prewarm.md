# Profiler budgets and pre-warm

> AStar/path time-slicing, shader pre-warm, VRAM compression tables. Prefer `navigation_agent_optimization.gd` and `object_pool_system.gd` in hot paths.

## Common Optimizations

### Object Pooling

```gdscript
var bullet_pool: Array[Node] = []

func get_bullet() -> Node:
    if bullet_pool.is_empty():
        return Bullet.new()
    return bullet_pool.pop_back()

func return_bullet(bullet: Node) -> void:
    bullet.hide()
    bullet_pool.append(bullet)
```

### Visibility Notifier

```gdscript

### AStar-Throttler (Pathfinding Budget)
Spreading pathfinding costs over multiple frames to prevent frame-time spikes.
- **Implementation**:
    ```gdscript
    var _query_queue: Array[Callable] = []
    const TIME_BUDGET_USEC := 1000 # 1ms budget

    func _process(_delta):
        var start_time := Time.get_ticks_usec()
        while not _query_queue.is_empty() and (Time.get_ticks_usec() - start_time) < TIME_BUDGET_USEC:
            var query = _query_queue.pop_front()
            query.call()
    ```

### Pipeline warmup (measured, not zero-hitch)
- **Forward+ / Mobile**: Instancing during loading can trigger mesh/surface pipeline work, including for nodes that are not visible. Draw pipelines compile on demand when content is drawn; render representative variants under an opaque loading cover in the same viewport and graphics context when first-draw hitches are measured.
- **Compatibility**: Render the representative content in the camera frustum for at least one frame behind a loading cover. Hidden content does not exercise the draw path.
- **Verification**: On fresh caches, record pipeline monitor deltas/logs and the first-use frame interval before and after warmup. Warmup may increase load time and memory, and only covers the material, scene, and rendering variants it actually exercises. See [Godot's pipeline compilation stages](https://docs.godotengine.org/en/4.7/tutorials/performance/pipeline_compilations.html).

### VRAM Compression Guide
- **S3TC (Desktop)**: Best for high-quality textures on Windows/Linux/macOS.
- **BPTC (Desktop)**: Superior quality for HDR and normal maps; slightly higher VRAM usage.
- **ETC2 (Mobile)**: The standard for Android/iOS; ensure textures are opaque where possible for maximum compatibility [13].
