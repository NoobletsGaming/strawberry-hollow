# Codebase quality with Desloppify · Checkpoint 2

**Owner** Codex · **Status** Verified and published · **Review** User accepted the checkpoint · **Baseline revision** `b1e75c5`

## Player and author intent

Chibi's face should keep the same expressions and blends across the original and modular looks. During a fall, the picker can still override the automatic reaction and Auto can still restore it. The bake tools should build the same geometry by calling the mesh-building code directly. [Expression gameplay](../docs/gameplay/expressions.md) · [Actor state and expression ownership](../docs/references/actor-state-machines.md#current-runner)

`desloppify next` selected `review::.::holistic::design_coherence::baker_drives_face_internals`. The baker sets up a temporary production rig, instantiates `ChibiExpressionFace`, writes its private prepared-pose dictionary, and calls private mesh builders. The controller combines those builders with per-runner blend timing, interruption, visibility, and warmup. Start with [expression_face.gd](../features/runner/expressions/scripts/expression_face.gd), [expression_transition_baker.gd](../tools/expressions/expression_transition_baker.gd), and [expression_transition_library.gd](../features/runner/expressions/face/expression_transition_library.gd). Keep the existing Godot 4.7.2 authoring entry points and exported geometry inputs.

## Work and acceptance

- [x] Capture the baseline bake and focused expression results. Use the CLI baker's `--output` option for a scratch resource. Record the shipped bake's hash and the Godot version and imports used to prepare the baseline.
- [x] After approval, delegate implementation to GPT-6 Luna at Max reasoning. Extract shared mesh construction behind a typed builder that takes the original face mesh, layout and source-geometry inputs, plus endpoint assets or the current surface data needed for a dynamic transition. Let the authoring tool bind the rig inputs and call the builder directly. Keep the per-runner cache and shared-library lookup, blend timing and interruption, overlays and visibility, and eye-fade warmup with the face controller. Update bake source fingerprints to cover the builder. Preserve the resource format and the existing editor and CLI entry points.
- [x] Rebake to scratch and compare both presentation layouts, all 8 endpoints, and all 12 directed transitions. Require equal mesh surfaces and blend-shape data, materials, and bundle flags after reload. Record metadata or serialization differences separately. Confirm compatibility with the checked-in resource and preserve it when the generated payload matches.
- [x] Run `tests/test_manual_expressions.gd`, `tests/test_expression_interruptions.gd`, `tests/test_wardrobe_presets.gd`, and `tests/run_tests.gd`. Use the normal Title → Atlas route to check Rooftop and First Steps with the picker and Auto. Verify timed blends and interruption in the focused suites. Exercise a baked pair and an unbaked pair for the original full-face and modular mouth-only layouts. Record Godot 4.7.2 renderer, driver and resolution for matched rendered checks.
- [x] Review the diff and verify that the baker creates meshes through the builder without constructing a live face controller. Resolve the finding in Desloppify, run `next` and the root rescan, record comparable scores, and present the verified checkpoint for user review.
- [x] After acceptance, commit, push, and confirm the remote revision.

## Starting evidence on 2026-12-07

