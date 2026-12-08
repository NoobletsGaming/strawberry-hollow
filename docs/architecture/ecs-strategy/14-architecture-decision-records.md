# 14 · Decision records

**All Proposed, awaiting your decision.** [Index](README.md)

| ADR | Decision | Alternatives | Why | Cost accepted |
| --- | --- | --- | --- | --- |
| 01 | Hybrid: simulation data plus Godot views | Scenes only; pure ECS | State must outlive scenes; existing gameplay stays | Sync code and an inspector to build |
| 02 | Typed GDScript, ECS-style, no framework | GECS; Bevy | No new toolchain; GECS entities are nodes; speed is adequate in synthetic tests | We write queries and saving; slower than native |
| 03 | Bevy deferred behind a measured trigger | godot-bevy now; custom Rust bridge now | See [15](15-bevy-ecs-feasibility.md) | A later port would rewrite the rules |
| 04 | One writer per fact; commands up, changes down | Two-way sync | Avoids competing truths | More explicit code |
| 05 | Extend `WorldClock` | A separate sim clock | `AGENTS.md` requires one clock | LAN message changes |
| 06 | Building keeps its own model and save | Fold into `SimWorld` | It works and is approved | Two save files |
| 07 | World-wide integer IDs, authored text keys | Per-layout IDs; NodePaths | Survives reloads and moves | An ID registry |
| 08 | Utility scoring for agents | Behaviour trees; scripted sequences | Fits emergence; easy to inspect | Needs tuning |
| 09 | Single-threaded until profiled | Parallel from the start | Godot nodes are main-thread; simpler to debug | Unused cores |
| 10 | Slice in the Rooftop Gym, solo | First Steps; bedroom garden | See [12](12-vertical-slice-specification.md) | Not seen in a story setting yet |

Superseding a record: add a new one and mark the old one; do not rewrite history.

## Questions for you

| # | Question | Recommendation | Needed before |
| --- | --- | --- | --- |
| Q1 | Should the world advance while the game is closed? | **Decided 2026-12-08: no, it waits.** Reopening restores the saved day and time with no catch-up for time away (#6) | T03 |
| Q2 | Can neglected things ever die or be lost? | No; they pause or droop | T05 |
| Q3 | Which devices must run it, and what is the lowest? | **Decided 2026-12-08: Samsung Galaxy A35 5G** is the budget device (#13, #31) | T10 |
| Q4 | Do LAN guests need the living world soon? | After the slice | After T10 |
| Q5 | Is anyone willing to own Rust long term? | If not, keep Bevy off the table | Any Bevy work |

## Unresolved technical questions

- Phone and Windows performance of a GDScript simulation (unmeasured).
- Whether typed-object memory (about 1.1 KB each in the synthetic test) forces packed columns for more kinds.
- Final save format once entity counts are known.
- Whether LAN needs per-cell deltas or can start with a small snapshot.
- Whether the chunk streamer behaves as documented once chunks are indexed again.
