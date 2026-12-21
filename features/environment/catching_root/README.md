# Catching root

Place `catching_root.tscn` at the root's surveyed origin. Its StaticBody3D
owns the simple bark collision and the Grip and RibbonTip markers. The
imported visual is shared by the human catch and the enlarged miniature
study. Blender source and export instructions live in source-art under
`resources/act_i/catching_root/`. Export metres with X east, Y north and
Z up. Godot converts these to X east, Y up and negative Z north.

The Grip is at (0, 0.18, 0) metres and RibbonTip at (0, 0.12, 0) relative
to the root origin. The study places that origin at (-120, 0, 40) cm in
landing coordinates. The ribbon's fixed wrap and knot retain their imported
materials. Only the two tail meshes use UV.x to fade the flutter from zero
at the attachment to full motion at the free edge.

## Bark controls

The root exposes `grain_strength` for the painted palette's grain variation
and `relief_m` for the shading relief in local metres. Defaults are 0.55 and
0.0012 m. Set either to zero to compare against the imported colour. The
shader preserves the vertex palette, fades fine grain as it becomes too small
to resolve and scales relief with the instance. Roughness comes from the
imported bark material. The geometry supplies the broad ridges and collision
remains unchanged by these controls.

## Verification

Run `godot --headless --path . --script res://tests/run_all.gd -- --only test_act_i_catching_root`.
Compare the catch, sole and low reverse at the same time and light in Act I.
Check the knot stays fixed, the tails move gently and the bark retains its
broad shape at both scales. Inspect the root in neutral and low light and
check for shimmering at the gameplay camera. Physical device performance
and visual approval require a separate playtest.
