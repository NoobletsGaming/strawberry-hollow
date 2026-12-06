---
name: chibi-activity-progression
description: Design or review Chibi’s per-player activity XP, skill levels, thresholds, unlocks, and completion credit for weaving, painting, farming, and similar activities.
---

# Chibi activity progression

- Read [activity progression](../../../docs/references/activity-progression.md) for designer-authored skill definitions, player records, and the proposed completion path.
- Award XP when an eligible activity completes. Use a stable player ID and completion ID so a retry applies the award once. Keep progress independent of a loaded Chibi, chunk, or HUD.
- Define visible unlocks and test threshold crossing, a repeated completion, and reload. When a completion also changes shared world state, follow the [world edit guidance](../../../docs/references/colony-building.md#commit-player-edits).
