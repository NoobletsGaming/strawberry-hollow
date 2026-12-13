# First Steps pilot fixture

This is a private, deterministic review fixture for issue #172. It contains
four signed 64 m cells at `(-1,-1)`, `(-1,0)`, `(0,-1)`, and `(0,0)`. Its
content-addressed chunk files and `world.json` are regenerated with
`python3 tests/fixtures/first_steps_pilot/generate.py`.

The route starts beside oversized leaf shrubbery and strawberry plants, follows
a warm woodland path to a short, meandering 48 m creek, crosses it on a
walkable leaf bridge set among mushroom caps, creek stones, and moss mounds,
then loops around the creek tip and ends at the ancient oak. A tuned balance
beam, warm path paint, mossy creek banks, and layered woodland foliage use
shared game catalog assets. Chunk ownership and the terrain sample grid
continue through both signed axes.

| Identity | Value |
| --- | --- |
| Level | `a4a71921-ec1b-496a-a172-000000000172` |
| Revision | `c8d9f234-074c-4ef8-bef8-000000000172` |
| Manifest SHA-256 | `2eff9cbb954c14b449f5f2aeb1b92debd30ce7168df623fd7c0a33d3d442863f` |
| Required catalog | `sh.chibi` 1.2 or newer |
| Atlas review key | `first_steps_review` |

Run the sandboxed regression from the Strawberry Hollow project root:

```sh
godot --headless --path . --script res://tests/run_all.gd -- --only test_first_steps_pilot
```

For a scratch export, include this fixture under
`res://authored_worlds/first_steps_review/`, then run the same test with
`--exercise-atlas` to verify Title → Atlas → valid pinned launch, rejected hash
recovery, disposable edits, and reset. The exporter owns its temporary Atlas
catalog overlay. The production Atlas configuration remains untouched.

The test writes a copied fixture and all playtest edits only to its runner
sandbox under `user://`. Reset discards the in-memory terrain, paint, foliage,
and placement changes. No fixture or revision is written to the external
`level-first_steps` repository.

For a hands-on designer review, open the postcard in the scratch build, enter
Developer Mode with three Berry presses on Title, and enter a playtest. Raise
and paint the signed origin, brush a Forest Floor foliage layer near the creek's
south bank, and move the oversized leaf shrub. Reset the playtest and check the
beam, bridge collision, terrain, plants, and transforms return to their authored
state. End the playtest without saving.

For a player walkthrough, launch the scratch build with a throwaway profile:

```sh
godot --path . --script res://tools/launch.gd -- --save-profile first_steps_pilot_review
```

Open the `first_steps_review` postcard and follow the warm path from the start
clearing to the creek at `x=-16, z=20`. Cross the walkable leaf bridge north to
the signed-origin cells, continue east to `x=32`, loop south around the creek
tip, and finish beside the ancient oak at `x=34, z=-10`. Desktop uses the
standard keyboard controls; landscape touch uses the on-screen movement pad.

Rollback is limited to discarding the throwaway playtest. The pilot fixture is
read-only content under `tests/fixtures/first_steps_pilot`; the public Atlas
and external `level-first_steps` repository remain unchanged.
