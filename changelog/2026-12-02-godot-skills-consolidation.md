# Godot skills consolidation

## Intent

Keep the eight Chibi skills first for project-specific work. Use Godot Master for general guidance and its bundled domains, and keep Godot Version Migration separately for engine upgrades. Players should reach the title through the configured main scene.

## Checkpoint

- [x] Remove the 98 redundant standalone Godot domains and the separate GDAS-reader registration. Start from `4db1ab7` and retain the requested ten packages, their bundled files and the upstream license.
- [x] Update project guidance and provenance. Route engine upgrades to the local migration skill and redirect its six example links to the corresponding scripts bundled in Godot Master.
- [x] Verify the remaining skill inventory, Markdown links, Codex discovery and normal Godot startup. Include the verification record in the dedicated commit.

## Acceptance

Codex lists the eight Chibi skills, `godot-master` and `godot-version-migration` as enabled repository skills. Local documentation links resolve and Godot reaches the title with the configured Forward Mobile renderer.

## Implementation and verification · 2026-12-02

- Removed 1,830 files belonging to 98 redundant Godot domain packages and the separate GDAS-reader package. Godot Master retains its bundled domain guides, examples and reader. The two Godot packages retain their pinned upstream source and license. [Upstream attribution and license](../.agents/skills/godot-master/UPSTREAM.md)
- Updated `AGENTS.md` and the hub to point to the local migration skill. Its six example links now point to byte-identical scripts bundled with Godot Master. The retained skill documents passed checks for all 5,199 local link occurrences and three heading anchors. [Project guidance](../AGENTS.md#chibi-skills)
- A forced `skills/list` rescan in Codex CLI 0.170.0 returned all ten requested skills as enabled repository skills at the expected paths with no repository skill errors.
- The normal graphical launch loaded `res://ui/menu/main_menu.tscn` and ran for 240 frames at a requested 1280 × 720. Godot 4.7.2 on Apple M1 macOS used Forward Mobile and Metal 4.0. The engine logged its existing RGB8-to-RGBA8 conversions. Verification used engine logs.

## Review record

2026-12-02 · The user approved this ten-skill set and requested a commit and push after verification. One of one checkpoints approved. Publication target is `origin/main` in `Consolidate Godot agent skills`. [Standalone import record](2026-12-02-game-dev-agentic-skills-standalone.md)
