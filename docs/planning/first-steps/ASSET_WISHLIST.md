# First Steps Grove — Art Pipeline Asset Wishlist

> **Purpose:** Guide for upgrading existing placeholder assets and generating new world-dressing assets that make **First Steps Grove** feel lush, densely inhabited, and unmistakably tiny-scaled against a towering woodland world.
>
> Current performance headroom on Apple M1 (**Metal 4.0 Forward Mobile**, `1280×720`) is **8.3–12.6 ms median / 153–352 draw calls**, leaving strong budget for denser flora, perimeter tree silhouettes, layered canopy, and ground clutter—especially when batched via `MultiMeshInstance3D` or merged perimeter chunks.

---

## 1. Technical Drop-In Contract (Godot 4.7.2 · Forward Mobile)

Follow these conventions so new or replacement GLBs drop straight into `res://assets/` and `res://features/` without breaking scripts, lighting, or collision:

- **Format & Coordinate Space:** Binary **`.glb` (glTF 2.0)**, **`+Y` Up**, **`-Z` Forward**, scale `1.0` (`1 unit = 1 meter` in game space, where `Chibi` is `~0.95 m` tall).
- **Origin / Pivot:** Place object origin `(0, 0, 0)` cleanly at the **ground contact base (`min_y ≈ 0.0`)** unless noted otherwise (e.g., hanging tassels pivot at top twig attachment).
- **Geometry & Tangents:** Triangulate meshes cleanly before export; include **UV0** and **tangents/normals** (`Materials` use PBR metallic/roughness). Avoid double-sided transparent alpha-blend piles that cause sorting flicker on mobile.
- **Foliage Transparency Rule:** Use **`ALPHA_SCISSOR` (`alpha_cut` / `MASK`)** or solid geometry for leaves, ferns, grass, and flower petals—avoid soft `ALPHA_BLEND` on layered plants so depth sorting and Forward Mobile overdraw stay fast.
- **Textures (Packed inside GLB or sibling `textures/`):**
  - **BaseColor** (`sRGB`), **NormalGL** (`OpenGL +Y` normal map), **Roughness** (or packed ORM where Metallic stays near `0.0` for organic matter).
  - **Resolution:** `2048×2048` max for hero landmarks (`ancient_trunk`, `crown_lobes`, `leaf_shelter`); `1024×1024` for medium flora & critters; `512×512` for small scatter props/tufts.
  - **Palette Cohesion:** Warm-cool balance with rich organic variation (deep bark umbers, damp moss greens, warm dappled cream highlights, pale lavender petals, amber fungi)—avoid harsh pure-white `1.0` albedo or flat uniform plastic colors.
- **Materials & No-Bloom Rule:** Important focal elements must read clearly via **albedo value contrast and silhouette alone** (`emission_enabled = false`), since Mobile bloom/glow is disabled in daylight.
- **No Unintended Physics Colliders in Upgrade GLBs:** Keep visual upgrades collider-free (`-colonly` omitted) when replacing purely visual placements—existing handcrafted `StaticBody3D` climb/root/terrain colliders stay authoritative unless explicitly paired.

---

## 2. Priority P0 — Highest Impact: Cure Sparseness & Sell Tiny Scale

Right now the grassy hill slopes between the oak clearing, the root path, and the horizon look too open and bare. These assets give the biggest immediate leap in fullness and scale:

### 2A. Towering Fairy-Scale Flora & Rim Frame (4 m – 14 m tall)
*To an 8-year-old Chibi-sized character, ordinary backyard weeds, wildflowers, and ferns feel like redwoods and cathedral arches.*

