# Working on Chibi

For Act I planning and production, read [the production handoff](docs/references/act-i-production.md) before dispatching work.

## Work one issue per worktree

1. Start with the user’s target and its GitHub issue. Read this file and inspect the current scenes, scripts, project settings, and assets relevant to the request. Read the issue’s prerequisites, acceptance checks and latest comments.
2. Assume other Codex chats may have changed the project. Use Git status and diffs when available. In a folder without Git, read the affected files and record the current behavior before changing them. Treat the project on disk as the current baseline and preserve concurrent edits.
3. Plan the target first in its issue. Describe the intended player experience, the scope, and how to verify it. Resolve open choices with the user when they would materially change the result. Wait for the user’s approval before implementing.
4. Once the user approves the plan, delegate implementation to GPT-6 Luna subagents at Max reasoning effort. The lead agent reviews and integrates their work, verifies the result in the normal Godot entry point, and records the outcome and any remaining work on the issue before waiting for the next checkpoint.

Separate issue branches and Git worktrees allow work on different issues to proceed concurrently. Keep each worktree focused on one issue, and coordinate before multiple contributors edit shared scenes, generators, or tests.

## Delegate with Luna Max

- When delegating, use GPT-6 Luna at Max reasoning effort. Give each subagent the current target, the approved plan for implementation work, the relevant project context, and clear ownership of the files or section it will edit.
- Coordinate edits to shared scenes, generators, and tests before agents write to them. Ask agents to report their changes, checks, and unresolved issues. Review the integrated result.

## GitHub issue-first workflow

Use Issues and the linked GitHub Project in `NoobletsGaming/strawberry-hollow` for new work. Every repository change, investigation, documentation update or maintenance task has an issue. The issue is the plan, tracker and conversation; its pull request carries the diff. Keep player-facing acceptance and user approval explicit.

- Before starting new work, search open issues and the project board for an existing target. If none covers the request, file one with the Task or Bug template in `.github/ISSUE_TEMPLATE/`. Keep its intended player outcome, approved scope, starting paths and references, checklist, acceptance checks, evidence to collect, dependencies, and review checkpoints actionable enough for another contributor to continue.
- New issues start in **Backlog**. Keep one `status: …` label in sync with the board and preserve the area, type, priority, and review labels. Keep test verification and user approval as distinct statements. Follow these transitions for every issue.

  | Transition | Required action |
  | --- | --- |
  | **Backlog → Ready** | Confirm the scope, acceptance checks, dependencies, and required plan approval are clear. |
  | **Ready → In Progress** | Assign yourself to the issue, use its issue branch and worktree, and comment with the branch, next action, and current checkpoint. |
  | **In Progress → Review** | Finish the applicable implementation and verification checklists and tick each completed item in the issue description itself, record checks and outcomes, and link the pull request when one exists. For a pull request handoff, mark the pull request **Ready for review** before changing the issue label and board status to **Review**. A checkpoint-only handoff may move to **Review** without a pull request when none is expected yet. |
  | **Review → In Progress** | When the owner requests changes in Codex or submits a GitHub **Request changes** review, move the issue label and board status to **In Progress**. Record the owner's feedback and next action on the issue. Continue on the existing branch and worktree and keep the existing pull request open. Apply the requested changes, rerun affected checks, and explicitly resubmit on the issue using the **In Progress → Review** handoff. |
  | **In Progress or Review → Blocked** | When a blocker prevents progress, move the label and board status to **Blocked** and comment on the issue with the blocker and next step. |
  | **Blocked → In Progress** | Once unblocked, update the label and board status, comment with the next action, and resume on the existing issue branch, worktree, and pull request when present. |
  | **Review → Verified** | Use only after relevant checks pass and the required review decision is recorded. |

  After changing an issue status or pull request state, read back the issue’s GitHub status label, linked board status, and pull request state when one exists. Confirm all applicable values persisted before proceeding. After merge, confirm the issue is closed and its status label and project status are **Verified**. Reconcile any mismatch before reporting completion. A `human-review-required` issue still needs its human decision before it is verified or closed.
