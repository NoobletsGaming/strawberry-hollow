# Chibi game direction

`docs/` is the source of truth for approved game direction. A page marked **Proposed** records design for review. Mark decisions approved when the user confirms them and record outstanding choices where the next contributor will find them.

| Location | Owns |
| --- | --- |
| `gameplay/` | What the player does, minigame controls and feedback, world effects, and villager behavior. |
| `player-skils/` | What earns XP, how levels are reached, what unlocks, and who receives credit. |
| [References](references/) | Current system behavior, architecture, and technical verification guidance. |

The [living-world architecture audit](architecture/ecs-strategy/README.md) proposes how plants, creatures and tasks become a shared simulation, with its roadmap, decisions and benchmarks. It is **Proposed** apart from its recorded decisions.

[Recorded device and rendering benchmarks](benchmarks/README.md) collects measured Chibi cases with their setup, comparisons, timing scope, and limits.

The [world and scene architecture](references/world-architecture.md) records Chibi's current ownership and command boundaries, including streaming and LAN. It also records design defaults for future shared-world features.

[World authoring](references/world-authoring.md) records the proposed in-game level creation direction, chunk and coordinate model, collaboration, and review gates for #103. The current editor workflows are documented separately in [World Authoring and Editor Previews](references/world-authoring-and-editor.md).

Change the owning page when a mechanic changes. Cross-link related rules and update any affected pages in the same change. If approved direction and observed behavior diverge, record the discrepancy and its resolution on the GitHub issue for the work.

[World time](gameplay/world-time.md) describes the shared time of day, when it passes, and how it is kept between sessions.

[Living flowers](gameplay/living-flowers.md) describes how flowers dry out, grow and fill with nectar, and what watering does.

[Running and sprinting](gameplay/running.md) describes how Flow builds speed and how to sprint with Shift.

[Controller setup](gameplay/controller-setup.md) describes teaching the game a controller whose buttons are in different places.

[Touch setup](gameplay/touch-setup.md) describes moving and resizing the on-screen buttons.

[Adaptive movement review](references/adaptive-movement-review.md) gives shared criteria for reviewing weight, contact and recovery across destinations.

[Climbing and ledge jumps](gameplay/climbing.md) describes shifting between grips, pulling back, and jumping to the next ledge.

[Gameplay camera](gameplay/camera.md) describes mouse-wheel zoom during play.

[First Steps Valley](gameplay/first-steps-valley.md) reserves the Atlas entry for the future main world. Use Rooftop Gym to test movement and shared features.

[Expressions](gameplay/expressions.md) describes how to open the shared picker and use manual expressions during play.

[Rooftop Gym balance rope](gameplay/rooftop-balance-rope.md) describes crossing the rope and rounding a corner post.

[Rooftop Gym rope swing](gameplay/rooftop-rope-swing.md) covers catching the moving handle and jumping to the far pad.

[Rooftop Gym raised meadow](gameplay/rooftop-raised-meadow.md) is a practice area for reactive grass and moss-covered footing.

[Rooftop Gym map and waypoints](gameplay/rooftop-gym-map.md) covers inspecting the roof and travelling to a practice area.

[Roaming Atlas](gameplay/roaming-atlas.md) describes zooming, panning, and choosing a destination.
[Adventures and belongings](gameplay/adventure-inventory.md) describes character identity, travel, loot and practice rules.

[Chibi's bedroom and garden](gameplay/intro-home.md) covers the legacy home fixture and its arranging view.

[Developer Arrange](gameplay/developer-arrange.md) covers opening Arrange in a solo level with the developer console.
