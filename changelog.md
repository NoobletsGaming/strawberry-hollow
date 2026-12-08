# Chibi changelog

## In progress

- **Tree of Life opening area · Owner Antigravity with project owner** · Replacing First Steps Valley from a clean layout. **Checkpoints 1–5** accepted (`5/6`; CP1–CP4 published `e21d460`, `2439020`, `3f7f4ce`, `62d2de4`; **CP5** `285966f`; `source-art` `e61178b`) and **Checkpoint 6 tasks `6.1–6.2`** (cutover, legacy cleanup, migration ledger & standalone test closeout) verified and brought onto `main` so code refactors can proceed cleanly. **Paused remaining checkpoints** (to resume once the art pipeline asset drop is ready): **Asset drop** (`ASSET_WISHLIST.md`) → **6.3** (asset & source parity audit) → **6.4** (full scene & visual polish pass) → **6.5** (Windows/Android exports, performance & interruption matrix) → **6.6** (fresh blind playthrough, retired test cleanup & final closeout). [Resume instructions](docs/planning/first-steps/RESUME_CP6_AFTER_ASSETS.md) · [Asset wishlist](docs/planning/first-steps/ASSET_WISHLIST.md) · [Living tracker](docs/planning/first-steps/TRACKER.md) · [CP1 record](changelog/2026-12-07-grove-01.md) · [CP2 record](changelog/2026-12-07-grove-02.md) · [CP3 record](changelog/2026-12-07-grove-03.md) · [CP4 record](changelog/2026-12-07-grove-04.md) · [CP5 record](changelog/2026-12-07-grove-05.md) · [CP6 record](changelog/2026-12-07-grove-06.md) · [Creative brief](changelog/2026-12-07-tree-of-life-direction.md)

- **Codebase quality with Desloppify · Owner Codex** · Stopped at the user's request after two verified, approved, and published checkpoints. Checkpoint 2 was published as `f4763f2`. Strict score 78.3/100. The queue retains 109 review findings. [Checkpoint 2 publication](changelog/2026-12-07-desloppify-quality-02.md#publication-on-2026-12-07) · [Checkpoint 1 publication](changelog/2026-12-07-desloppify-quality-01.md#publication-on-2026-12-07)

### Other active work

Add each active target here with its owner, status, and a short description. Check the current project and reread this file before editing. Update your own entry and preserve edits from other agents. When work is verified, move it to the relevant section below with the date and the checks that ran.

## Completed work

