# 01 · Current architecture audit

**Findings on `main` at `cf78fe0`.** Paths are from the repository root. "Verified" was read or run; "Concern" is an inference. [Index](README.md) · [Options](02-architecture-options.md)

## Size

About 84,000 lines of GDScript outside `addons/`, including tests and tools.

| Area | Lines | Area | Lines |
| --- | ---: | --- | ---: |
| `features/runner` | 15,014 | `features/building` | 2,753 |
| `ui` | 14,505 | `features/fairies` | 1,816 |
| `levels` | 6,737 | `features/stations` | 1,226 |
| `features/network` | 3,567 | `features/vegetation` | 740 |
| `features/water` | 2,912 | `tests` | 25,784 |

Largest scripts: `parkour_controller.gd` (3,345), `chibi_pose_modifier.gd` (3,010), `level_map_view.gd` (2,009), `lan_runtime.gd` (1,684), `expression_face.gd` (1,433), `grove_morning_director.gd` (1,407).

## How things are represented (verified)

- **World objects** are Node subclasses with a script on the scene root. There is no entity, actor or component base class. Inheritance is shallow.
- **Composition** exists as exported child nodes (`parkour_controller.gd:45-54`), `RefCounted` helpers (swim, climb, inventory, hotbar) and level scripts that wire parts together (`levels/intro_home/intro_home.gd:45`).
- **Resources** are used well as read-only definitions: `ItemDefinition`, `BuildItemDef` and friends, `ParkourConfig`, `WaterProfile`, `SkyPalette`.
- **Data still in code**: the plant response catalogue keyed by 21 model paths (`features/vegetation/plant_response/plant_proximity_response.gd:12-34`), home surfaces and obstacles (`intro_home.gd:57-74`), director coordinates and radii.
- **Creation and removal**: direct `instantiate()`/`new()` and `queue_free()`. No registry or factory. A picked-up item frees itself and leaves no record (`pickup_item.gd`).

## Where changing state lives (verified)

| State | Owner | Saved? |
| --- | --- | --- |
| Movement, timers, inventory, hotbar | `ParkourController` fields | No |
| Arranged room | `BuildLayout` (`features/building/layout/build_layout.gd`) | Yes, `user://homes/intro_home.json` |
| Encounter facts | `GroveSession` (has snapshot and revision) | No (LAN only) |
| Encounter timers and visuals | Fields on `GroveMorningDirector` | No |
| Time of day, moon, cloud drift | `WorldClock` autoload | No |
| Preferences, wardrobe | `GameSettings` autoload | Yes, `user://settings.cfg` |
| Guest identity | `lan_runtime.gd` | Yes, `user://colony_lan_identity.bin` |

There is **no object that owns the world**. `docs/references/world-architecture.md` describes a "loaded world session" that should; no such class exists.

## Communication and dependencies (verified)

Counts over `features levels ui settings`, by `grep`:

| Pattern | Count |
| --- | ---: |
| `signal` declarations / `.connect(` | 90 / 304 |
| `has_method` (in 29 files) | 115 |
| `.call(`, `.call_deferred(`, `call_group(` | 292 |
| `get_node` / `get_node_or_null` | 157 |
| `_process` / `_physics_process` definitions | 45 / 16 |

Autoloads: `GameSettings`, `DebugBugReporter`, `ColonyLan`, `WorldClock`, `PhantomCameraManager`, `SimpleGrass`. There is no global event bus.

## Paradigms already present

| Paradigm | Status | Evidence |
| --- | --- | --- |
| Composition over inheritance | Partial | Runner child nodes, level wiring |
| ECS or ECS-like | Two near-examples | Building model/view; plant response manager with compact records and a spatial hash |
| Finite state machine | Hand-written | String `current_state` and `match` (`parkour_controller.gd`, `transition_to`) |
| `godot_state_charts` | **Mirror only** | Events are sent (`parkour_controller.gd:433, 3099`); nothing in game code listens to the chart |
| Event-driven | Local signals | `BuildLayout.changed` drives `BuildWorld.sync` |
| Data-driven | Partial | `.tres` definitions, `config/*.json` |
| Dependency injection | Informal | `setup()`, `bind_runner()`, `bind_level()` |
| Service locator | Informal | `/root/...` lookups and groups |
| Spatial partitioning | Local | 8 m hash in plant response; `WorldChunkStreamer` |
| Object pooling | Absent | Water ripples are capped but newly allocated |
| Fixed simulation tick, behaviour trees, utility AI, navigation, scheduler | Absent | |

