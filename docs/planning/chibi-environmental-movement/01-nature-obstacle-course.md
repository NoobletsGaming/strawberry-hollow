# 01 · Nature Obstacle Course and production baseline

[Master checklist](TRACKER.md) · [Grounded movement](02-grounded-movement.md) · [Verification](05-verification.md)

## Player experience

The player can choose a quiet, solo Nature Obstacle Course from the Roaming Atlas, practice on varied natural surfaces, and restart a clean run at any time. The course is available in every build. The Atlas keeps **First Steps Valley** as its current default and preserves the existing controller-driven route to the Rooftop Gym. The new pin and postcard use captures made from the playable course so the destination preview matches what the player can explore.

The course is a dedicated local environment for repeatable movement reviews. It runs the production Chibi runner and reusable production stations. Put a safe hub near the start with short routes and clear reset points.

## Scope and boundaries

- Add one enabled, solo Atlas destination using the established menu/controller route. Keep First Steps Valley as `default_destination` and preserve the current Rooftop Gym launch route. [Atlas guide](../../gameplay/roaming-atlas.md) · [Atlas catalog](../../../config/roaming_atlas.json)
- Give the course its own scene, spawn, fixed local lighting, fixture timing, and short-lived course profile. Reset and course settings must not write a personal world save, change another level, or affect player-built objects.
- Use fixed lighting and a visit-local session outside the global world-time flow.
- Reuse the production runner and shared stations. Course-only movement selection must be explicit and opt-in at the course boundary. Baseline uses the existing production movement rules. Adaptive is opt-in for the course. [Shared runner](../../../features/runner/chibi_runner.tscn)
- Keep the visible surfaces and collision readable as one surface. Fixed terrain can use static-mesh collision. Use compound convex collision for moving fixtures and line up the collision lips with the visible grips.
- Prefer existing props or CC0 scenery. Record the source and license for new assets.

## Ordered implementation checklist

- [ ] **C1 — Atlas destination and postcard.** Add the all-builds solo Nature Obstacle Course pin/postcard from in-course captures. Preserve First Steps as the default and preserve the current controller navigation and launch route to the Gym. Verify the Atlas remains usable with keyboard, gamepad, and touch.
- [ ] **C2 — Independent course session.** Create a dedicated course scene and local session profile/reset boundary. Use the production runner and shared stations. Keep lighting and state local to the visit, including temporary carry-and-place fixtures. Register reusable fixtures in the [Scene Builder catalog](../../../Data/scene_builder/README.md).
- [ ] **C3 — Measured fixture layout.** Build the fixture set below with documented dimensions and matching visible collision. Use a course-local Terrain3D region for ground and banks. Use separate collision for the roots and boulders the runner needs to read.
- [ ] **C4 — Controls and deterministic reset.** Provide a checkpoint selector, **Baseline / Adaptive** comparison controls, and **Reset** on keyboard, gamepad, and landscape touch. Let the player select a profile and reset using each of those input methods. Both movement profiles start from the same deterministic course state. Reset restores the checkpoint's spawn, facing, comparison view, and moving fixture phase. Clear velocity, stale input, and contact and animation history.
- [ ] **C5 — Production baseline capture.** Before Adaptive movement changes are enabled, capture a repeatable Baseline run on the production runner. Record the scene/build, renderer, resolution, input device, route, fixed conditions, and evidence of movement and contact on the fixtures. This is the comparison record for [02 · Grounded movement](02-grounded-movement.md) and [05 · Verification](05-verification.md).

## Course fixture matrix

Measure in Godot metres after blockout and record actual dimensions beside the fixture. Use the dimensions below as the first blockout. Record both the visible surface and the collision surface, and resolve any difference that affects the test.

