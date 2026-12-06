# Signal implementation patterns

For Chibi's ownership and world-command boundaries, see [world architecture](../../../../docs/references/world-architecture.md). Signals below are local notifications, not command or persistence APIs.

## Pattern 1: Typed signals

```gdscript
signal health_changed(new_health: int, max_health: int)
signal died()
```

## Pattern 2: Emit on setter

```gdscript
var health: int = 100:
    set(value):
        health = clamp(value, 0, max_health)
        health_changed.emit(health, max_health)
        if health <= 0:
            died.emit()
```

## Pattern 3: Owner connects child

```gdscript
func _ready() -> void:
    player.health_changed.connect(_on_player_health_changed)
    player.died.connect(_on_player_died)

func _on_player_health_changed(current: int, maximum: int) -> void:
    ui.update_health_bar(current, maximum)
```

## Pattern 4: App-lifetime bus (only for app-lifetime facts)

```gdscript
# events.gd (AutoLoad)
signal level_completed(level_number: int)
```

An Autoload is not automatically the right owner for events about one loaded world or chunk. Prefer the world session as owner for world-scoped facts.

## Pattern 5: Signal chains

Enemy `died` → combat manager → score bus. Prefer typed payloads.

## Pattern 6: CONNECT_ONE_SHOT

```gdscript
timer.timeout.connect(_on_timer_timeout, CONNECT_ONE_SHOT)
```

## Pattern 7: Typed event payloads

Prefer typed signal parameters or a typed data object. Keep authoritative state queryable separately; event payloads should identify a change, not be the only copy of world truth. Use a Dictionary only where the schema is intentionally open-ended.

## Best practices

- Descriptive names: `enemy_defeated(enemy_type: String)` not `done()`.
- Mediator breaks A↔B circular graphs.
- Group related signals (combat / movement / inventory).

## Testing (GdUnit4)

Use signal monitors from peer skill [`godot-testing-patterns` / `signal_emission_test.gd`](https://github.com/thedivergentai/gd-agentic-skills/blob/main/skills/godot-testing-patterns/scripts/signal_emission_test.gd) — not GUT `watch_signals`.

## Gotchas

| Issue | Fix |
|-------|-----|
| Silent no-op | Typo in connect; verify emit path runs |
| Double fire | Duplicate connect; use `is_connected` or ONE_SHOT |
| Null instance | Disconnect in `_exit_tree`; capturing lambdas need manual disconnect |

> [!CAUTION]
> `CONNECT_REFERENCE_COUNTED` stacks identical connects — it does **not** auto-clean capturing lambdas.
