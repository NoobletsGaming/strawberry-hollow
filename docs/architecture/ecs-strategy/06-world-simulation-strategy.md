# 06 · World simulation strategy

**Proposed.** [Index](README.md) · [Systems](05-system-catalogue.md) · [Benchmarks](10-performance-and-benchmarks.md)

## Two separate scaling problems

| | Limited by | Tools |
| --- | --- | --- |
| Drawing | GPU, draw calls, video memory | MultiMesh, visibility ranges, chunk streaming, fewer shadows |
| Simulating | CPU time, memory | ticks, batching, level of detail, spatial index |

An ECS helps only the second. Today First Steps is the slowest level measured (median 22 ms a frame on this Mac) with under 1,000 nodes, which points at drawing rather than game logic. That is an inference; no GPU profile was taken.

## Time

- `WorldClock` gains a saved, ever-increasing count of game minutes. Hour, day and season are derived from it.
- The scheduler turns it into fixed steps per system. Frame rate never changes outcomes.
- At today's 16-minute day, one game hour is 40 real seconds.

## Levels of detail

| Level | Where | Behaviour |
| --- | --- | --- |
| Near | Loaded cells by the player | Normal rates; creatures travel and are drawn |
| Far | Same world, not loaded | Plants step rarely with larger elapsed time; creature trips resolve as outcomes |
| Dormant | Other worlds | Nothing runs. On return, one catch-up from the saved tick |

## Catch-up

- Plants: compute from elapsed time in a few large steps, split where a threshold changes behaviour (ran dry, matured).
- Pollination while away: apply a rate from the number of pollinators in the cell, using the seeded generator.
- Cap catch-up (suggested: three game days) so returning after a long break is gentle, not punishing.
- Time while the game is closed is [your decision](14-architecture-decision-records.md#questions-for-you). Recommendation: the world waits.

## Space

- Grid cells keyed by world and `Vector2i`, as the streamer and plant response already use.
- Start with 8 m query cells and the existing 64 m streaming cells. Measure before changing.
- `WorldChunkStreamer` decides which **views** exist. It never owns state. It is currently idle because the chunk index is empty, so re-prove it before relying on it.

## Budgeting

- Give the scheduler a per-frame time allowance; spread a system's entities across frames in a stable order.
- Pool views only when profiling shows creation spikes.
- Draw crowds of identical plants with MultiMesh; give a plant its own node only when it needs to bend, glow or be picked.

## Benchmark scenarios

100, 1,000, 10,000 and 50,000 entities are test loads, not targets. Results and the repeatable plan are in [10](10-performance-and-benchmarks.md).
