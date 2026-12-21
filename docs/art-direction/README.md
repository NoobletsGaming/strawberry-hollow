# Chibi art direction

Use Chibi’s gameplay camera and scale as the common reference. The ground establishes the route, flowers identify the place, and a creature’s silhouette and motion draw attention to it. At close range, use texture and lighting to show the material of each subject. Keep that hierarchy when the scene is viewed on a landscape phone.

The retired First Steps Valley illustrates the small-fairy scale. Place a few taller flower clusters at recognizable turns and keep the softer scatter low around the route. The fallen birch and root ledges provide recognizable obstacles at Chibi’s height. [Valley gameplay](../gameplay/first-steps-valley.md)

| Category | What the player should read | Starting reference |
| --- | --- | --- |
| [Flowers](flowers.md) | Species through petal shapes, stems, and the outline of the whole plant. | [First Steps palette](https://github.com/NoobletsGaming/source-art/blob/main/docs/images/flower-palette.jpg) |
| [Creatures](creatures.md) | Species, expression, and movement through the pose and body silhouette. | [Pip source](https://github.com/NoobletsGaming/source-art/blob/main/resources/characters/pip/PipFairy.blend) beside [playable Chibi](../../features/character/chibi_player.tscn) |
| [Terrain](terrain.md) | Walkable routes, surfaces, and elevation changes through broad shapes and values. | [First Steps creek bend](https://github.com/NoobletsGaming/source-art/blob/main/docs/images/first-steps-bend.jpg) |

The original pilots are the bellflower for flowers, Pip for creatures, and Terrain3D for terrain. Their owning guides preserve the approved references and review steps.

## Review a change in context

Start with an evenly lit close view to judge shape, materials, and contact. Use Rooftop Gym for controlled scale and movement comparisons with the playable runner. Use the First Steps creek bend for a mixed view of plants, creatures, and terrain. Include a gameplay camera view at landscape-touch size. Compare the same camera with neutral gameplay lighting and a temporary grey-overcast or low-light setup. Use a disposable scene for lighting adjustments. Derive live world effects from the shared clock. [World clock design](../references/world-streaming-and-time.md#authoritative-world-clock)

Choose close-up detail according to how often players see it. Preserve the silhouette and authored scale when simplifying an asset for repeated placement or distance. Measure repeated plants and actors together with terrain at representative density. Record viewport, render scale, renderer, hardware, and test conditions with the images and measurements. Device tests are the basis for Android performance limits. [Desktop and mobile verification](../references/desktop-mobile-verification.md)

These references establish the starting direction. Review later species, new areas, and material variants against the closest approved example. Record a deliberate change to the direction in the relevant category guide. [Blender-to-Godot handoff](../references/blender-to-godot.md) · [Flowers](flowers.md) · [Creatures](creatures.md) · [Terrain](terrain.md)

For Act I, use the [production guide](../references/act-i-production.md) to resolve approved references and scene scale. The [environment material guidance](terrain.md#act-i-environment-materials) covers reusable artist controls and comparison before rollout. Preserve the First Steps pilot settings for their original scene.
