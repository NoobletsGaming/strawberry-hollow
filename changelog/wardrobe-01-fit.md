# Shared wardrobe fit

**2026-11-28 · Approved plan, in progress.** Establish that a player can combine signature pieces across all three characters and keep movement readable in Chibi’s existing animations. Use the current Blender masters as inputs to a separate mixed-outfit scene.

1. Extract Chibi’s hoodie, scarf and hands with their existing weights. Bind Jade’s face, left-parted curtain bangs and glasses and Shaun’s cropped chinos, exposed calves and sneakers to the same deform armature. Keep the pieces independently selectable and preserve the source masters.
2. Render the resulting outfit standing, at a sprint stride and hanging overhead. Inspect glasses against bangs, hands against hair, scarf against hood, and skin transitions at the calves and shoes.
3. Load the proof with the existing Godot runner. Verify bone and animation binding, exercise movement, and record test results, renderer, captures and remaining fit issues. Review the actual poses before preparing the full wardrobe.

### 2026-11-28 · Blender fit verification

The [editable proof](<../source_art/wardrobe/Mixed fit.blend>) combines Jade’s auburn hair, glasses and hazel eyes, Chibi’s mint hoodie, gloves and scarf, and Shaun’s cropped sage chinos and sneakers. Rebuild from the original ChibiRunner master with [build_fit.py](../source_art/wardrobe/build_fit.py), which calls [fit_parts.py](../source_art/wardrobe/fit_parts.py). Use [render_fit.py](../source_art/wardrobe/render_fit.py) on the resulting scene to recreate the [1500 × 830 Cycles pose sheet](<../source_art/wardrobe/Mixed fit poses.png>).

Blender 5.3.0 verified all 35 rest bones against the original armature. All 62 meshes have normalized deform weights. The sheet samples idle frame 1, sprint frame 6 and ledge hang frame 45. The first sprint exposed a gap at the rolled cuffs. Sharing the knee blend between each cuff and its pant leg closed it. Lifting the low sidelock tips behind the hands cleared the remaining fingertip contact across all 24 sprint frames. Hair mesh validation removed four duplicate faces from the reduced copy.

### Godot gameplay verification

The review loads the Blender GLB on the normal Rooftop Gym runner before its rig binder starts. Its 24 native clips use the same rest skeleton as the production model. The review attaches 12 additional clips from the production animation library, including SlothHang. The export converts rest bones, animated translations, mesh coordinates, shape keys and object offsets from authoring centimetres to gameplay metres. The mixed model measures 1.131 m tall including hair, compared with Chibi’s 1.194 m. Pelvis rest height matches at 0.258 m.

The runner reached 7.8 m/s in LocomotionGait. On the rooftop overhead line it entered RopeHang and kept both hands at least 0.14 m above their shoulder joints while the input stopped and reversed. The stowed scarf bound to material surface zero. The baseline Godot gameplay suite passed 370/370, and the title-to-rooftop menu flow passed.

The rooftop facial-reaction driver expects Chibi’s original mouth surface. The proof displays Jade’s fixed smile. Testing face selection with the production expression driver carries forward to the playable presets checkpoint.

Godot 4.7.2 on Windows rendered the [1280 × 720 rooftop line capture](<../source_art/wardrobe/Mixed fit Hang side.png>) with Forward Mobile and Vulkan on an RTX 4070 Ti SUPER. The corrected export preserves the mint hoodie, lavender gloves and peach scarf. To repeat, first run the Blender builder above, then run Godot from the project root with `--path . --rendering-method mobile --resolution 1280x720 --fixed-fps 60 --script source_art/wardrobe/verify_fit.gd`.

### 2026-11-28 · Jade review adjustments

The player likes Jade’s current look and requests Chibi’s original mouth for expressions. They also suggested subtle wind response in the long hair. Bring Jade’s mouth integration forward into this checkpoint. Fit the original mouth surface to her face and route the existing expression driver to it. Verify a resting smile, a contrasting rooftop reaction and the return to rest.

Use the existing Godot spring and runner wind systems to give the lower side and back locks a small delayed sway. Anchor the crown and left-parted bangs. Compare matching still-air and windy captures, show the hair settling after a gust, and repeat sprint and hang checks for clearance around glasses, scarf and gloves.

**Review state.** The player approved implementation of both adjustments on 2026-11-28 and requested expression stills and a short wind clip.

### 2026-11-28 · Revised fit and motion evidence

Rebuilt the mixed-fit Blender scene with Chibi’s original weighted mouth, material and six morph targets in place of the static smile and tongue. Adjusted the depth of the Happy and Focused targets to clear Jade’s cheeks. The runner binder and juice driver select the mouth independently of the scarf. The existing Chibi expression library supplies the visible mouth drawings during expressive poses. The camera check caught partial occlusion on the first fit; centering the drawings on the mouth and moving them forward by 8 mm restored the full smile and gasp. The rooftop drop triggered a fall reaction on Jade, caught the ledge, and returned her mouth to rest.

