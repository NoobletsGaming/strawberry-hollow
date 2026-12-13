# World Authoring

**Proposed specification for [#103](https://github.com/NoobletsGaming/strawberry-hollow/issues/103)** This page consolidates the owner’s creative direction and interaction studies for in-game world authoring. A design approval records intended experience. It does not approve implementation, a data format, multiplayer protocol, or retirement of an existing tool. Resolve the open decisions below in the relevant issue before implementation.

The owner approved the Scene Builder removal checkpoint on [#173](https://github.com/NoobletsGaming/strawberry-hollow/issues/173) and the initial still-water scope plus Chibi Water dock removal on [#174](https://github.com/NoobletsGaming/strawberry-hollow/issues/174). Terrain-aware fill, level adjustment, and drain remain available in Designer, along with shared Still Water and Rooftop Pool scenes for authored levels. New Designer authoring for rivers, current, terrain refitting, and waterfall connections is deferred. Follow [current world authoring and editor workflows](world-authoring-and-editor.md) for implementation guidance.

## Purpose

Godot is where Nooblets Gaming builds Strawberry Hollow's systems, shared assets, and authoring tools. Designers and AI contributors use Strawberry Hollow to build, refine, and playtest its worlds. A designer should be able to shape a complete level in the game without opening Godot.

The official Atlas presents curated experiences. Each player has a personal home, with one home supported initially. Company designers work on dedicated level projects. First Steps Valley is being redesigned and will be the main authoring test bed. Its authored world belongs in [level-first_steps](https://github.com/NoobletsGaming/level-first_steps), while the game remains the home of runtime systems and shared assets. An art-bible project is in progress and will own the approved visual direction.

Keep common assets in the game so improvements benefit every level. World data refers to stable asset identifiers, so each level can use improved models without replacing placements. A separate asset loader may be considered later. It is not a prerequisite for the first authoring workflow. Future themes, including an underwater world with its own characters, assets, and building tools, should be able to provide themed catalogs and tools while reusing suitable editor foundations.

## Experience direction

The reference is a familiar life-simulation building experience, interpreted with Strawberry Hollow's whimsical, tactile visual style. Use the art bible as it develops. The existing concept images express rounded, generous silhouettes with small surface details such as leaf veins, moss, and bark. UI illustrations should help explain controls, as the flower-density and brush-size studies do.

The same editor should support object placement, terrain work, foliage painting, and eventually water. Keep a persistent world view and make the tool tray compact and responsive. A selected object exposes contextual bubble controls beside it for rotation, scale, nudging, and additional actions. The catalog collapses after choosing an item. Show precise rotation in degrees and scale as a percentage of the asset's original size. Touch interactions must not depend on hover.

Nature content needs a browsable hierarchy, search, favourites, and illustrated folders. Support both deliberate single-object placement and dense foliage painting. A foliage brush contains only the selected species. Designers can search to add or remove ingredients and assign each a percentage independently. Percentages may total less than 100, leaving open space for a sparse result. Density controls spacing. A later stroke with another brush fills available gaps while preserving existing plants. Keep hand-placed objects distinct from painted foliage so ordinary foliage erasing does not remove carefully placed trees.

Brush recipes have a personal collection with an illustration derived from their ingredients. Selecting a recipe paints with it. Editing supports saving, saving as a new recipe, or cancelling. Proposed editing flow uses a disposable preview so test strokes do not alter the live garden.

Terrain tools include raising, lowering, smoothing, flattening from a sampled height, restoring original height, painting ground materials, and restoring original material paint. Height restoration and material restoration are separate operations. Terrain and foliage tools need brush size, strength, falloff, and density where relevant. Use illustrated controls with exact values available for precision.

Water authoring should eventually fill terrain depressions, allow level changes and draining, and respond to terrain connections. Designers create channels by sculpting terrain. Do not require a special stream-connection shortcut. The proposed level controls support click, press-and-hold, and scroll gestures. A hold or scroll gesture should form one undoable change. The current authored water shapes do not simulate this redistribution.

Show Chibi while designing so designers can judge scale. Provide a life-simulation camera for PC and tablets. Desktop wheel and keyboard shortcuts can support camera and selection controls. On touch, provide a clear one-finger pan mode, pinch zoom, and two-finger rotation. Designer Mode does not target controller input. Pan or multitouch navigation must not accidentally paint the world.

Provide a play/pause control and a day-to-night slider. Weather controls are a future extension for seasons. The exact interaction between time preview, world simulation, and durable events needs an implementation decision. Previewing a time must not silently replay growth, schedules, or saved world events.

### Interaction details to carry into playtesting

| Study | What to try in the game |
| --- | --- |
| Lantern Garden | Select a bench and drag it freely or snap it to the grid. Hover over a selection bubble on desktop or tap on a tablet. Keep controls in reach at all four edges. Hide them during drag and preview. Use two-way rotation arrows, small and large blossoms for scale, editable numbers and a nudge pad. |
| Group placement | Select several items, duplicate them, align a row, distribute evenly and undo. Test rotation around the group centre. Try 15° and five percentage point steps, with Shift for a single unit. These increments are proposals. Keep scroll adjustments local to the active tool so camera zoom does not also fire. |
| My Brushes | Start empty, duplicate or favourite a brush. Use feathered dots for size and one flower versus a cluster for density. Show exact values on hover, focus or touch. A 60% recipe gives each eligible site a 40% chance of staying empty. Sample a site once per stroke and replay the same arrangement on redo. |
| Clover Pond | Sculpt a channel by hand. Hold to adjust one pond continuously. Test one undo after the shoreline moves. Verify both volume and swim depth across the seam. Decide separately how weather and overflow affect water. |
| Camera and lighting | Try desktop pan, orbit, tilt, focus and return to Chibi. Follow the camera for placement streaming. On a tablet, introduce a second finger mid-stroke. Preview dusk, resume and return to live lighting. |
| Collision and traversal | Place the same bridge twice. Preview one walkable collider and one pass-through instance. Test clearance under a transformed bridge. Tune a beam, move a linked rope post and replay the route after reopening. |

The proposed entry command is `/designer` through the existing developer console. Check authorisation again when applying each edit. Keep player plot bounds, unlocks, costs and permissions in player Build mode. Neither a hidden menu nor access to the console establishes authority.

## Levels, files, and Atlas

Keep player homes and designer levels separate. Begin the redesigned First Steps pilot after the art direction and level contract are available. The former Valley scene was retired in [#151](https://github.com/NoobletsGaming/strawberry-hollow/issues/151). Designers can create additional levels locally and find them in a separate Atlas section. Curated levels can be loaded by the game from approved, pinned level revisions. The game should also ship a validated copy so an exported build can load its selected level offline. The First Steps Git repository is the intended home for its authored level data.

The [portable world format](../../addons/sh_world_format/README.md) defines `world.json` and content-addressed chunk payloads. The manifest identifies the level, revision, catalog requirements, spawn and bounds. Chunk records hold height samples and placements with stable IDs, transforms and validated settings from the game catalog. Player progress uses separate save records.

Keep the personal brush library separate from any recipe data needed to reproduce a published patch. Saved object arrangements remain a proposal. The art bible guides presentation. Ownership of editable art masters remains open.

The [Atlas](../../config/README.md) can launch a pinned revision through the [shared authored-world entry](../../features/world_loading/README.md). The retired First Steps pin remains unavailable until a reviewed release is ready. My Worlds will use the same entry for independent local worlds created from templates and report unavailable worlds on their own cards.

### Local revisions

The local store places each level under `user://authored_worlds/local/<level-uuid>/`. A seed has its own manifest and chunk payloads. After an edit, autosave protects the working copy. An explicit named save gives the designer a selectable recovery point. Each save stages a manifest and the newly needed payloads together, checks the expected working head, then publishes the complete generation in one directory rename. Unchanged chunk digests keep referring to existing payloads.

An interrupted stage leaves the previous complete revision available. If a committed generation is damaged, the store can reopen an earlier compatible revision and asks for acknowledgement before saving from that recovered head. A newer format or catalog requirement needs a compatible game version. Select a pinned or named source for a disposable playtest. Reset restores the starting snapshot and discards the playtest's edits.

Publishing is an explicit promotion of a reviewed revision. Validate its format, asset references, chunk completeness, collision data, and level entry before publishing. The GitHub publication workflow remains an open decision.

## Coordinates and chunks

Expose a single world-space X/Y/Z coordinate and the equivalent signed chunk coordinate and within-chunk position. The woodland Terrain3D starter uses 64-metre regions at one-metre vertex spacing. The current gameplay chunk streamer also defaults to 64 metres. The proposed rule is `chunk = floor(world / 64)` and `local = world - 64 × chunk` on each horizontal axis. For example, X = −64 belongs to chunk −1 at local X = 0. Confirm the coordinate convention and persistence format before making it a public API.

Use floor division for signed X/Z chunk indices, so positions on the negative side of the origin map consistently. With 64-metre cells, world position `(145.25, 8.40, -12.50)` maps to chunk `(2, -1)` and local position `(17.25, 8.40, 51.50)`. Preserve world Y in the local result. Support copying a coordinate and navigating to a level plus coordinate. Verify negative positions and exact cell boundaries.

Chunk boundaries organize files and work areas. They must not break the visible world or the tools. A terrain stroke, smoothing sample, paint stroke, foliage brush, or connected water may touch neighbouring chunks. Preview and validate the complete world-space operation, identify every affected chunk, commit it as one undo step, and update the affected terrain and placements together. A placement crossing a boundary retains one stable ID and one owning chunk, selected by a documented anchor rule.

For a placement move, preview the old and new footprint, retain the touched neighbours while preparing the edit, and transfer the placement between its old and new anchor cells in one transaction. The receipt supplies one undo step and checks that its placement and touched cells still match before applying the inverse. A conflict leaves later edits intact. Temporary preview and streaming state live outside revision data. Terrain3D keeps allocated terrain regions resident. See [world streaming and time](world-streaming-and-time.md) for the separate terrain and gameplay streaming budgets.

Named work areas can group chunks for planning and review. They label the same coordinate grid. Their naming, notes, assignment, and overlay design remain to be specified.

## Collaborative editing

The intended experience is multiple designers working in the same level, potentially from PC and tablet. One designer hosts the session. The host owns the level files and is the only machine that saves the shared revision. Participants see each other's presence and confirmed edits. The host validates and orders edit requests before broadcasting committed results.

Undo must preserve later edits made by other participants. Terrain tools reserve or otherwise coordinate their full affected area, including neighbouring chunks. Object manipulation protects the selected object while it is being edited. Temporary conflict reservations are a proposal. Whether work-area markers are advisory, exclusive, or combined with short-lived reservations remains undecided. Transport, permissions, reconnect behavior, and an initial supported collaborator count also require their own plan.

## Addon and game responsibilities

Plan reusable mechanisms as independent `addons/sh_*` libraries under the addon standards in [AGENTS.md](../../AGENTS.md#planning-and-verifying-first-party-addons). Keep Chibi content and policy in `features/` and the level repositories.

| Reusable mechanism | Game or level supplies |
| --- | --- |
| `sh_world_editor`: editing session, camera, selection, tool framework, history, and catalog presentation framework | Strawberry Hollow UI theme, catalog contents, Chibi commands, permissions, level workflow, and publishing policy |
| `sh_placement`: preview, transforms, snapping, validation hooks, and multi-selection | Asset definitions, stable IDs, allowed surfaces, game permissions, and collision choices |
| `sh_terrain`: brush operations and a Terrain3D adapter | Terrain3D region data, ground palette, player plot rules, and world authority |
| `sh_water`: terrain-aware water model and reusable queries or rendering hooks | Water profiles, level setup, game interactions, and the decision on simulation behavior |
| `sh_world_format` (proposed): portable records, validation, and migrations | Curated level metadata, approval, and release process |
| Collaboration support (boundary undecided) | Host identity, permissions, session integration, and local file ownership |

Keep related editor internals together until an independent consumer or release cycle justifies a split. Each addon needs a documented public API, explicit dependencies and supported versions, boundary tests, and a runnable example. Verify it in a clean Godot project using only declared dependencies. Follow #144 and record decisions and evidence on the issue.

## AI authoring

Human designers and AI contributors should use the same validated world-edit operations. Provide project skills for reading the world format and art bible, inspecting catalog assets and coordinates, previewing a bounded change, applying it through the same edit authority, checking the result, and saving the affected chunks. Skills should describe the current tool workflows and verification steps. Do not make generated files depend on a script that overwrites subsequent designer edits.

An AI-authored change should be easy for a designer to open and refine in Strawberry Hollow. Capture repeatable views, check boundaries and collision, and test save/reopen. The exact headless command interface and which authoring skills to provide should be planned with the corresponding tools.

## Pilot and review gates

Use a small redesigned First Steps slice to prove the authoring workflow before producing the complete level. Test a four-chunk area, including a four-way corner and negative chunk coordinates. Sculpt, smooth, and paint across seams. Layer foliage, move an object across a boundary, undo and redo, then save and reopen. Check for visible seams, duplicate placements, lost changes, collision problems, and incorrect plant anchoring. Test interrupted saves and confirm the last complete revision remains available. Test an exported build against a pinned level version while offline.

Keep three reviews distinct.

1. **Design approval** covers the specification, world format, permissions, publishing workflow, and migration inventory.
2. **Pilot review** covers the First Steps slice in-game, save/reopen, cross-boundary editing, collaboration as scoped, and an exported playtest.
3. **Retirement approval** follows a complete inventory and verification of each editor workflow. The owner approved Scene Builder retirement under #173 and Chibi Water dock removal under #174; implementation verification and human review remain separate.

Design prototypes establish interaction direction. They do not verify Godot behavior or replace the required in-game reviews. The Scene Builder workflow dispositions and removal are tracked on #173. The approved still-water migration and Chibi Water dock removal are tracked on #174; source and fresh-export verification remain part of that delivery.

## Existing work and open decisions

- [#103](https://github.com/NoobletsGaming/strawberry-hollow/issues/103) owns the overall authoring workflow and retirement inventory.
- [#104](https://github.com/NoobletsGaming/strawberry-hollow/issues/104) supplies the developer console and gated command entry. It does not itself grant world-edit permissions.
- [#45](https://github.com/NoobletsGaming/strawberry-hollow/issues/45) is player plot terrain sculpting. It currently excludes water editing. Designer-wide terrain tools and water have separate scope.
- [#73](https://github.com/NoobletsGaming/strawberry-hollow/issues/73) covers per-instance collision requirements for the bridge case.
- [#144](https://github.com/NoobletsGaming/strawberry-hollow/issues/144) records addon planning and portability standards.

Resolve these questions in delivery issues before implementing dependent behavior.

- Exact versioned level and chunk file schemas, ownership rules for boundary placements, and migrations.
- Host session transport, participant permissions, conflict handling, reconnect, and undo semantics.
- Whether shared work areas are advisory or reserve edits, and how reservations expire.
- How curated and local levels enter the Atlas, resolve approved revisions, and behave offline.
- Day/night preview semantics and whether any environmental simulation advances during a preview.
- Water quantity, overflow, sources, rainfall, and persistence. Overflow remains provisional, and player-engineered water systems are later work.
- How terrain and foliage edits interact with existing authored vegetation, collision refresh, and large-world performance.
- New Designer authoring for flowing rivers, directional current, terrain refitting, and waterfall connections remains deferred under #174; reusable runtime types and authored fixtures remain available through Godot scenes.

## Delivery map

Start with #161. Agree on a sample manifest, stable IDs, catalog compatibility and signed coordinate fixtures before commissioning permanent First Steps content. The first test checks whether an exported build can load a tiny level without the authoring checkout.

| Issue | Deliverable | Inputs for integration |
| --- | --- | --- |
| [#161](https://github.com/NoobletsGaming/strawberry-hollow/issues/161) | Define the portable world format and level loader | Scope review |
| [#162](https://github.com/NoobletsGaming/strawberry-hollow/issues/162) | Save world revisions across chunk boundaries | #161 |
| [#163](https://github.com/NoobletsGaming/strawberry-hollow/issues/163) | Open Designer Mode and navigate the world | #161 fixture, then #162 |
| [#164](https://github.com/NoobletsGaming/strawberry-hollow/issues/164) | Create local worlds and open them from the Atlas | #161, #162 |
| [#165](https://github.com/NoobletsGaming/strawberry-hollow/issues/165) | Build the designer catalog and placement bubbles | #161–#163 |
| [#166](https://github.com/NoobletsGaming/strawberry-hollow/issues/166) | Sculpt and paint continuous designer terrain | #162, #163 and coordination with #45 |
| [#167](https://github.com/NoobletsGaming/strawberry-hollow/issues/167) | Paint foliage and curate My Brushes | #165, #166 |
| [#168](https://github.com/NoobletsGaming/strawberry-hollow/issues/168) | Author terrain-aware ponds and connected water | #162, #166 |
| [#169](https://github.com/NoobletsGaming/strawberry-hollow/issues/169) | Tune fixtures and collision in Designer Mode | #165 and coordination with #73 |
| [#170](https://github.com/NoobletsGaming/strawberry-hollow/issues/170) | Coordinate designers in a host-owned editing session | #162, #163, #165, #166 |
| [#171](https://github.com/NoobletsGaming/strawberry-hollow/issues/171) | Expose supported authoring commands and AI skills | #161, #162, #165, #166 |
| [#172](https://github.com/NoobletsGaming/strawberry-hollow/issues/172) | Playtest and publish a First Steps pilot revision | #161–#163, #165–#167, #169 and art direction |
| [#173](https://github.com/NoobletsGaming/strawberry-hollow/issues/173) | Verify migration and retire Scene Builder | #167, #169, #172 and workflow approval |
| [#174](https://github.com/NoobletsGaming/strawberry-hollow/issues/174) | Migrate the Chibi Water dock and retire chibi_river | #168, #172 and workflow approval |

After the fixture is agreed, the revision and camera teams can work in parallel. Agree on host authority and undo with collaboration and AI contributors while defining edit commands. Once the shell and commands are stable, placement and sculpting can proceed in separate worktrees. Keep one integrator for the tool registry, shared scenes and test fixtures. Start local Atlas work against the same loader. Water and collaboration can progress independently of the first exported pilot unless the owner adds them to its review.

Keep the detailed migration checklist on [#103](https://github.com/NoobletsGaming/strawberry-hollow/issues/103). Each child needs its own approved implementation plan. A closed child does not authorise changes outside its approved plugin scope; #173 and #174 keep their editor workflows separately tracked.

## Related references

- [Current authoring and editor workflows](world-authoring-and-editor.md)
- [World streaming and time](world-streaming-and-time.md)
- [World and scene architecture](world-architecture.md)
- [Woodland terrain](../../features/terrain/woodland/README.md)
