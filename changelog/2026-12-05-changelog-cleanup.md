# Changelog cleanup

Owner Codex. The user approved the 12-entry retention rule and removal of older completed, unreferenced records on 2026-12-05. Implemented and verified on 2026-12-05.

## Intent

Make the root changelog quick to scan for active work and recent releases. Keep the history needed for active plans, project documentation, and handoffs easy to follow. This is a documentation target.

## Starting points

- [Root changelog](../changelog.md), [contributor instructions](../AGENTS.md), and documentation or skills that link to milestone records.
- Baseline `2fa7d9b8de863998e4c920cc58741cacc035585f`, shared by local `main` and its locally recorded upstream. Before planning edits, the root changelog was 334 lines and 50,086 bytes. The milestone directory held 170 tracked records. Twenty records have direct Markdown links from elsewhere in the repository outside the root changelog and milestone directory.
- The active map and LAN tracker has one approved checkpoint and two queued checkpoints. Some older records still document unresolved review or have newer dated updates. Use the latest review status and incoming references when determining eligibility.

## Changes and checks

- [x] Keep all active trackers and their checkpoint links. Reduce completed history to the 12 most recent entries, with one short line and the supporting link for each. Record the pre-cleanup Git revision so readers can recover the full older index and records.
- [x] Identify closed, superseded, or retired records outside the recent list. Keep records linked by an active plan, project instructions, current documentation, or a retained record. Keep records with uncertain status. Confirm each proposed removal exists in committed Git history before deleting it from the current tree.
- [x] Update the retention instructions in `AGENTS.md` to match the approved rule so the top-level history stays short.
- [x] Verify the active tracker against the baseline, check repository references to each removed file, open a sample of removed records from the recorded revision, and run `git diff --check`. Record the before and after size, number of records removed, and any exceptions. No playable assets or scripts are in scope.

## Review

2026-12-05 · Inspected the changelog, tracked milestone inventory, active checkpoint plans, and inbound references from project documentation and skills. The user approved the proposed cutoff and deletion of eligible old records.

2026-12-05 · On Windows with Godot 4.7.2 headless, `tests/run_tests.gd` passed 419 checks and `tests/test_menu_level_flow.gd` passed the configured startup, Title, Atlas, both level launches, pause and resume, Gear, and return to title. The menu-flow test logged its deliberate invalid-destination case and an ObjectDB leak warning for 10 instances at exit. Both processes exited 0.

2026-12-05 · Kept the active tracker unchanged and retained the twelve newest completed entries in their original order with the original record links. The root changelog went from 334 lines and 50,086 bytes to 35 lines and 5,356 bytes. Removed 92 older completed or superseded milestone files, leaving 79 records including this one. Updated the retention rules in [AGENTS.md](../AGENTS.md).

Checked all tracked project text for references to the removed files and found zero surviving references. Preserved the full chain of dependencies from retained records as well as evidence for open checks and the explicitly retained original Jade and Shaun art record. Confirmed all removed paths were tracked and unchanged at the baseline before deleting them, recovered three sample records from that revision, and passed the Git whitespace check.

The dedicated cleanup commit is titled **Trim Chibi changelog history** on the current tracking branch, origin/main. The pre-cleanup revision in the root history note is the recovery point.
