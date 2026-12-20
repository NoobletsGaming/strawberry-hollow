# Colony building

These design rules define reusable foundations for future colony and planting systems. The First Steps colony prototype was retired when the Valley became a nature and movement test level. Designer Mode is the in-game placement catalog for local authored worlds, and Terrain3D region data holds authored terrain. See [current Valley gameplay](../gameplay/first-steps-valley.md), [Colony Craft prototype balance](../player-skils/colony-craft.md#retired-prototype-balance-evidence), and [world architecture](world-architecture.md).

## Developer Arrange

The solo developer console opens the shared [Arrange view](../gameplay/developer-arrange.md)
in the current level with `/build`. The level supplies its world session and
runner to the developer build coordinator. Arrangements are kept in the world's
`developer_build` save record and restored when that world is opened. Developer
placement uses physical support and clearance checks without designated plots.
The Intro Home sign retains its own plot and protected areas.

Developer Arrange does not award activity credit or establish player building
permissions. The console checks developer mode and solo status at execution.

## Shared definitions and eligibility

Give each reusable placeable or plant a stable definition ID and a shared feature scene. Keep Designer catalog cards for in-game placements. Build player-facing options from the same reusable definitions plus the current player's unlocks, available materials, and colony permissions. A catalog entry by itself does not grant a player permission or unlock.

Definitions should include the feature scene, footprint and clearance data, allowed terrain surfaces, material costs, upgrade paths, and planting or growth parameters where needed. Keep definitions editable and versioned so designers can review changes without changing player records.

## Preview and confirmed validation

The preview should use cached definitions, terrain samples, and nearby occupancy to draw a light ghost. It should explain a known restriction when possible. Previewing consumes no materials, changes no world state, and grants no activity XP.

On confirmation, validate the current terrain surface and slope, world bounds, object footprint and clearance, required unlocks, material quantities, and current permissions. Recheck all values at commit time because the preview can become stale while another action changes the world or inventory.

## Stable world edit records

Store player edits as durable data keyed by stable chunk and object IDs. Keep each accepted operation under its own stable edit ID. A record can identify the definition, world transform, actor, expected object revision, upgrade state, and world timestamp. Persist plain data rather than a scene instance or node reference.

Layer these records over the level's authored chunk data. Placement and planting create an object ID. Upgrade and move operations update that same object ID. Removal records a tombstone so the authored object stays removed when the chunk returns. A move across a chunk boundary preserves the object ID and updates its chunk membership in the same commit.

## Commit player edits

Confirmation runs through one logical transaction. Material debit, the durable world edit, and any activity completion credit succeed together or leave the saved state unchanged. The loaded world authority owns this transaction. Resolve the acting player from the bound connection and send the same commands to the host. Scope replicated views to the current owner and subscribed cells. See the [world authority and multiplayer contract](world-architecture.md#authority-and-multiplayer-contract).

Use the edit ID as an idempotency key. A repeated accepted request returns its recorded result and cannot place a second object, spend materials twice, or grant XP twice. Check an expected object revision before applying an upgrade, move, or removal. A stale revision, newly occupied footprint, missing material, changed unlock, or revoked permission returns a rejection reason and leaves the world, materials, and XP unchanged. Competing requests for one object resolve through the authoritative revision check.

If the save spans separate world, inventory, and player records, include a recovery strategy for interrupted writes. A transaction journal is one option. Give the builder and each edit author stable player IDs for attribution. Track those IDs separately from colony permissions so builder credit does not grant edit permission.

When a committed edit awards an activity, use its stable completion identity and follow [activity progression](activity-progression.md#stable-completion-credit). The co-op rule for assigning completion credit remains open there.

## Shared world time and chunk return

Store a plant's start time using the [authoritative world clock](world-streaming-and-time.md#authoritative-world-clock). Derive growth from that timestamp and the shared clock when a chunk loads or receives its scheduled simulation work. Unloaded chunks do not keep private clocks. Saving and returning to the same chunk yields the same object ID and the same growth stage for the same world time.

For example, place a planter and plant a seed. Leave the chunk, advance world time, and return. Check that the planter retains its ID and the crop derives its new growth stage from the planting timestamp. Retrying the planting edit returns the original result with one seed spent and one award. After a move succeeds, a second move based on the planter’s old revision must be rejected.

## Historical planting prototype

**Retired prototype behavior:** First Steps Valley once granted each player three Forked Birch seeds and one seed each for Hollow Oak, Woodland Fir, Berry Rowan, Broad Elder, Leaning Creek Tree, Tiered Hazel, and Weeping Willow. The seven non-starting species were a one-time grant for new and existing players. If the inventory was full, remaining seeds were granted once room became available through planting or returning to the Valley.

The planting preview marked a valid footprint with a green sapling. It explained known restrictions such as a blocked path, water, steep ground, nearby objects, out-of-range placement, or a missing seed. Confirmation revalidated the current placement and inventory. Each accepted planting spent exactly one seed, created one tree, and awarded 6 XP to its planter under the [retired Colony Craft balance](../player-skils/colony-craft.md#retired-prototype-balance-evidence). Rejected or cancelled attempts spent no seed and granted no XP.

Trees reached their young shape after 45 active Valley seconds and their mature shape after 120 active Valley seconds from planting. The shared clock paused while the game was paused or the Valley was closed. Growth was derived from the saved planting time and shared world clock, so a tree continued to age while its chunk was unloaded and returned at the corresponding stage. A tree that matured while its chunk was loaded produced one shower of gold glints. Existing mature trees and trees that matured while unloaded did not replay that effect when loaded. The initial seed grant and growth itself awarded no XP.

These details record prototype behavior. The old Valley is retired.

## Open decisions

The rule for shared work credit in co-op still needs a decision. Preserve the actor and completion IDs in each accepted edit so the rule can be applied consistently after it is set. See [activity progression](activity-progression.md#open-co-op-credit-decision).

Player terrain deformation is also open. Decide how sculpting and texture-paint edits compose with the authored Terrain3D region files, save as chunk deltas, and interact with undo and conflicting edits before exposing those tools to players.

## Inspirations

These pinned upstream references inform the future defaults. Chibi keeps its own IDs, rules, and acceptance checks.

- [Sandbox patterns at the pinned upstream revision](https://github.com/thedivergentai/Game-Dev-Agentic-Skills/blob/db004d74c40686ca2f7a35fe067b119a9cda593e/skills/godot-genre-sandbox/SKILL.md) inform dirty-chunk updates, saved world deltas, and host-side placement validation.
- [Survival patterns at the pinned upstream revision](https://github.com/thedivergentai/Game-Dev-Agentic-Skills/blob/db004d74c40686ca2f7a35fe067b119a9cda593e/skills/godot-genre-survival/SKILL.md) inform data-driven recipes, resource definitions, and chunk-aware world work.
- [Save and load systems at the pinned upstream revision](https://github.com/thedivergentai/Game-Dev-Agentic-Skills/blob/db004d74c40686ca2f7a35fe067b119a9cda593e/skills/godot-save-load-systems/SKILL.md) inform versioned data, validation, and recovery after interrupted writes.
- [Resource data patterns at the pinned upstream revision](https://github.com/thedivergentai/Game-Dev-Agentic-Skills/blob/db004d74c40686ca2f7a35fe067b119a9cda593e/skills/godot-resource-data-patterns/SKILL.md) inform reusable feature definitions and per-object state.
- [Godot runtime file loading and saving](https://docs.godotengine.org/en/stable/tutorials/io/runtime_file_loading_and_saving.html) documents runtime persistence considerations.
