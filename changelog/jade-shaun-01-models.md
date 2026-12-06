# Jade and Shaun · Model proportions and clothing

**Player intent.** Recognize both characters from the front, profile and behind, alongside Chibi.

**Approved art.** [Jade turnaround](<../source_art/concept_art/Jade and Shaun/Jade reference.png>) · [Shaun turnaround](<../source_art/concept_art/Jade and Shaun/Shaun reference.png>) · [garden selfie](<../source_art/concept_art/Jade and Shaun/Garden selfie reference.png>). SHA-256 comparison verified each archived PNG against the selected original.

**Decision, 2026-11-28.** Shaun approved checkpoint 1 and requested the unrigged models beside Chibi for a proportion review.

## Work and evidence

- [x] **Align references and establish scale.** Use the two corrected turnarounds for geometry and the final garden selfie for materials, smiles and clothing. Import the three views as orthographic guides, align soles and eyes, and reconcile drawn-view differences against the front silhouette.
- [x] **Block out both bodies against Chibi.** Begin separate Jade and Shaun Blender masters under source_art/. Compare blockouts with source_art/ChibiRunner.blend in its rest pose. Match soles, shoulder pivots and hand reach before adding silhouette differences through head shape, hair, boots and clothing.
- [x] **Model the approved outfits and silhouettes.** Sculpt Jade’s auburn waves, round glasses, plum puff sleeves, black bodice, lace and short flared skirt. Give Shaun distinct curl masses, rolled white sleeves, charcoal waistcoat with tan trim, pink tie and dark trousers. Keep lace in a material and glasses in separate geometry.
- [x] **Compare three views and rear-camera lineup.** Capture matched orthographic views and one rear gameplay-size lineup with Chibi. Check head/body ratios, the gap between each arm and torso, and eye visibility through Jade’s lenses.

## Review record

2026-11-28 · The corrected sheets supply the model silhouettes. The garden selfie supplies the expression and outfit reference. Each master contains three packed orthographic image guides in a hidden Outliner collection. Open the collection for tracing.

The native Chibi file uses 0.01 m per Blender unit. In its rest pose the shoulder, elbow and wrist landmarks on each side are at |X|/Z of 10.5/48.0, 17.2/41.2 and 23.2/35.2. Both characters use these arm landmarks and the same sole plane. The standing heights are a proposed artistic choice for this review.

The first studio pass exposed clipping around Jade’s corset and Shaun’s waistcoat. The fitted waistcoat now follows the shirt with a curved V opening and individually positioned buttons. Jade wears green eyes and separate clear lenses, and Shaun has brown eyes and a clean-shaven face.

### 2026-11-28 · Proportion review

Built and reopened [Jade](../source_art/Jade.blend) and [Shaun](../source_art/Shaun.blend) in Blender 5.3.0 on Windows. Verified both masters contain three packed guides and zero armatures or armature modifiers. Both stand on Z = 0. Heights to the highest hair vertex are 1.0705 m for Jade and 1.1332 m for Shaun. Chibi measures 1.1935 m including the tuft. Jade’s hem, sleeve coverage, corset, packed floral sleeve texture, and back hair tips were revised after the first captures.

[Orbit the linked Blender lineup](<../source_art/concept_art/Jade and Shaun/Checkpoint 1/Lineup.blend>) · [Front lineup](<../source_art/concept_art/Jade and Shaun/Checkpoint 1/Front lineup.png>) · [Jade turnaround](<../source_art/concept_art/Jade and Shaun/Checkpoint 1/Jade turnaround.png>) · [Shaun turnaround](<../source_art/concept_art/Jade and Shaun/Checkpoint 1/Shaun turnaround.png>) · [Rooftop Gym rear camera](<../source_art/concept_art/Jade and Shaun/Checkpoint 1/Gameplay rear.png>)

Studio images use Blender Cycles, 16 samples, the same orthographic scale and a 1230 × 720 frame plus caption. The lineup file resolves all three relative library paths. Verified normal Title → Play → Atlas → Rooftop Gym → Play entry. A temporary harness placed the static models either side of the original runner at spawn and captured its chase camera in Godot 4.7.2, Forward Mobile/Vulkan, Windows, 1280 × 720. The headless gameplay suite reported 340 passed, 0 failed.

**Review pending.** Check the relative height, head size, and silhouettes beside Chibi. Movement and deformation checks belong to checkpoint 2. Await Shaun and Jade’s proportion decision before the checkpoint commit, push and rigging.

### 2026-11-28 · Requested adjustment

Shaun asked for both characters to closely resemble Chibi’s proportions, with soft, rounded forms and connected silhouettes. Rebuilt the head and neck from the original rest mesh, retained Chibi’s eye and cheek placements, and used the original torso, sleeve, hand, lower-leg and shoe surfaces as the body base. Refit the costumes to the rounded torso and merged the hand and shoe components into continuous surfaces. The vertex comparison found zero displacement on each character's head, neck, nose, sampled eye contour and cheek against Chibi. Recheck the new silhouettes in the studio lineup and the rooftop rear camera before review.

