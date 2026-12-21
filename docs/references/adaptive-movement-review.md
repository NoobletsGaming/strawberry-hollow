# Adaptive movement review

Use this guide when reviewing Chibi's weight, support and recovery in any
destination. Adaptive is the shared movement direction. The Nature Obstacle
Course was cancelled. Use the normal Rooftop Gym or another existing playable
route. Preserve historical evidence without restoring the course. See
[#125's ALS direction](https://github.com/NoobletsGaming/strawberry-hollow/issues/125#issuecomment-7888449069),
[#229's accepted gait review](https://github.com/NoobletsGaming/strawberry-hollow/issues/229#issuecomment-7895604737)
and [#142's rollout](https://github.com/NoobletsGaming/strawberry-hollow/issues/142).
The historical [#68 plan](https://github.com/NoobletsGaming/strawberry-hollow/issues/68)
and [#69 references](https://github.com/NoobletsGaming/strawberry-hollow/pull/69)
explain the original course comparisons. Their course gates no longer apply.

## Review the whole move

| Case | What to inspect |
| --- | --- |
| Walk, jog, run and sprint | Start, brake, reverse, cut 90° and 180°, and cross diagonally. Stride and playback should follow resolved travel. Turns respond immediately. Hips and torso show load while arms balance. Interrupt a turn or stop and check the next step. |
| Slopes, steps and uneven ground | Stand side-on with one foot higher, then run across a slope. Inspect each sole against its own surface as the pelvis shifts. Check roots and rocks for sliding, floating or penetration. Compare stance drift separately from swing. |
| Moving or unfamiliar support | Approach ordinary collision and a moving platform. Check that a planted limb follows the support through translation or rotation until release. Reject unreachable holds and blocked paths. Interrupt, lose support and reset. Check that control returns safely. |
| Jump, vault, mantle and landing | Watch the last loaded foot, takeoff, hand plant, pull-up or vault, release and first recovery stride. Compare lower and higher ledges and soft and hard landings. Momentum and compression should carry through the transition without a snap or held frame. |
| Stations and water | Check both station entry and exit, including moving grips and cancellation. Station ownership takes priority over traversal. Wade, swim, rise or dive, and exit at a bank or reachable edge. Check clearance, gear and hand release. |
| Wind, carrying and reactions | Enter and leave wind while steering. Check drift and recovery against resolved travel. Pick up, carry and put down an object. Check hands and clearance through turns. Time footsteps, splashes and effort sounds to contact. Follow the next support with the gaze. Switch from a manual expression to Auto during a fall and check face, body and secondary motion remain synchronized without stealing control. |

Use matched inputs, spawn, fixture phase, camera, renderer and resolution.
Inspect rear and side views at 1× first, then slow playback or frame steps.
Record the revision, route, inputs, platform, renderer, resolution, captures,
contact measurements and any missed samples. A passing contact metric does not
establish visual approval. Check approach and release as well as the loaded
pose. Use the [isolated runner and launcher](../../AGENTS.md#godot-tools-and-verification)
for tests and captures. Never launch a scene directly against a real save.

## Motion references and authority

The pinned ALS v4 community implementation is a visual reference for
[stride and playback](https://github.com/PanicPetal/ALS-Community/blob/d044fcd9da572212be8de76f4d248063695a38d2/Source/ALSV4_CPP/Private/Character/Animation/ALSCharacterAnimInstance.cpp#L730-L767),
[independent foot sampling, locking and pelvis adjustment](https://github.com/PanicPetal/ALS-Community/blob/d044fcd9da572212be8de76f4d248063695a38d2/Source/ALSV4_CPP/Private/Character/Animation/ALSCharacterAnimInstance.cpp#L318-L520),
and [ledge timing](https://github.com/PanicPetal/ALS-Community/blob/d044fcd9da572212be8de76f4d248063695a38d2/Source/ALSV4_CPP/Private/Components/ALSMantleComponent.cpp#L94-L126)
and [position correction](https://github.com/PanicPetal/ALS-Community/blob/d044fcd9da572212be8de76f4d248063695a38d2/Source/ALSV4_CPP/Private/Components/ALSMantleComponent.cpp#L311-L363).
For gait, compare how speed changes stride length and playback rate. For a
mantle, compare how measured ledge height selects timing and how correction
curves align the body to the ledge in horizontal and vertical directions.
Compare the result against actual support and collision. ALS does not decide
which supports Chibi can use. [ShCharacter3D](../../addons/sh_character/sh_character_3d.gd)
owns capsule motion. Its snapshot reports resolved travel with platform carry
removed when grounded. The [stride state](../../features/character/chibi_stride_state.gd)
and [animation presenter](../../features/character/chibi_animation_presenter.gd)
use that result. The [ground foot sensor](../../addons/sh_character/pose/sh_ground_foot_sensor.gd)
tracks separate foot targets and clears them on reset or incompatible states.
The [traversal controller](../../addons/sh_character/traversal/sh_traversal_controller.gd)
validates offers, respects higher priority owners and releases contacts on
cancel or support loss. [Character playground](../gameplay/character-playground.md)
records the earlier comparison controls. Use the canonical Gym for review. [Climbing](../gameplay/climbing.md)
documents player intent. See the [addon contract](../../addons/sh_character/README.md)
and [actor ownership](actor-state-machines.md).

## Current checks and future work

Current checks cover gait and ramp presentation, independent foot contacts,
vaults, mantles, ledge hangs, wall runs and station hand locks. Use focused
checks such as `test_sh_ground_foot_sensor`, `test_chibi_traversal_contacts`,
`test_chibi_traversal_vault_mantle`, `test_chibi_traversal_wall_run`,
`test_station_entry_characterization`, `test_chibi_action_grounding` and
`test_chibi_character_adapters` through `tests/run_all.gd`. Review current
routes and observed limitations in the issue evidence before claiming coverage.
The [water](../../features/character_adapters/chibi_water_adapter.gd),
[wind](../../features/character_adapters/chibi_wind_adapter.gd) and
[carry](../../features/character_adapters/chibi_carry_adapter.gd) adapters
integrate with the same motor.

### Future movement studies

Use these cases to review proposals before adopting new abilities.

- **Climbing catches and transitions.** The historical [#283 review](https://github.com/NoobletsGaming/strawberry-hollow/pull/283) and [c71e8bf](https://github.com/NoobletsGaming/strawberry-hollow/commit/c71e8bfc160560ef7d4a1ae285f076fd1abb60d1) offer visual cues to check on future climbing. Catch the lower grip first. On level holds, catch the nearer grip first or both together if equally close. Watch a hand rise early toward a higher hold and stay high until late when reaching down. During a leap, look for loose hands swinging across, then closing as they reach the holds. Check that interrupted phases blend targets, weights and lean smoothly, and that the body sinks briefly into the catch before settling into the hang.
- **Reach and reversal.** Try a rock or root withheld during tuning, with no grip markers. Shift the hips over the loaded hand and braced foot before reaching. Reverse before the catch and look for a return to the source hold. Reverse after the catch and check that weight settles onto the new hand first.
- **Directional leap.** Compare a short transfer and a longer leap. Look for a brief load, sharp push, a leading hand catching with a yielding shoulder, then the hips and trailing limbs swinging through. Remove the destination during flight and check recovery.
- **Moving grips.** Repeat the same reach on fixed and rotating supports. Track each grip relative to its surface. Block the route mid-reach and check whether the source grip remains reachable before releasing it.
- **Overhead grips.** Compare a hooked lip or wrapping branch with a smooth underside. The fingers need purchase and each braced shoe needs real support.
- **Automatic ducking.** Compare a passable beam with a blocked passage. Check walkable footing, room for the lowered body, stopping and reversing under cover, and full standing clearance on exit.

See the [climbing module direction on #125](https://github.com/NoobletsGaming/strawberry-hollow/issues/125#issuecomment-7909693760).

For future climbing, place reusable traversal behavior in
`addons/sh_character/traversal/` and coordinate it through
`ShTraversalController`. Keep one motor, per-actor state and validated live
contacts. Optional authored hints must obey the same reach, clearance and
support checks as ordinary geometry. Animation and IK present accepted
contacts. See [#230](https://github.com/NoobletsGaming/strawberry-hollow/issues/230)
for the traversal boundary and deferred work.
