# First Steps · Eight woodland trees

**Owner** Codex · **Status** Final sculpt revision user-approved · **User-approved checkpoints** 1/1

Players should recognize the tree species and their growth habits from the First Steps camera. Up close, the trees should read as soft, sculpted botanical forms, with bark that follows the wood, moss that hugs the roots, and small shoots at ground level.

## Starting point

- Use `source_art/concept_art/Trees/Set 1.png` for Hollow Oak, Weeping Willow, Woodland Fir, and Berry Rowan. Use `source_art/concept_art/Trees/Set 2.png` for Broad Elder, Forked Birch, Leaning Creek Tree, and Tiered Hazel. Panel labels identify the trees. The written request governs the deliverables.
- Use `source_art/ValleyTrees/Valley_ElderTree.blend` and the First Steps valley scene for scale and visual context. Use the existing ValleyRoot work and approved Moss Boulder and Moss Mound variants as secondary references for bark relief and moss materials.
- Author in installed Blender 5.3 using native mesh, material, and instancing tools. Use the existing woodland tools as a reference for import and scale checks. The Blender deliverables require no additional plugin. The project declares Godot 4.7 with the Mobile renderer.

## Foliage references

Use the concept sheets for silhouette, branching, canopy placement and sculpted finish. Use the botanical sources below for leaf outlines and attachment to shoots. Compare one representative spray per tree side by side before duplicating foliage into the crowns.

