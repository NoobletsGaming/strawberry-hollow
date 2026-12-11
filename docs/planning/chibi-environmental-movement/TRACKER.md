# Chibi environmental movement

Chibi should adjust naturally to the world she finds. Show which foot carries her through a turn, which hand holds her during a reach, and how she absorbs a catch. She should keep her playful timing and expressive proportions while responding to unfamiliar slopes, rocks, branches, moving supports, water, wind, and carried objects. Use Uncharted as a reference for the clarity of contact, anticipation, weight transfer, and recovery.

The Nature Obstacle Course is a separate solo Roaming Atlas destination available in every build. It uses the shared runner and stations. The course owns its fixtures, test controls, and comparison settings. Keep Rooftop Gym, First Steps Valley, and building fixtures in their existing roles. Adaptive movement stays opt-in at the course until a separate rollout is approved.

## Master checklist

| Order | Review checkpoint | Work and dependency | Gate |
| --- | --- | --- | --- |
| 1 | Playable course and baseline | [01 · Nature Obstacle Course](01-nature-obstacle-course.md) and the [checkpoint 1 verification](05-verification.md#checkpoint-1--playable-course-and-baseline) | Launch from the Atlas, reset and compare repeatably, return to the menu, and capture the unchanged runner on measured and irregular fixtures. |
| 2 | Grounded response | [02 · Grounded movement](02-grounded-movement.md) uses the fixtures and reference run from checkpoint 1. Follow the [checkpoint 2 verification](05-verification.md#checkpoint-2--grounded-movement). | Starts, braking, reversals, slopes, and uneven ground show readable weight and contact. Automatic steps and ducking respect measured clearance. |
| 3 | Traversal and world response | [03 · Climbing and traversal](03-climbing-and-traversal.md), then [04 · World interactions](04-world-interactions.md). The climb and ground tracks can be developed in parallel after the baseline, with the world routes exercising their integrated results. Follow the [checkpoint 3 verification](05-verification.md#checkpoint-3--traversal-and-world-response). | Unmarked geometry, cancelled reaches, corners, long leaps, underside travel, moving supports, and the other environmental routes pass gameplay, regression, export, and physical mobile checks. |

- [ ] Review checkpoint 1 with the baseline captures before changing course movement.
- [ ] Review checkpoint 2 on measured and irregular ground before advancing the integrated review.
- [ ] Review checkpoint 3 with the unfamiliar-geometry run, all environment routes, and the export and mobile evidence.

[05 · Verification](05-verification.md) maps each test to its implementation task. The ground response uses stable support-relative motion. Traversal extends that principle to accepted grips and transfers. World routes combine both against actual forces or moving supports. The shared runner keeps authority for movement, with animation and effects responding to its accepted contacts and transitions.

## Dependencies and handoff

- Use the course baseline before tuning either movement track. Review the existing runner controller, pose modifier, and movement state transitions before changing shared behavior. [Actor state machines](../../references/actor-state-machines.md)
- Reuse the transfer and long-leap work when [issue #64](https://github.com/NoobletsGaming/strawberry-hollow/issues/64) lands. The Atlas, fixture, baseline, and grounded work can proceed independently of that dependency.
- After implementation approval, delegate grounded locomotion and climbing to two GPT-6 Luna Max subagents. The lead integrates the course controls, coordinates shared runner edits, and verifies the normal game entry point at each checkpoint.
- Track live work, evidence, and user approval in the implementation issue. [Issue #68](https://github.com/NoobletsGaming/strawberry-hollow/issues/68) tracks this documentation handoff.

## Evidence and review

| Checkpoint | Build and captures | Technical verification | User decision |
| --- | --- | --- | --- |
| 1 · Course and baseline | Pending | Pending | Pending |
| 2 · Grounded movement | Pending | Pending | Pending |
| 3 · Traversal and world response | Pending | Pending | Pending |

For each review, record the build revision, fixture revision or arrangement, exact inputs and views, renderer and device, actual test outcomes, and links to evidence. Keep technical verification and the owner's approval distinct. Start the next checkpoint after the current one is accepted.
