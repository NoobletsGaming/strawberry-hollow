# Tooling cleanup · Checkpoint 2

**Owner** Codex · **Status** Closed on 2026-12-07 · **Review** User-approved, verified and published · **Baseline** Published Checkpoint 1 `ddd94ba`

## Intent and starting point

Simplify authoring while keeping the same game models, materials, collision, animation and Scene Builder placements. Compare Blender 5.3 outputs from the same source-art revision in disposable directories.

- [x] Share source-root resolution across the runner, scarf, woodland and wardrobe scripts, preserving the directory markers and flat-root behavior. Share runner and wardrobe animation-curve traversal.
- [x] Share common selection, UV projection, descendant traversal, bake setup, and GLB options across the woodland boulder and mound exporters. Preserve per-exporter bake passes, materials, geometry, entry points and arguments.
- [x] Compare generated GLB structure, meshes, materials, embedded textures, animation and morph data where applicable, and runner WAV hashes. Verify representative imports, wardrobe presets and Scene Builder placements in Godot and confirm shipped assets are clean.
- [x] Record checks and present the checkpoint for review.
- [x] After approval, review the staged diff, commit, and confirm remote publication.

## Implementation and verification on 2026-12-07

- `tools/blender_common.py` holds source-root selection and legacy/layered action f-curve traversal. All four entry points retain their existing directory markers and one-argument resolver interfaces. `tools/woodland/_moss_export_common.py` holds the shared selection, UV projection, bake flags and GLB settings. The boulder and mound scripts retain their own cage settings and bake passes.
- The active sibling checkout lacked the two moss masters. Both rounds used pinned source-art `5e6bd4e523bb36f99f899fedf51655607542818d` from a disposable checkout. Verified all 353 resource LFS hashes. Blender 5.3.0, build `02f0899d78e3`, ran both exporter versions from outside the game checkout with matching arguments.
- Runner GLB with 36 actions, all 16 WAVs, four scarf outputs, all three wardrobe presets and all six moss GLBs matched byte for byte. The 52 woodland GLBs retained identical JSON and non-tangent buffers, and textures and companion files matched byte for byte. Maximum tangent component difference was 0.000100017, the same as two runs of the original exporter. Checked all marker families for checkout, direct resources and flat paths and preserved both action layouts and curve order.
- Regenerated assets imported in a clean Godot 4.7.2 scratch project. Scene Builder passed 212 collection checks and 18 terrain placement checks. Stock shipped assets passed the wardrobe suite. Pairing meshes from either exporter version with the shipped face transition resource reproduced the same fall-expression failure and vertex count warnings. Baking 8 endpoint poses and 12 transitions from the regenerated meshes in the disposable project restored all 129 wardrobe checks. The shipped face bake remains intact.
- At the GLB export boundary, both the mixed and Shaun fit runs matched all 24 scaled actions and their 3,132 curves before and after, including keyframe values and Bézier handles. The full keyframe snapshot SHA-256 for both fits is `37c5e682a6e7b1efbd8389c130e5bb73ecd2a99058ea89a423b6b9a8c5a0dfae`. Each fitting proof also produced a byte-identical GLB in matching runs with 60-frame sampling. Both GLBs carried 24 animations and passed the native mouth morph validation. The 60-frame option was applied only in scratch. Stopped the full-density diagnostic runs after the sampled and keyframe checks passed.
- Local logs and disposable inputs and outputs are under `/tmp/chibi-blender-refactor.MvAbSH/`. The game and source-art asset files have no workspace changes.

## Review on 2026-12-07

The user approved the Blender refactor and requested publication of Checkpoint 2, followed by closing the tooling cleanup in the changelog.

## Publication and closeout

Reviewed the staged diff and confirmed the published Checkpoint 2 commit `6d2e47d9f1fd2004f405460e0744dc5449abfebc` on `origin/main` on 2026-12-07. Both checkpoints are approved and complete.

Moved the tooling cleanup to Completed work. The root index retains 12 entries. The two older index entries remain available in the pre-closeout changelog at `6d2e47d9f1fd2004f405460e0744dc5449abfebc`. [First Steps nature and mechanics](2026-12-05-first-steps-scenic-trees.md) · [Rooftop portrait and book](2026-12-04-player-map-portraits-book.md)
