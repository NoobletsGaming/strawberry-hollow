# Codebase quality with Desloppify · Checkpoint 1

**Owner** Codex · **Status** Verified and published · **Review** User accepted the checkpoint · **Baseline revision** `3c05a2b`

## Intent and starting point

Improve maintainability while preserving how players launch, play, pause, and resume Chibi. Start at the configured startup scene, `ui/menu/startup/startup_loader.tscn`, and verify the affected flow in Godot 4.7.2 with Forward Mobile configured. Use the matching standalone tests for the area selected by the Desloppify queue.

- [x] Install Desloppify with full dependencies and its Codex guide. Keep scan state under ignored `.desloppify/`.
- [x] Exclude the Godot import cache, Android and build output, the two bundled Godot reference libraries, and the upstream Godot AI, State Charts, Phantom Camera, and Virtual Joystick add-ons. Keep Chibi Water Placement and the mixed upstream and local Scene Builder, SimpleGrassTextured, and Terrain3D integrations eligible for scanning.
- [x] Record the baseline with `desloppify scan --path .`, inspect `desloppify next`, and complete the blind review. Confirm the first queued code item against the Godot source and its existing regression coverage.
- [x] Use the dedicated `codex/` branch and delegate implementation to GPT-6 Luna at Max reasoning. Inspect the diff, resolve the verified Atlas wardrobe finding, run `next`, and rescan the project root to compare scores.
- [x] Run `tests/run_tests.gd` and both wardrobe and normal startup checks with desktop and landscape touch input. Compare the graphical wardrobe checks on the same renderer and resolution.
- [x] Record the before and after scores, the affected files and tests, and the remaining issues. Present the verified changes for checkpoint review.
- [x] After checkpoint approval, review the staged diff, commit, push to the checkpoint branch, and confirm the remote revision.

## Acceptance

The first group of verified fixes addresses source or test quality issues supported by code evidence. The same scan scope measures both ends of the checkpoint. The game starts and the affected player flows pass their runtime checks. Test failures present at baseline are recorded separately. Further checkpoints take their scope from the live queue.

## Setup on 2026-12-07

Installed Desloppify 1.0 with Python 3.12.16 in `/private/tmp/strawberry-hollow-desloppify`. Installed the Codex guide version 7 at `.agents/skills/desloppify/SKILL.md`. Added `.desloppify/` to `.gitignore` and saved exclusions through `desloppify exclude`.

## Mechanical baseline on 2026-12-07

The first `scan --path .` auto-detected GDScript and reported 275 open items. It measured 18.3 overall and strict, and 73.3 objective and verified, with JavaScript-based duplication detection unavailable and the GDScript AST parser missing. The repeat scan used jscpd 5.4.3 and the GDScript parser from `tree-sitter-language-pack` 1.6.2. It covered 287 files, about 88,000 lines, and 309 open items. Use this scan as the mechanical comparison point. Desloppify puts GDScript add-ons in its built-in config zone. The excluded directories and scoring configuration remained the same across both scans.

| Score | Initial scan | Fully provisioned scan |
| --- | ---: | ---: |
| Overall | 18.3 | 17.9 |
| Strict | 18.3 | 17.9 |
| Objective | 73.3 | 71.7 |
| Verified | 73.3 | 71.7 |
| Code quality | 87.0 | 86.6 |
| File health | 85.2 | 85.2 |
| Duplication | Unavailable | 12.5 |
| Security | 99.7 | 99.7 |
| Test health | 13.7 | 13.7 |

Lenient and strict scores match for each listed dimension. Before review, Desloppify used 0.0 for every unassessed subjective dimension.

| Subjective dimension | Before review |
| --- | ---: |
| Abstraction fit | 0.0 |
| AI generated debt | 0.0 |
| API coherence | 0.0 |
| Auth consistency | 0.0 |
| Contracts | 0.0 |
| Convention drift | 0.0 |
| Cross-module architecture | 0.0 |
| Dependency health | 0.0 |
| Design coherence | 0.0 |
| Error consistency | 0.0 |
| High-level elegance | 0.0 |
| Incomplete migration | 0.0 |
| Initialization coupling | 0.0 |
| Logic clarity | 0.0 |
| Low-level elegance | 0.0 |
| Mid-level elegance | 0.0 |
| Naming quality | 0.0 |
| Package organization | 0.0 |
| Test strategy | 0.0 |
| Type safety | 0.0 |

The GDScript baseline is the first checkpoint's starting scope. Python exporters, PowerShell release scripts, and the JavaScript gallery generator need language-specific scans for comparable scores in their own queues.

## Godot baseline on 2026-12-07

- Godot 4.7.2 on macOS ran `tests/run_tests.gd` headless with 425 passes and zero failures. The sandbox emitted macOS certificate and ENet listener errors during the run. The configured startup scene also exited normally in a 120-frame headless smoke run with the same certificate warning.
- The separate headless menu flow passed with desktop input and simulated landscape touch at the 1280 × 720 reference size. Both runs used normal socket access and scratch settings, and covered Title, Atlas, First Steps and Rooftop launches, pause and resume, Gear and hotbar, return to title, and replay. Both deliberately exercised a bad scene path and reported ten leaked ObjectDB instances on shutdown.
- The focused wardrobe suite passed all 129 assertions headless with desktop input and simulated touch. A graphical run at 1280 × 720 on Apple M1 with Metal 4.0 and Forward Mobile passed the Atlas wardrobe and custom-character launch checks. It failed 15 later jump, sprint, and canopy assertions across five looks. The same 15 failures occurred in a matched run at fixed 60 FPS.

## Subjective review on 2026-12-07

