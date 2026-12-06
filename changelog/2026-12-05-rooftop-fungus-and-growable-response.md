# Rooftop fungus block and small growable response

**Owner** Codex · **Checkpoint** 1 of 1 · **Status** Verified and user-approved · **Verified checkpoints approved** 1 of 1

## Player intent

Chibi reaches a fungus block at the far end of the grass bed. Small mushrooms and flowers nearby lean away as she approaches and spring back after she passes. The block provides solid footing. Chibi can still sprint across the grass and step off its edge.

## Starting point and choices

- Start with the [verified raised meadow](2026-12-05-rooftop-reactive-grass-field.md) and the existing [Amber Step mushroom](../assets/environment/woodland/valley_mushrooms/amber_step.glb) or [Wind Overlook step-cap model](../assets/environment/woodland/forest/mushroom_cap_step.glb). Choose the silhouette that reads as a low, solid step. The position is at the end opposite the ramp, with clearance beside it for straight runs and drop-offs.
- [Creek Vegetation](../levels/first_steps/environment/scripts/creek_vegetation.gd) already bends selected rooted plants and bellflowers, then settles them with a spring. It finds plants through Valley-specific registrations and terrain batches. Reuse the spring and the [woodland foliage shader](../assets/environment/woodland/foliage.gdshader) for an authored plant feature shared by the Valley and Gym.
- Use Chibi's standing height as the threshold for growable stages. Give each small growable a rooted reference point and a response tuned to its size and stiffness. A short flower stem bends more than a short mushroom cap. The test set covers grass, bellflowers, and small mushrooms. The common response should apply as new growable scenes and stages are authored. Eligibility comes from growable registration. Pebbles and rocks keep their existing materials, transforms, and collision, including the existing moss response where present.

## Checkpoint tasks

- [x] Inspect the current meadow, existing mushroom art, and Valley plant response. Record placement and size threshold for review.
- [x] Place a reusable fungus block with a full collider at the far end of the grass, and register its scene in Scene Builder. Keep the ramp-to-grass route and a low exit clear.
- [x] Promote the rooted spring into the shared vegetation feature. Register the small growable stages and support stage changes and removal. Keep grass on its batched shader path. Reuse the same player proximity and recovery cues across both paths.
- [x] Verify the normal desktop and landscape-touch route in Forward Mobile. Walk past small mushrooms and flowers, pause nearby, and leave. Confirm anchored bases, visible bend and recovery, and a solid supported top and side on the block. Check stage height at the threshold, dynamic placement, level reentry, nearby pebbles and rocks, and First Steps flower regressions. Capture the route and record the renderer.
- [x] Record the player's approval and publish the verified checkpoint on the tracking branch.

## Acceptance

The fungus block fits at the end of the bed and supports Chibi. The straight grass route remains playable. Grass, small flowers, and small mushrooms visibly respond to Chibi's approach and recover after she moves away. The same response is available to growables across levels and follows their authored growth stages. Pebbles and rocks retain their existing appearance, position, and collisions during these interactions.

## 2026-12-05 planning

The player requested a fungus block at the end of the grass platform and player-proximity response for plants smaller than Chibi, including flowers and future growables. Proposed one solid block with small responsive examples beside it, and a shared response driven by the height of each growable stage. Awaiting review of the layout and cutoff.

## 2026-12-05 implementation approval

The player approved the checkpoint and specified that pebbles and rocks should be unaffected by the growable response. The shared plant code, playable fixture, and regression are delegated to GPT-6 Luna at Max reasoning effort. The lead owns catalog integration, documentation, and the combined gameplay review.

## 2026-12-05 implementation and verification

- The [fungus step](../features/vegetation/fungus_block/fungus_block.tscn) uses the existing forest step-cap model and a fitted convex collider in the [raised meadow](../features/vegetation/raised_meadow/raised_meadow.tscn). Its cap supported Chibi at world Y 1.559 m. The straight grass run and low deck exit remained clear. **Fungus Block** appears under Scene Builder Gameplay. Catalog lookup, placement undo and redo, and save and reopen all passed. [Step physics probe](/tmp/chibi-rooftop-fungus.LXe72X/assembled-fungus.log) · [Scene Builder placement](/tmp/chibi-rooftop-fungus.LXe72X/fungus-catalog.log)
- The [shared proximity response](../features/vegetation/plant_response/plant_proximity_response.gd) and [rooted spring](../features/vegetation/plant_response/plant_spring.gd) handle registered growable stages below Chibi's standing height. Stage changes and removal clear earlier bends. The meadow binds two small mushrooms and bellflowers. First Steps uses the shared spring for its existing rooted plants. The pebble, Olive Cushion stone, and Creek Bank moss cover kept their materials and transforms during the new interaction, and the stone retained its collision. [Stage and pebble checks](/tmp/chibi-rooftop-fungus.LXe72X/plant-stages.log) · [Authoring guide](../Data/scene_builder/README.md#raised-meadow)
- The [meadow replay](../tests/run_rooftop_meadow.gd) ran from the Atlas in Godot 4.7.2 Forward Mobile on macOS with Metal 4.0 and Apple M1 at 1280 × 720 desktop and 844 × 390 simulated landscape touch. All three plants bent and recovered. The replay checked the block's side and top, left the bed, and returned to the Atlas. The matched response-off view held all three plants at rest. [Desktop capture](/tmp/chibi-rooftop-fungus.LXe72X/desktop/fungus-step-small-foliage-response-on.png) · [Landscape-touch capture](/tmp/chibi-rooftop-fungus.LXe72X/touch/fungus-step-small-foliage-response-on.png) · [Response-off capture](/tmp/chibi-rooftop-fungus.LXe72X/desktop-off/fungus-step-small-foliage-response-off.png)
- All 419 gameplay checks and 154 Valley foliage checks passed. Both menu layouts passed, and the rendered First Steps creek replay passed all six waypoints and reentry. The standalone routes reported the existing Godot shutdown cleanup diagnostics. Landscape touch was simulated on macOS. [Gameplay log](/tmp/chibi-rooftop-fungus.LXe72X/gameplay.log) · [Valley foliage log](/tmp/chibi-rooftop-fungus.LXe72X/valley-foliage.log) · [Creek replay](/tmp/chibi-rooftop-fungus.LXe72X/creek-touch.log) · [Desktop menu](/tmp/chibi-rooftop-fungus.LXe72X/menu-desktop.log) · [Touch menu](/tmp/chibi-rooftop-fungus.LXe72X/menu-touch.log)

## 2026-12-05 approval and publication

The player approved publishing the verified fungus and growable response checkpoint. The dedicated commit `Add the Rooftop fungus step and small-growable response` carries this implementation and verification record to `origin/main`.
