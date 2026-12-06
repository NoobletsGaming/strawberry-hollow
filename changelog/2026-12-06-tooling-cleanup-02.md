# Tooling cleanup · Checkpoint 2

**Owner** Codex · **Status** Planned · **Dependency** Verified, user-approved, published checkpoint 1

## Intent and starting point

Simplify authoring while keeping the same game models, materials, collision, animation and Scene Builder placements. Compare Blender 5.3 outputs from the same source-art revision in disposable directories.

- [ ] Share source-root resolution across the runner, scarf, woodland and wardrobe scripts, preserving the directory markers and flat-root behavior. Share runner and wardrobe animation-curve traversal.
- [ ] Share common selection, UV projection, descendant traversal, bake setup, and GLB options across the woodland boulder and mound exporters. Preserve per-exporter bake passes, materials, geometry, entry points and arguments.
- [ ] Compare generated GLB structure, meshes, materials, embedded textures, animation and morph data where applicable, and runner WAV hashes. Verify representative imports, wardrobe presets and Scene Builder placements in Godot and confirm shipped assets are clean.
- [ ] Record checks and present the checkpoint for review. After approval, review the staged diff, commit, and confirm remote publication.
