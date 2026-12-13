# Scene Builder collections

## First Steps palette

The checked-in Scene Builder palette lists First Steps scenery in these collections:

- **Stones & Moss** contains the three approved Moss Boulder and three Moss Mound variants.
- **Flowers** contains 14 imported bloom and petal scenes from Valley Flora, Valley Understory, Valley Lotus, and the woodland forest kit.
- **Plants & Leaves** contains 9 groundcover, shrub, grass, and leaf scenes. Autumn Leaf Bridge and Lotus Step are larger scenery pieces; place and align them deliberately.
- **Strawberries** contains four decorative strawberry models. These are scenery items, separate from the collectible strawberry.
- **Gameplay** points directly to the shared [balance-beam scene](../../features/stations/balance_beam/parkour_balance_beam.tscn), whose tunable editor preview follows its beam length, radius, and `show_default_mesh` setting. It also contains the [raised meadow](../../features/vegetation/raised_meadow/raised_meadow.tscn) used in Rooftop Gym.

The same collection includes the shared [moving platform](../../features/stations/moving_platform/translating_platform.tscn) and [rotating grip](../../features/stations/rotating_grip/rotating_grip.tscn). Their motion timing and reset ownership belong to the level that places them. **Movement Fixture Deck** is the reusable measured character practice bay used in Rooftop Gym; place it on a clear, connected deck and use its `RouteStarts` markers for repeatable trials. `reset_dynamic_fixtures()` returns its moving supports to phase zero.

## Water palette

- **Still Water** points directly to the shared [WaterBody3D scene](../../features/water/water_body_3d.tscn), with its flat level outline and no directional current. Use the Water Placement dock to draw flowing rivers.
- **Rooftop Pool** contains the [Rooftop Pool Fixture](../../levels/rooftop_gym/stations/chibi_pool.tscn). Place it in an empty/open area: it builds its own basin and collision and does not cut or edit the host deck. Its `fit_existing_deck` option is off for standalone placement; the shipped Rooftop Gym pool keeps that option on for its authored deck opening.

Vegetation and strawberries keep their authored scale and receive a random yaw from 0 to 360 degrees when placed. Vertical offsets and random scaling are disabled. The leaf bridge and lotus step keep their authored orientation so they can be positioned to fit the terrain.

In Rooftop Gym, rooted flowers, soft groundcover, and moss mounds sway in the breeze and spring back after Chibi brushes through them. Floating Petals drift with the breeze. Moss on solid boulders moves at the surface and responds to supported feet and climbing grips where the placement permits climbing. Place stem bases and moss rims at the supporting surface so the motion reads as anchored. [Interactive Meadow authoring](../../features/terrain/woodland/README.md#painting-interactive-meadow)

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
