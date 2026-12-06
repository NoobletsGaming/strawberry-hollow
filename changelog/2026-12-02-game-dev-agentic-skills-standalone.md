# Standalone Godot domain skills

## Intent

Make each upstream Godot domain skill available by name in Codex. Keep the eight Chibi skills first for project-specific work and preserve the normal Chibi title launch.

## Checkpoint

- [x] Inventory the packages at upstream commit `db004d74c40686ca2f7a35fe067b119a9cda593e` and the existing workspace skills. [Godot Master import](2026-12-02-game-dev-agentic-skills.md)
- [x] Install the 99 standalone `godot-*` packages and `gdas-reader`, which supplies the ledger used by `godot-rea`. Retain Godot Master and exclude Bevy. Extend the project guidance and upstream attribution to cover the collection.
- [x] Verify the imported inventory and Codex discovery. Check local references and repair the 19 relative links that already fail at the pinned revision. Record differences from the upstream files.
- [x] Launch Chibi through the normal Godot entry point and record the renderer and result.

## Acceptance

Codex lists all 100 Godot packages, the shared reader and all eight Chibi skills as enabled repository skills. Chibi opens the title screen with its configured Forward Mobile renderer.

## Implementation and verification · 2026-12-02

- Installed 1,931 files from the pinned upstream packages. All matched upstream before patching. The installed files retain upstream contents except for 19 corrected relative Markdown links in 14 reference files. The hub retains its pinned files and the collection uses the existing upstream LGPL-3.0 license. [Upstream attribution and license](../.agents/skills/godot-master/UPSTREAM.md)
- Checked 8,004 local Markdown link occurrences and three local heading anchors. All resolved. Codex CLI 0.170.0 returned 109 enabled repository skills with unique names and correct manifest paths, including 100 from Godot, eight from Chibi, and the shared GDAS-reader. [Project guidance](../AGENTS.md#chibi-skills)
- Ran the configured `res://ui/menu/main_menu.tscn` through the graphical entry point for 240 frames at a requested 1280 × 720. Godot 4.7.2 on Apple M1 macOS used Forward Mobile and Metal 4.0. The title loaded successfully. The engine logged its existing RGB8-to-RGBA8 conversions. Verification used engine logs.

## Review record

2026-12-02 · The user requested the 99 standalone Godot skills as a correction to the hub-only import. Verified using the earlier approval to publish once working and the instruction to omit the full gameplay suite. Publication target is `origin/main` in `Install standalone Godot agent skills`.

The subsequent [consolidation checkpoint](2026-12-02-godot-skills-consolidation.md) records the current skill set.
