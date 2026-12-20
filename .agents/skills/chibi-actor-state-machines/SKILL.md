---
name: chibi-actor-state-machines
description: Design or review typed transitions and guards for Chibi’s motion, activity, or expressions, and for autonomous or player-directed villager jobs.
---

# Chibi actor state machines

For Act I work, read the [production handoff](../../../docs/references/act-i-production.md) for approved references, measurements and review checks.


- Read [actor state machines](../../../docs/references/actor-state-machines.md). Find the current authority for the state before changing it and keep decision rules with the behavior that owns them.
- Keep persistent jobs and schedules with their world owner. Streamed actor views present the accepted record and clock without owning the work.
- Prefer named events and guarded transitions. Share graph definitions where useful and keep live state per actor. Keep motion, activities, and expression arbitration independently understandable.
- Use the existing fall, picker, and Auto cases when changing reactions. For villagers, test two actors with independent jobs, including an invalid order and a chunk unload and return.
