# Strawberry Hollow character adapters

`features/character_adapters/` holds the game-side bindings between Strawberry
Hollow's services (pickups, inventory, hotbar, carrying, wind, water, and
`LivingWorld`) and the portable `ShCharacter3D` / `ChibiPlayer` stack.

Neither `addons/sh_character/` nor `features/character/` imports or references
anything in this folder. A scene with no adapters runs `ShCharacter3D` and
`ChibiPlayer` without UI, inventory, saves, or a world session.

## Required vs. optional services

| Adapter | Required inputs | Optional inputs | Behavior when absent |
| --- | --- | --- | --- |
| `ChibiActorReadView` | `ShCharacter3D` | Water state provider `Callable` | Returns zeroed/empty values when character is freed or outside the tree; `has_active_water()` returns `false` when no water provider is supplied. |
| `ChibiPickupAdapter` | `ShCharacter3D` | `PlayerInventory`, `PlayerHotbar` (created locally if omitted), `PickupItem` nodes in group `parkour_pickups`, `WorldSession` on pickups | Character runs normally without pickups; `try_pickup_nearest()` returns `0` when unbound or no pickup is reachable. |
| `ChibiCarryAdapter` | `ShCharacter3D`, `PlayerInventory`, `PlayerHotbar` | `ChibiAnimationPresenter` (for optional `SOFT_BRACE` hand IK), `external_busy_check` `Callable` | Carry visual still positions from the character root/skeleton if `presenter` is omitted; hand targets are skipped cleanly. |
| `ChibiWindAdapter` | `ShCharacter3D` | `ChibiAnimationPresenter`, `RunnerWindField3D` | When `wind_field` is `null`, clears any previously applied drift and leaves normal locomotion untouched. |

## Rejection behavior

- **`ChibiPickupAdapter`**: Rejects pickups when the character is unbound, the item is out of reach or occluded, or `PlayerInventory.try_add()` accepts `0` items (emits `pickup_rejected("Pack full")` and leaves the world `PickupItem` intact). Uses `PickupItem.take_with_receiver()` so `ShCharacter3D` never exposes game methods and duplicate pickups/world-event writes cannot occur.
- **`ChibiCarryAdapter`**: Hides carry visuals and releases `SOFT_BRACE` hand targets whenever the character leaves grounded locomotion (`airborne`, `sliding`, `rolling`, `external`) or `external_busy_check` returns `true`.
- **`ChibiWindAdapter`**: Clears drift and `presenter.wind_velocity` while `ShCharacter3D.is_external_control_active()` is true, outside the wind field, or on non-finite flow samples.

## Bind, unbind, and scene lifetime

- Every adapter is injected and owned by the level or host scene (no `/root/` lookups or ancestor `get_parent()` probing).
- Calling `bind(...)` calls `unbind()` first, disconnecting previous signals and releasing active pose targets or motor overrides so rebinding never duplicates subscriptions.
- Every adapter calls `unbind()` in `_exit_tree()`, releasing motor overrides (`clear_external_drift_velocity()`), pose targets, and signal connections cleanly across repeated scene changes.
- `LivingWorld.open(level, world_id, player.chibi, true)` owns the `WorldSession`, `WorldEvents`, and `WorldSaveService` lifetime for the level and frees them when the level exits the tree.