## Strengths (verified)

1. **Building is a model with a view.** `BuildLayout` is node-free, validates with one `check` for preview and commit, has undo, stable per-layout IDs, versioned data and a `revision`. `BuildSave` writes through a temporary file.
2. **`PlayerInventory`** is a pure model with a snapshot version.
3. **Plant response** is one manager over many plants, with bucketed queries and sleep-when-still, plus `register_plant` for growables.
4. **Capability-style interfaces**: `RunnerWindField3D.flow_velocity_at`, `get_climb_capability()`, `land_on_top()`, `WaterBody3D.find_at` (accepts any `Node3D`).
5. **One clock**, host-authoritative, validated on receipt, with preview kept separate.
6. **Chunk streamer** is generic, threaded, with retry and retain/release.
7. **Written rules** for ownership and shared systems (`AGENTS.md`, `world-architecture.md`) and widespread typing.
8. **Tests**: `tests/run_tests.gd` ran here: 493 passed, 0 failed, 469 s, headless.

## Risks

| ID | Risk | Evidence | Kind |
| --- | --- | --- | --- |
| R1 | **Room save can destroy itself.** "Damaged" means unparseable only, so a parseable file that `load_data` rejects is copied over the backup, then overwritten | `build_save.gd:35-40`, `build_layout.gd:432`; reproduced: gone after two writes. **Fixed after the audit** (T01, uncommitted) | Verified |
| R2 | **Inventory snapshot cannot survive JSON.** `restore_snapshot` demands `TYPE_INT`; JSON yields floats | Reproduced: direct restore `true`, after round trip `false`. Latent: nothing saves inventory yet | Verified |
| R3 | **Clock cannot measure age.** Hour wraps at 24, no day count, not saved; moon phase never advances | `features/world_time/world_clock.gd` | Verified |
| R4 | **World is built around one player.** Plant and grass response take a single `runner`; plant wind is read from the player's field | `plant_proximity_response.gd:35, 54` | Verified |
| R5 | **Monolithic runner.** About 141 functions and 160 variables; each new station touches many places | `parkour_controller.gd` | Verified |
| R6 | **Director script as template.** One `_process` mixes triggers, state, movement, effects and audio with literal node paths | `grove_morning_director.gd` | Verified; that agents will copy it is a Concern |
| R7 | **State chart looks authoritative but is not** | see above | Concern |
| R8 | **Silent duck typing.** A renamed method behind `has_method` fails quietly | 115 uses | Concern |
| R9 | **Per-frame scans.** Pickup and water group lookups every physics tick; `BuildWorld._process` walks all items | `parkour_controller.gd`, `water_body_3d.gd`, `build_world.gd` | Verified; costly only at larger counts |
| R10 | **Layering leaks.** `features/` depends on `ui/`; shared-looking mechanics live under `levels/` (moss response, meadow, breeze) | `lan_region_session.gd:10-15` | Verified |
| R11 | **Most tests are not gated.** CI runs only `run_tests.gd`, only on tags. Building, save, inventory, streaming and LAN tests are outside it | `.github/workflows/release.yml` | Verified |
| R12 | **Tests write into the real save folder.** 291 test-named files were found in it | e.g. `tests/test_menu_level_flow.gd:51` | Verified |
| R13 | **Docs drift.** Streaming docs describe two live chunks; the index is empty, so nothing streams | `config/first_steps_chunks.json` | Verified |
| R14 | **Tests reach into private members** (about 470 `._name` accesses), which will resist refactors | `tests/` | Verified |
| R15 | **LAN replicates whole snapshots**, capped at 256 KiB, with no guest-to-host world commands | `lan_runtime.gd` | Verified |

Circular type references exist between the runner and several stations, and between the runner and the swim controller. They work today.

## Standalone tests run for this audit

See [10 · baseline](10-performance-and-benchmarks.md#test-baseline).
