# World Interactions

[Tracker](TRACKER.md) · [Climbing and traversal](03-climbing-and-traversal.md) · [Verification plan](05-verification.md)

## Player outcome

Chibi's movement responds to the world she touches and the forces moving around
her. A narrow balance surface asks for small corrections. A moving station has a
readable catch and release. Water changes her support and resistance with depth.
Wind moves her scarf and body in a way that agrees with its force. A carried item
changes her silhouette and reach only where the existing carry behavior allows
it.

## Scope, ownership, and dependencies

This plan covers the environmental-movement course and its adaptive route
profile. Shared stations, water, wind, scarf, inventory, and placement systems
keep ownership of their current behaviors. The Runner remains the authority for
movement and collision. The course arranges paired fixtures, route order, and
local tuning. Shared systems supply real contacts, forces, and motion.

## Dependencies

- Moving-support rules and the common comparison conditions are in [03 — Climbing and Traversal](03-climbing-and-traversal.md).
- Reuse the shared ledge transfer work where it applies. [Issue #64](https://github.com/NoobletsGaming/strawberry-hollow/issues/64)
- The [balance beam](../../../features/stations/balance_beam/scripts/parkour_balance_beam.gd), [balance rope](../../../features/stations/balance_rope/scripts/balance_rope.gd), [pole](../../../features/stations/pole/scripts/parkour_pole.gd), [rope swing](../../../features/stations/rope_swing/scripts/parkour_rope_swing.gd), and [water body](../../../features/water/scripts/water_body_3d.gd) provide the production behavior for these routes.
- Inventory carry presentation is currently limited to grounded locomotion and is suppressed on balance footing, climbing, swimming, and other incompatible poses by [ChibiCarryPresenter](../../../features/runner/animation/chibi_carry_presenter.gd). Reuse the existing placement flow with an isolated, in-memory course layout. Keep its placements, item selection, and inventory effects local to the course visit. [Builder setup](../../../features/building/builder/builder.gd)
- Record fixture pairs, repeated inputs, player-readable cues, and captures in the [verification plan](05-verification.md).

## Planned work

- [ ] **W1 — Compare fixed and moving supports in local space.** Pair a fixed support with an equivalent translated and rotated support. Follow the same contact route and inputs under matched camera, movement speed, and simulation conditions from [03 — Climbing and Traversal](03-climbing-and-traversal.md). Contacts should stay attached to their local points, body motion should follow the support frame, and any lost or obstructed support should revalidate and recover safely.
- [ ] **W2 — Traverse between production balance, perch, pole, rope, and swing stations.** Reuse the existing stations and their transfer rules, including issue #64 work when available. Show where Chibi braces, what carries her weight, and when a jump or release transfers support. Preserve the forgiving directional Jump between valid poles. Preserve each station's actual constraints and safe fall, landing, and resume behavior.
- [ ] **W3 — Read water depth, current, swimming, wind, and scarf response.** Cross the real shallow-water edge into deeper water and through an actual current, then approach a real wind field. Use the existing wade/swim and wind response. Make the transition visible in foot contact and splash, body height and drag, swimming stroke and current carry, and scarf/body response to wind. Forces must come from the water and wind systems used by the course.
- [ ] **W4 — Carry and place through uneven terrain using existing permissions.** Pair the same uneven ground route with hands free and with an inventory item selected while the existing carry pose is eligible. Show occupied hands while the runner is in a supported carry state. At the route end, exercise permitted and blocked placement on the course-local layout. Check a safe fall, resume, and reset for both fixture variants.

- [ ] **W5 — Tie feedback to the accepted movement.** Use the same resolved support, contact, slip, and impact facts across ground, traversal, and world routes. Time footsteps, splashes, effort sounds, and surface effects to the actual contact. Aim gaze toward a plausible next support and let Chibi’s existing automatic expressions respond to effort, a slip, or a real fall. Give the scarf and free limbs follow-through appropriate to the action. Use the existing expression arbitration so a new automatic cue respects manual expressions and state-change priorities. [Runner movement and expressions](../../references/actor-state-machines.md) · [Runner sound and effects](../../../features/runner/vfx/chibi_juice.gd)

## Acceptance

- Fixed and moving support pairs use equivalent geometry and repeatable inputs. A moving support carries Chibi in its local frame without losing wall, limb, or body clearance, and invalidated contact returns to a safe recoverable state.
- Each station handoff uses its live collision and current production behavior. The player can tell which support they have, which support is next, and when the transfer completed. A missed handoff has a safe fall or landing and a clean resume.
- Water tests cross shallow-to-deep transitions and real current volumes. The player's motion and cues correspond to sampled depth/current, and leaving the water restores the normal land movement state.
- Wind tests use an active wind field. Scarf and body response agree with the force direction, and the character stays steerable.
- A mixed route connects real supports and stations with water and wind sections through their actual collision and force volumes using the shared movement rules throughout the transitions.
- The paired carry route shows the existing carry item and hand pose over uneven ground only while carry eligibility is true. Placement succeeds or is rejected according to the existing builder rules, and any course placement clears on reset or exit.
- Footsteps, splashes, effort cues, gaze, and automatic expressions agree with contact and load at gameplay speed. An interrupted or rejected action clears its pending cue. Fall, resume, and reset leave no stale contact, station, water, wind, or carry pose state. Use the [verification cases](05-verification.md) and record route setup, active forces, player-visible cues, outcomes, and capture links on the implementation issue.
