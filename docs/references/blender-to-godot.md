# Blender-to-Godot handoff

Use the [category guide](../art-direction/README.md) to choose a visual reference and the player-scale test. Record the expected runtime library and the editor or gameplay entry where the asset is used before changing files. Keep editable `.blend` sources and their linked inputs under `resources/` in the sibling [source-art checkout](https://github.com/NoobletsGaming/source-art). Check in the approved `.glb`, required runtime textures, importer settings and UID companions with their owning library. Level folders hold placements and local tuning. [World authoring and editor previews](world-authoring-and-editor.md)

## Make the export repeatable

1. Locate the current source, linked libraries, textures, and existing export script. Record the Blender build and asset provenance. Check dependencies before opening the scene on a different machine. Use Blender’s interface or the background executable. A Blender bridge can drive either workflow when it is available.
2. Work on a copy and export the intended collection or selected objects to a disposable directory. Record scene units, world dimensions, local origin, forward direction, object and material names, UVs, vertex attributes, and animation clips that downstream tools use. Preserve existing import identity when replacing the same runtime asset. Keep category-specific normal, foliage, texture packing, and rig choices in the relevant art guide.
3. Prefer the project’s existing exporter when the asset uses its material and import pipeline. The woodland tool calls for Blender 5.3 and accepts a separate output directory via `--output-root`. Its foliage exports carry normals, tangents, and active vertex colors, with materials resolved by the woodland manifest and post-import script. For a rigged creature, use a GLB export that includes the armature, skin, and intended animations. Inspect the result for missing or unintended assets before opening Godot. [Woodland exporter](../../tools/export_woodland_assets.py) · [Woodland post-import script](../../assets/environment/woodland/import_woodland.gd) · [Godot 4.7 model import](https://docs.godotengine.org/en/4.7/tutorials/assets_pipeline/importing_3d_scenes/available_formats.html)
4. Import the export in a disposable Godot copy. Run a clean import and instantiate it through the feature or scene that uses it. Check material assignments, scale relative to Chibi, contact points and bounds, and playback or terrain placement where applicable. Launch the affected level through the Atlas and exercise the referenced assets in an exported pack when they will ship.

For a woodland export, run this from the repository root with the documented Blender 5.3 build available. Record the installed version and compare scratch output with the existing manifest. The 5.2.5 LTS audit against game `efaa212` and source-art `3e16c99` found 57 texture keys. All 44 shared maps matched byte for byte. The additional 13 belong to `valley_ground`, which the exporter includes even for unused maps except the path mask. Both strawberry recipes wrote explicit zeroes for some omitted vertex tints. All 52 material dictionaries matched after applying the importer’s default of zero. Compare the actual export and rendered result before replacing the library. Use your actual scratch output directory. For a checkout elsewhere, pass `--source-root` with the art checkout or its resources directory.

```sh
blender --background --python-exit-code 1 --python tools/export_woodland_assets.py -- --output-root /path/to/disposable/woodland
```

After copying the selected runtime export and its required dependencies into a separate scratch Godot project, import through the protected launcher. Use the installed executable path on a machine where Godot or Blender is outside `PATH`.

From the scratch project, with the game’s `tools/launch.gd` and `tools/sandbox/` copied into it, run

```sh
godot --headless --path . --script res://tools/launch.gd -- -- --headless --import
```

Use the game’s test runner for tests. Keep source blends outside the scratch import project so Godot sees only the intended runtime files. For Act I, follow the [production guide](act-i-production.md) for approved IDs, scale, contact and evidence.

## Record the result

Keep a handoff record with the source-art and game revisions, source and output paths, selected objects and clips, export settings, Godot importer and wrapper scene, and reproducible verification steps. Use matched camera, time or animation pose, and lighting for visual comparisons. Report triangles and materials alongside texture memory and repeated runtime cost when those determine the asset budget. Distinguish per-texture estimates from GPU measurements and simulated mobile settings from physical devices. [Verification reference](desktop-mobile-verification.md)

Codex and Antigravity can discover the category skills under `.agents/skills/`. Their instructions link to these same project files so an author can switch agents or use Blender directly. In a shared workspace, keep temporary builds, renders, importer experiments, and modified copies of levels outside the production asset tree. [Antigravity workspace skills](https://antigravity.google/docs/skills)
