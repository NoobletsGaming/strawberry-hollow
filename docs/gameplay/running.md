# Running and sprinting

On flat, dry ground with full movement input, Chibi’s base run speed is 4.8 m/s. Sustained movement builds Flow and raises her running speed up to 7.8 m/s. At lower travel speeds, Chibi blends from a walk into a jog.

On keyboard, hold either **Shift** key with **WASD** or an arrow key to reach top speed immediately while grounded. Release Shift to ease toward the speed your current Flow supports. Shift alone won’t move Chibi. A running jump carries the momentum from the ground. Touch and gamepad build speed through Flow.

Press Jump again in midair to double-jump, then press it a third time to open the scarf. You can open it during the second ascent or wait until Chibi starts falling. The scarf needs room above and below Chibi to open. Over a ledge, a clear drop gives her room to deploy. If the ground is too close, wait for clearance and press again. The scarf eases into a slow descent, and landing resets the combo.

Wind, shallow water, and obstacles can affect how fast Chibi actually moves. [Runner movement](../references/actor-state-machines.md#current-runner)

## Nature Course grounded movement

Entering Nature Obstacle Course through the Atlas starts a course-only Adaptive movement trial on the shared production runner. Grounded starts, speed changes, braking, and turns use this profile. Chibi automatically steps onto reachable rises and ducks only when standing clearance is blocked and the lower capsule has a clear path. Under an opening, the crouch pose follows Chibi’s resolved travel direction and blends into a crouched idle when she stops. A sprint vault blends into the first grounded stride based on the height and slope of the landing. Jump, vault, climb, swim, and station actions keep their existing entry rules.

While grounded in the course, hold the **right mouse button** to keep Chibi facing where the camera points while you sidestep or back up. Release it to return visual facing to movement. Resetting, pausing, or leaving the course clears the hold. Release a button that was held through one of those transitions before using it again.

Other destinations keep the production movement profile. The Nature Course comparison path is documented with its [fixtures and capture instructions](../../levels/nature_obstacle_course/fixture_record.md#capture-and-verification).