- **Global world sky and clock · 2026-12-08** · User-approved · The pastel sky is now a shared feature in every level, driven by one `WorldClock` that LAN hosts send to guests. Rooftop Gym and First Steps use it. Verified on macOS Metal with the test suite passing. [Plan, verification, and approval](changelog/2026-12-08-global-world-sky.md)
- **Rooftop pastel sky and time of day · 2026-12-08** · User-approved · Drifting cumulus and wisps, palette-driven time of day from a `SkyCycle` node, and moon phases that set night brightness. Verified on macOS Metal with the test suite passing. [Plan, verification, and approval](changelog/2026-12-08-rooftop-pastel-sky.md)
- **Bedroom and garden building · 2026-12-08** · User-approved · Chibi's bedroom and garden can be arranged with Sims-style controls, 18 items and saving, solo, on keyboard and mouse. Its art and sounds are borrowed placeholders to replace. Verified on macOS, including from an exported data pack. [Plan, verification, and approval](changelog/2026-12-08-bedroom-garden.md)
- **Strawberry Hollow tooling cleanup · 2026-12-07** · Both checkpoints user-approved and published. Consolidated picnic artwork, retired one-off creek and benchmark tools, and shared Blender exporter logic. Verified matched picnic previews, Godot gameplay and menu flows, Blender export comparisons, wardrobe behavior, and Scene Builder placement. [Cleanup and gameplay checks](changelog/2026-12-06-tooling-cleanup-01.md) · [Blender refactor and closeout](changelog/2026-12-06-tooling-cleanup-02.md#publication-and-closeout)
- **Official Strawberry Hollow repository · 2026-12-06** · User-approved cutover and verified build-only workflow. The game uses the sibling source-art resources and both platforms build from a clean game checkout. [Cutover and build verification](changelog/2026-12-06-official-repository.md) · [Earlier source-art layout](changelog/2026-12-05-source-art-layout.md)
- **Rounded ledge shimmy · 2026-12-05** · User-approved after playtesting · Chibi follows the Rooftop mushroom cap with shorter reaches, keeps a hand on the outer bevel, and settles into a two-hand hang. Verified in both directions on desktop and simulated landscape touch. [Plan, verification, and approval](changelog/2026-12-05-rounded-ledge-shimmy.md#2026-12-05-playtest-approval-and-publication)
- **Roaming Atlas zoom · 2026-12-05** · User-approved · A vertical slider sits beside the open postcard, wheel zoom eases around the cursor, and pins and labels keep their size. Verified on desktop and simulated landscape touch. [Plan, verification, and approval](changelog/2026-12-05-roaming-atlas-zoom.md#2026-12-05-publication-approval)
- **Live companion markers on both maps · 2026-12-05** · User-approved · A friend's portrait follows their position on either map, clears when they leave, and returns at the destination spawn after following a region transfer. Verified on desktop and simulated landscape touch. [Plan, verification, and approval](changelog/2026-12-04-first-steps-player-map.md)
- **LAN for both levels and region transfers · 2026-12-05** · User-approved · The host can admit one friend in either level and change regions from the strawberry tab. Guests can follow to the destination spawn or disconnect to their Atlas. [Plan, verification, and approval](changelog/2026-12-04-level-lan.md)
- **Alt+B for Windows bug reports · 2026-12-05** · User-approved for publication · Players can open bug reporting during play or from the pause journal, then resume mouse look after closing it. [Plan, verification, and approval](changelog/2026-12-05-bug-reporter-alt-b.md#2026-12-05--publication-approval)
- **First Steps zipline reach · 2026-12-05** · User-approved after playtesting · Chibi can jump onto the Canopy Gap zipline from the swing landing after stopping or on a run-up. [Plan, verification, and approval](changelog/2026-12-05-first-steps-zipline-reach.md#2026-12-05-approval-for-publication)
- **Shared moss and flower response · 2026-12-05** · User-approved in both levels · Moss and flowers sway and bend as Chibi passes, then spring back while moss stays attached to solid surfaces. [Plan, verification, and approval](changelog/2026-12-05-shared-moss-flower-response.md#2026-12-05-approval-for-publication)

## History and retention

Revisions `b73b0fd` and `5d72324` contain the index prior to merging `first-steps-grove` into `main`, when [Shared low-poly journal map](changelog/2026-12-05-shared-journal-map.md#2026-12-05-approval-and-publication) and [Rooftop fungus block and small growable response](changelog/2026-12-05-rooftop-fungus-and-growable-response.md#2026-12-05-implementation-and-verification) aged out of the 12-entry index; both dated records remain in `changelog/`.

Revision `c57e19c` contains the index before the global sky entry was added. The Rooftop fungus block and small growable response entry aged out of the 12-entry index, and its record remains in the archive.

Revision `285966f` contains the index before the Rooftop sky entry was added. The Rooftop Gym reactive grass field entry aged out of the 12-entry index. [Its record](changelog/2026-12-05-rooftop-reactive-grass-field.md) remains in the archive.

Revision `6d2e47d9f1fd2004f405460e0744dc5449abfebc` contains the index before the tooling cleanup closed. The First Steps nature and mechanics and Rooftop portrait and book entries aged out of the 12-entry index. Their dated records remain in the archive. [Tooling cleanup closeout](changelog/2026-12-06-tooling-cleanup-02.md#publication-and-closeout)

Pre-snapshot commits are in the [legacy repository](https://github.com/countnoobula/chibis-playground). In a fresh official clone, fetch the legacy main branch before using the historical git show commands below.

Older completed index entries have been removed. Recover the former index and any tracked record from baseline `2fa7d9b8de863998e4c920cc58741cacc035585f` with `git show 2fa7d9b8de863998e4c920cc58741cacc035585f:changelog.md` and `git show 2fa7d9b8de863998e4c920cc58741cacc035585f:changelog/2026-12-05-bug-reporter-alt-b.md`. See the [cleanup record](changelog/2026-12-05-changelog-cleanup.md).

The [documentation consolidation record](changelog/2026-12-05-changelog-docs-consolidation.md) covers the retired walkthrough and the second archive pass. Revision `584f281451ffe3c970cb56ead4f2e3baf0cb3d79` contains those source files.

Revision `82ae36bf3a46858702ca1c810cc5a2ac2ccc40f2` contains the completed index before the LAN entry was added. The [Windows debug bug reporter UI record](changelog/2026-12-04-pc-debug-bug-reporter-ui.md) remains in the archive.

Revision `5efe46dd9e53c2a1f50f9b7c65a3fdf0856f3243` contains the completed index before the [live companion marker checkpoint closed](changelog/2026-12-04-first-steps-player-map.md#2026-12-05-publication-approval). The [First Steps one-friend LAN record](changelog/2026-12-04-first-steps-lan-modes-reconnect.md) remains in the archive.

Revision `7fc546802d23f5113a485f7d0d92574d45a6637c` contains the completed index before the [Roaming Atlas zoom checkpoint closed](changelog/2026-12-05-roaming-atlas-zoom.md#2026-12-05-publication-approval). The [Shared Windows bug reports record](changelog/2026-12-04-shared-bug-reports.md) remains in the archive.

Revision `f897212e276b2e5b5e6a9904ac78e14099bae33d` contains the completed index before the rounded ledge shimmy checkpoint closed. The [Rooftop Gym map and waypoints record](changelog/2026-12-04-rooftop-gym-map-waypoints.md) remains in the archive.

Revision `6cf6cd67ce2a881335851293f014b556b5200444` contains the index before the bedroom and garden entry was added. The Rooftop Gym reactive grass field entry aged out then; its dated record remains.
