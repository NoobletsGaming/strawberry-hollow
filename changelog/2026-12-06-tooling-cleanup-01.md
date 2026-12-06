# Tooling cleanup · Checkpoint 1

**Owner** Codex · **Status** Implemented and verified on 2026-12-06 · **Review** User-approved for commit and push on 2026-12-07

## Intent and starting point

Keep picnic buttons, both playable levels, and the authoring previews visually identical while removing redundant tool inputs. Baseline `fa38092` tracks two byte-identical sets of nine picnic PNGs. The creek benchmark's meadow capture runner extends its creek capture runner. The independent meadow-paint and shared vegetation tests exercise gameplay.

- [x] Route the picnic preview and Node generator to the production button artwork. Delete the nine preview images and import companions. Compare output hashes and matched rendered captures.
- [x] Retire the creek grass bootstrap, meadow paint seeder, bank survey, benchmark wrappers and both standalone benchmark runners. Remove matching Godot UID companions. Search tracked source and documentation for references and benchmark-specific records.
- [x] Run the meadow paint, shared vegetation, and gameplay suites and verify Title through Atlas, both levels, pause, and resume on desktop and simulated touch in Godot 4.7.2. Use writable scratch user data and capture logs, renderer, resolution, and any findings.
- [x] Present the verified checkpoint for user review.
- [x] After approval, review the staged diff, commit the checkpoint, and confirm publication before advancing.

## Verification on 2026-12-06

- Removed 30 files under `tools/` and `tests/`, including nine duplicate PNGs totaling 381,364 bytes. The stale-reference scan found no remaining callers or benchmark-specific records. The production artwork and both build and release entry points have no changes.
- The Node generator reproduced all nine production PNG hashes. The matched default picnic captures in Godot 4.7.2 at 1280 × 720 on macOS, Apple M1, Forward Mobile and Metal were byte-identical. Both captures have SHA-256 `12cc0d8c6eb42b6c297817b617c15d05e9067efdc3e555196149f32cd8066012`. Both show the editor preview's existing raw-image load warnings in their logs.
- A clean scratch import exited successfully. The sandbox denied saving global editor preferences after import completed.
- In a scratch project with isolated writable user data, the Interactive Meadow test saved and reopened 453 grass and eight flower positions identically. The shared vegetation regression passed 748 checks. The desktop and simulated landscape touch menu tests passed Title through Atlas, both maps, pause and resume, quit to Title, and replay.
- The gameplay suite passed 425 checks in the initial run and again on a dedicated LAN port. The dedicated port avoided the parallel run's ENet bind warnings. The diff whitespace check passed.
- Local logs and captures are in `/tmp/chibi-cleanup-qa.p8XtWb/`. The checkpoint is ready for review, with commit and push pending the review decision.

## Review on 2026-12-07

The user approved Checkpoint 1 for commit and push and authorized starting Checkpoint 2 after publication. Reviewed the staged diff, committed as `ddd94ba3042a3f703830d1c3a1e63702662d9513`, and confirmed that `origin/main` pointed to that revision before starting Checkpoint 2.
