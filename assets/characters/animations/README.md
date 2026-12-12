# Chibi UAL animation library

`chibi_ual_library.tres` is the shared `AnimationLibrary` for the 115 selected
Quaternius Universal Animation Library (UAL1 and UAL2) clips. The runner
mounts it on Chibi's existing `AnimationPlayer` as `ual`, giving clips names
like `ual/Walk_Fwd` and `ual/Slide_Enter`. The requested `Slide_Enter` slot
uses UAL2's `Slide_Start` source clip.

Each animation is stored as a small binary resource under `clips/`. The
selection and exact source mapping are in `ual_selection.json`. The generated
`ual_import_manifest.json` records source-file SHA-256 hashes, CC0 provenance,
loop mode, root-track motion, target bone coverage and the retarget settings.
Quaternius publishes both packs under CC0 1.0. The source packs live outside
the project. Git tracks the Chibi retargets. [UAL1](https://quaternius.com/packs/universalanimationlibrary.html) · [UAL2](https://quaternius.com/packs/universalanimationlibrary2.html)

To preview a clip in the editor, open an editable copy of Chibi's model scene,
add `chibi_ual_library.tres` as `ual` in the AnimationPlayer library manager,
and select a clip in the Animation panel. A standalone pose preview can use a
library path such as `animation_player.play("ual/Crawl_Fwd")`.

## Regenerate

Use Godot 4.7.2 and point the generator at the local folder containing
`UAL1_Source/` and `UAL2_Source/`.

```sh
godot --headless --path . --script tools/generate_chibi_ual_library.gd -- --source-root /path/to/animations
```

The generator reads Chibi's actual GLB rest pose and the source T-pose for each
pack. It retargets each local quaternion delta through the source and Chibi
rest axes, aligns forward from Chibi's toe direction, and scales translations
from the source Hips height to Chibi's pelvis rest height. Source-only finger
and helper leaf tracks are omitted because Chibi has no corresponding bones.

The library stores root tracks on Chibi's `root` skeleton bone for preview.
The gameplay controller owns `CharacterBody3D` movement and facing.
For Adaptive traversal, the controller mounts in-memory aliases for the fitted
root-motion clips and removes only their `root` bone tracks. The original UAL
clips and manifest keep the authored root paths for clip fitting and timing;
the aliases let the pose blend over the controller's approved capsule path.

## Verify

```sh
godot --headless --path . --script tools/generate_chibi_ual_library.gd -- --verify
godot --headless --path . --editor --quit
```