| Wishlist ID | Asset Name | Target Size (m) | Tri Budget | Placement & Purpose |
|---|---|---|---:|---|
| `WL-P0-01` | **Giant Arching Ferns (3 variants: young frond curl / wide arching / clustered base)** | `3.5–7.5 m` H, `4–6 m` span | `600–1,400` each | Frame the east/west/south clearing edges, curl overhead beside the leaf shelter, and break harsh grass-to-sky horizon lines. |
| `WL-P0-02` | **Towering Wildflowers — Foxglove / Harebell Stalks (3 variants)** | `5.0–10.0 m` H | `500–1,100` each | Tall spotted bell-spires rising well above Chibi along ridges and perimeter banks to sell miniature scale. |
| `WL-P0-03` | **Giant Dandelion Puffball & Wilted Bloom Set (2–3 variants)** | `4.5–8.0 m` H | `600–1,200` each | Sculptural fuzzy-white / spiky-seed spheres silhouettes along distant sunlight patches and behind Station B. |
| `WL-P0-04` | **Giant Clover Leaf Canopies (3–4 stem clusters)** | `2.5–5.0 m` H, `2–3.5 m` crown | `400–800` each | Broad three-leaf green umbrellas casting dappled silhouettes along damp creek edges and shaded nooks. |
| `WL-P0-05` | **Lush Shrub / Wild Berry Bramble Clumps (3 modular clumps)** | `2.5–4.5 m` H, `3–5 m` W | `700–1,300` each | Thick woody understory shrubs with layered opaque/scissor leaves to fill the empty meadow expanses around the perimeter. |

### 2B. Dense MultiMesh Ground Cover Kit (Scatter Instanced — Zero Draw-Call Bloat)
*Single-mesh or 2-surface low-poly kits designed specifically for `MultiMeshInstance3D` scattering (`200–1,500+` instances across banks and clearing edges).*

| Wishlist ID | Asset Name | Target Size (m) | Tri Budget | Placement & Purpose |
|---|---|---|---:|---|
| `WL-P0-06` | **Wild Grass Clump Pack (4 blade tufts: short turf / tall swoop / seed head / bendy patch)** | `0.25–1.1 m` H | `24–64` per tuft | Dense border tufts along path edges, root bases, creek banks, and hilltops so dirt-to-grass seams feel soft and overgrown. |
| `WL-P0-07` | **Carpet Clover & Chickweed Clusters (3 variants)** | `0.4–1.0 m` span | `40–90` each | Scatter in damp sunny clearings and shaded tree-base pockets. |
| `WL-P0-08` | **Fluffy Moss Pillow & Bark Lichen Patches (4 shapes: domed / kidney / creeping apron / log hugger)** | `0.5–1.8 m` span | `80–180` each | Bridge hard terrain/bark intersections everywhere roots meet dirt. |
| `WL-P0-09` | **Fallen Dried Oak Leaves & Curled Bark Chips (4 ground litter pieces)** | `0.4–1.4 m` span | `30–70` each | Break up flat dirt clearings and brown bark aprons naturally around root bases and paths. |
| `WL-P0-10` | **Tiny Ground Daisies / Violet Sprigs / Buttercups (4 micro-blooms)** | `0.2–0.65 m` H | `40–90` each | Sprinkle warm color pops in clusters beside pebbles, shelf moss, and clearing edges. |

---

## 3. Priority P1 — Direct Drop-In Upgrades for Existing Hero Flora & Oak Architecture

Replacing these existing `.glb` files in-place (`Overwrite at exact path`) immediately transforms every landmark while preserving scene bindings:

### 3A. Ancient Oak & Root Architecture (`assets/environment/woodland/life_oak/`)
- **`ancient_trunk.glb`** *(Hero `2048 px` bark + moss crevices)*: Deeply furrowed giant oak base with mossy root crevices. **Critical spatial requirement:** ensure the southern root flare facing `Station K` (`(-5, 3, -12)`) leaves an open recessed bark pocket right behind `z = -14.0` around `x = 1.5` so the focal bud at `(1.5, 2.98, -13.65)` sits naturally nestled into the tree rather than clipped inside bark.
- **`crown_lobes.glb`** *(Hero canopy overhead)*: Sculpted billowing high oak leaf clusters + hanging dappled-light boughs that frame the upper sky cleanly without darkening the lower clearing.
- **`low_tassel_limb.glb`**: Richer weathered oak limb extending cleanly at `Station I` (`~10 m` high) with natural twig sockets.
- **`crest_and_arch.glb`**, **`approach_ramp_f.glb`**, **`bark_climb_corner.glb`**, **`climb_apron.glb`**, **`return_ridge_g_to_e.glb`**, **`water_root.glb`**, **`buttress_east.glb`**, **`buttress_west.glb`**, **`bridge_origin_tail.glb`**, **`shelf_cap_moss_e.glb`**, **`shelf_cap_moss_g.glb`**: Upgraded sculpted bark slabs, lichen seams, and plush mossy caps. *(Note: keep `bark_climb_corner.glb` and climb aprons matching current exterior grip thickness/bounds so existing ledge-climb handholds stay 100% aligned.)*
- **`distant_trunk_a.glb`**, **`distant_trunk_b.glb`**, **`distant_trunk_c.glb`**: Richer distant gnarled oak/beech trunks + low root bases so the background looks like an old-growth grove instead of smooth cones.

