---
name: chibi-world-authoring
description: Author Chibi levels and shared placeable assets with Terrain3D and Designer Mode, compose scenes in Godot, design editor previews or gameplay streaming, or wire time-based world features to the shared clock.
---

# Chibi world authoring

For Act I work, read the [production handoff](../../../docs/references/act-i-production.md) for approved references, measurements and review checks.


- Follow the [project ownership and clock rules](../../../AGENTS.md#world-rules). A placeable scene is the feature entry point. Designer Mode indexes trusted in-game placements; Godot level scenes can instance shared scenes directly. The level supplies placement and local tuning.
- For sculpting, placement, Rooftop Gym fixtures, or live editing, read [world authoring and editor previews](../../../docs/references/world-authoring-and-editor.md). Reuse the current placement and meadow preview workflows wherever they fit.
- For gameplay chunks, durable records, simulation time, or preview time, read [world streaming and time](../../../docs/references/world-streaming-and-time.md). Evaluate gameplay chunk budgets and Terrain3D memory independently.
- Distinguish live world clock signals from save acknowledgments and confirmed guest state when implementing timed features.
- Verify the edited scene through its normal level entry. For chunked work, exercise a boundary in both directions and check save, reopen, and resource use over repeat visits.

## AI authoring in a local world

Use the gameplay console's `/author` commands only after the project owner has
enabled developer mode on the Title screen and the authored world is running in
a solo session. Writes require a local working revision. Guest, pinned, named,
recovery-blocked, and playtest worlds remain unavailable for writes.

1. Read the trusted placement choices with `/author catalog [filter]`. Use
   `/author position <world_x> <world_z>` to resolve world coordinates into a
   signed 64 m cell and inspect its placement IDs, or `/author cell <x> <z>` to
   read a cell directly. Queries return a bounded sample; filter the catalog
   when its result list is capped.
2. Submit one typed request as a dry run. For placement, use
   `/author dry-run place <asset_id> <x> <y> <z> [yaw_degrees]`. For terrain,
   use `/author dry-run terrain <raise|lower|smooth> <x> <z> <radius_m> <strength>`.
   Terrain brush radius is limited to 1–16 m and one command changes one brush
   point. Review the local footprint or brush, candidate cells, and write cells
   before continuing.
3. Apply only the returned token with `/author apply <preview_token>`. Use
   `/author cancel <preview_token>` to discard it. The token captures the
   current workspace stamp; if a hand edit or another change makes it stale,
   query the current world, prepare a new dry run, and review that result before
   applying. Never reuse an old token.
4. To preserve a hand edit, make it in Designer Mode, close Designer, then
   query and dry-run the next AI patch against the current authored world. The
   command edits only its typed placement or terrain patch through the same
   authority, validation, history, handoff, and local revision save path as the
   Designer tools. Recheck the hand-edited placement ID and position after the
   patch, then save a named local revision or wait for the normal local save
   moment and reopen that exact revision to compare IDs and positions.

Commands accept stable asset IDs from the trusted catalog. They do not accept
scene paths, scripts, raw chunk dictionaries, generated-level rewrites, or
external publication actions. `/author` currently covers single placement
intents and bounded raise/lower/smooth terrain strokes; use Designer Mode for
multi-selection, fixtures, foliage, water, and other authored tools. This
workflow fits this skill's existing level-authoring scope, so it does not need
a separate AI-authoring skill.
