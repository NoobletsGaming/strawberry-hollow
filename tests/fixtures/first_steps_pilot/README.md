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

For a scratch PCK, include this fixture under
`res://authored_worlds/first_steps_review/`. Run the scripted pinned-launch,
edit, reset, and exit replay through the sandbox launcher:

```sh
godot --path . --script res://tools/launch.gd -- \
  -- --headless --main-pack /absolute/path/to/review.pck \
  --script res://tests/run_all.gd \
  -- --only test_first_steps_pilot -- --exercise-atlas
```

The test creates its Atlas catalog overlay under `user://tests` and checks
Title → Atlas → valid pinned launch, rejected hash recovery, disposable edits,
and reset. The production Atlas configuration remains untouched.

The test writes a copied fixture and all playtest edits only to its runner
sandbox under `user://`. Reset discards the in-memory terrain, paint, foliage,
and placement changes. No fixture or revision is written to the external
`level-first_steps` repository.

The current UI has no controls for the authored root's `begin_playtest`,
`reset_playtest`, or `end_playtest` methods. The `--exercise-atlas` regression
above drives those APIs in its disposable sandbox: it raises terrain across
`(x=0, z=0)`, paints around `(x=6, z=6)`, brushes a Forest Floor foliage layer
near `(x=12, z=12)`, and moves the oversized leaf shrub. It resets and verifies
the authored terrain, plants, beam, bridges, and transforms return, then ends
playtest without publishing a revision.

For an interactive player walkthrough, the scratch PCK needs a review-only
Atlas entry named `first_steps_review`. Launch it with a throwaway profile:

```sh
godot --path . --script res://tools/launch.gd -- \
  -- --main-pack /absolute/path/to/review.pck
```

Open the `first_steps_review` postcard. From the start at `(x=-4, z=-4)`, follow
the warm path to the walkable leaf bridge near `(x=-16, z=20)`. Continue along
the path to `(x=-16, z=28)`, then follow `z=28` through `(x=8, z=28)` to
`(x=32, z=28)`. Follow the path from there to `(x=32, z=-10)` and finish beside
the ancient oak at `(x=34, z=-10)`. Desktop uses the standard keyboard
controls; landscape touch uses the on-screen movement pad.

Rollback is limited to discarding the throwaway playtest. The pilot fixture is
read-only content under `tests/fixtures/first_steps_pilot`; the public Atlas
and external `level-first_steps` repository remain unchanged.
