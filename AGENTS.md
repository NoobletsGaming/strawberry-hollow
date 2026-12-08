# Working on Chibi

## Work one target at a time

1. Start with the user’s target. Read this file and `changelog.md`, then inspect the current scenes, scripts, project settings, and assets relevant to the request.
2. Assume other Codex chats may have changed the project. Use Git status and diffs when available. In a folder without Git, read the affected files and record the current behavior before changing them. Treat the project on disk as the current baseline and preserve concurrent edits.
3. Plan the target first. Describe the intended player experience, the changes, and how to verify them. Resolve open choices with the user when they would materially change the result. Wait for the user’s approval before implementing.
4. Once the user approves the plan, delegate implementation to GPT-6 Luna subagents at Max reasoning effort. The lead agent reviews and integrates their work, verifies the result in the normal Godot entry point, and records the outcome and any remaining issue before waiting for the next target.

## Delegate with Luna Max

- When delegating, use GPT-6 Luna at Max reasoning effort. Give each subagent the current target, the approved plan for implementation work, the relevant project context, and clear ownership of the files or section it will edit.
- Coordinate edits to shared scenes, generators, and tests before agents write to them. Ask agents to report their changes, checks, and unresolved issues. Review the integrated result.

## Keep the changelog current

- Put the active target at the top of `changelog.md` under **In progress** with its owner and status. Track planning, implementation, and verification there.
- Reread the file before updating it. Keep edits from other agents and update the entry you own.
- When adding an active target or checkpoint, create its linked plan in `changelog/` immediately. Give each milestone a separate file, with actionable steps for every tracker checkbox, player intent, dependencies and starting files, acceptance criteria, and evidence to collect. Preserve design decisions, the current blocker or next action, and the review state so another chat can resume directly.
- Keep the plan and dated changes in that same file. Update it as work lands with the actual paths, tests, renderer or platform, captures, remaining issues, user decision, and approval commit/push. Link to it from the active tracker, then keep that link in the recent completed entry. After the entry ages out of the 12-entry window, use the history note's baseline Git revision to retrieve the older index and record.
- During history pruning, leave active trackers and their links intact. Keep only the 12 most recent completed product entries in the root `changelog.md`. Add a short History and retention note with the cleanup record link and baseline Git revision.
- Remove older completed record files only when their status is closed, superseded, or retired and repository-wide reference checks find no links from `AGENTS.md`, active or retained records, docs, skills, or other project files. Retain records with uncertain review or status, any still-referenced record, and historical execution plans these instructions require.
- For multi-checkpoint work, keep a tracker first under **In progress** with the owner, current checkpoint and status, tasks completed in that checkpoint, and checkpoints explicitly approved out of the total. Give each checkpoint its own task checkboxes and player-visible acceptance check.
- Link each checkpoint to its dated verification record as work lands. Record tests, relevant renderer, resolution, captures, open issues, and the review decision. Distinguish implemented, verified, and user-approved. Keep the overall checklist at the top until the target closes.
- Stop at every checkpoint for user review. Record requested adjustments under that checkpoint, repeat the affected checks, and advance only after user approval.
- Close each verified, user-approved checkpoint with a dedicated Git commit and push to the current tracking branch. Review the staged diff, include its changelog entry, preserve unrelated and concurrent work, and confirm the remote contains the commit. Report the commit and push result before advancing.

## Godot tools and verification

- Reuse the project’s existing tools where they meet the target. Consider Godot plugins or extensions when they solve a specific problem. In the plan, explain the benefit and check compatibility with the project’s Godot version and renderer, maintenance, and licensing.
- When changing generated scenes, update their generator and verify the playable scene. Regenerate only the affected scenes where the tooling supports it.
- Run the relevant automated checks and verify the affected flow in the game. For visual or motion work, compare equivalent views or repeatable gameplay inputs and record the renderer and test conditions.

```powershell
godot --headless --path . --script res://tests/run_tests.gd
```

Run this from the Godot project root using the installed Godot executable if `godot` is unavailable on PATH.

## Editable game content

