# Nature Obstacle Course fixture record

The course uses metres and +Y up. The trail runs from the safe hub near Z=+29 toward the moss arch near Z=-59. The four edited terrain regions live in `terrain/nature_course_data/` and use `FULL_GAME` collision. The course scene sets the light, sky color, ambient fill, and fog.

The scenery uses the shipped [woodland kit](../../assets/environment/woodland/manifest.json). The course adds measured primitives and uses the mesh surface for the large stock props.

Playable bounds are approximately X=-12..+12 and Z=-62..+33. The normal route runs south to north on the Z axis. The measured bays sit beside that route. A level trail pad bypasses the vault and overhang lanes, paired pads bypass each gap bay, and the branch grip and cliff ruins are optional side bays. The ground route through the irregular roots and the `Roots and Branches` checkpoint remain clear. Falling reaches the course-local recovery volume, which spans 200 x 200 m around the course and extends past the four terrain regions, then resets to the selected checkpoint.

## Measured movement matrix

| Fixture | Scene nodes | Authored measurements | Verification cue |
| --- | --- | --- | --- |
| Flat reference | `FixtureRoutes/FlatReferencePad` | 4.0 x 0.2 x 3.2 m. Top Y=0.2 m | Run, stop, turn, and repeat the same input line before other trials. |
| Step rises | `Step020`, `Step035`, `Step040` | 1.4 m wide x 0.45 m deep. Rises 0.20, 0.35, and 0.40 m from terrain | The `StepsAndGrades` checkpoint starts on the flat lead-in at Z=+15.45 m. Approach each rise at the same speed. The 0.35 m and 0.40 m cases bracket the production step limit. |
| Slopes | `Grade15`, `Grade30`, `Grade45`, `Grade50` | 1.3 m wide x 2.0 m long x 0.12 m thick. Uphill toward -Z. 15, 30, 45, and 50 degrees | Repeat uphill and downhill approaches. The nominal 2 m rise values are 0.52, 1.00, 1.41, and 1.53 m. Matching upper pads catch each slope. |
| Turns | `Turn90_*`, `Turn180_*` | Level 1.1 m wide lanes, with a 90-degree L and 180-degree U route | Compare speed retention on the right-angle and U-turn paths. |
| Vaults | `Vault025`, `Vault050`, `Vault050SideSlope` | 1.4 m wide x 0.50 m deep. Rises are 0.25 m and 0.50 m above the 0.20 m approach-pad top. The 0.25 m obstacle uses a 0.15 m step-down landing. One 0.50 m obstacle has a flat landing and the other a 9-degree cross-slope landing. | The added depth places the production runner’s top probe on the block. The high lane has continuous approach and landing collision and is authored for a real production SpeedVault. The 0.25 m lane remains a measured low obstacle if the unchanged production runner falls back to a jump or step-up. |
| Gaps | `Gap025_*`, `Gap060_*`, `Gap100_*` | 1.4 m wide x 1.0 m lips with 0.25, 0.60, and 1.00 m clear gaps. Lip tops are 0.60 m above the lower terrain | Use the west/east level bypasses to return to the approach. Fall recovery is local. |
| Overhangs | `OverhangFloor*`, `OverhangRoof*` | 1.8 m wide x 2.8 m long floor. Measured roof underside clearances 0.50, 0.90, and 1.30 m | Compare normal movement and slide clearance. The roof dimensions and lane floor are authored independently with matching box collision. |
| Irregular roots | `FixtureRoutes/RootBaseLane`, `FixtureRoutes/IrregularRootCrossings/*` | 4.0 x 0.2 x 4.7 m continuous base lane. Five fitted bark cylinders: radii 0.12, 0.15, 0.17, 0.19, and 0.24 m. Spans 2.2–3.5 m. Rotated across the trail | Cross each from both directions and diagonally. Each visible cylinder and its collision share one radius and length. |
| Overhead branch and ledge | `FittedWoodlandProps/OverheadBirchBranch`, `FixtureRoutes/BranchSideApproach`, `FixtureRoutes/BranchStep`, `FixtureRoutes/BranchGripAssembly` | Stock birch branch with collision generated from the imported mesh. 2.8 x 0.2 x 1.8 m side approach and 1.4 x 0.6 x 0.55 m step. Grouped face 2.0 x 0.9 x 0.18 m, 2.0 x 0.16 x 0.42 m lip, and 2.3 x 0.2 x 1.45 m landing | Reach the ledge with a repeatable normal jump from the west approach. The branch crosses the side lane overhead and has mesh-matched collision. This route is optional to the clear root path. |
| Fitted woodland rock | `FittedWoodlandProps/CreekBankBoulder`, `MossCliffShelf` | Stock woodland meshes with generated triangle collision from the exact imported mesh transforms | Walk around and climb only where the art surface supports it. Collision is generated from the visible mesh. |
| Cliff ruins wall | `FixtureRoutes/RuinWall*`, `FixtureRoutes/CliffRuinsApproach`, `CliffRuinsBypass`, `CliffRuinsReturn` | Broken-stone assembly with 0.5–1.7 m block heights, a 1.1 m wide lintel, footings, rubble sill, and open gaps. Each piece uses the same mesh and collision dimensions. | Traverse the optional ruins bay or return along the east bypass. |
| Stone arch | `FixtureRoutes/StoneArch` | The 3.2 m span has a smooth underside at Y=1.69 m. The west grip tops out at Y=0.9 m. | Walk through the center and approach the low grip from the side. |
| Crosswind | `WindField` | Local bounds half-extents 5 x 2.3 x 6 m. Steady +X flow at 2.4 m/s | Repeat the same jump/air control just inside and outside the marked wind lane. Session binds this course provider directly to the runner. |
| Translating platform | `FixtureRoutes/Moving/MovingPlatform` | 2.0 x 0.20 x 1.8 m. X travel span 2.4 m. 6.0 s round-trip. Authored phase 0 s. Deterministic reset | Repeat the same takeoff timing after reset. Only the course instance is in `nature_course_resettable`. |
| Rotating grip | `FixtureRoutes/Moving/RotatingGrip` | 1.8 m long x 0.14 m square. 8.0 s rotation period. Authored phase 0 s. Deterministic reset | Repeat the same grab/release timing after reset. Its runtime collision follows its visible bar. |

