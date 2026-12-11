
## Nature Obstacle Course terrain

`nature_course_terrain.tscn` and `nature_course_data/` are the course's independent copy of the four-region designer starter. The playable scene uses that local copy with the shared woodland four-slot texture palette and full-game terrain collision. The course authoring pass keeps the measured route surface at its 0 m datum, paints the continuous Warm Path trail (slot 1), Creek Earth around the wading pool (slot 2), and Mossy Stone accents (slot 3), and lifts a soft creek shoulder and rolling forest banks outside measured footprints.

After importing Terrain3D in the editor, regenerate the course-owned regions with:

```sh
godot --headless --path . --script res://tools/generate_nature_course_terrain.gd
```

The generator writes only `nature_course_data/`, saves four 64 m regions, reopens them, checks the trail/creek paint and bank heights, and compares the protected `designer_starter_data/` region hashes before and after. Do not point the course scene at either First Steps dataset.
