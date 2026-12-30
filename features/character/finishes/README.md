# Hero finishes and clearing poses

The shared Chibi visual applies private material copies at instantiation. The
native model, rig, wardrobe, and animation resources stay intact. The finish
uses a subtle knit texture, a hair fibre normal, softer cloth highlights, and
clearcoat on the goggle lenses. The Pip helper preserves the imported mesh,
facial shapes, and textures while adding leaf backlighting and fine veins.
Call `PipFinish.apply(visual)` after the fairy enters the scene and its palette
has been applied.

`clearing_seat_pose.gd` layers the optional clearing pose over the authored
GroundSit clip. Call `chibi_legs` after placing the pelvis, then `chibi_hands`
before any acting hand is aimed at the cheek. The fourth argument of
`chibi_legs` controls the close-shot thigh extension. Set it to `1.0` for
native proportions. Foot targets stay on the floor. `chibi_clasp` and
`chibi_goggle_touch` are optional gestures for hands free of props.
`pip_kneel` folds the legs beneath the skirt, and `pip_floor_y` estimates the
lowest knee or toe for placement. `pip_clasp` is available after the dipper
has left her hands.

The visual references are study 024, `024-clearing/render.png`, study 009,
`009-pip/wings-ABC.png` panel B with a little C transmission, and study 007,
`007-chibi/materials.png` and `hoodie.png`. The close shot uses the source
models' proportions, with a bounded thigh extension for the knee silhouette.
The source art and binary model files are unchanged.

`test_hollow_portrait_finish.gd` checks the private Chibi materials and Pip's
leaf finish. The existing fairy and departure tests cover the native rig,
facial shapes, wardrobe, and embroidery. Visual review remains important for
the hand wraps, shoe contact, and lighting.