## Shared station and world fixtures

- `FixtureRoutes/StationPractice/BalanceBeam` is the production balance-beam scene, set to a 5.0 m span and 0.20 m diameter.
- `PerchPole` is the production pole fixture at 1.20 m high and 0.16 m radius.
- `BalanceRope` uses three production rope posts at 2.2 m intervals and the production route generator/collision.
- `RopeSwing` is the production swing scene with 2.4 m rope length. Its course instance is resettable. The shared scene now exposes a level-facing reset hook so a ridden line returns to rest when a checkpoint resets.
- `FixtureRoutes/Water/CurrentWater` uses the shared `WaterBody3D` surface/profile inside a 5 x 8 m outline, at surface Y=1.1 m and maximum depth 1.2 m. Its 1.2 m wide submerged shelf has top Y=0.6 m (0.5 m wading depth). The open bed remains deep enough for the production swim start. The `CurrentWater` checkpoint is at the safe approach at Z=-40.8 m. The level-local current flows -Z at 1.1 m/s. Water and current are visit-local and not time-driven.
- `RiverPebblePickup` uses the reversible course adapter with the shared `material.river_pebble` definition and model. Its pickup root is at Y=0.24 m to keep the production reach ray above the Y=0.20 m lane top. `PlacementSpot` has a tall overlap area rooted at Y=0.80 m, a 1.0 m square marker centered at world Y=0.25 m, and displays the same pebble model at world Y=0.46 m, resting on the lane. Placement consumes only the visit's pebble. Reset clears this visit's pebble and restores pickup and spot.

The two shared motion fixtures are also registered in Scene Builder. Their entry scenes contain visible authored box geometry for editor preview. Level instances supply their local dimensions and reset phases.

## Capture and verification

The normal Atlas launch uses the course-only Adaptive grounded movement profile with the shared production runner. For a same-build developer Baseline comparison, launch the project with `--nature-baseline` after Godot's `--` separator (for example, `godot --path . -- --nature-baseline`). This changes only the Nature Course visit and is not saved. Both runs use this scene's fixtures, checkpoints, camera, and reset path. The [production baseline](../../docs/benchmarks/nature-obstacle-course/README.md) includes the original clips, playback conditions, and exact cameras for the course pin and postcard.

For matched movement runs, use the pinned [reference inputs](../../docs/benchmarks/nature-obstacle-course/reference-inputs.json), restore the same checkpoint, runner position, velocity, Flow, fixture phase, and camera before each case, and repeat the input sequence at 60 physics ticks per second. Record the active profile and capture conditions with each result. The production baseline video records the pre-trial behavior. The [Adaptive comparison](../../docs/benchmarks/nature-obstacle-course/adaptive-comparison.md) pairs both profiles and records the replay inputs and measured outcomes.

Physics raycasts hit the branch grip, broken lintel, and stone span on their visible surfaces. A standing 0.28 m radius, 1.2 m high capsule swept through the centers of both arches without blocking.
