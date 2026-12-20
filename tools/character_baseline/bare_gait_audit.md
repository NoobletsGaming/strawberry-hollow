# Bare gait source audit

Run from the project root through the isolated launcher. Supply an absolute
output path outside the project if the evidence should remain untracked.

```sh
godot --headless --path . --script res://tools/launch.gd -- \
  -- --headless --script res://tools/character_baseline/bare_gait_audit.gd -- \
  --out=/tmp/chibi-bare-gait.json
```

The audit samples the raw source for eight directions at each gait and both
90-degree pivots at 120 evenly spaced times per clip. It also measures a copy
of forward jog from the presenter's mounted local animation library, including
pelvis lift, arm fitting and jog contact correction.
The model is at the origin. No physics, terrain, IK or blend graph is applied.
The source and prepared clips are never saved or modified in place.

The JSON records per-foot sole heights using the same rig offsets as
`ChibiPosePreset`. Heights are world metres for the isolated model. Foot and
ball joint heights, pelvis height and yaw, and foot travel ranges are also
recorded. The stance estimate requires a sole within 4 cm of that foot's
sampled minimum and backward foot movement relative to the pelvis along the
requested direction. The swing estimate is the remaining fraction. These
thresholds are diagnostic and do not establish actual contact. Pivot clips
have no travel direction, so their reported stance fraction only uses height
and should not be interpreted as a loaded stance. Directional clips may
have different source axes or mirrored motion.

Cadence uses the presenter's cycle distance and UAL rate cap at the requested
speed. It describes the isolated gait at a speed endpoint, with two steps per
cycle. The source's native duration is recorded separately.

Forward clips include the minimum distance from elbow or hand joints to the
pelvis-to-neck segment and sampled skinned vertex separation between the
forearm/hand and torso. The latter uses a deterministic reservoir of up to
240 vertices per region and the source skin weights. It is unsigned and
sparse, so it cannot establish penetration or guarantee surface clearance.

## Historical reference findings (0f0340e)

These numbers describe the earlier preparation at commit `0f0340e` and precede
the current contact corrections. Run the audit again for current measurements.

At 1.8, 3.2 and 4.8 m/s, forward walk, jog and run give 2.67, 3.81 and 5.00
steps/s respectively. Raw sole ranges in millimetres are walk −0.68 to
75.56 on both feet, jog left −43.83 to 128.29 and right −46.10 to 127.77,
and run −2.56 to 193.82 on both feet. Prepared jog ranges are left 20.17 to
192.29 and right 17.90 to 191.77. These measurements exclude runtime ground
alignment.

Forward sampled vertex separation in millimetres is walk 31.07 left and
5.76 right, raw jog 0.90 left and 1.42 right, run 1.97 left and 4.44 right,
and prepared jog 19.31 left and 5.01 right. The raw pivots turn the pelvis
approximately +90 and −90 degrees over two seconds. The JSON contains all
directional measurements and stance sample indices.