| Fixture | Proposed measured blockout | What it exercises and records |
|---|---|---|
| Flat and straight approach | A level 4 × 4 m pad and a 1.2 m-wide, 4 m-long lane | Start, walk, run, sprint, stopping distance, foot planting, turning in place, and reset alignment. |
| Steps and curbs | 1.2 m-wide steps with 0.40 m treads. Rises at 0.20 m, the current 0.35 m auto-step maximum, and 0.40 m | Approach speed, foot contact, body lift, and the visible boundary between automatic step-up and deliberate jump/climb. Confirm the live config value before building the final fixture. |
| Ramps and cross-slope | 1.5 m-wide ramps at 15°, 30°, 45°, and 50°. Include uphill, downhill, and a cross-slope pass | Support-relative travel, planted feet, torso/arm balance, walkable-floor boundary, and recovery when the surface is too steep. Current `parkour_config.gd` sets a 45° walkable-floor limit. |
| Sharp turns and reversals | Flat 1.2 m-wide lanes with 90° and 180° direction changes. Mark a 0.25 m and 0.50 m inside corner radius | Start into a turn, brake, reverse, diagonal approach, and keep the support foot stable while hips and torso turn. |
| Vaults and uneven landings | Reproduce the lab's 0.25 m and 0.50 m vaults with both straight and oblique approaches. Provide flat, step-down, and sideways-sloped landings | Compare the whole approach, vault, first landing plant, and next running stride. Include space to turn and brake without a checkpoint reset. |
| Gaps | Level 1.0 m-wide lips separated by 0.25 m, 0.60 m, and 1.00 m gaps | Measure takeoff/landing lips and recovery space. Baseline records grounded approach and edge response. Test assisted leaps with the shared transfer work in the [traversal checkpoint](03-climbing-and-traversal.md). |
| Overhangs | Straight, walkable passages with measured underside clearances at 0.50 m, 0.90 m, and 1.30 m for blocked, duck, and standing cases | Head/capsule clearance, whether ducking is needed, whether a standing route remains available, and whether the player can stop or reverse under the ceiling. Check clearances against the production rig before art lock. |
| Roots and boulders | Course-local Terrain3D banks plus several visible root ridges and rounded boulders. Log each ridge height, top width, slope, and boulder radius | Footing on irregular ground, small rises, around-the-side routes, and collision/art agreement. Keep Terrain3D data and edits local to this course. |
| Cliff and ruins | One exposed cliff face, one broken ruin wall, measured ledges and gaps, and a clear safe return route | Readability of handholds and ledges, silhouette against sky, collision at corners, safe fall/reset, and route choice. Keep intentional climbs distinct from walkable ramps. |
| Branch canopy and rock arch | One overhead branch traverse and one natural stone arch with reachable grips and a continuous smooth stretch | Actual grips must exist where hands can reach. Test release at the smooth stretch and clearance where the route goes beneath the arch. |
| Moving and balance fixtures | Include a translating platform, a rotating grip, a narrow balance beam, perch poles, a balance rope, and a swing | Moving-support velocity, phase-stable reset, balance and catch behavior, and transfers onto/off the station. Record start/end transforms, cycle time, beam width, rope length, and clearances. Use compound convex collision on moving fixtures. |
| Water, wind, and carry | A crossing from shallow water to swimming depth with a current, a crosswind lane, and a carry-and-place route over uneven ground | Record water depth, current and wind direction and strength, and object dimensions. Check swimming, bracing, and how Chibi walks with occupied hands. [World interactions](04-world-interactions.md) |

Connect the fixtures into short repeatable lanes with safe stopping space and clear return paths. Leave room for one continuous route through running, vaulting or climbing, uneven landing, and a switch into water or wind. Provide side approaches and detours so a player can test steering and recovery without following floor marks. It should allow each test to be repeated from the same approach without requiring a full course lap. Place movement-critical surfaces in plain view, then add optional foliage and licensed props without obscuring the contact silhouette.

## Player-visible acceptance

- The player can find and launch the solo course from the Roaming Atlas on every build, while First Steps still opens by default and the Gym remains reachable through its existing controller flow.
- The player can select a checkpoint, tell which comparison profile is active, and reset from keyboard, gamepad, or landscape touch.
- Reset returns the runner to the same position and facing, clears momentum and stale contact/animation state, and returns moving fixtures to the same phase. Repeating the same input produces a comparable run.
- Ground, roots, boulders, ramps, gaps, overhangs, grips, and station surfaces look like the surfaces that support or block the runner. Reachable grips support the runner and smooth undersides offer no catch.
- The course can be entered and left without changing the First Steps default, First Steps or Gym content, building fixtures, global time, or saved world data.
- A production Baseline route and its fixed test conditions are recorded before Adaptive changes begin. Record the capture links and platform coverage on the implementation issue.