- Prefer a checked-in configuration file for designer-authored collections such as atlas destinations. Keep presentation and gameplay behavior in their respective scripts. Verify that the same configuration and referenced assets load from an exported pack.
- Edit Roaming Atlas destinations in [config/roaming_atlas.json](config/roaming_atlas.json). The field reference and pin artwork dimensions are in [config/README.md](config/README.md).

## Chibi skills

Load the skills relevant to the current target. Their linked references distinguish current Godot workflows from design defaults for future systems.

| Work | Skill |
| --- | --- |
| Terrain3D, Scene Builder, shared assets, editor previews, chunks, or world time | [`chibi-world-authoring`](.agents/skills/chibi-world-authoring/SKILL.md) |
| XP, skill levels, unlocks, or credit for completed activities | [`chibi-activity-progression`](.agents/skills/chibi-activity-progression/SKILL.md) |
| Planting, placing or upgrading structures, or saving player edits | [`chibi-colony-building`](.agents/skills/chibi-colony-building/SKILL.md) |
| Chibi’s motion and reactions, villager jobs, or typed transitions | [`chibi-actor-state-machines`](.agents/skills/chibi-actor-state-machines/SKILL.md) |
| Desktop and touch input, export checks, or device profiling | [`chibi-desktop-mobile-verification`](.agents/skills/chibi-desktop-mobile-verification/SKILL.md) |
| Blender flowers, foliage silhouettes, or repeated meadow assets | [`chibi-blender-flowers`](.agents/skills/chibi-blender-flowers/SKILL.md) |
| Blender creature modeling, rigging, and motion export | [`chibi-blender-creatures`](.agents/skills/chibi-blender-creatures/SKILL.md) |
| Blender rocks, roots, and surface bakes for Terrain3D | [`chibi-blender-terrain`](.agents/skills/chibi-blender-terrain/SKILL.md) |

Start with the Chibi skills above for project-specific work. Apply the [world architecture](docs/references/world-architecture.md) when deciding state ownership, command boundaries, and scene lifetimes. For general Godot work, use [`godot-master`](.agents/skills/godot-master/SKILL.md) and the relevant bundled guides. Use [`godot-version-migration`](.agents/skills/godot-version-migration/SKILL.md) for engine upgrades. Check the current project version and active renderer when applying upstream examples. [Upstream source and license](.agents/skills/godot-master/UPSTREAM.md)

## Game direction and player-skill review

- Treat [docs](docs/README.md) as the source of truth for Chibi’s game direction. Keep player-facing rules and minigame mechanics in `docs/gameplay/` and XP, levels, unlocks, and credit rules in `docs/player-skils/`. Update the affected documents with every approved mechanic change, including changes to existing behavior, before calling the work complete.
- Before agreeing to any player-skill suggestion or improvement, read the relevant gameplay and skill pages, cross-linked technical references, and current implementation. Raise all related documented behavior with links. For each connection, say whether the suggestion is compatible, creates a dependency, or conflicts. Rate any conflict as low for local presentation or tuning, medium for a player-facing rule or cross-system interaction, or high for world authority, save compatibility, or a core design commitment.
- Ask the user at least three substantive clarifying questions for each player-skill suggestion or improvement before agreeing to it. Tailor them to how it plays, how it connects to the world and other systems, and what the player gains or gives up. Record the answers, open choices, and approval in the relevant design pages.

## World rules

- Build every system and feature as a global, reusable system that all levels can use, unless the user says otherwise. Do not build one-off versions for a single level. Put shared code, shaders, and resources under `features/`. Levels place the shared feature and keep only their placements and local overrides, such as palettes or tuning. The shared sky and world clock are an example: `features/sky/` and the `WorldClock` autoload.
- Use one shared library of reusable assets and feature scenes across levels. Levels and chunks own placements and local tuning. Give each new placeable feature one entry scene at its folder root and group private supporting files underneath as needed.
- Scene Builder is the editor placement catalog for shared scenes. Register Rooftop Gym test fixtures there as they are added. Reuse the playable feature scene when testing a mechanic in the gym. In-game build options can reference the same definitions and apply player unlocks and permissions.
- Time-based world systems use one authoritative world clock across players and chunks. Derive growth, schedules, and environmental changes from that clock and saved timestamps. Editor time previews evaluate a chosen time without changing the live clock. See [world streaming and time](docs/references/world-streaming-and-time.md).

