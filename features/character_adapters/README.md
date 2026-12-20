# Strawberry Hollow character adapters

`features/character_adapters/` holds the game-side bindings between Strawberry
Hollow's services (pickups, inventory, hotbar, carrying, wind, water, and
`LivingWorld`) and the portable `ShCharacter3D` / `ChibiPlayer` stack.

The portable player uses `ChibiActorReadView`, a standalone script in this
folder included individually in the player installation manifest. The other
adapters remain game-side bindings. A scene with no game adapters runs
`ShCharacter3D` and `ChibiPlayer` without UI, inventory, saves, or a world session.

## Required vs. optional services

| Adapter | Required inputs | Optional inputs | Behavior when absent |
| --- | --- | --- | --- |
| `ChibiActorReadView` | `ShCharacter3D` | Water state provider `Callable` | Returns zeroed/empty values when character is freed or outside the tree; `has_active_water()` returns `false` when no water provider is supplied. |
| `ChibiPickupAdapter` | `ShCharacter3D` | `PlayerInventory`, `PlayerHotbar` (created locally if omitted), `PickupItem` nodes in group `parkour_pickups`, `WorldSession` on pickups | Character runs normally without pickups; `try_pickup_nearest()` returns `0` when unbound or no pickup is reachable. |
| `ChibiCarryAdapter` | `ShCharacter3D`, `PlayerInventory`, `PlayerHotbar` | `ChibiAnimationPresenter` (for optional `SOFT_BRACE` hand IK), `external_busy_check` `Callable` | Carry visual still positions from the character root/skeleton if `presenter` is omitted; hand targets are skipped cleanly. |
| `ChibiWindAdapter` | `ShCharacter3D` | `ChibiAnimationPresenter`, `RunnerWindField3D` | When `wind_field` is `null`, clears any previously applied drift and leaves normal locomotion untouched. |
| `ChibiWaterAdapter` | `ShCharacter3D` | `ChibiAnimationPresenter`, `ChibiPlayer`, busy-check `Callable` | Without a presenter, swimming still works. Without a player wrapper, held dive/rise controls are unavailable. Without a busy check, water yields while another controller owns the motor. |

## Water

Add a `ChibiWaterAdapter` to the host scene and call
`bind(character, presenter, player, busy_check, traversal)`. The optional busy check returns
`true` while an authored station or traversal owns the actor. The adapter samples
`WaterBody3D` volumes before each motor step. It caps speed in shallow water and
requests collision-resolved external movement while swimming. The player wrapper
maps held Slide and Jump to dive and rise across desktop and touch.
Pass an optional `ShTraversalController` to let a swimmer pull up onto a
reachable bank. At the open surface, moving into a wall while holding Jump
requests a mantle. Traversal owns the motor and hands during the climb.
Without this controller the swimmer can still walk up a sloping bank.

`get_water_state()` returns a detached dictionary with `in_water`, `swimming`,
`mantle_handoff`, `wet_depth`, `floor_depth`, and `surface_y`. `get_active_water()` returns the
current body or `null`. Call `reset()` before a host-controlled reset or travel
to clear water presentation, speed caps, camera constraints, and swim control.
`unbind()` also releases the injected references. The adapter unbinds on scene
exit. Keep water geometry and character presentation in their respective game
systems and let the motor resolve all movement and collisions.

## Rejection behavior

- **`ChibiPickupAdapter`**: Rejects pickups when the character is unbound, the item is out of reach or occluded, or `PlayerInventory.try_add()` accepts `0` items (emits `pickup_rejected("Pack full")` and leaves the world `PickupItem` intact). Uses `PickupItem.take_with_receiver()` so `ShCharacter3D` never exposes game methods and duplicate pickups/world-event writes cannot occur.
- **`ChibiCarryAdapter`**: Hides carry visuals and releases `SOFT_BRACE` hand targets whenever the character leaves grounded locomotion (`airborne`, `sliding`, `rolling`, `external`) or `external_busy_check` returns `true`.
- **`ChibiWindAdapter`**: Clears drift and `presenter.wind_velocity` while `ShCharacter3D.is_external_control_active()` is true, outside the wind field, or on non-finite flow samples.
- **`ChibiWaterAdapter`**: Yields to an active station or traversal and clears its
  overrides when unbound. A low water ceiling limits rising. Swim gear deploys
  on entry and retracts in shallows, with the same assembly used on every swim.

## Bind, unbind, and scene lifetime

- Every adapter is injected and owned by the level or host scene (no `/root/` lookups or ancestor `get_parent()` probing).
- Calling `bind(...)` calls `unbind()` first, disconnecting previous signals and releasing active pose targets or motor overrides so rebinding never duplicates subscriptions.
- Every adapter calls `unbind()` in `_exit_tree()`, releasing motor overrides (`clear_external_drift_velocity()`), pose targets, and signal connections cleanly across repeated scene changes.
- `LivingWorld.open(level, world_id, player.chibi, true)` owns the `WorldSession`, `WorldEvents`, and `WorldSaveService` lifetime for the level and frees them when the level exits the tree.