**Revised captures and measures.** Reopened both Blender masters and verified the packed guides, smooth shading, sole plane and absence of armatures. Jade now stands 1.1258 m to the crown, Shaun 1.1728 m to the curls, and Chibi 1.1935 m to the tuft. Chibi’s main hair crown measures approximately 1.126 m. Jade has one continuous sculpted hair mass with a softly scalloped lower edge and a single rounded skirt shell. Shaun’s curl roots, hands and trouser legs have smooth joins. The studio and rear captures above now show this revision. The [matched side profiles](<../source_art/concept_art/Jade and Shaun/Checkpoint 1/Profile lineup.png>) show the head depth, posture and shoulder junctions at the same scale.

The final rooftop comparison used the committed game baseline at d109a007 in a temporary worktree with the same renderer, camera, resolution and common 0.01 unit conversion. The active shared worktree had concurrent runner edits referencing missing expression/UI scripts. The comparison masters and renders live in the main workspace. Checkpoint 1 is implemented and verified; art approval, commit and push are pending. Next action is the requested proportion review before rigging.

### 2026-11-28 · Jade’s likeness and pastel wardrobe

Shaun requested a closer match to Jade’s approved turnaround and softer clothing colors. Keep the Chibi head, eye placement and limb proportions. Compare the side part and wave silhouette in all three views, open the smile to the sheet’s expression, and fit a pastel interpretation of the sweetheart bodice, puff sleeves, lace and fluted skirt. Review the ankle-boot shape, buckles and eye reflections in the same studio framing. Capture the revised lineup and gameplay view before proportion approval.

**Implemented for review.** Revised [Jade.blend](../source_art/Jade.blend) with a raised auburn side part, cheek-framing S waves, layered back curls, an open smile and painted green irises. Fitted the dress waist and sweetheart edge, added three gold closures, blush gathered sleeves, pale patterned lace, a longer dusty-lilac fluted skirt, and rose-taupe ankle boots with shaped toes and strap buckles. The choice of mauve for the bodice preserves contrast. The hair sculpt retains its editable high-resolution surface with a simplification modifier for review. Corrected the exported hair albedo after the first Mobile capture rendered it white.

**Checks.** Reopened the unrigged master in Blender 5.3. Verified the previous head, eyes, cheeks, neck, hands and legs by vertex comparison. Measured the crown at 1.1464 m. The linked lineup resolves the updated Jade collection. Rerendered the [turnaround](<../source_art/concept_art/Jade and Shaun/Checkpoint 1/Jade turnaround.png>), [front lineup](<../source_art/concept_art/Jade and Shaun/Checkpoint 1/Front lineup.png>) and [profile lineup](<../source_art/concept_art/Jade and Shaun/Checkpoint 1/Profile lineup.png>) under the existing studio conditions. The [rear gameplay capture](<../source_art/concept_art/Jade and Shaun/Checkpoint 1/Gameplay rear.png>) shows the auburn hair and lilac dress at the standard 59° camera, 1280 × 720, Godot 4.7.2 Forward Mobile on Windows. Title through Atlas into Rooftop Gym opened in the active project. Concurrent rooftop edits referencing a missing rooftop_reactions.gd caused suite errors (164 passed, 23 failed); the isolated d109a00 baseline passed 340/340 and provided the reference level for the final capture.

**Review pending.** Await Jade’s likeness and palette decision. The checkpoint commit and push follow user approval.

### 2026-11-28 · Shaun’s likeness and formalwear

Shaun requested the same polish pass after reviewing Jade. Use his corrected clean-shaven, brown-eyed turnaround as the likeness reference. Rework the large forelock and overlapping curls around the ears and nape, give him an open smile, and fit a charcoal waistcoat, folded shirt collar, rolled sleeves and blush tie. Finish the trousers and shoes; inspect all three views, the linked lineup and the rooftop rear view before checkpoint approval.

**Implemented for review.** [Shaun.blend](../source_art/Shaun.blend) now has swept chestnut forelocks and layered curls that turn around the exposed ears and nape. The clean-shaven face has a raised brow arch, packed painted brown eyes and an open smile. Fitted the folded ivory collar and blush tie within a charcoal V-neck waistcoat, rounded the rolled cuffs and wrist transitions, and shaped the trouser breaks and cocoa dress shoes. The existing base head, eye contours, cheeks, neck and hands matched the previous master in vertex comparisons. Blender 5.3 reopened the unrigged model with all three packed guides. The linked lineup loaded the revised 101-object Shaun collection. His crown measures 1.1810 m, against Chibi’s 1.1935 m including the tuft.

