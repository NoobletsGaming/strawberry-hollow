# Plants

Chibi's plant rules over the `sh_sim` world: moisture, growth and nectar. They are shared by every level and run headless. What the player sees is in [living flowers](../../../docs/gameplay/living-flowers.md).

## Components

Each is stored as packed columns (`PlantRules.COLUMNS`).

| Component | Fields | Written by |
| --- | --- | --- |
| `identity` | `def`: the `PlantDef` id | spawn only |
| `moisture` | `level`, 0–1 | `PlantMoistureSystem`, `WaterPlant` |
| `growth` | `stage` (int), `progress` 0–1 within the stage | `PlantGrowthSystem` |
| `nectar` | `amount`, 0 to the definition's capacity | `PlantNectarSystem`, bees later (#11) |

When a plant reaches its last stage while the world runs, `PlantGrowthSystem` notes the outcome `PlantRules.BLOOMED` (detail `{def}`), which the world announces as `plant_bloomed` (see [living_world](../../living_world/README.md#the-event-bus)). Catch-up notes none. Nothing in the rules depends on it.

A plant that makes no nectar has no `nectar` component. There is no thirsty flag. Read it as `def.is_thirsty(moisture.level)`, so it cannot disagree with the moisture.

## Files

- `plant_def.gd`: `PlantDef`, the numbers for one kind. `defs/` holds the definitions, and `PlantCatalog.DEFAULT_DEFS` lists them.
- `plant_catalog.gd`: definitions by id. A plant whose definition is missing is left untouched by the rules, and the world save sets it aside (`PlantRules.keep_check`), keeping it as it was until a build has the definition.
- `plant_spawn.gd`: the starting components for `SimWorld.spawn`.
- `plant_rules.gd`: defines the columns and installs the three rules. `LivingWorld.open()` calls it.
- `nectar_system.gd`, `growth_system.gd`, `moisture_system.gd`: the rules.
- `water_plant.gd`: the `water` command.

## Adding a plant

Add a `PlantDef` `.tres` under `defs/` and list it in `PlantCatalog.DEFAULT_DEFS`. Spawn it with `world.spawn(PlantSpawn.components(def))`. The rules find it by its components, so a new kind needs no code. Never rename a shipped `id`, because saves refer to it.

## Order and exactness

The three rules run in `Phase.PLANTS` in this order: nectar, growth, moisture. They all run at `PlantRules.EVERY_TICKS`. Each reads its inputs as they were at the start of the step. Drying is linear, so `PlantDef.moist_minutes` gives the exact moist part of any step. As a result, one long step gives the same growth and moisture as many short ones, within float rounding. Nectar starts on the step after a plant first blooms, so it can trail by up to one step's worth there. Catch-up after time away (#9) steps all three rules together by `PlantRules.CATCH_UP_STRIDE` (a game hour), so growth and moisture match ticking within rounding, and nectar can trail by up to one stride at bloom. Anything that steps plants at another rate (#31) must step all three rules for an entity together.

The rules use no random numbers.

## Watering

`world.submit(WaterPlant.new(id, amount, actor))` adds moisture and clamps it at full. It is refused if the target is gone or has no `moisture`, or if the amount is not positive. It applies at the start of the next tick. The player and fairies use the same command.

## Tests

`tests/ecology/test_plant_rules.gd` covers the rules, and `tests/ecology/test_plant_catch_up.gd` covers catch-up and the keep-check. `addons/sh_sim/tests/test_sim_columns.gd` covers the storage. `tests/ecology/bench_plant_rules.gd` times them and is not part of the test run.