Four directional shape keys affect the side and rear locks, tapering to zero toward the crown. The runner filters the sampled wind over time. Maximum displacement is about 2.4 cm standing and 1.3 cm at full sprint. A diagonal gust at the initial maximum touched the glove on sprint frame 7. At the final limits, cardinal and diagonal checks found no hand intersection over the full 24-frame sprint and the sampled idle and ledge-hang poses. All 61 meshes bind to the original 35-bone rig. The normal sprint and overhead-line check and the 370-test gameplay suite passed.

Godot 4.7.2 Forward Mobile/Vulkan captured the [expression sheet](<../source_art/wardrobe/Jade expressions.png>) and [five-second breeze clip](<../source_art/wardrobe/Jade hair in wind.mp4>). To reproduce the source frames after building the GLB, run `--path . --rendering-method mobile --resolution 840x720 --fixed-fps 60 --script source_art/wardrobe/verify_fit.gd -- --jade-preview`. The portrait camera hides the dive goggles and level dressing. The wind clip holds the runner in place and samples the real hair response at 20 fps. The peak shape weight was 0.712 and settled below 0.0001.

**Review state.** Revision implemented and verified. Await visual approval of this checkpoint before committing, pushing and starting playable presets.

### 2026-11-28 · Shaun curl and expression revision

Shaun asked for the same expression and wind treatment as Jade and for his hair to read more naturally. Start from [Shaun.blend](../source_art/Shaun.blend) and compare with the [casual outfit reference](<../source_art/concept_art/Jade and Shaun/Shaun casual outfit reference.png>) and the [current turnaround](<../source_art/concept_art/Jade and Shaun/Checkpoint 1/Shaun turnaround.png>).

1. Replace the repeated thick coils with a connected chestnut crown and irregular, swept curls. Bury the roots into the crown, taper exposed tips and use shallow grooves to show how each curl turns. Check the sculpt in matched front, side and back renders. Keep the brown eyes, clean-shaven face and casual pastel clothes as likeness references.
2. Adapt the existing wardrobe builder and expression binder to fit Chibi’s original mouth and expression poses to Shaun’s face. Capture the smile, pout and gasp under the same portrait lighting used for Jade. Check the profile for depth and verify the automatic rooftop reaction and return to rest.
3. Reuse the runner wind sample and damped hair response. Anchor the crown and let the outer curls lift and settle by a small amount suited to short hair. Capture a five-second still-air, gust and settle sequence in Godot Forward Mobile. Check the fringe against the brows and ears and verify sprint and hang on the shared rig. Rerun the existing expression checks and gameplay suite.

**Review state.** Shaun approved the connected-curl direction and requested the turnaround, expression sheet and wind clip.

### 2026-11-28 · Shaun implementation

The builder’s `--shaun` option creates [Shaun fit.blend](<../source_art/wardrobe/Shaun fit.blend>) from the source master. It draws the locks into the scalp and merges them into one continuous volume, then smooths the joins and reduces the mesh before adding four wind shapes. A softer chestnut material keeps the curl grooves readable under highlights. Blender 5.3 found one connected hair component with 32,701 vertices, and all 76 outfit meshes had normalized weights on Chibi’s 35-bone rig. The GLB review uses the original mouth surface and its six blend shapes. The portrait captures use Chibi’s existing mouth pose library.

Godot 4.7.2 on Windows captured the [turnaround](<../source_art/wardrobe/Shaun turnaround.png>), [expressions](<../source_art/wardrobe/Shaun expressions.png>) and [five-second wind clip](<../source_art/wardrobe/Shaun curls in wind.mp4>) at 840 × 720 using Forward Mobile and Vulkan. The clip holds the idle pose steady and samples the normal wind field at 20 fps. The strongest shape weight reached 0.712 and settled below 0.0001. The real rooftop fall produced a mouth reaction and returned to rest after the ledge catch. Shaun reached 7.8 m/s and held the overhead line for 59 sampled poses. The casual review outfit has no scarf. Playable equipment coverage belongs to the presets checkpoint.

The gameplay suite passed 370/370. The manual expression and interruption checks passed, and Jade’s expression and wind capture passed after sharing the binder code. To repeat Shaun’s captures, generate the GLB with `-- --shaun`, then run `verify_fit.gd` with `-- --shaun-preview` for the three deliverables or `-- --shaun-fit` for the rooftop sprint and hang.

**Review decision, 2026-11-28.** Shaun approved the fit and revised curls and requested the playable presets checkpoint.