**Visual checks.** Reviewed the [turnaround](<../source_art/concept_art/Jade and Shaun/Checkpoint 1/Shaun turnaround.png>), [front lineup](<../source_art/concept_art/Jade and Shaun/Checkpoint 1/Front lineup.png>) and [profile lineup](<../source_art/concept_art/Jade and Shaun/Checkpoint 1/Profile lineup.png>) in the matching Cycles studio, 1230 × 720 before captions. The [rooftop rear capture](<../source_art/concept_art/Jade and Shaun/Checkpoint 1/Gameplay rear.png>) used the active checkout, Godot 4.7.2 Forward Mobile on Vulkan, 1280 × 720, the 59° gameplay camera and the shared 0.01 model scale. The title-to-rooftop flow and pause/resume passed. The gameplay suite passed 337 of 340 checks; the outstanding failures cover saved wall approach steering and the base-flow vault and mantle phases.

**Review pending.** Await the player’s decision on the revised Shaun and the lineup before the checkpoint commit, push and body rig.

### 2026-11-28 · Shaun’s casual pastel outfit

Shaun requested a pastel shirt and three-quarter-length pastel trousers. Propose an untucked powder-blue short-sleeved shirt with a soft open collar, pale sage trousers ending at mid-calf and low cream sneakers. Work from the current Shaun.blend and use the existing Chibi proportions and ankle positions. Remove the waistcoat and tie, shape the trouser hems and model the exposed calves. Reopen the master and inspect front, profile and rear renders, the linked lineup and the rooftop camera. Both knees should be covered and bare lower legs visible between hems and shoes at gameplay scale. Await palette and outfit-plan approval before modeling.

**Outfit approved and modeled, 2026-11-28.** Shaun selected the [casual outfit sheet](<../source_art/concept_art/Jade and Shaun/Shaun casual outfit reference.png>). Updated [Shaun.blend](../source_art/Shaun.blend) with an open powder-blue camp collar, chest pocket, three ivory buttons, turned short sleeves, rolled sage chinos, visible calves and low cream lace-up sneakers. Packed all three casual views into the existing orthographic guides. Vertex comparison confirmed the head, hair, eye outlines, neck and hands match the preceding sculpt. Blender 5.3 reopened the 1.181 m unrigged model and resolved all three linked masters in Lineup.blend.

**Verification.** Rendered the [turnaround](<../source_art/concept_art/Jade and Shaun/Checkpoint 1/Shaun turnaround.png>), [front lineup](<../source_art/concept_art/Jade and Shaun/Checkpoint 1/Front lineup.png>) and [profile lineup](<../source_art/concept_art/Jade and Shaun/Checkpoint 1/Profile lineup.png>) with the established Cycles cameras at 1230 × 720 before captions. The roll sits at approximately 12.6 cm above the sole plane, with about 5 cm of bare calf above the sneakers. Verified the crop in the [rooftop rear view](<../source_art/concept_art/Jade and Shaun/Checkpoint 1/Gameplay rear.png>) at 1280 × 720 with the 59° Forward Mobile gameplay camera. The active checkout passed the title-to-rooftop menu flow and pause/resume. The full suite recorded 337 passes and three movement failures involving saved wall approach steering, the base-flow vault phase and wall-kick pose progression. The rendered checkpoint awaits user review before rigging, commit and push.

### 2026-11-28 · Jade’s curtain bangs and hazel eyes

Shaun corrected Jade’s likeness after reviewing the lineup. His latest direction supersedes the earlier side part and green eye color. Start from Jade.blend, part the auburn fringe near the center, and taper the sweeping ends into the longer waves beside her glasses. Paint the packed iris texture with amber-brown centers blending to olive at the edges. Use the existing glossy catchlights. Inspect a front portrait for color through both lenses, check the fringe against the rims in profile, and review the refreshed turnaround and lineup at their established scale. Await approval of this sculpt and color plan.

**Implemented after approval and correction, 2026-11-28.** Shaun specified a part on Jade’s own left. The final sculpt places the opening on the viewer’s right in a front view, with a fuller sweep over Jade’s right brow. Both lenses show the new packed 512 px hazel iris painting with amber-brown centers and olive rims. Blender 5.3 reopened the unrigged master and linked lineup. Face, neck, eye contours, hands and legs passed vertex comparisons with the preceding sculpt. Jade stands 1.1308 m to the crown.

**Render evidence.** Checked the [portrait](<../source_art/concept_art/Jade and Shaun/Checkpoint 1/Jade portrait.png>) at 950 × 860 and refreshed the [turnaround](<../source_art/concept_art/Jade and Shaun/Checkpoint 1/Jade turnaround.png>), [front lineup](<../source_art/concept_art/Jade and Shaun/Checkpoint 1/Front lineup.png>) and [profile lineup](<../source_art/concept_art/Jade and Shaun/Checkpoint 1/Profile lineup.png>) in the matched Cycles studio. Verified the final side-part [rear gameplay view](<../source_art/concept_art/Jade and Shaun/Checkpoint 1/Gameplay rear.png>) in Godot 4.7.2 Forward Mobile, 1280 × 720, 59° FOV. The menu-to-game flow and 340/340 gameplay checks passed for this art review.

**Review decision, 2026-11-28.** The player closed the standalone plan in favor of Shared Wardrobe. This checkpoint is retained as the original art record. The [approved shared fit and likeness refinements](wardrobe-01-fit.md) document the art carried forward into the playable versions.
