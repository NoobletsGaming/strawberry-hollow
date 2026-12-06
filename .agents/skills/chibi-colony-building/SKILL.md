---
name: chibi-colony-building
description: Design Chibi’s planting, player-built structures, colony upgrades, placement validation, or persistent player edits to shared world objects.
---

# Chibi colony building

- Read [colony building](../../../docs/references/colony-building.md) for placement checks, edit records, construction costs, and co-op authority defaults.
- Use the shared scene definition and an inexpensive preview. Validate the confirmed action against current terrain, occupancy, materials, unlocks, and applicable permissions. Commit the placement and its cost together.
- Keep object state independent of the scene instance. Store planting times against the [world clock](../../../docs/references/world-streaming-and-time.md#authoritative-world-clock). When the activity grants skill credit, follow the [progression rules](../../../docs/references/activity-progression.md).
- Verify one valid and one rejected placement, then unload and reload the chunk to check the accepted edit and any awarded credit.
