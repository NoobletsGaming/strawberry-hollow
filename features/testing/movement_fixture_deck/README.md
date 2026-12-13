# Movement Fixture Deck

`movement_fixture_deck.tscn` is a reusable, self-contained set of character movement fixtures. The scene builds its gym-styled visual and collision geometry from the authored measurements in `movement_fixture_deck.gd`. Add the root scene to a level on an open, connected surface. Rooftop Gym places it at `(28, 0, 1)`.

The root script exposes these methods:

- `build_fixtures() -> void` creates the geometry and dynamic supports once. It is called by `_ready()` and is safe for a level generator to call after adding the deck to a temporary scene tree.
- `get_route_start(route_id: StringName) -> Marker3D` returns a stable named start marker.
- `reset_dynamic_fixtures() -> void` restores all supports with `reset_fixture()` to their authored phase.

The `RouteStarts` children also appear as ordinary `Marker3D` nodes for level and test callers. Available markers are `FlatReference`, `Grade30DualPlant`, `Overhang50`, `Overhang90`, `Overhang130`, `CrossSlopeVault`, `SmoothSpanUnderside`, `SmoothCrownUnderside`, `IrregularRoots`, `SteppedRockWest`, `SteppedRockEast`, `BranchUnderside`, `OutsideSeam`, `InsideSeam`, `MovingGrip`, `FixedGrip`, `MovingPlatform`, `FixedPlatform`, `Gap025`, `Gap060`, and `Gap100`.

Measured route geometry lives under `FixtureRoutes`:

- `StepsAndGrades` includes 0.20, 0.35, and 0.40 m steps and 15°, 30°, 45°, and 50° ramps. Each ramp is 1.3 m wide, 2.0 m long, and 0.12 m thick, with matching approach and high landing pads.
- `OverhangTests` includes paired approach/floor/roof/exit assemblies at 0.50, 0.90, and 1.30 m clear height. Each roof underside is measured from the matching floor's top collision surface.
- `VaultTests/Vault050SideSlope` is a 1.4 x 0.5 x 0.5 m obstacle rising 0.50 m above its connected 0.20 m approach. Its 1.6 x 0.2 x 1.4 m landing is tilted 9° across the lane.
- `IrregularRootCrossings` contains five collision backed round rails with visible radii and lengths matching their colliders. `CreekBankBoulder` is a faceted, gym-painted contact surface with trimesh collision generated from its visible mesh.
- `BranchGripAssembly`, `SeamRoutes`, `StoneArch/SmoothSpan`, and `ArrivalRootArch` cover underside contacts, untagged corner turns, and smooth surfaces that reject an unsupported grip while still colliding with the runner.
- `Moving` contains paired fixed and moving platforms, a rotating grip and counterpart, and translating/rotating grips with matching blockers. Moving support scripts expose `reset_fixture()`, `fixture_phase_seconds()`, and `set_fixture_phase_seconds(seconds)` where applicable.

The scene depends only on shared feature content. It does not set a level movement profile or bind a runner. The level owns its placement, waypoint, input profile, and trial sequence. The `Gameplay` Scene Builder collection registers the entry scene for reuse.
