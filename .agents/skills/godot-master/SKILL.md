---
name: godot-master
description: Choose and verify Godot 4.x architecture, GDScript, scenes, rendering, performance, and export workflows. Use the bundled references for general Godot work and the project's own skills for established project systems. Use godot-version-migration for engine upgrades.
---

# Godot Master

Read the current project and establish the running Godot version, renderer, and entry point before applying examples. Use the installed executable directly when `godot` is absent from PATH. Use [Godot Version Migration](../godot-version-migration/SKILL.md) for engine upgrades.

## Work in Chibi

Follow the repository guidance and the relevant Chibi skill. Use [Chibi world architecture](../../../docs/references/world-architecture.md) for scene composition, command authority, signal direction, and world lifetime. Begin with the owner of the state. A coordinator calls typed methods to request work and observes resulting facts through signals. The loaded world owns shared saves, time, and committed world changes. Presentation binds a snapshot and observes updates.

- For terrain, streamed scenes, and world time, start with [Chibi world authoring](../chibi-world-authoring/SKILL.md) and [world streaming and time](../../../docs/references/world-streaming-and-time.md).
- For movement or villager work, start with [Chibi actor state machines](../chibi-actor-state-machines/SKILL.md). For planting, inventory costs, and progress credit, start with [Chibi colony building](../chibi-colony-building/SKILL.md) and [activity progression](../chibi-activity-progression/SKILL.md).
- For rendering or input, confirm the active driver and renderer. Start with [Chibi desktop and mobile verification](../chibi-desktop-mobile-verification/SKILL.md). Record task-specific measurements, including frame pacing for performance work.

## Select a Godot reference

| Task | Read first |
| --- | --- |
| Ownership and communication | [Composition](references/composition.md), [signal architecture](references/signal-architecture.md), [resources](references/resource-data-patterns.md) |
| Movement and queries | [Physics 3D](references/physics-3d.md), [raycasting](references/raycasting-queries.md), [state machines](references/state-machine-advanced.md) |
| Streaming and durable data | [Open world](references/genre-open-world.md), [scene management](references/scene-management.md), [save/load](references/save-load-systems.md) |
| Authority and replication | [Server architecture](references/server-architecture.md), [multiplayer](references/multiplayer-networking.md) |
| UI and touch | [Input handling](references/input-handling.md), [UI containers](references/ui-containers.md), [desktop-to-mobile adaptation](references/adapt-desktop-to-mobile.md) |
| Frame pacing, shaders, and exports | [Debugging and profiling](references/debugging-profiling.md), [performance](references/performance-optimization.md), [shader basics](references/shaders-basics.md), [exports](references/export-builds.md) |

See the [module index](references/module-index.md) for other domains and [upstream provenance](UPSTREAM.md) for the library revision. Check API and renderer requirements for an example against the running engine, then test it in the relevant scene or an isolated fixture. Parse checks cover script syntax. Runtime and exported builds cover input, resource availability, rendering, and device-specific behavior.
