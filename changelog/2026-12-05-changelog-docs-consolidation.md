# Fold historical changelog details into Chibi’s docs

Owner Codex. The user approved this documentation checkpoint on 2026-12-05. Implemented and verified on 2026-12-05. Baseline 584f281451ffe3c970cb56ead4f2e3baf0cb3d79 on main and origin/main.

## Intent and decisions

Give players and contributors a current First Steps guide, independent system references, and a stable home for measured performance. Remove the retired prototype walkthrough. Preserve historical LAN save and reconnect behavior, planting and growth rules, and Colony Craft as clearly labeled prototype evidence. Keep only reusable system rules for future quests. The former walkthrough and quest-specific details stay in Git history.

## Scope and checks

- [x] Consolidate historical LAN, planting, growth, progression, and transaction rules into the owning docs. Remove the walkthrough, rename the player-skill page, and update affected links. Check that the docs distinguish historical colony behavior from current First Steps and preserve the general co-op credit question.
- [x] Add a benchmark index and move the documented Fold5 terrain, Fold5 face transition, and Windows first eye-fade measurements. Validate conditions, figures, and limits against the source records. Keep profiling instructions in the verification guide.
- [x] Update current Valley and streaming guidance, art direction and terrain, and Godot skill provenance. Verify dates, values, implementation links, and historical sources.
- [x] Remove the special colony execution-plan reference and retention requirement. Preserve the 12 recent entries and all open work, including evidence still needed for open checks. Prune eligible older records after auditing references and confirm historical recovery.
- [x] Review scoped staged changes, verify Markdown links and Git whitespace, run the normal Godot verification, and publish a dedicated documentation commit.

## Starting points

- [Root changelog](../changelog.md), [contributor instructions](../AGENTS.md), and [game direction](../docs/README.md).
- The audit found 25 local changelog links across eight pages in docs, two in Godot skill source notes, and one in contributor instructions. Use the baseline to recover the original walkthrough and any removed checkpoint.

## Verification and publication

2026-12-05 · Windows Godot 4.7.2 headless passed all 419 gameplay checks. The configured Title → Atlas → both playable levels → pause and resume flow passed for desktop and simulated landscape touch at the fixture’s 1280 × 720 logical size. The chunk fixture passed 90 streamed checks and 26 eager-control checks, peaking at two attached fixture chunks in both modes. The menu tests logged the intentional invalid-destination case and a 10-instance ObjectDB cleanup warning. The streamed fixture logged its intentional missing test scene. All five processes exited successfully.

2026-12-05 · The [Colony Craft balance](../docs/player-skils/colony-craft.md), [historical planting rules](../docs/references/colony-building.md#historical-planting-prototype), and [historical LAN save and reconnect behavior](../docs/references/world-architecture.md#historical-valley-lan-save-and-reconnect-behavior) now live in their owning system docs. The retired walkthrough and quest-specific material are available at the baseline revision. The [benchmark index](../docs/benchmarks/README.md) lists the three sourced device and rendering cases. Current Valley and streaming guidance, the art pilots, and Godot skill provenance have permanent references.

Removed 30 older completed or retired milestone records. Preserved active trackers, the 12 recent completed entries, and the records still needed for ongoing reviews or local references. Where retained verification records cited a retired prototype source, their links now point to the pinned archive or the restored system rules. The second cleanup uses the pre-consolidation baseline above as its Git recovery point.

Verified 121 local Markdown links and 29 pinned Git targets. A repository-wide text scan found zero live references to the 30 removed changelog records. Reopened the retired walkthrough, the original skill page, and three sampled milestone files from the baseline. The active tracker and all twelve recent entries match that revision. The Git whitespace check passed.

The dedicated documentation commit is titled **Consolidate Chibi changelog references** on origin/main.
