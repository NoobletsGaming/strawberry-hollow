# Chibi gait audit

The audit runs a real `ChibiPlayer` with travel-facing presentation on an isolated flat floor. The launcher gives each run a throwaway save profile. Run from the project root, replacing the Godot executable and output paths as needed.

```sh
GODOT=/Applications/Godot.app/Contents/MacOS/Godot
"$GODOT" --headless --path . --script res://tools/launch.gd -- -- \
  --headless --fixed-fps 60 --script res://tools/character_baseline/chibi_gait_audit.gd -- \
  --mode=default --view=rear --out=/absolute/path/default-rear.jsonl
```

For a 60 fps movie, omit the child `--headless` and add `--write-movie /absolute/path/default-rear.avi` before the child `--script`. Repeat with `--mode=off` and with `--view=side` for matching views. The camera follows the actor's resolved facing, placing the rear camera behind the actor and the side camera to its right. The floor grid makes travel visible.

## Timeline

Each run uses the same 60 Hz input sequence. The 1,170 commanded ticks span 19.5 seconds.

| Stage | Ticks | Requested speed |
| --- | ---: | ---: |
| Settle | 60 | 0 m/s |
| Walk | 120 | 1.8 m/s |
| Jog | 120 | 3.2 m/s |
| Run | 120 | 4.8 m/s |
| Jog down | 100 | 3.2 m/s |
| Walk down | 100 | 1.8 m/s |
| Brake | 70 | 0 m/s |
| Turn | 100 | 3.2 m/s |
| Diagonal | 100 | 3.2 m/s |
| Cut | 100 | 4.8 m/s |
| Jump | 110 | 3.2 m/s |
| Stop | 70 | 0 m/s |

The jump input is pressed at the start of the jump stage. The accepted jump can occur later as the motor prepares it.

## Reading the trace

The JSONL contains metadata, stage events, per-physics-frame samples and a summary. Stage ticks start at zero. Samples include requested and resolved speed, position, velocity, facing, grounded and jump state, stride phase, lean, support and braking. Bone poses use skeleton space and include positions and rotations. Sole positions, normals and rotations use world space.

Sole height measures the configured sole contact frame's origin above the floor at world Y = 0. It is a rig contact measurement and can differ from the lowest visible skinned vertex. A loaded foot indicates a receiver target with load; an unloaded foot still has a measurable sole.

`default` uses the project's default ground-foot mode. `off` disables ground-foot correction while retaining the rest of the animation presenter and pose processing. It therefore does not represent a raw, unprocessed animation clip.