| Tree | Foliage to model | Botanical reference |
| --- | --- | --- |
| Broad Elder | Common elder foliage on the fantasy umbrella-shaped trunk. Compound leaves with a few pairs of broad, pointed, softly serrated leaflets and a terminal leaflet. | [NC State Extension](https://plants.ces.ncsu.edu/plants/sambucus-nigra/) |
| Forked Birch | Small, tapered, roughly triangular to diamond-shaped single leaves with softened double teeth and alternate placement. | [NC State Extension](https://plants.ces.ncsu.edu/plants/betula-pendula/) |
| Leaning Creek Tree | Approved common alder foliage. Broad single leaves that widen toward a rounded, subtly notched tip, with shallow teeth. | [Kew](https://growwild.kew.org/plants/common-alder), [Minnesota DNR](https://www.dnr.state.mn.us/invasives/terrestrialplants/alder.html) |
| Tiered Hazel | Broad, nearly round single leaves with a slight heart-shaped base, a short pointed tip and soft double teeth. | [NC State Extension](https://plants.ces.ncsu.edu/plants/corylus-avellana/) |
| Hollow Oak | Broad leaves with deep, rounded side lobes and a slight pair of basal lobes. | [NC State Extension](https://plants.ces.ncsu.edu/plants/quercus-robur/common-name/english-oak/) |
| Weeping Willow | Long, narrow, tapered leaves with understated fine teeth, spaced alternately along hanging twigs. | [NC State Extension](https://plants.ces.ncsu.edu/plants/salix-babylonica/) |
| Woodland Fir | Short, flat needles with blunt, rounded tips, attached individually along the twig and grouped into chunky sprays. | [Forestry Commission](https://cdn.forestresearch.gov.uk/1972/03/fcbk033.pdf) |
| Berry Rowan | Compound leaves with more pairs of slimmer, rounded-oblong leaflets than the elder, plus one terminal leaflet. Keep coral-orange fruit clusters visible. | [EUFORGEN](https://www.euforgen.org/species/sorbus-aucuparia/), [Woodland Trust](https://www.woodlandtrust.org.uk/trees-woods-and-wildlife/british-trees/a-z-of-british-trees/rowan/) |

## Model and review the complete collection

- [x] Block all eight at common metric scale with origins at ground contact. Shape Broad Elder around two spreading boughs and a flared base. Keep Forked Birch's unequal low fork open and add sparse horizontal markings and curled bark edges. Sweep Leaning Creek Tree sideways over an open span, with long opposing roots and staggered low boughs. Give Tiered Hazel three offset tiers over a compact base, with forks visible between tiers.
- [x] Shape Hollow Oak with heavy buttress roots and a modeled recess behind a rounded rim. Arch the Willow's upper branches and leave openings between its long tapered leaf curtains. Shape the Fir as a soft taper with staggered, down-swept skirts, lifted tips, and short rounded needle sprays. Keep the Rowan airy, with visible fine forks, paired rounded leaflets, and a few coral-orange berry clusters.
- [x] Blend trunk, branch, and root transitions and follow the growth with broad shallow folds. Check the leaf shape and attachment of all eight source sprays, then build a few thick, cupped or folded variants per species and instance them with varied placement. Add separate lobed moss cushions with tapered edges, clustered bump and olive-to-golden-green variation, plus two or three short-stemmed shoots with round-ended cupped leaves per tree.
- [x] Save and reopen `source_art/ValleyTrees/FirstSteps_Tree_Collection.blend`. Check all eight named collections, ground-level origins, relative dimensions, and separately editable wood, foliage, moss, shoots, and berries where present. Confirm the foliage instances share their editable source geometry.
- [x] Render `FirstSteps_Tree_Set_1.png` and `FirstSteps_Tree_Set_2.png` beside the master, following the original panel order with one shared orthographic camera scale and framing convention, warm grazing light, and a neutral backdrop. Render `FirstSteps_Tree_Closeup.png` of the Hollow Oak base to show cavity depth, grain, moss lip, and shoots. Inspect renders for canopy gaps, readable branch forks, ground contact, and moss seating. Rotate the oak in Blender to inspect the cavity geometry from an oblique view.
- [x] Use the normal Godot entry to reach First Steps and check the gameplay camera. Check the authored trees at comparable distance in a temporary local preview, and record the platform, renderer, render dimensions, captures, and any limits of the preview. The requested package is Blender source and review artwork. Runtime placements, collision and palette registration are outside this checkpoint.
- [x] Present the master and three renders for review.
- [x] Record the final art approval and close the checkpoint with its dedicated commit on the tracking branch.

**Player-visible acceptance.** Each tree is identifiable at the same camera scale, the oak has a visibly recessed hollow, and the roots, raised moss, and shoots read as a connected base.

## Dated record

**2026-11-28** Reviewed both concept sheets, the Git baseline, First Steps scene references, woodland tools, and installed Blender version. Existing changelog, level, and woodland edits are in progress in the shared workspace. The next action is user approval of this plan before modeling. Implementation, render verification, and checkpoint approval are pending.

**2026-11-28** The user flagged the leaf types in the concept sheets before modeling. Added botanical references and a side-by-side spray check. Common alder is proposed for the creek tree because the prop name describes its shape and setting. The revised plan is awaiting approval.

**2026-11-28** User approved the revised modeling plan and both updated concept sheets, and selected common alder for Leaning Creek Tree. Blender work started. Final checkpoint review is pending.

### 2026-11-28 · Blender art review

- [Blender master](../source_art/ValleyTrees/FirstSteps_Tree_Collection.blend) · Reopened in Blender 5.3 on Windows. The workshop has eight named, asset-marked collections, metric scale, origins at ground level, and separately editable wood, foliage, moss, shoots and Rowan berry clusters. Each species uses three source spray meshes linked across its crown. Both approved foliage sheets are packed into the master. Tree heights range from 7.0 m (Leaning Creek Tree) to 8.4 m (Woodland Fir).
- [Set 1](../source_art/ValleyTrees/FirstSteps_Tree_Set_1.png), [Set 2](../source_art/ValleyTrees/FirstSteps_Tree_Set_2.png), and [Hollow Oak close-up](../source_art/ValleyTrees/FirstSteps_Tree_Closeup.png) · Cycles with OptiX. Both 2244 × 1564 sheets use unscaled 1120 × 780 panels and the same 14.45 m orthographic camera width. The close-up is 1440 × 1024 and uses an oblique view. Inspected the eight source sprays side by side and checked both sheets for silhouette, branch openings, root contact and moss placement. A frontal mesh ray and an oblique ray hit the oak interior. The frontal hit lands about 0.61–0.90 m behind the two sampled points on the rim.
- Godot 4.7.2 · The title-to-atlas-to-First-Steps flow passed, including pause/resume and return to title. The test also reported a journal projection error and an ObjectDB exit warning. The gameplay suite passed 370 checks with zero failures.
- The local Windows Vulkan Mobile preview rendered all eight temporary GLB copies at 960 × 600 using the game's 59° camera field of view and a 13.3 m stand-off. The preview used shared glTF meshes with individual node transforms and flat material approximations for silhouette comparison. The GPU-instancing export produced missing foliage in that preview, so the captures use the shared-mesh export. Runtime materials, collision, placement and performance budgets are outside this checkpoint.
- Review decision pending. The revised plan and alder choice were approved before modeling. No checkpoint commit or push has been made.

### 2026-11-28 · Sculpting revision requested

- [x] Add rounded growth-aligned bark folds to the eight tree meshes, with extra attention to the oak rim and buttresses.
- [x] Refine moss cushion relief and add short velvety tips. Add secondary veins to the broadleaf sprays and refine the near-view shoots.
- [x] Compare revised renders with the previous views at the same camera settings. Recheck the wood connections and hollow geometry in Blender and compare silhouettes in the existing Godot Mobile preview. Return the master and three updated renders for review.

The user asked for a moderate increase in visible detail and sculpting across the collection. The approved species, leaf outlines, overall forms, scene scale and camera settings remain the reference for this revision.

The revision adds physical growth-aligned folds to all eight wood meshes, with stronger relief on the elder, oak and alder and finer relief on the birch. The birch lenticels were reseated on the revised bark. Moss cushions have fuller crests and separate moss tip meshes. Broadleaf sprays and ground shoots have modeled secondary veins.

Reopened the revised master in Blender 5.3 and verified that all eight trunk meshes remain connected and manifold, the three spray variants per species are linked, and the revised moss parts are independently editable. The oak cavity measured 0.66–0.90 m behind the sampled rim points. Reviewed both 2244 × 1564 sheets and the 1440 × 1024 oak close-up against the first pass at the same camera settings in Cycles/OptiX.

The Godot 4.7.2 Vulkan Mobile check rendered all eight revised props in the temporary 960 × 600 preview at 59° and 13.3 m with simplified materials. The title and First Steps flow passed with the same journal projection error and exit warning. The gameplay suite passed 370 checks with zero failures. The four revised art files replace the prior review copies at the paths above. Awaiting user art approval for the checkpoint commit and push.

### 2026-11-28 · Resculpt for closer reference match

- [x] Rework the primary forms of all eight trees using the original sheets for silhouettes and the approved foliage sheets for species identification. Strengthen the sweeping elder, oak and alder buttresses, shape the oak opening into an irregular rolled rim, and vary the lighter trees' trunk profiles and relief.
- [x] Rebuild the crown profiles with overlapping curved sprays and clearer individual masses. Keep the birch V, willow curtain gaps, fir skirts and rowan forks readable. Deepen and reseat the moss cushions and retain the small shoots.
- [x] Compare all eight in the same orthographic framing, inspect the oak opening and connected wood geometry, and recheck the First Steps camera in the local Mobile preview. Return the revised Blender master and matched renders for art review.

The user requested a stronger sculpting pass that gets closer to the original reference images. Keep the approved foliage species and the editable collection structure.

The third art pass uses the original sheets for the larger forms and the approved species sheets for leaves. Widened the oak and elder root bases, added swept relief and secondary incised seams to the bark, rolled and skewed the oak opening, and reshaped the alder into a stronger overhang. Layered more linked foliage sprays into the crowns with fuller edges, swept the fir tips up, and added a soft needle leader. Increased moss cushion volume and reseated the moss tip meshes on the revised wood.

Reviewed the updated master and the two 2244 × 1564 review sheets and 1440 × 1024 oak close-up in Blender 5.3/Cycles with OptiX. Used the same 14.45 m orthographic width and framing and a warmer grazing key. All eight trunk meshes are connected and manifold. Front and oblique test rays hit the recessed oak interior. The central ray reached about 1.02–1.56 m behind the sampled rim points.

All eight meshes rendered in the Godot 4.7.2 Vulkan Mobile preview with flat material approximations at 960 × 600, 59° field of view and 13.3 m distance. The normal game entry reached First Steps. The menu-flow test passed and reported the same journal projection error and exit warning. The gameplay suite passed 370 checks with zero failures. The revised master and three renders replace the prior review copies at the paths above. Art approval and the checkpoint commit and push are pending.

### 2026-11-28 · Rounder roots, softer grooves and fuller crowns

- [x] Round and overlap the root buttresses on the eight trees and soften the bark cuts, retaining the primary growth folds.
- [x] Tilt the carved oak hollow from lower left toward upper right in the review view. Keep the opening visibly recessed and reseat moss and shoots against the roots.
- [x] Fill the crowns with linked foliage drawn from the approved species. Review elder leaflet pairing, birch teeth and outline, alder tip notches, and hazel leaf bases in a close view.
- [x] Repeat the matched Blender renders, cavity and wood mesh checks, and the Godot Mobile silhouette check. Return the revised master and review sheets.

The user requested these changes after reviewing side-by-side concept and render comparisons. The approved species and editable collection structure remain the reference.

Rounded the root tips and fused overlapping lobes into the wood on all eight trees. Softened the grooves without removing the larger growth folds and reseated cushions, moss tips and shoots. Added crown volume with linked spray geometry, keeping the willow curtains, birch fork, fir skirts and Rowan branch openings. The four-spray render confirmed compound elder leaves, simple toothed birch leaves, notched common alder leaves and broad hazel leaves with a pointed tip and heart-shaped base. The alder notch and hazel base were emphasized during this pass.

Reopened the master and verified eight connected, manifold trunk meshes in Blender 5.3. The oak hollow remained recessed about 0.99–1.49 m behind the two sampled sides. Upper cross-sections of the recess were about 0.22 m to the right of the lower sections. The two 2244 × 1564 sheets and 1440 × 1024 close-up were rendered with the same orthographic framing and Cycles/OptiX settings. Reviewed the new renders alongside the original concept sheets.

All eight silhouettes rendered in the local Godot 4.7.2 Vulkan Mobile preview at 960 × 600 with simplified materials. The normal menu flow reached First Steps and passed with the existing journal projection error and exit warning. The gameplay suite passed all 370 checks. The new review sheets and master are awaiting user art approval before commit and push.

### 2026-11-28 · Final art approval

User approved all eight revised trees after reviewing the rounded roots, softer bark, fuller crowns, tilted oak hollow and species-specific foliage. Approval covers the editable Blender collection, both matched review sheets and the Hollow Oak close-up. The checkpoint commit is titled `Approve First Steps woodland tree collection` and targets the current tracking branch, `origin/main`.
