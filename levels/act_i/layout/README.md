# Act I survey blockout

The temporary meshes in `survey.tscn` show the scale and relationships of the
landmarks. Terrain is a separate scene. Edit `build_survey.py` and run
`python3 levels/act_i/layout/build_survey.py` from the project root to regenerate
both the survey and `levels/act_i/act_i.tscn`. The generator does not edit
terrain data.

Survey coordinates are east, north and height in metres. Godot uses east,
height and negative north. The south facade midpoint is the origin and the door is 3 m east. The pitch spans
east 16–68 and north 2–32. The walk follows north −5 and the near rail
north −3. The woodland centreline follows Volume III to (211, 79); the bank
runs east to (217, 79), dropping 2 m.

For this trial the creek head is at (155, 8), height +0.8, in the southern
woodland. It runs through (133, −4) and (109, −22) to (−92, −31) inside
the lake. This keeps the surveyed trail dry. The lake surface is −1.2 m.
The residential gate is a temporary boundary proxy.

Open the level with the sandbox launcher. `ReviewCamera` is the default
aerial view; `StreetReview`, `FieldReview`, `WoodlandReview` and
`WindowReview` are alternate Camera3D nodes. Set the desired camera current
for a local capture. The window view is at (4.2, 4.25, −2) in Godot
coordinates, looking 3 degrees south of east through the open casement.

The log at (115, 2) lies across the incoming trail. Its 1.2 m diameter
and 5 m length are shared by the mesh and static collision. The top is 0.55 m
above the path surface. The orange butterfly at (65, −5, 1.35) and the
pink ribbon at the bank grip are stationary visual markers. The level uses
a warm sun and a separate ambient colour for shaded surfaces.

To verify the route after regenerating the survey, run the sandboxed checks
from the project root with Godot 4.8.

```bash
GODOT="/Applications/Godot 4.8.app/Contents/MacOS/Godot"
"$GODOT" --headless --path . --script res://tests/run_all.gd -- --only test_act_i_routes
"$GODOT" --headless --path . --script res://tests/run_all.gd -- --only test_act_i_walk
```

For repeatable desktop and phone camera views, use the launcher with a
rendering window and inspect the resulting captures together.

```bash
"$GODOT" --headless --path . --script res://tools/launch.gd -- -- \
  --script res://tools/capture_act_i_route.gd -- --output=/tmp/act-i-route-review
```

The survey is a blocking study. The log and markers do not implement
character animation, a moving butterfly, story triggers or the bank fall.
Visual readability and player contact still require review in the game.

To regenerate terrain, use Godot 4.8 from the project root:

```bash
"/Applications/Godot 4.8.app/Contents/MacOS/Godot" --headless --path . \
  --script res://tools/launch.gd -- -- --headless \
  --script res://levels/act_i/terrain/generate.gd -- --replace
```

The --replace flag disables the overwrite guard and removes the existing
Act I region files before generating new ones. Preserve any manual sculpt
edits before running it. Without --replace the generator refuses to overwrite
existing regions.
