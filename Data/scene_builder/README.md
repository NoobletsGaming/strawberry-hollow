# Scene Builder collections

## Environment palette

Shared scenery and the 79 optimized environment models are available from **Environment**:

- **Architecture** contains the Autumn Leaf Bridge and Lotus Step alongside the batch's architectural pieces. These larger placements need deliberate alignment with the surrounding terrain.
- **Flora** contains the former First Steps flower, groundcover, shrub, grass, and strawberry entries alongside the batch's plants. Decorative strawberries are scenery, separate from the collectible strawberry.
- **Furniture & Props** contains the batch's reusable props.
- **Terrain & Stone** contains the six Moss Boulder and Moss Mound variants alongside the batch's terrain and stone pieces.

Existing scenery keeps its entry name, resource identity, and placement settings when moved into Environment. A canonical placeable resource is registered once; when a model is part of a gameplay item, the catalog entry uses its behavior scene so editor placement retains that behavior.

The optimized GLBs come from Hollow Forge Batch 01 and are integrated under Strawberry Hollow's established asset folders. Retained-source Blender exporters in `tools/woodland/` for Life Oak, Grove Flora, and Grove Props target some of the same paths; a wholesale export would replace these upgraded models with earlier art. Use those exporters only when intentionally regenerating from their retained source files.

## First Steps palette

**Gameplay** retains the balance-beam preview item, which instantiates the shared [balance-beam scene](../../features/stations/balance_beam/parkour_balance_beam.tscn) at runtime, and the [raised meadow](../../features/vegetation/raised_meadow/raised_meadow.tscn) used in Rooftop Gym. Catalog membership provides editor placement only; levels own their placements and instance settings.

## Water palette

- **Still Water** contains the shared [WaterBody3D scene](../../features/water/water_body_3d.tscn), with a level outline and no directional current. Use the Water Placement dock to draw flowing rivers.
- **Rooftop Pool** contains the [Rooftop Pool Fixture](../../levels/rooftop_gym/stations/chibi_pool.tscn). Place it in an empty/open area: it builds its own basin and collision and does not cut or edit the host deck. Its `fit_existing_deck` option is off for standalone placement; the shipped Rooftop Gym pool keeps that option on for its authored deck opening.

Flora entries and the six existing Moss Boulder and Moss Mound variants keep their authored scale and receive a random yaw from 0 to 360 degrees when placed. Vertical offsets and random scaling are disabled. Autumn Leaf Bridge, Lotus Step, and the new Architecture, Furniture & Props, and Terrain & Stone models keep their authored orientation.

In First Steps Valley and Rooftop Gym, rooted flowers, soft groundcover, and moss mounds sway in the breeze and spring back after Chibi brushes through them. Floating Petals drift with the breeze. Moss on solid boulders moves at the surface and responds to supported feet and climbing grips where the placement permits climbing. Place stem bases and moss rims at the supporting surface so the motion reads as anchored. [Interactive Meadow authoring](../../levels/first_steps/terrain/README.md#painting-interactive-meadow)

If the collection changes, use **Reload all items** in the Scene Builder dock. Placement uses generated collision surfaces; on Terrain3D, generate or rebuild terrain collision in the editor after sculpting before placing props.

Use the entry scene in `features/stations/` or `features/items/` when adding a reusable gameplay item. The collection owns the palette entry. Each level owns its placement and instance settings.

## Raised meadow

Place **Raised Meadow** from **First Steps → Gameplay** on a flat surface. Leave room on its local +X side for the ramp and on the other sides to step off onto the deck. The scene includes the grass bed, the moss patch, and the moss-capped stone with its collision shape. The level binds its local runner to the meadow to enable grass bending in play.

Place **Fungus Block** from **First Steps → Gameplay** to reuse the solid step at the far end of the meadow. Set it on a level surface and leave room for an approach and a drop from the cap. The meadow's small mushrooms and bellflowers use its local runner for their proximity response.

A level can bind a `PlantProximityResponse` to its runner and register each growable's rooted anchor and foliage meshes. Pass the active stage's height in world-space meters, and update it when the stage changes. The response uses the runner's standing height and clears the previous bend when registration ends. Register only foliage. Keep pebble and rock meshes on their existing material and collision paths.

## Balance rope

Open **Draw Balance Rope** at the top of Scene Builder. Click a floor or terrain surface to start a new post. Hover over an existing Balance Rope Post to highlight it in gold, then click to reuse that node. You can place standalone posts from **First Steps → Gameplay → Balance Rope Post**.

- Move the pointer to preview the span and its turn. A red preview gives the reason a span cannot be placed. Keep the posts upright and leave room to approach the rope on both ends.
- **Click** commits and finishes. **Ctrl+click** commits and starts the next span at the end post. You can snap either end of a span to an existing post.
- **Esc** clears the preview. Undo and redo work one span at a time. Moving a connected post redraws the rope and updates its walkable path.

Draw open routes with two spans at most through a post. Save the scene to keep the post links. The same [Balance Rope scene](../../features/stations/balance_rope/balance_rope.tscn) is used in the Rooftop Gym.
