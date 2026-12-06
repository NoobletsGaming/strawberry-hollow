---
name: chibi-world-authoring
description: Author Chibi levels and shared placeable assets with Terrain3D and Scene Builder, design editor previews or gameplay streaming, or wire time-based world features to the shared clock.
---

# Chibi world authoring

- Follow the [project ownership and clock rules](../../../AGENTS.md#world-rules). A placeable scene is the feature entry point. Scene Builder indexes it, and the level supplies placement and local tuning.
- For sculpting, placement, Rooftop Gym fixtures, or live editing, read [world authoring and editor previews](../../../docs/references/world-authoring-and-editor.md). Reuse the current placement and meadow preview workflows wherever they fit.
- For gameplay chunks, durable records, simulation time, or preview time, read [world streaming and time](../../../docs/references/world-streaming-and-time.md). Evaluate gameplay chunk budgets and Terrain3D memory independently.
- Distinguish live world clock signals from save acknowledgments and confirmed guest state when implementing timed features.
- Verify the edited scene through its normal level entry. For chunked work, exercise a boundary in both directions and check save, reopen, and resource use over repeat visits.
