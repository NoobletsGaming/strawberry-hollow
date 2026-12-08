# Private visual direction · First Steps Valley

Antigravity, start with the six authentic project images under **style/**. They reproduce the current art direction at the inspected source-art revision 9ed3d7203d9dacb0b646715edec810c1a0c3d6bf (source folder `docs/images/`). Compare shape and scale to those originals and the checked-in Blender masters. The generated plates are concept targets. The live runner, climb contracts, coordinates and registered assets govern final dimensions and contact geometry. Confirm limb counts, hand positions and plant attachment points in Blender.

## Director’s corrections after reviewing the generated boards

- **Playable character.** In several panels the illustrative scale figure has fairy wings. Instantiate the actual Chibi runner with the player’s current appearance. Use the silhouette in the left foreground as a camera-height marker. Check cast proportions against the authentic Pip reference and existing actor rig.
- **Relative size.** The tree and fruit read smaller in some prop panels than they should from the runner camera. Use the documented H study, eye-height reveal and real reach envelope. Palette and massing can come from the art. Never scale a collision mesh by measuring a character painted into a plate.
- **Houses and UI.** Incidental cottages, berry-trimmed signboards, decorative panels and iconography are illustration artefacts. Preserve the root-built commons and the project’s existing title and HUD. In FX06 and FX07 use the plate to study contrast and empty space. Implement text separately at runtime.
- **Anatomy and contacts.** The carer/newborn drawings communicate tenderness and silhouette. Rehearse the finger reach, wing release and seat gesture from the staging cards. Confirm the bee's six legs, spider's eight, hand counts and all load-bearing contacts on actual rigs. In V05 confirm both hands visibly engage wood through the playable climb.
- **Light and water.** Generated highlights and ornamental sparkle can be brighter than the game needs. FX04 defines a local inward-moving seam; test its brief appearance against plain bark. FX05 shows a much more pronounced cascade than the intended shallow runnel. Use the low leaf outlet in V04 and the ground plan for its actual profile.
- **Paint and sound.** SET09 illustrates a blended end result. The five swatches and stable Terrain3D IDs govern the materials. Sound cards picture the emitter or listener; the written audio prompt and animation contact govern the resulting sound.
- **Blocking fidelity.** Do not move the trunk, move a viewing wedge or raise the climb lip to match a painted perspective. Use stations.csv and the runner-camera checks. Make a quick matched screenshot, record a worthwhile visual difference and iterate only if the change also plays well.

## Site views

| Keyframe | Station | What must read from play |
|---|---|---|
| [V01 · Under the curled leaf](shots/V01.jpg) | A | Player shoulder camera beneath a great curled green leaf; veins lit overhead, shallow hollow nut shell catching water, gap of warm morning light right of center, tree still completely hidden. Tiny brown-haired Chibi seen from behind. |
| [V02 · The scale reveal](shots/V02.jpg) | B | Player height. A huge ripe strawberry and a dew bead on one golden seed cross foreground, white sister blossom with a heavy striped bee. Beyond, ancient asymmetric split oak visible across shallow root hollow. Open area of sky upper left reserved for the game's title. |
| [V03 · Listening bank](shots/V03.jpg) | C/D | Look obliquely down from moss bank as two tiny round fairy porters brace a grass sling against a strawberry their own size. Hands and feet show opposing force. Path and root crest diverge behind them. |
| [V04 · Under the root](shots/V04.jpg) | E/H | From the low dry trail a moss-covered root arches over the camera; damp underside and daylight at far end. Round sleepy spider guides dew along silk to a folded leaf and little runnel; player's route stays dry. |
| [V05 · The climb](shots/V05.jpg) | F/G | Side-back gameplay view of tiny Chibi hanging by BOTH hands at a rounded traversable bark lip. Feet clear below, moss rim above, visible lateral route around one corner to a flat overlook. Dry bowl below. No ladders or climbing hardware. |
| [V06 · What sustains the grove](shots/V06.jpg) | I/J | Low east bank: long low oak limb bears pale tassels, one bee brushes dust into a lavender bellflower; a narrow interrupted warm seam leads inwards along a root. Ordinary dark bark dominates; path leads into living square. |
| [V07 · A place beside the child](shots/V07.jpg) | K/L | At the sheltered foot of a massive oak a tiny fairy child shuffles on a moss shelf and pats empty seating space for Chibi. Crescent of quiet villagers, pale closed bark bud and kneeling carer in same line of sight; keep invitation legible. |
| [V08 · The return](shots/V08.jpg) | G/J/L | West bark balcony on return, two acorn cups foreground, connected low walking path and root crest in middle, far open bud shelters a small newborn and carer at tree base. Softly resumed work, peaceful inhabited morning. |

## Asset reference cards

Each item in production/assets.csv has one visual, its own prompt, a scene target, a project style anchor and a runtime check. For sound the image identifies its physical source, and the card also gives a sound-production prompt. Use the asset register to track actual files and approvals. Reuse rows begin with inspecting the current shipped asset.

| Asset card | Station | Scene |
|---|---|---|
| [TREE01 · Ancient trunk](assets/TREE01.md) | M | [V02](shots/V02.jpg) |
| [TREE02 · Crown lobes and cutouts](assets/TREE02.md) | M | [V02](shots/V02.jpg) |
| [TREE03 · Low tassel limb](assets/TREE03.md) | M/I | [V06](shots/V06.jpg) |
| [TREE04 · Crest and arch](assets/TREE04.md) | C/E/J | [V04](shots/V04.jpg) |
| [TREE05 · Sheltering buttress](assets/TREE05.md) | K/L | [V07](shots/V07.jpg) |
| [TREE06 · Water root](assets/TREE06.md) | H/I | [V06](shots/V06.jpg) |
| [TREE07 · Bark climb corner](assets/TREE07.md) | F/G | [V05](shots/V05.jpg) |
| [TREE08 · Bark tile and seams](assets/TREE08.md) | M/F | [V05](shots/V05.jpg) |
| [TREE09 · Shelf cap moss](assets/TREE09.md) | E/G | [V08](shots/V08.jpg) |
| [TREE10 · Distant trunks](assets/TREE10.md) | perimeter | [V02](shots/V02.jpg) |
| [PLANT01 · Leaf shelter](assets/PLANT01.md) | A/B | [V01](shots/V01.jpg) |
| [PLANT02 · Berry reveal plant](assets/PLANT02.md) | B | [V02](shots/V02.jpg) |
| [PLANT03 · Loose berry](assets/PLANT03.md) | D | [V03](shots/V03.jpg) |
| [PLANT04 · Torso seed](assets/PLANT04.md) | C | [V01](shots/V01.jpg) |
| [PLANT05 · Tassels](assets/PLANT05.md) | I | [V06](shots/V06.jpg) |
| [PLANT06 · Bell cup](assets/PLANT06.md) | I | [V06](shots/V06.jpg) |
| [PLANT07 · Tall grass and clover](assets/PLANT07.md) | A/C/N | [V03](shots/V03.jpg) |
| [PLANT08 · Flower turn markers](assets/PLANT08.md) | H/N | [V04](shots/V04.jpg) |
| [PLANT09 · Fungi family](assets/PLANT09.md) | F/H | [V05](shots/V05.jpg) |
| [PLANT10 · Folded dew leaf](assets/PLANT10.md) | H | [V04](shots/V04.jpg) |
| [PLANT11 · Pocket birth bud](assets/PLANT11.md) | L | [V07](shots/V07.jpg) |
| [PLANT12 · Canopy skirt and litter](assets/PLANT12.md) | boundary | [V08](shots/V08.jpg) |
| [SET01 · Acorn cups](assets/SET01.md) | G/K | [V08](shots/V08.jpg) |
| [SET02 · Berry sling](assets/SET02.md) | D | [V03](shots/V03.jpg) |
| [SET03 · Berry resting shelf](assets/SET03.md) | D/J | [V03](shots/V03.jpg) |
| [SET04 · Dew shell](assets/SET04.md) | A | [V01](shots/V01.jpg) |
| [SET05 · Socks and twig line](assets/SET05.md) | J | [V08](shots/V08.jpg) |
| [SET06 · Basket](assets/SET06.md) | J | [V07](shots/V07.jpg) |
| [SET07 · Dew web](assets/SET07.md) | H | [V04](shots/V04.jpg) |
| [SET08 · Pool stones](assets/SET08.md) | H/F | [V04](shots/V04.jpg) |
| [SET09 · Ground paint](assets/SET09.md) | all | [V03](shots/V03.jpg) |
| [CAST01 · Carrier pair](assets/CAST01.md) | D/J | [V03](shots/V03.jpg) |
| [CAST02 · Local child](assets/CAST02.md) | J/K | [V07](shots/V07.jpg) |
| [CAST03 · Carer](assets/CAST03.md) | K/L | [V07](shots/V07.jpg) |
| [CAST04 · Newborn](assets/CAST04.md) | L | [V08](shots/V08.jpg) |
| [CAST05 · Bumblebee](assets/CAST05.md) | B/I | [V02](shots/V02.jpg) |
| [CAST06 · Dew spider](assets/CAST06.md) | H | [V04](shots/V04.jpg) |
| [FX01 · Vein transmission](assets/FX01.md) | A | [V01](shots/V01.jpg) |
| [FX02 · Hero droplet](assets/FX02.md) | A/B/H | [V02](shots/V02.jpg) |
| [FX03 · Dust](assets/FX03.md) | B/I | [V06](shots/V06.jpg) |
| [FX04 · Return light](assets/FX04.md) | I/L | [V06](shots/V06.jpg) |
| [FX05 · Runnel surface](assets/FX05.md) | H | [V04](shots/V04.jpg) |
| [FX06 · Opening title](assets/FX06.md) | B | [V02](shots/V02.jpg) |
| [FX07 · Subtitles and direction cues](assets/FX07.md) | all | [V07](shots/V07.jpg) |
| [FX08 · Birth dust](assets/FX08.md) | L | [V08](shots/V08.jpg) |
| [FX09 · Shade and distant air](assets/FX09.md) | A/H/J | [V04](shots/V04.jpg) |
| [SND01 · Grove bed](assets/SND01.md) | all | [V08](shots/V08.jpg) |
| [SND02 · Drip and runnel](assets/SND02.md) | A/H | [V01](shots/V01.jpg) |
| [SND03 · Bee flight and alight](assets/SND03.md) | B/I | [V02](shots/V02.jpg) |
| [SND04 · Work at the roots](assets/SND04.md) | D/J | [V03](shots/V03.jpg) |
| [SND05 · Care gestures](assets/SND05.md) | H/I/L | [V08](shots/V08.jpg) |
| [SND06 · Fairy voices](assets/SND06.md) | D/J/K | [V07](shots/V07.jpg) |
| [SND07 · Movement sounds](assets/SND07.md) | F/E/G | [V05](shots/V05.jpg) |

## Use during reviews
At blockout, compare silhouette and open tread from the marked station. At art integration, match a still from the actual runner camera to the scene target. At playtest, compare in motion with the current camera, lighting, particles and HUD enabled. Track differences and their reason beside the existing checkpoint evidence. The owner receives a neutral review prompt. Keep these plates and side-by-side captures behind the spoiler boundary.
