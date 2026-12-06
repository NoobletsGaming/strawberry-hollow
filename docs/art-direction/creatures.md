# Creature art direction

## Player read

From the gameplay camera, a creature should be easy to distinguish by its body silhouette, face, and pose. Use motion to distinguish hovering, walking, and resting. At close range, use material marks and soft surface detail to reinforce its shape. Preserve that order of attention at landscape-touch size.

Pip is the fairy and rigging anchor for this pilot. Use [Pip’s editable source](https://github.com/NoobletsGaming/source-art/blob/main/resources/characters/pip/PipFairy.blend) to review the fairy proportions, face, dress, and wings beside the [playable Chibi](../../features/runner/chibi_runner.tscn). Develop insect silhouettes against species-specific references. For the proposed Bug Groomer encounter, judge the bee’s silhouette and fuzz with a working model at the close interaction distance.

## Silhouette and material

- Give each creature family a readable body shape, head and face placement, and movement profile. Keep fairy proportions, insect shells and wings, and spider legs distinct at a glance.
- Let pose, expression, and large wing or shell patterns carry recognition. Add close-range details where the player can inspect or act on them, such as bee fuzz during grooming or a painted wing pattern.
- Keep body colors and markings clear under the valley's neutral and low-light previews. Use broad value changes before fine texture so the creature remains readable against grass, flowers, bark, and water.
- Reduce material and animation cost for repeated or distant actors only after checking that the simplified silhouette and species cues still read.

## Blender and rig conventions

Verify the source dimensions, origin, forward axis, armature, and action ranges. Pip’s source uses `scale_length = 0.01` and a ground-level origin. The Blender 5.3 exporter retained the authored centimeter coordinates. Scaling the armature object alone caused a second scale on the skinned mesh while animation channels kept their authored values.

For Pip’s round-trip preview, export the armature, skin, materials, and named actions to GLB at the source coordinates. Place the imported scene beneath a `0.01` visual child. Keep the actor root at meter scale for placement and physics. Apply a 180° yaw to align the imported `+Z` front with a `-Z`-forward actor. Recheck posed bounds whenever the unit conversion changes.

Pip’s nine-bone rig uses `root`, `body`, `head`, `arm_l`, `arm_r`, `wing_l`, `wing_r`, `leg_l`, and `leg_r`. Export both named actions, `Anim_Pip_HoverWave` (frames 1–61 at 24 fps) and `Anim_Pip_Celebrate` (frames 1–49). The eight source material slots use color factors and export without image textures. Recheck linked images and packed resources when the source changes.

## Review in Chibi

Use the normal Godot import with Forward Mobile and place one creature beside the playable Chibi at authored scale. Check close expression, gameplay-distance silhouette, ground or water clearance, and each exported clip in motion. Repeat the view with a small group and record triangles, surfaces, materials, images, skeletons, animation players, and per-instance cost. Measure lower-cost material or geometry variants at the actual crowd count.

Use a neutral controlled preview first, then the same camera in First Steps Valley. Compare neutral lighting with a disposable grey-overcast or low-light preview. Review the landscape-touch view at the gameplay camera size. Keep behavior, interaction, villager coverage, and progression with the relevant gameplay and actor-state references. The [shared art rules](README.md) and [Blender-to-Godot handoff](../references/blender-to-godot.md) cover cross-category review and export evidence. For runtime transitions, read the [actor state-machine skill](../../.agents/skills/chibi-actor-state-machines/SKILL.md).
