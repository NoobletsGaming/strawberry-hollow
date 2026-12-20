# Act I survey blockout

The temporary meshes in `survey.tscn` show the scale and relationships of the
landmarks. Terrain is a separate scene. Edit `build_survey.py` and run
`python3 levels/act_i/layout/build_survey.py` from the project root to regenerate
both the survey and `levels/act_i/act_i.tscn`. The generator does not edit
terrain data.

Survey coordinates are east, north and height in metres; Godot uses east,
height and negative north. The south facade midpoint is the origin; the door is 3 m east. The pitch spans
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
