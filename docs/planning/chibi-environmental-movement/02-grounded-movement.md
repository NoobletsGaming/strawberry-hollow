# 02 · Grounded movement on unfamiliar surfaces

[Master checklist](TRACKER.md) · [Course and baseline](01-nature-obstacle-course.md) · [Verification](05-verification.md)

## Player experience

Chibi's feet and body respond to the actual ground underfoot. Walking, running, and sprinting feel continuous across level ground, small steps, slopes, and uneven surfaces. Starting, braking, turning through 90° or 180°, and reversing read clearly in the body while the feet stay planted when they are supporting weight. Automatic steps and ducking clear small obstructions while the player steers. Jumps, vaults, and climbing take deliberate input.

## Scope and implementation boundary

Tune the production runner through an explicit course-only opt-in profile. The course's Baseline profile remains the current production movement rules and is the comparison point from [01](01-nature-obstacle-course.md). Enable Adaptive at the course boundary. Reuse the existing 35-bone rig and current locomotion states. [Runner scene](../../../features/runner/chibi_runner.tscn) · [Movement config](../../../features/runner/movement/parkour_config.gd)

Use the support surface and resolved, support-relative motion as the source of pose feedback. Walls, slopes, and moving platforms can change the travel produced by the same input. Use the resulting motion and contact state to drive the visible response. Keep climbing, swimming, carrying, and station behavior under their existing owners. [Parkour controller](../../../features/runner/movement/parkour_controller.gd) · [Animation controller](../../../features/runner/animation/chibi_anim_controller.gd) · [Pose modifier](../../../features/runner/animation/chibi_pose_modifier.gd)

## ALS v4 reference

