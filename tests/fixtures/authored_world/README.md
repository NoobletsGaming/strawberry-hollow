# Four-cell authored-world fixture

The fixture covers the four 64 m cells with X and Z indices −1 and 0. Its height is `(X + Z) / 128` metres, so a continuous surface crosses the two axes without a step. Chibi starts at world position `(4, 1.5, 4)` and settles onto the slope. Each cell has a shared fungus marker at its centre.

The beam is anchored at `(8, 0.5, 2)` in cell `(0, 0)`, which holds its placement. Its stored 6 m length crosses into cell `(0, -1)`.

| Identity | Value |
| --- | --- |
| Level | `9b92ecba-85bc-496e-b0cc-96dce0954e02` |
| Revision | `98010111-8e8e-400c-9a9f-24b9bd35effa` |
| SHA-256 of `world.json` | `ddeb09cea936f97f00947c5060d425df008f06536423018973cad27d3c815565` |
| Catalog | `sh.chibi` 1.0 |

Run `godot --headless --path . --script res://tests/run_all.gd -- --filter authored_world_loading` to exercise a local copy. The test reopens the encoded revision, walks each seam in both directions, and tries invalid sources with the local world active.

For a native export check, copy `world.json` and `chunks/` under `authored_worlds/origin_fixture/` in a scratch export checkout. Give the test Atlas a solo `origin_fixture` world pin using the level, revision and hash above, plus a `bad_origin_fixture` pin using a different hash. Include `tests/test_authored_world_loading.gd` as the export's QA scene-tree script or exercise both pins from the normal Atlas controls. The script accepts `--exercise-atlas` and uses the packaged fixture when present. Record the exported version, renderer and platform.