The first `next` requested the initial blind review. Generated 20 prompts with the dry run and ran them with three concurrent read-only Codex reviewers. Retried the one stalled batch against the same immutable packet and imported all 20 results with `review --import-run`. It added 111 review work items and established a reviewed baseline of 78.3 overall and strict, and 71.7 objective and verified. This score change reflects assessment coverage. The import's automatic follow-up scan defaulted to the absent `src/` directory. Explicit scans use `--path .` again for verification.

| Subjective dimension | Reviewed score |
| --- | ---: |
| Abstraction fit | 81.5 |
| AI generated debt | 87.5 |
| API coherence | 79.0 |
| Auth consistency | 81.0 |
| Contracts | 82.0 |
| Convention drift | 86.5 |
| Cross-module architecture | 78.0 |
| Dependency health | 86.0 |
| Design coherence | 78.0 |
| Error consistency | 78.0 |
| High-level elegance | 79.0 |
| Incomplete migration | 82.0 |
| Initialization coupling | 82.5 |
| Logic clarity | 83.0 |
| Low-level elegance | 81.4 |
| Mid-level elegance | 79.0 |
| Naming quality | 87.0 |
| Package organization | 83.0 |
| Test strategy | 78.0 |
| Type safety | 81.5 |

## Plan approval on 2026-12-07

The user approved the first checkpoint plan while the blind review was running. Created `codex/desloppify-code-health` from `3c05a2b`. Checkpoint acceptance and publication will follow implementation and verification.

## First execution item

`desloppify next` selected `review::.::holistic::design_coherence::atlas_owns_wardrobe_flow`. In `ui/menu/atlas/atlas_preview.gd`, map navigation and layout share an owner with character picker and editor transitions, persistence, portrait updates, and focus. The checkpoint moves wardrobe flow ownership to a child control. Atlas keeps map input isolation and restores postcard focus when the flow ends.

- [x] Move picker and editor lifecycle, setting the selected character, saving, and internal Back behavior into the wardrobe control. Reuse the existing picker and editor. Preserve GameSettings persistence, the Atlas portrait, and launch of the selected look.
- [x] Validate the normal Atlas route. Open the picker with the portrait, cancel back to the portrait, select a preset, create and edit a custom look, and launch it into Rooftop. Confirm the scripted mobile flow and prior menu cases pass and compare the gameplay suite to its baseline.
- [x] Verify the diff, record the Desloppify resolution for the observed code change, rescan the root, and inspect the next item for the following checkpoint.

## Implementation and rescan on 2026-12-07

- Added `ui/menu/atlas/atlas_wardrobe_flow.gd` and its Godot-generated UID. The typed flow owns the picker, editor, saved character selection, and cancellation. `ui/menu/atlas/atlas_preview.gd` delegates to the flow and keeps modal placement, map input gating, portrait refresh, and focus return. `tests/test_wardrobe_presets.gd` uses the new child paths and preserves its existing assertions.
- Resolved `review::.::holistic::design_coherence::atlas_owns_wardrobe_flow` as fixed, then ran `next`, `scan --path .`, and `next` again. The subsequent item is to separate expression mesh construction from the live face controller. There are 110 review items still in the execution queue.
- The test detector added an untested-module finding for the new script. The existing wardrobe integration suite exercises that script from the Atlas through both modal transitions, selection, custom editing, saving, and launch. The finding is recorded in scan state.

| Score | Reviewed baseline | Checkpoint rescan |
| --- | ---: | ---: |
| Overall | 78.3 | 78.3 |
| Strict | 78.3 | 78.3 |
| Objective | 71.7 | 71.7 |
| Verified | 71.7 | 71.7 |
| Code quality | 86.6 | 86.7 |
| File health | 85.2 | 85.2 |
| Duplication | 12.5 | 12.5 |
| Security | 99.7 | 99.7 |
| Test health | 13.7 | 13.6 |

The 20 subjective scores are listed in the reviewed baseline above. They carried forward on the rescan, which marked design coherence stale for a future reassessment. The living plan displays the strict score frozen at plan start until the current queue clears. The default strict checkpoint target is 85.0, a gap of 6.7 points from 78.3.

## Checkpoint verification on 2026-12-07

- `tests/run_tests.gd` completed with 425 assertions passed and zero failed in Godot 4.7.2 headless, matching baseline. The managed sandbox produced the same ENet listener errors.
- Final `tests/test_wardrobe_presets.gd` passed all 129 assertions headless with desktop input and all 129 with simulated touch. It covered picker dismissal and portrait focus, preset changes, custom creation and editing, discarding a draft, settings reload, and launch with the saved custom look.
- Final `tests/test_menu_level_flow.gd` passed through configured startup, both Atlas destinations, pause and resume, Gear and the hotbar, return to Title, and replay on desktop and simulated landscape touch. The same intentional failed launch and ten-object exit warning were reproduced.
- The final graphical wardrobe run at 1280 × 720 and fixed 60 FPS on Apple M1 with Forward Mobile and Metal 4.0 passed the Atlas wardrobe and launch assertions. The archived failure and script-error lines match the graphical baseline, including 15 post-launch physics assertions and two Rooftop warmup errors involving a freed node.
- `git diff --check` passed. Verification logs are under `/private/tmp/strawberry-hollow-desloppify/` and `/private/tmp/strawberry-hollow-desloppify-gameplay-candidate.txt`.

## Checkpoint acceptance on 2026-12-07

The user accepted the verified Atlas wardrobe checkpoint and approved committing and pushing it to `codex/desloppify-code-health`.

## Publication on 2026-12-07

Reviewed the staged diff and confirmed that `refs/heads/codex/desloppify-code-health` on `origin` points to checkpoint commit `c6ec8a89e96be045d8ff2896fe1a0f6f8ce49a57` after the push. Desloppify recorded the commit against the resolved Atlas wardrobe finding. The next queue item is to separate expression mesh construction from the live face controller.