- Make every repository change on an issue branch and deliver it through a pull request to the default branch. Do not commit or push directly to the default branch. Use exactly `feat/<id>-<slug_of_issue_name>` for task issues and `fix/<id>-<slug_of_issue_name>` for bug issues. Use the issue number for `<id>`. Leave out a leading template label such as `[Task]: ` or `[Bug]: `, then lowercase the rest of the issue title, replace each run of characters outside `a–z` and `0–9` with an underscore, trim edge underscores, and use `issue` if the result is empty. For example, issue `#123` titled `Rooftop shadow casting` uses `feat/123-rooftop_shadow_casting`.
- Use one Git worktree per issue when working concurrently. Keep a worktree and branch scoped to that issue; do not combine unrelated issues in one pull request. Put `Refs #123` on its own line in the pull request body for partial work or a checkpoint. Use `Closes #123` once the pull request completes that issue’s approved scope.
- Put overall and checkpoint checklists, current checkpoint, owner, dependencies, evidence, blockers, and decisions on the issue. For named demos, release targets, or review checkpoints that need grouping, use GitHub milestones. Record actual changed paths, test commands and results, renderer/platform and resolution when relevant, captures, remaining issues, and review decisions on the issue.
- For multi-checkpoint work, keep the overall checklist and approved checkpoint count in the issue. Give each checkpoint its own actionable tasks and player-visible acceptance check. Make a dedicated commit on the issue branch for each verified, user-approved checkpoint, review the staged diff, push it, and post the evidence and commit on the issue. Stop for user review at every checkpoint, record requested adjustments, repeat affected checks, and advance only after approval. Never publish a checkpoint directly to the default branch.
- After the issue’s entire approved scope is complete and reviewed, make sure the pull request links it with a closing keyword, then follow the repository’s PR review and merge process. Preserve unrelated and concurrent work.

### Keep communication on the issue

The issue is the one place to follow a piece of work. There is no changelog.

- Post a start comment with the intended deliverable, approach and verification.
- Comment at meaningful checkpoints, on material decisions or scope changes, when blocked or unblocked, and when submitting for review. Include what changed, decisions, evidence and the next action.
- Keep the pull request body to the issue link and a short summary of the diff. Record questions, review feedback and approvals on the issue. If feedback arrives on the pull request, answer it on the issue and link it.
- Before moving to `status: review`, tick each completed item in the implementation and verification lists by editing the issue description. A comment that lists the items does not count; leave unfinished items unticked and explain them on the issue. Link the pull request, record commands and outcomes, and call out skipped, failing or unverified checks with reasons.
- A `human-review-required` issue needs a human decision on the issue before it is verified or closed.
- Record newly discovered work on a linked issue. Keep secrets, local personal paths and spoilers for the project owner out of public issues.
- If GitHub is unavailable, tell the user which update failed and give them the issue link and a ready-to-paste comment.

## Commit messages

All commits follow the Commitizen convention, as in `source-art`. Write the subject as `type(scope): Summary`, with an optional scope.

1. Use one of `feat`, `fix`, `docs`, `style`, `refactor`, `perf`, `test`, `build`, `ci`, `chore` or `revert`.
2. Keep the type and scope lowercase, and capitalize the first word of the summary.
3. Limit the entire subject line to 50 characters, with no trailing period.
4. Use the imperative mood.
5. Separate the body with a blank line and wrap it at 72 characters.
6. Use the body to explain what changed and why.

Keep each commit focused on one coherent change. The required pull request check rejects other messages; merge commits are exempt. To check messages as you commit, enable the hook once per clone:

```bash
git config core.hooksPath .githooks
```

```text
fix(building): Keep rejected room saves

Move a save the game cannot read aside so the next change does not
overwrite it.
```

## Godot tools and verification

- Reuse the project’s existing tools where they meet the target. Consider Godot plugins or extensions when they solve a specific problem. In the plan, explain the benefit and check compatibility with the project’s Godot version and renderer, maintenance, and licensing.
- When changing generated scenes, update their generator and verify the playable scene. Regenerate only the affected scenes where the tooling supports it.
- Run the relevant automated checks and verify the affected flow in the game. For visual or motion work, compare equivalent views or repeatable gameplay inputs and record the renderer and test conditions.

```powershell
godot --headless --path . --script res://tests/run_all.gd
```

Run this from the Godot project root using the installed Godot executable if `godot` is unavailable on PATH. By default the runner runs gameplay tests and addon tests affected since the merge base with `origin/main`. Each test runs in its own process with a time limit and a temporary `user://` folder, several at once (CPU cores minus two, at most six). The runner exits non-zero on failure, hang or script error. Use `-- --all` for all gameplay, addon, LAN and diagnostic tests, `-- --addons` for all addon tests, or `-- --diagnostics` for specialist diagnostics. Supply `-- --base <sha>` to compare addon changes with a specific revision. An unknown base runs all addon tests. Use `-- --filter <text>` for a subset or `-- --jobs 1` to run one at a time. Record expected failures (with their issue), longer time limits, slow tests to start first, and host-plus-guest LAN tests in `tests/run_all.json`. Name new standalone tests `test_*.gd` and place addon tests in `addons/sh_<name>/tests/`, with game tests in `tests/`.

