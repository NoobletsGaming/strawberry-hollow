# 00 · Executive summary

**Proposed.** [Index](README.md) · [Target architecture](03-target-architecture.md) · [Roadmap](11-migration-roadmap.md)

## ECS in plain words

- An **entity** is just an ID number. "Thing 4012."
- A **component** is a small bundle of data attached to it. "Moisture: 0.6." No behaviour.
- A **system** is one rule that runs over every entity with certain data. "Everything with moisture dries a little."

A flower is then not a `Flower` class. It is an ID that has `Growth`, `Moisture` and `Nectar`. A bee looks for *anything with nectar*, not for flowers. Add a nectar-bearing mushroom later and bees visit it with no new code. That is where emergent behaviour comes from: rules that read shared data and never name each other.

Two things often get mixed up:

| | What it is | Do we need it? |
| --- | --- | --- |
| ECS as a way of organising | IDs, data, rules | **Yes**, for the living world |
| ECS as a library (Bevy, GECS) | A fast engine for doing that | **Not now** |

## Where the game is today (verified)

It is a well-built movement and arranging game with **no living-world simulation yet**: no moisture, seasons, needs, jobs or agent decisions exist in the game code. So there is little to migrate. This is a good moment: the choice is about how to build something new, not how to rewrite something old.

## Recommendation

1. Add a **simulation layer** that owns the living world as plain data, with no scene nodes in it. Scenes become disposable pictures of that data.
2. Write it in **typed GDScript**, organised ECS-style, with one writer per piece of data.
3. Leave movement, camera, animation, water, UI, sky and level scripts as ordinary Godot.
4. Before building on it, fix the save bug below and give the world clock a day count.
5. Prove it with **one flower patch, one bee and one fairy task** in the Rooftop Gym.
6. Revisit Bevy only if a [measured trigger](15-bevy-ecs-feasibility.md#triggers-to-revisit) is hit.

You already have the right pattern in your own code: `features/building` keeps your room as plain records (`BuildLayout`), saves them, and a separate `BuildWorld` node draws them. The proposal is that idea, generalised.

## Why not Bevy now

- It adds Rust, a native build for each platform, and a second language for you and your agents.
- `godot-bevy` does not officially support Godot 4.7 (researched).
- In a synthetic test on this Mac, a simple rule over 10,000 plants took about 1 ms in GDScript ([measurements](10-performance-and-benchmarks.md)). Speed is not today's problem.
- The hard work (what owns what, IDs, saving, time) is the same in either language.

## The save bug (fixed after the audit)

**At `cf78fe0`, your arranged room could be lost.** If the save file is readable text but the game cannot understand it (for example after a catalogue item is renamed), the next two edits overwrote both the save and its backup. Reproduced on throwaway files: the original was gone from both. It is now fixed, uncommitted: rejected files are set aside and never written over. See [task T01](11-migration-roadmap.md#t01--stop-the-room-save-overwriting-itself).

## Final report

| # | Item | Answer |
| --- | --- | --- |
| 1 | Existing architecture | Godot scenes with one script per thing, a large player controller, shared `features/`, a few autoloads |
| 2 | Main strengths | Data/view split in building; pure inventory model; definition resources; chunk streamer; written ownership rules; 493 passing checks in the main suite |
| 3 | Main weaknesses | No world-state owner or world save; clock cannot measure age; the world revolves around the one player; very large controller and director scripts; most tests are outside the main suite |
| 4 | Keep unchanged | Movement, camera, animation, expressions, water, sky rendering, UI, LAN transport, editor tools, Terrain3D |
| 5 | Better as Node components | Interaction prompts, wind and water queries, plant bending for more than one disturber |
| 6 | Better ECS-style | Plants, moisture, pollination, creature needs, tasks, seasons, off-screen progress |
| 7 | Stay conventional | The player, stations, authored encounters, menus |
| 8 | Long-term architecture | Hybrid: simulation data plus Godot scenes as views |
| 9 | Migration complexity | **Moderate.** Mostly new code. About 9 small tasks to a working slice. No rewrite |
| 10 | First slice | Flower patch, bee, fairy watering task, in the Rooftop Gym |
| 11 | Open decisions | [Five questions for you](14-architecture-decision-records.md#questions-for-you) |
| 12 | Documents | [The index](README.md#reading-order) |
| 13 | Order of work | T01–T03 safety, T04–T06 core, T07–T09 slice ([roadmap](11-migration-roadmap.md)) |
