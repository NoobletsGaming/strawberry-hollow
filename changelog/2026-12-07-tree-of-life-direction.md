# First Steps · Tree of Life creative brief

## Checkpoint 1 · Decide what it feels like to arrive

Owner Codex with project owner. Planning only. No implementation approved. Updated 7 December 2026.

The project owner wants a full overhaul of the First Steps destination. The old map was a test. Begin with an empty layout. Reuse individual assets where they suit the new place. The Tree of Life produces pixie dust. Its relationship to everyday forest life should be visible at Chibi’s height.

- [x] Inventory the current destination. The playable entry is `levels/first_steps/first_steps_valley.tscn`. It references the runner, water feature, root arch, bellflowers, moss cushions, fitted boulders and painted clover. Preview candidates with Chibi for scale. Treat every placement as disposable.
- [x] Identify migration dependencies. The controller uses named terrain, water and spawn nodes. The clearing and lookout stream from `config/first_steps_chunks.json`. Journal geometry and pins describe the old course. Read `docs/gameplay/first-steps-valley.md` for Atlas entry, fall recovery and LAN arrival behavior when planning cutover.
- [ ] Record the owner’s choices about arrival, tree character and life at the roots. Decide which parts of the proposal below survive.
- [ ] Sketch the selected footprint from above and describe the entrance and root-level views. Label paths, masses, player scale and where the player first sees the dust.
- [ ] Review the sketch with the owner. Acceptance means the owner can identify the first destination, how to reach it and what gives the place its identity. Record adjustments and explicit decision here.

## Fairy-scale direction

Owner confirmed the Tree must feel immense because Chibi is tiny, with grass, mushrooms and flowers scaled alongside it. Hold the playable runner and camera settings fixed for the first comparison. Use one standing Chibi as the reference height, and the torso-sized seed as a familiar object. The following ratios are blockout hypotheses.

| Subject | First trial | Gameplay view to check |
| --- | --- | --- |
| Grass | Blades 1–3 Chibis tall in banks | Walk between stems. Use pressed blades and worn earth in the tread. |
| Flower | Bell rim 4–8 Chibis overhead | See the underside of the petals and follow the stem back to the soil. |
| Mushroom | Cap 2–5 Chibis across | Stand beneath its gills. Try a whole family from emerging button to broad cap. |
| Main root | Crest 5–10 Chibis high | Follow the flank around a bend before seeing where it joins the trunk. |
| Trunk | Trial widths of 40 and 80 Chibis | Compare a distant framed view with standing against the bark. Let the crown extend out of frame near the roots. |

Before commissioning final assets, build one scale study with a dummy trunk and root plus a single specimen of each plant, Chibi and the seed. Vary spacing independently of height. Record player-eye views, camera obstruction, walking time and chosen dimensions. Inspect bark furrows, grass width, stem thickness, leaf veins and gill spacing at player distance. Keep project-wide asset scales intact while evaluating local variants.

## Proposed opening walk

Start beneath a curled leaf in cool shade. Through its torn edge the player can see warm grains drifting sideways. A few strides lead to a moss shelf where the player first sees the Tree across a shallow hollow. A forked crown and one sweeping low limb give it a recognizable silhouette. Leave sky around that limb.

Give three roots different jobs. One buttress cradles a sheltered gathering pocket. A second dips low enough to walk onto and overlook the hollow. The third crosses a damp runnel where fairies have tied up a leaf to catch dust. From the shelf the player can see that leaf dipping with the weight of its catch. A continuous ground route takes the player to it. The raised root offers a short return loop. Use seed husks, leaf veins and Chibi-height moss edges as scale cues. Concentrate light and dust around the low limb and catcher.

## Antigravity handover and progress protocol

Resume at the first open item in the current approved checkpoint. Update this record at the start and end of each work session and whenever blocked. Record the date, owner, completed action, changed paths, evidence, blocker or next action, and review decision. Mirror checkpoint status in the root changelog. Mark verification only after running the check. Record user approval separately. Stop for review at each checkpoint.

After direction approval, create separate linked checkpoint records before opening implementation work. Suggested sequence:

1. Block out a fresh Terrain3D dataset copied from the designer starter. Place a rough tree, three roots, scale markers and Chibi. Walk both routes with the gameplay camera. Capture entrance, reveal and root pocket in the Mobile renderer, record resolution and traversal times, and check camera clearance on landscape touch.
2. Freeze the silhouette and scale from the approved views. Make a per-asset list with owner, dimensions against Chibi, reference angle, reuse or new, editable master, runtime path, collision needs and approval. Prioritize tree and walkable roots, then the catcher. Dress one camera view before duplicating foliage. Use the sibling source-art checkout for editable masters.
3. Assemble the chosen layout at the existing First Steps destination. Audit old streamed placements, generated terrain, spawn overrides, map data, progression and tests before retiring course-specific references. Verify Title → Atlas → First Steps, respawn, journal and multiplayer arrival. Run the project gameplay suite. Record captures, results and approval before publication.

## Dated decisions

7 December 2026 · Owner confirmed the old map was a test and requested a full overhaul. Codex inspected the authored scene, controller, terrain guide and gameplay page. The opening walk and production sequence are proposals. Next action is owner feedback on the creative direction. No game resources changed or runtime checks performed.

### Antigravity handover · 7 December 2026

The owner selected a shared discovery of Chibi's scale at the leaf opening, a title reveal and a climbable Tree of Life clearing in First Steps. Everyday village life and worship share the roots. The Tree sustains the fairies, brings new ones into existence and draws life back from the forest they nurture. The owner requested a private narrative, an asset-by-asset Blender brief and staged playtests that preserve discovery.

The delivered archive is `Strawberry-Hollow-First-Steps-Antigravity.zip`. Its spoiler-safe entry is `First-Steps/START-HERE.md`. Production contains the narrative, site drawing and coordinates, a 53-row asset register, staging cards, engineering and QA instructions, a live tracker and six dated checkpoint records. The proposed map and staging are production hypotheses for playtest. At intake, install the records, link them from the active tracker and get checkpoint 1 scope approval. At each checkpoint record evidence, wait for owner review, and publish approved work before advancing.

Verified the archive, its internal links, map station IDs, asset rows and checkpoint task counts. This handover is planning work. Implementation, Godot verification and playtest acceptance are pending.

**Note (2026-12-07):** Handover accepted by Antigravity. Live production records are installed at [docs/planning/first-steps/TRACKER.md](../docs/planning/first-steps/TRACKER.md) and dated checkpoint records [01](2026-12-07-grove-01.md), [02](2026-12-07-grove-02.md), [03](2026-12-07-grove-03.md), [04](2026-12-07-grove-04.md), [05](2026-12-07-grove-05.md), [06](2026-12-07-grove-06.md).

7 December 2026 · Updated the same Antigravity handover archive with 53 illustrated asset cards and prompts, eight station keyframes, six authentic project style anchors and director corrections. Validated card and station references and all 152 archive entries. Game implementation and checkpoint approvals remain pending.
