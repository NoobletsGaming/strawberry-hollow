# Course fixture helpers

`measured_box.tscn` is a course-private box fixture. Its `fixture_size` drives both `BoxMesh` and `BoxShape3D` in metres. Use it for measured steps, vaults, pads, lips, and overhang tests.

`BranchUnderholdLower` and `BranchUnderholdUpper` reuse `measured_box.tscn` under the course's branch assembly. Their visible 1.8 x 0.16 x 0.16 m boxes and convex collision shapes match. Keep the front edge reachable from the west side; the body root is shared with the branch wall so all contacts remain local to the optional route.

`root_ridge.tscn` is a course-private low bark cylinder. Its radius and length exports update both the visible cylinder and cylinder collision. Use it for irregular root crossings without changing shared movement rules.

`stock_mesh_collision.gd` attaches static triangle collision to each `MeshInstance3D` under a fitted stock woodland prop. It keeps imported local transforms and mesh geometry, so large rock/arch collision follows the visible runtime asset. Use it only on static props.

`course_moving_grip.gd` is a resettable course-only `AnimatableBody3D` with one visible box grip and a matching convex box shape. It moves along its exported `travel_axis`, returns over `cycle_seconds`, and adds a phase-aligned yaw. `reset_fixture()` restores `start_phase_seconds`; `fixture_phase_seconds()` and `set_fixture_phase_seconds(seconds)` support exact local replay. Its lane and blocker are course geometry and it reads no world-clock, save, or gameplay progression state.

The seam wraps use untagged `measured_box.tscn` panels, caps and shoe rails. Keep the split joints flush and the rails shallow enough for the approach and capsule sweep. A short return rail covers the exposed end of the outside front panel. The runner measures the adjoining faces, shimmies to the edge, then transfers weight through overlapping hand grips. Releasing or reversing early brings Chibi back along the same curve.

The grip-route test traverses each turn in both directions. It runs first with the full rails, then with bare panels for vertical shoe presses, and finally with only the caps for free legs. Each rendered turn pose must have a collision-valid loaded hand. The test checks each loaded palm and shoe against its support-local target after the pose stack. It also checks the capsule path and probes the pelvis, spine and head for obstruction.

`course_wind_field.gd` and `current_water.gd` provide the local steady wind and water current. The course root owns wind binding. Neither provider reads the global clock, saves state, or needs phase reset.

`placement_spot.gd` is an Area3D limited to the player's inventory in this visit. It exposes `bind_runner`, `can_place`, `try_place`, and `reset_fixture`. It delegates placement geometry to `course_build_layout_adapter.gd`, which uses the shared in-memory `BuildLayout.check` and `BuildLayout.commit` rules, then resets by rebuilding that layout. Neither script registers a save participant, calls colony progression, or writes a world-save record.