### 3B. Hero Story & Interactive Flora (`assets/environment/woodland/grove_flora/`)
- **`leaf_shelter.glb`** *(Starter alcove `Station A`, `~8.9 × 5.6 × 10.8 m`)*: Detailed veined giant oak leaf ceiling with organic curled dry-brown tip (`SM_PLANT01_ShelterRoofDry`), translucent-friendly green vein surface (**MUST keep mesh name `SM_PLANT01_ShelterRoofMain`** for backlight material hookup in `GroveMorningDirector`), and soft curved curtain edge.
- **`berry_reveal_plant.glb`** *(Entrance beat `Station B`, `~1.5 × 2.36 × 0.66 m`)*: Juicy detailed strawberry fruit with sunken achenes/seeds, leafy calyx, arching stem, and articulated delicate white 5-petal strawberry blossom above.
- **`pocket_birth_bud.glb`** *(Square climax `Station L`, `~1.05 × 1.44 × 1.08 m`)*: Multi-layered silky sepal/bract bud resting in moss. **STRICT RIGGING/NODE CONTRACT:** must contain 4 named child meshes whose origins sit cleanly at **`(0, 0, 0)` base pivot**:
  - `SM_PLANT11_BudLobe1`, `SM_PLANT11_BudLobe2`, `SM_PLANT11_BudLobe3` (arranged ~120° apart so tilting radially outward opens a clean lotus cup around `y = 0.14`)
  - `SM_PLANT11_BudVelvetCore` (inner downy cradle)
- **`bell_cup_hero.glb`**, **`bell_cup_dress_a.glb`**, **`bell_cup_dress_b.glb`** *(Tall 3–4.2 m nodding bellflowers)*: Richer translucent-looking petals, stamen detail inside cup, veined stem leaves, and sturdy organic stems.
- **`folded_dew_leaf.glb`** *(Spider dew station `H`, `~0.76 × 0.39 × 1.09 m`)*: Veined folded fern/plantain trough leaf with dew bead socket (`SM_PLANT10_FoldedDewLeaf`, `SM_PLANT10_DewDrop`).
- **`loose_berry.glb` & `loose_berry_settled.glb`** (`~0.37 × 0.34 × 0.40 m`): High-detail bruised/ripe wild strawberry with glossy dimples and squashed calyx when settled on shelf.
- **`torso_seed.glb`** (`~0.46 × 0.56 × 0.32 m`): Detailed split acorn/chestnut husk revealing soft fibrous pale interior.
- **`tassel_cluster_a.glb`, `tassel_cluster_b.glb`, `tassel_brushed.glb`** (`~0.77 m` hanging catkins): Fluffy hanging oak catkins with dusty golden stamen clusters.
- **`fungi_button.glb` & `fungi_broad_cap.glb`**: Textured woodland toadstools with underside gills, slight organic irregularity, and mossy stem bases.
- **`canopy_skirt_a.glb` & `canopy_skirt_b.glb`**, **`boundary_litter.glb`**: Richer layered root-edge fern/leaf skirts and dry leaf drifts.

---

## 4. Priority P2 — Living Cast Visual Upgrades (Drop-In Skeletal Contracts)