## Project structure

| Location | What belongs here |
| --- | --- |
| `features/sky/` and `features/world_time/` | Place a `WorldSky` node in each level and point it at the level's WorldEnvironment, sun and optional fill light. The sky material uses `world_sky.gdshader`. Shared time-of-day palettes live in `palettes/`. Give a level its own palettes or cloud tuning only when its look should differ. The `WorldClock` autoload owns the time of day. |
| `features/water/` | Place `water_body_3d.tscn` in a level and set its outline, depth, and profile. Shared scripts, profiles, river tools, shaders, and examples have their own subfolders. |
| `features/runner/` | The playable `chibi_runner.tscn`, movement and climbing, camera, animation, gear, swimming, and runner effects. |
| `features/stations/` | Placeable beam, pole, line, swing, and trampoline scenes, their behavior, and equipment paint defaults. Set station dimensions and line mode on each instance. |
| `features/items/` | Pickups shared across levels, including the strawberry. |
| `levels/rooftop_gym/` | The gym scene, course layout, spawns, palette, sky, pool, tower, wind tunnel, and rooftop-specific assemblies. |
| `levels/first_steps/` | Play `first_steps_valley.tscn`. Course sections, environment, level scripts, shaders, and Terrain3D data have their own subfolders. Follow the [terrain starter guide](levels/first_steps/terrain/README.md) to give each new level its own editable region directory. |
| `Data/scene_builder/` | Editor placement catalog. The current [collection guide](Data/scene_builder/README.md) covers First Steps woodland props and reusable gameplay scenes. Register gym fixtures here when they are added. |
| `ui/` and `settings/` | Start at `ui/menu/main_menu.tscn`. The controller lives in `ui/menu/scripts/`. Under `ui/menu/`, use `title/` for title presentation, `atlas/` for destinations and launch transitions, `options/` for title settings, `journal/` for pause and Gear, and `character/` for the editor and thumbnails. Menu art lives in `ui/menu/art/`, touch controls in `ui/hud/`, and persisted preferences in the GameSettings autoload. |
| `assets/` and sibling `source-art/` | Shared runtime models, audio, fonts, and the self-contained woodland kit live in `assets/`. Editable masters and regeneration inputs live under resources/ in the separate sibling source-art checkout. |
| `addons/` | Vendored Godot integrations and editor plugins. Keep upstream files, version information, and licenses together. |

- Compose levels from feature scenes. Keep the geometry and tuning unique to a course in its level folder. A reusable feature should load without the rooftop scene.
- A level can assign a `RunnerWindField3D` to `runner.wind_field`. A climbable assembly can supply authored leap profiles, corners, and summit data through `get_climb_capability()`. Bind a level's `JournalLevelProgressProvider` with `runner.touch_hud.bind_journal_level_progress(provider)` to show its area in the journal.
- Keep woodland models, textures, manifest, shader, and post-import script together under `assets/environment/woodland/`. Regenerate with `tools/export_woodland_assets.py`. The kit has a runtime texture directory also named `source_art`; preserve it when copying or exporting the project.
- Move Godot resources together with existing `.uid` and `.import` companions. Update explicit loads, formatted asset paths, shader includes, autoloads, generators, exporters, and tests in the same change.
- `tools/build_parkour_scenes.gd` owns the runner, three particle scenes, and rooftop scene. Use its `-- --rooftop-only` option for course assembly changes. Edit a station's own scene or script for behavior shared by all instances.
- For moves, verify a clean import, run the gameplay suite and affected standalone checks, and run `tests/test_menu_level_flow.gd` through Title → Play → Atlas → Rooftop Gym → Play → pause → Resume. Check atlas Back and focus restoration on desktop and landscape touch. Exercise dynamically loaded art and shaders in a fresh export, and compare fixed-camera captures for rendering changes.