Never start a test, probe, capture or scene with a plain `godot --script` or scene launch, headless or not: Godot would use the real `user://` folder and can overwrite saves. Run tests through the runner, even one at a time: `godot --headless --path . --script res://tests/run_all.gd -- --only <test>` (arguments after a second `--` go to the test). Start probes, captures and playtests through the launcher: `godot --headless --path . --script res://tools/launch.gd -- [--save-profile <name>] -- <godot arguments>`, which uses a throwaway profile unless you name one. Start every new test with `extends "res://tests/sandboxed_test.gd"`; it refuses to run outside the runner or launcher.

## Editable game content

- Prefer a checked-in configuration file for designer-authored collections such as atlas destinations. Keep presentation and gameplay behavior in their respective scripts. Verify that the same configuration and referenced assets load from an exported pack.
- Edit Roaming Atlas destinations in [config/roaming_atlas.json](config/roaming_atlas.json). The field reference and pin artwork dimensions are in [config/README.md](config/README.md).

## Chibi skills

Load the skills relevant to the current target. Their linked references distinguish current Godot workflows from design defaults for future systems.

| Work | Skill |
| --- | --- |
| Terrain3D, Designer authoring, shared assets, editor previews, chunks, or world time | [`chibi-world-authoring`](.agents/skills/chibi-world-authoring/SKILL.md) |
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

## Single-player first

LAN development is deferred while the game is being polished. Build and verify new
features for solo play. Preserve stable player and world identities, separate
player and world records, and use commands that a future host can validate
before committing changes. Keep shared state under its existing world owner.
New features do not require multiplayer UI, synchronization or LAN acceptance
checks. Keep existing LAN code available for deliberate developer testing.

LAN is off at each launch. Press the title strawberry three times to enable
developer mode, then turn on **Enable LAN** in Title Options → Developer for the current session.
Use `-- --lan` for the LAN test group. The normal suite excludes it.
`-- --all` includes LAN, addon and animation diagnostics alongside gameplay.
See [world architecture](docs/references/world-architecture.md) and
[Roaming Atlas](docs/gameplay/roaming-atlas.md).

## World rules

- Build every system and feature as a global, reusable system that all levels can use, unless the user says otherwise. Do not build one-off versions for a single level. Put shared code, shaders, and resources under `features/`. Levels place the shared feature and keep only their placements and local overrides, such as palettes or tuning. The shared sky and world clock are an example: `features/sky/` and the `WorldClock` autoload.
- Use one shared library of reusable assets and feature scenes across levels. Levels and chunks own placements and local tuning. Give each new placeable feature one entry scene at its folder root and group private supporting files underneath as needed.
- Designer Mode is the in-game placement catalog for local authored worlds. Its cards use stable asset IDs and existing reusable feature scenes. Levels own placements and tuning. Instance shared scenes directly in Godot when composing levels or Rooftop Gym fixtures. In-game build options can reference the same definitions and apply player unlocks and permissions.
- Time-based world systems use one authoritative world clock across players and chunks. Derive growth, schedules, and environmental changes from that clock and saved timestamps. Editor time previews evaluate a chosen time without changing the live clock. See [world streaming and time](docs/references/world-streaming-and-time.md).
- First-party reusable mechanisms go in `addons/sh_<name>/` and stay generic: no Chibi code, no reads of the game's autoloads or classes, and no paths into `features/`, `levels/` or `ui/`. Chibi content and configuration go in `features/`. `features/living_world/` composes the world session. Each `sh_*` addon has a boundary test in `addons/<addon>/tests/` that fails on a forbidden dependency.
- Every addon we write (`addons/sh_*`, and our own editor plugins) has a `README.md` at its root. It covers what the addon is for, how to use it with a short example, and everything it exposes: public classes and their methods, signals, the callbacks or overrides a user implements, and any files it writes. Change the README in the same pull request as the code it describes.

## Planning and verifying first-party addons

When planning a new addon or changing an existing one, answer these questions on the issue before implementation.

- What can another Godot project use independently? Keep related tools together unless a separate consumer or release cycle justifies a split.
- What does the addon own, and what does Chibi supply? Keep game rules, assets and integration in the game. For visible tools, provide usable defaults and explain how callers replace or theme them.
- Which dependencies are required and which are optional? Document them in the README with supported Godot and dependency versions. Version each addon independently and describe compatibility or migration steps for breaking API or data changes.
- How will a developer exercise the public API outside Strawberry Hollow? Include a minimal standalone scene or runnable script and keep it aligned with the README.

Before review, run the boundary test and exercise the example in a clean Godot project with only the addon and its declared dependencies. Record the versions, commands and results on the issue. See the [sh_fsm portability test](addons/sh_fsm/tests/test_sh_fsm_portability.gd) for an automated example.

## Developer console commands

When planning a feature, consider whether a developer-console command would
make its behavior easier to inspect, reproduce, or verify. Suggest concrete
commands for owner approval when they would help; keep command families within
their approved issue scope and enforce game policy at execution time.