For G1 and G2, study how the ALS v4 community implementation uses actual speed to set stride length and animation playback rate. Use smooth walk-to-run changes, braking, and reversals as visual references while keeping steering responsive. Chibi’s gait follows resolved support-relative travel. [Stride and playback](https://github.com/PanicPetal/ALS-Community/blob/d044fcd9da572212be8de76f4d248063695a38d2/Source/ALSV4_CPP/Private/Character/Animation/ALSCharacterAnimInstance.cpp#L730-L767)

Study separate ground sampling and locking for each foot, with pelvis height adjusted to support both legs. Compare Chibi standing side-on on a ramp with one foot higher, then running across it at roughly constant elevation. On roots and rocks, watch whether each planted foot stays on its own contact point as the hips shift and the other foot swings. [Foot sampling, locking, and pelvis adjustment](https://github.com/PanicPetal/ALS-Community/blob/d044fcd9da572212be8de76f4d248063695a38d2/Source/ALSV4_CPP/Private/Character/Animation/ALSCharacterAnimInstance.cpp#L318-L520)

## Ordered implementation checklist

- [ ] **G1 — Ground sensing and step response.** Evaluate walking, running, and sprinting over starts/braking, 90° and 180° turns and reversals, diagonals, uphill/downhill/cross-slope travel, steps, and uneven support. Drive pose and stride from actual support-relative travel and planted-foot contacts, including on moving supports. The controller retains authority over speed and movement. Preserve the support foot while the body turns or changes height.
- [ ] **G2 — Authored poses and readable load.** First use the existing 35-bone rig and improve animation/pose weights. Author the missing walk, start, brake, turn, step, and duck poses. Use hips, torso, and arm balance to show acceleration, braking, turning, slope, and load without hiding the face or foot contact. Consider new exported bones only if a specific visible failure remains after pose authoring and weight correction.
- [ ] **G3 — Automatic step and duck.** Keep automatic step-up at the current 0.35 m maximum unless a separate approved tuning decision changes it. Duck automatically only when standing motion is blocked, the floor remains walkable, and the lowered body has a clear route. Permit the player to stop or reverse while ducking. Cap speed at regular run while ducking and restore standing only with full-body clearance. Jumps, vaults, and climb entry remain deliberate.
- [ ] **G4 — Clean state boundaries, presentation, and regression.** Keep the response scoped to grounded locomotion, clear state/contact history at reset and state changes, and make the response readable but restrained. Compare Baseline and Adaptive on the same fixtures, route, spawn, moving-fixture phase, inputs, renderer, and resolution. Recheck title-to-Atlas selection and ensure First Steps, Gym, building fixtures, climbing, water, carry, and existing station behavior retain their baseline behavior.

- [ ] **G5 — Handle facing independently of travel.** Use the actual ground-travel vector in Chibi’s visual facing frame for forward, sideways, and backward steps. Blend diagonals and keep the support foot loaded when direction changes. Plant both feet during small stationary camera changes and use a visible turn step for a substantial facing change. Keep the visual pose separate from the collision body and traversal probes, and ease it out on jump, vault, or climb entry. Use the IWALS lab’s camera-facing hold, release into sprint, and approximately 55° turn-step entry and 15° settle tolerance as comparison references. For course verification, let a repeatable fixture input specify the facing target and movement direction independently in both comparison modes. The existing lab key bindings stay in the lab.

## Motion response cues

| Player action or surface | Body response | Foot/support rule |
|---|---|---|
| Start and accelerate | A brief weight transfer and increasing stride. Running and sprinting gain energy without an instant pose snap | A planted foot may pivot or release, but must not slide along the support while bearing weight. |
| Brake, stop, and reverse | A clear deceleration and settling response. Reversal shows weight transfer before the new stride | Do not continue a walk cycle from input alone after resolved motion reaches zero. Resume on the opposite foot only after the prior support releases. |
| Sharp turn or diagonal | Hips and torso lead the change of heading. Arms counterbalance in proportion to speed and turn | Preserve the supporting foot through the turn where contact permits and keep the foot aligned with the ground. |
| Uphill, downhill, and cross-slope | Hips and torso react to support normal and direction of travel. Arms offer a small balance cue | Feet align to actual support and settle on the slope without floating, penetrating, or skating. |
| Step-up or uneven ground | A short, legible lift or recovery matched to the measured step and support surface | The foot follows the collision surface. Preserve the other support when it is planted. A step above the 0.35 m limit stays a deliberate obstacle. |
| Duck under a blocker | Lower the center of mass enough to clear the measured underside and retain directional control | Only enter duck when standing is blocked and lowered clearance exists. Stop and reverse remain available. Stand once the full-height capsule fits. |
| Moving support | Body response follows actual travel relative to the support | Track the support motion and preserve planted contact until release or transfer. Reset clears contact history. |

Keep motion variation readable at gameplay camera distance. Small irregularities can vary stride and balance. Use the measured contacts to keep the same inputs repeatable and the visible steps, grips, and landings aligned with collision.

## Rig and authored motion

The rig inspection found 35 deform bones and 36 clips in the runner export. Use the existing pelvis, spine, clavicles, feet and toes, and expressive face and secondary joints. Layer the start, stop, turn, step, and duck poses over the shared locomotion work. Add Blender-only controls if they help with authoring. If a named pose still visibly fails after skin-weight and joint checks, trial the smallest change in a source copy. Use a compatible Blender build and check Chibi, Jade, and Shaun, including wardrobe and existing clips, before changing the shared export. [Blender export workflow](../../references/blender-to-godot.md)

## Player-visible acceptance

- Across the course's measured fixture set, the player can walk, run, sprint, start, brake, turn sharply, reverse, and move diagonally with a body response that follows resolved travel.
- On slopes, roots, steps, and uneven ground, Chibi's feet follow the supporting surface and the hips, torso, and arms show enough weight and balance to make movement readable. A planted foot remains the visible support through turns where the contact allows it.
- A step at or below the existing 0.35 m limit can be stepped up consistently. An obstruction above that limit does not pull Chibi upward as if it were a small curb.
- A low overhead blocker causes ducking only when standing is blocked, the floor is walkable, and the lowered path is clear. The player can stop or back out and Chibi stands only after safe clearance is available.
- Jumps, vaults, and climbing remain intentional actions. Grounded animation does not steal control, fake contact, or leak into a climb, swim, carry, fall, or station state.
- Baseline and Adaptive can be compared under identical reset conditions on keyboard, gamepad, and landscape touch. Existing First Steps, Gym, and building-fixture behavior is unchanged outside the course-only opt-in.