Replacing any of the 7 character/critter `.glb` files in **`features/fairies/grove/`** works **automatically with zero GDScript changes** if the GLB keeps `+Y` up, feet at `min_y = 0.0`, cohesive stylized proportions matching Chibi, and the **exact `AnimationPlayer` clip names** below (`GroveCastActor` matches clip names case-insensitively and asserts non-frozen bone motion in `tests/first_steps_grove_cp4_checks.gd`):

| Drop-In Path (`features/fairies/grove/`) | Target Height / Span | Tri Budget | Exact Required `AnimationPlayer` Clips |
|---|---:|---:|---|
| **`carrier_a.glb`** *(older helper, berry-stained palm)* | `~0.68 m` H | `2,500–4,500` | `Idle`, `Brace`, `Pull`, `Slip`, `Sit`, `Wave`, `Carry`, `CrowdTurn`, `Walk` |
| **`carrier_b.glb`** *(sturdy partner helper)* | `~0.68 m` H | `2,500–4,500` | `Idle`, `Brace`, `Pull`, `Slip`, `Sit`, `Wave`, `Carry`, `CrowdTurn`, `Walk` |
| **`local_child.glb`** *(curious acorn-cap local fairy)* | `~0.65 m` H | `2,500–4,500` | `Idle`, `Run`, `GlanceBack`, `Shuffle`, `DoublePat`, `Sit`, `Whisper`, `ReturnGreet` |
| **`carer.glb`** *(gentle kneeling elder)* | `~0.74 m` H | `2,500–4,500` | `Idle`, `Turn`, `Kneel`, `OfferFinger`, `SettleBreathing` |
| **`newborn.glb`** *(tiny leaf-swaddled newborn with delicate translucent-style wings)* | `~0.39 m` H | `2,000–3,800` | `CurledRest`, `WingCatch`, `WingRelease`, `Reach`, `QuietRepeat` |
| **`bumblebee.glb`** *(chubby fuzzy bumblebee)* | `~0.55 m` L | `1,500–2,800` | `Hover`, `Land`, `Settle`, `Brush`, `PushOff` |
| **`dew_spider.glb`** *(friendly round moss/orb spider, broad gentle abdomen)* | `~0.41 m` L | `1,500–2,800` | `Idle`, `DrawThread`, `Release`, `Turn` |

---

## 5. Priority P3 — Lived-In Micro-Props & Environmental Storytelling

### 5A. Direct Upgrades for Existing Story Props (`assets/environment/grove_props/`)
- **`acorn_cup_upright.glb`**, **`acorn_cup_side.glb`**, **`acorn_cup_chipped.glb`** *(wood-grained carved acorn bowls; smooth rounded rims, tiny chip silhouette on K cup)*
- **`berry_resting_shelf.glb`** *(natural mossy fungus/bark shelf platform)*
- **`berry_sling_taut.glb` & `berry_sling_slack.glb`** *(woven grass-fiber rope loop)*
- **`dew_shell.glb`** *(carved half-walnut/hazelnut water catch cup at `Station A`)*
- **`dew_web.glb`** *(delicate radial gossamer thread geometry with bead anchor)*
- **`socks_twig_line.glb`** *(bent forked twig pinned in bark with braided grass twine and two tiny knitted wool socks)*
- **`woven_basket.glb`** *(coiled grass-reed harvest basket with handle)*

### 5B. New Narrative Clutter & Path Dressing Props (Feel Lived-In!)
Adding a dozen varied micro-props around root alcoves, ledges, creek banks, and fairy walkways makes the world feel genuinely inhabited even between scripted moments:

| Wishlist ID | Asset Name | Target Size (m) | Purpose / Story Feel |
|---|---|---|---:|
| `WL-P3-01` | **Bracket / Shelf Mushrooms on Bark (3-4 tiered cluster)** | `0.5–1.6 m` W | Attach along giant oak trunk flanks & root sides so vertical bark walls feel ancient, damp, and walkable/layered. |
| `WL-P3-02` | **Hollow Mossy Log Tunnel / Fallen Branch Segment (2–3 modular curved logs)** | `2.0–4.5 m` L | Break up open ground planes; cozy miniature bridges or shaded nooks near the clearing perimeter. |
| `WL-P3-03` | **Fairy Waystone Markers — Twig & Pebble Cairns / Mossy River Stones (4 variants)** | `0.35–1.1 m` | Natural non-invasive trail breadcrumbs along dark loam paths toward ledges and creek crossings. |
| `WL-P3-04` | **Fallen Whole Acorns, Caps & Pinecones (5 scatter props)** | `0.25–0.65 m` | Hero-scale woodland nuts resting in grass dips, near porters, and around root bases (huge scale cue!). |
| `WL-P3-05` | **Empty Snail Shells (2 coiled woodland varieties)** | `0.35–0.55 m` | Quiet cozy forest finds tucked along damp hollow edges and creek stones. |
| `WL-P3-06` | **Carved Bark Cupboards / Drying Herb Bundles & Grass Twine Coils (3 props)** | `0.3–0.8 m` | Tuck beside baskets, socks line, and root shelves in the clearing to suggest daily fairy chores beyond berries. |
| `WL-P3-07` | **Petal Carpets & Fallen Blossom Bowls (3 flat scatter pieces)** | `0.5–1.4 m` | Scattered purple/white petals resting beneath towering bellflowers and near Station B/J. |
| `WL-P3-08` | **Dew-Drop Glass/Pitcher Leaf Catchers & Woven Leaf Satchels (2 props)** | `0.25–0.45 m` | Placed neatly beside work shelves without looking human-industrial ("nobody has driven a nail into the Tree"). |

---

## 6. Priority P4 — Horizon Backdrop & Terrain Surface Richness

- **`WL-P4-01` — Surrounding Old-Growth Woodland Rim Ring / Canopy Backdrop Cards:** Low-cost merged outer ring of distant dark-bark tree silhouettes and hazy layered fern/bough cards positioned `55–95 m` outward around the terrain bowl so looking past every hillside reads *"deep continuous forest"* instead of bare grass hills meeting empty horizon sky.
- **`WL-P4-02` — 2K Tileable PBR Terrain Slot Upgrades (`Terrain3D` 5 slots):**
  1. **Root Loam / Cobble Path** (warmer organic soil variation, tiny exposed rootlets & pebble detail without shiny plastic normal artifacts)
  2. **Lush Woodland Moss** (soft velvety micro-clover variation)
  3. **Damp Creek Silt & Pebbles** (darker wet specular contrast near the runnel)
  4. **Oak Bark / Root Seam** (layered fibrous bark grain)
  5. **Fallen Leaf-Litter Duff** (crisp crunchy amber/russet oak leaves for outer perimeter blending)
- **`WL-P4-03` — Ambient Critters (Optional Later Stretch):** Tiny drifting pond skater / water strider silhouettes at the shallow runnel or a distant moth/butterfly flutter loop high in the oak sunbeam (`Vertex-animated` single-draw wing flap mesh — ultra cheap on Mobile).

---

## Suggested Art Delivery Order (Biggest Visual Lift First)
1. **Batch 1 (Fix Sparseness Fastest):** `WL-P0-01` (Giant Ferns), `WL-P0-02` (Towering Wildflowers), `WL-P0-05` (Woodland Shrubs), `WL-P0-06` (MultiMesh Grass Tufts), `WL-P0-08` (Moss Pillows), `WL-P4-01` (Distant Forest Rim).
2. **Batch 2 (Oak & Hero Landmarks):** `ancient_trunk.glb` (with outer `L` pocket), `crown_lobes.glb`, `leaf_shelter.glb`, `pocket_birth_bud.glb`, `berry_reveal_plant.glb`, `WL-P3-01` (Bracket Fungi).
3. **Batch 3 (Lived-In Storytelling Props):** `WL-P3-02` through `WL-P3-08` + `assets/environment/grove_props/*` upgrades.
4. **Batch 4 (Cast Polish):** `carrier_a/b`, `local_child`, `carer`, `newborn`, `bumblebee`, `dew_spider` drop-in skeletal upgrades.
