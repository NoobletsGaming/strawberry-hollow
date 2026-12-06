# Game Dev Agentic Skills import

## Intent

Make the upstream Godot skills available to contributors in this checkout. The player should reach the same title screen through the normal entry point.

## Checkpoint

- [x] Inspect the [upstream collection](https://github.com/thedivergentai/Game-Dev-Agentic-Skills), local `.agents/skills/`, `AGENTS.md`, and `project.godot`. The upstream README advertises Godot 4.7+, Bevy 0.20+, and shared tooling. Chibi declares Godot 4.7 Mobile and has eight project skills.
- [x] Inventory and import the pinned Godot hub with required references, scripts, attribution and license. Record revision and paths here.
- [x] Add a short discovery note to `AGENTS.md`. Route Chibi-specific work through its project guides and general Godot work through the Godot hub.
- [x] Reconcile installed manifests against the pinned inventory, check name collisions and local references, and confirm both existing and imported skills are discoverable. Launch the normal Godot entry point and record engine, renderer and result.
- [x] Record the user approval and include this record in the dedicated checkpoint commit for `origin/main`.

## Implementation and verification · 2026-12-02

- Installed the [Godot Master hub](../.agents/skills/godot-master/SKILL.md), 461 reference files and 1,273 scripts from pinned revision `db004d74c40686ca2f7a35fe067b119a9cda593e`. Added the upstream LGPL-3.0 license and Divergent AI attribution. The eight Chibi skills remain first in the project guidance. [Upstream source and license](../.agents/skills/godot-master/UPSTREAM.md) · [Project guidance](../AGENTS.md#chibi-skills)
- All 1,735 vendored package files and the upstream license matched the pinned Git blob IDs and file modes. The upstream files retain their original whitespace. The local attribution and project guidance passed Git's whitespace check. No Bevy package was added.
- Checked 4,502 local Markdown link occurrences across the installed package, the eight Chibi manifests and `AGENTS.md`, including three local anchors. All resolved. A forced `skills/list` rescan in Codex CLI 0.170.0 returned nine enabled repository skills at their expected paths with no repository skill errors or name collisions.
- The initial workspace launch hit stale cache entries for the Atlas transition class and title artwork. A clean editor import on a temporary checkout succeeded. Refreshing the workspace import also restored normal startup. Both graphical launches loaded `res://ui/menu/main_menu.tscn` for 240 frames at a requested 1280 × 720 in Godot 4.7.2 on Apple M1 macOS with Forward Mobile and Metal 4.0. Godot logged RGB8-to-RGBA8 conversions and no launch errors. The verification used engine logs.
- Desktop and simulated landscape-touch `tests/test_menu_level_flow.gd` passed through Title, Atlas, both playable levels, pause and resume, and return to Title. The base checkout reproduced the same headless focus warning, expected Atlas failure-recovery warning, scarf preview camera error and 13 ObjectDB leaks at exit.

## Review record

2026-12-02 · The user approved implementation of the Godot-only plan and authorized publishing after verification. The user then confirmed that the completed checks were sufficient, so the full gameplay suite was stopped. One of one checkpoints approved. Publication target is `origin/main` in the dedicated commit `Install pinned Godot Master agent skills`.

The user clarified that the standalone Godot skills must also be individually discoverable. The extension is recorded in the [standalone skills checkpoint](2026-12-02-game-dev-agentic-skills-standalone.md).