Checkpoint 1 is published. The last GDScript rescan measured 78.3 strict and 71.7 objective, with 110 review items left in the live queue. The published Atlas work used Godot 4.7.2 on Apple M1 with Metal and Forward Mobile for its graphical check. That run recorded pre-existing Rooftop warmup errors after a node was freed. Checkpoint 2 will compare the expression behavior against its own baseline before resolving the item. [Checkpoint 1 publication](2026-12-07-desloppify-quality-01.md#publication-on-2026-12-07)

The user asked to proceed with GPT-6 Luna at Max reasoning. One agent owns the production refactor and a second owns the scratch bake comparison. The lead owns the baseline, final runtime verification, and Desloppify state.

## Baseline bake and expression checks on 2026-12-07

Created an isolated copy of `b1e75c5` at `/private/tmp/chibi-expression-checkpoint-02/baseline`, with the working copy's Godot imports. Godot 4.7.2 headless ran the CLI baker with `--output=res://scratch/baseline-baked-transitions.res` and reloaded 8 endpoints and 12 transitions covering 46 unique meshes. The new baseline output is 43,396,017 bytes, SHA-256 `52d3f786a34f4832eeaa39d70103978ad6e770308545f6dac8f0c339b31834be`. The checked-in resource is 43,396,012 bytes, SHA-256 `96fc2aef6257da989856116ae487d0d9ae074c5ddb5a28995f16d044b604dd2e`. Compare reloaded mesh payloads and keep the tracked output intact during verification.

`tests/test_manual_expressions.gd` and `tests/test_expression_interruptions.gd` both reported zero failures at 60 physics ticks per second. The sandbox repeated its baseline certificate and ENet listener messages. Logs and the separately baked resource are in the scratch project's `scratch/` directory. A third Luna Max agent owns the repeatable normal-entry rendered playtest.

## Implementation and bake verification on 2026-12-07

- Added `features/runner/expressions/face/expression_mesh_builder.gd` and its Godot UID. The runtime face controller and scratch rig baker share endpoint and prepared transition construction. The controller also passes live surface data to the geometry builder for interrupted blends. It retains timing, caching, and visibility. The baker uses the rig binder's resolved face mesh, keeps format version 1, and fingerprints the new builder. A scratch guard check verified that a transition rejects a source with too few surfaces and still accepts extra source surfaces.
- Godot 4.7.2 headless rebuilt and reloaded `verified-candidate-baked-transitions.res` from the isolated candidate. The two presentation layouts, 8 endpoints, 12 directed transitions, 46 unique meshes, 203 surfaces, and 966 blend-shape arrays match the fresh baseline. Both normalized payloads have SHA-256 `536fcffc009faac8ef4c71529b278fbcfe956f25ac3c6c9c89538b073cb2eae9`. The checked-in resource has the same payload and is intact. The candidate raw SHA-256 `714d79570b1cc282f7fed5db2dd04f11e2f029963a5ddd1c5fac64e05a563d76` differs in resource serialization and source fingerprints. [Scratch comparison](/private/tmp/chibi-expression-verify/baseline-vs-candidate.json)
- Direct Godot parse checks passed for the runtime face controller and authoring baker. Final isolated headless manual expression and interruption tests reported zero failures. The wardrobe suite passed all 129 assertions.
- A clean `Windows Desktop` PCK included the builder, both geometry JSON files, and the shipped bake. A macOS headless asset smoke test loaded the compiled builder, built an overlay from each packaged geometry file, and loaded both baked presentation layouts. The Windows pack has no macOS Terrain3D extension library, so this checked the expression assets independently of native Windows gameplay.
- An isolated CLI bake with the moods JSON withheld still produced and reloaded all 8 endpoints and 12 transitions. The current offline bake uses the ensemble geometry. Runtime still loads moods when the player selects a mood expression.
- The final `tests/run_tests.gd` run passed 425 checks with zero failures. The final `tests/test_menu_level_flow.gd` passed on desktop and simulated touch, launching into both levels through Title and Atlas, selecting an expression and returning to Auto in each level, then exercising pause, resume, and replay. These were headless behavior checks.

## Desloppify rescan on 2026-12-07

Resolved `review::.::holistic::design_coherence::baker_drives_face_internals` as fixed after the payload and runtime checks. `next` then selected the duplicated local and LAN carry fitting. The root scan paused at the 109 unfinished review items, so the checkpoint measurement used the tool's attested `--force-rescan` option. All 109 unfinished review findings are still in the plan. The scan put Desloppify's strategy and triage steps ahead of the next code finding.

| Score | Before | After |
| --- | ---: | ---: |
| Overall | 78.3 | 78.3 |
| Strict | 78.3 | 78.3 |
| Objective | 71.7 | 71.6 |
| Verified | 71.7 | 71.6 |
| Code quality | 86.7 | 86.7 |
| File health | 85.2 | 84.9 |
| Duplication | 12.5 | 12.5 |
| Security | 99.7 | 99.7 |
| Test health | 13.6 | 13.5 |

The [20 subjective scores](2026-12-07-desloppify-quality-01.md#subjective-review-on-2026-12-07) carried forward. Abstraction fit and design coherence were marked stale. The scan recorded two builder findings for file size and transitive-only test coverage. The checkpoint exercises the builder through the scratch comparator and runtime integration suites. [Scan log](/private/tmp/chibi-expression-checkpoint-02/desloppify-verification-scan.txt)

## Rendered verification on 2026-12-07

Compared the baseline and final candidate on macOS, Godot 4.7.2, Apple M1, Metal 4.0, Forward Mobile, 1280 × 720 at fixed 60 FPS. The standalone runner fixture held camera and lighting constant and stepped the live face controller in increments of 1/60 second. It rendered neutral, midpoint and endpoint for the baked neutral-to-Bright Smile and dynamic neutral-to-e03 pairs on both original Chibi and Jade. Both layouts completed each blend. Seven of ten 384 × 384 crop pairs were pixel-identical. The other three differed by at most one RGB level in at most 13 pixels, and all ten mouth regions were pixel-identical. Both poses were visibly distinct from neutral. The separate normal-entry menu suites covered the real Title → Atlas → First Steps and Rooftop picker and Auto paths. [Baseline crops](/private/tmp/chibi-expression-checkpoint-02/fixture-baseline) · [Candidate crops](/private/tmp/chibi-expression-checkpoint-02/fixture-candidate)

An earlier scratch attempt combined the full normal entry route and matched close-ups in one rendered run. It reached the picker in both levels. Automatic Rooftop reactions interrupted direct pose sampling in the baseline, and freezing the global clock caused invalid skeleton captures in the candidate. Those close-ups were discarded. The fixed standalone fixture and unmodified normal-entry tests above supply the checkpoint evidence.

## Checkpoint acceptance on 2026-12-07

The user accepted the verified expression baker checkpoint and approved committing and pushing it to `codex/desloppify-code-health`. The user asked to stop this Desloppify work after publishing the checkpoint.

## Publication on 2026-12-07

Confirmed that `refs/heads/codex/desloppify-code-health` on `origin` points to checkpoint commit `f4763f22ebedab2a717c13dea91976c40465aee5` after the push. Desloppify recorded the commit against the fixed expression baker finding. Work ended after publication at the user's request. The recorded strict score is 78.3/100, with 109 review findings remaining.