## Project structure

| Location | What belongs here |
| --- | --- |
| `features/sky/` and `features/world_time/` | Place a `WorldSky` node in each level and point it at the level's WorldEnvironment, sun and optional fill light. The sky material uses `world_sky.gdshader`. Shared time-of-day palettes live in `palettes/`. Give a level its own palettes or cloud tuning only when its look should differ. The `WorldClock` autoload owns the time of day and the saved day count; a level's root joins the `world_time_level` group to let time pass there. |
| `features/water/` | Place `water_body_3d.tscn` in a level and set its outline, depth, and profile. Shared scripts, profiles, river tools, shaders, and examples have their own subfolders. |
| `features/character/` and `features/character_adapters/` | Adaptive player, presentation and game integration. Shared input, wardrobe, wind and effects remain under `features/runner/`. |
| `features/stations/` | Placeable beam, pole, line, swing, and trampoline scenes, their behavior, and equipment paint defaults. Set station dimensions and line mode on each instance. |
| `features/items/` | Pickups shared across levels, including the strawberry. |
| `levels/rooftop_gym/` | The gym scene, course layout, spawns, palette, sky, pool, tower, wind tunnel, and rooftop-specific assemblies. |
| `features/terrain/woodland/` | Shared woodland materials and the [Terrain3D starter guide](features/terrain/woodland/README.md). Each level owns its terrain data. |
| `config/designer_placement_catalog.json` and `features/world_loading/authored_world_catalog.gd` | Trusted in-game placement cards and their stable asset IDs. Levels own authored scene placements and tuning; reusable gameplay scenes live under `features/`. |
| `ui/` and `settings/` | Start at `ui/menu/main_menu.tscn`. The controller lives in `ui/menu/scripts/`. Under `ui/menu/`, use `title/` for title presentation, `atlas/` for destinations and launch transitions, `options/` for title settings, `journal/` for pause and Gear, and `character/` for the editor and thumbnails. Menu art lives in `ui/menu/art/`, touch controls in `ui/hud/`, and persisted preferences in the GameSettings autoload. |
| `assets/` and sibling `source-art/` | Shared runtime models, audio, fonts, and the self-contained woodland kit live in `assets/`. Editable masters and regeneration inputs live under resources/ in the separate sibling source-art checkout. |
| `addons/` | Vendored Godot integrations and editor plugins, and first-party `sh_*` addons. Keep upstream files, version information, and licenses together. First-party addons are generic: no game code. |
| `addons/sh_sim/` | The simulation core, world session and services. See its [README](addons/sh_sim/README.md). Tests are in `addons/sh_sim/tests/`. |
| `addons/sh_save/` | How everything saves: the `SaveHub` autoload (save moments: scene change, quit, Android backgrounding, once a minute), app, world and player scopes, and participants with versions, migrations and quarantine. A durable feature registers a `SaveParticipant`; it never writes its own file. See its [README](addons/sh_save/README.md). Tests are in `addons/sh_save/tests/`. |
| `addons/sh_events/` | Scoped buses of typed announcements (`EventBus`): past tense, after the owner commits, released when the scope ends. The world's bus is `WorldEvents` in `features/living_world/`; what does not belong on it is in that README. See its [README](addons/sh_events/README.md). Tests are in `addons/sh_events/tests/`. |
| `features/living_world/` | Chibi's composition of a level's world session: which services a level gets and the bridges to `WorldClock` and `SaveHub` (the world's save scope). See its [README](features/living_world/README.md). |

- Compose levels from feature scenes. Keep the geometry and tuning unique to a course in its level folder. A reusable feature should load without the rooftop scene.
- Bind wind, journal and inventory through the destination session and character adapters.
- Keep woodland models, textures, manifest, shader, and post-import script together under `assets/environment/woodland/`. Regenerate with `tools/export_woodland_assets.py`. The kit has a runtime texture directory also named `source_art`; preserve it when copying or exporting the project.
- Move Godot resources together with existing `.uid` and `.import` companions. Update explicit loads, formatted asset paths, shader includes, autoloads, generators, exporters, and tests in the same change.
- `tools/build_parkour_scenes.gd` owns three particle scenes, and rooftop scene. Use its `-- --rooftop-only` option for course assembly changes. Edit a station's own scene or script for behavior shared by all instances.
- For moves, verify a clean import, run the gameplay suite and affected standalone checks, and run `tests/test_menu_level_flow.gd` through Title → Play → Atlas → Rooftop Gym → Play → pause → Resume. Check atlas Back and focus restoration on desktop and landscape touch. Exercise dynamically loaded art and shaders in a fresh export, and compare fixed-camera captures for rendering changes.
