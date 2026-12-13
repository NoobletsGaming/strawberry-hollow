# Rooftop Gym movement baseline

This directory keeps the current in-game movement replay and its recorded
Rooftop Gym reference. The replay follows the configured startup scene through
Title → Play → Roaming Atlas → Rooftop Gym, then records the gym's ordinary
runner routes and existing station and wind regression helpers.

- [Replay instructions and route observations](gym.md) document the engine,
  renderer, conditions, current results, known gaps, and review criteria.
- [Rooftop Gym capture](rooftop.mp4) shows the jump, wall kick, and pole
  approach.
- [Rooftop Gym trace](rooftop.json) contains the eight route recordings.

The replay tools are `tools/character_baseline/gym_replay.gd` and
`tools/character_baseline/gym_tick_capture.gd`. The main script can write fresh
JSON and rendered frames using the `--output` and `--frames` arguments shown in
the instructions. It uses simulated movement input and does not measure
physical touch, controller, or mouse behaviour.

See the [runner reader contract](reader-contract.md) and [dependency inventory](dependencies.md) for shared integration constraints.

## Movement Lab

Choose **Movement Lab** on the Gym journal map to reach the east deck.
Returning to the waypoint resets the moving supports. The [fixture guide](../../../features/testing/movement_fixture_deck/README.md)
lists the measured geometry and named starts. The normal Gym profile stays
in place. Tests select Adaptive explicitly where required.

| Exercise | Start or location | Regression test under `tests/` |
| --- | --- | --- |
| Acceleration, braking, small inputs and facing | FlatReference | `test_rooftop_adaptive_*.gd` |
| Crouch and stand clearance | Overhang90 | `test_rooftop_adaptive_braking_and_crouch.gd` |
| Both feet planted on a slope | Grade30DualPlant | `test_rooftop_grade30_dual_plant.gd` |
| Rounded rails and faceted footing | IrregularRoots, SteppedRockWest | `test_rooftop_movement_lab_rock_contacts.gd` |
| Underside catches, smooth rejections and corners | BranchUnderside, SmoothSpanUnderside, SmoothCrownUnderside, OutsideSeam and InsideSeam | `test_rooftop_movement_lab_grip_routes.gd` |
| Moving versus static supports | MovingGrip, FixedGrip, MovingPlatform and FixedPlatform | `test_rooftop_movement_lab_grip_routes.gd` and `test_rooftop_moving_platform_contacts.gd` |
| Route markers, geometry and reset | Movement Lab waypoint | `test_rooftop_movement_lab_contract.gd` |

Run the Gym group with `godot --headless --path . --script res://tests/run_all.gd -- --filter test_rooftop_`.
