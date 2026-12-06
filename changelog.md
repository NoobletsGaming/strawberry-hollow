# Chibi changelog

## In progress

### Official Strawberry Hollow repository

- **Owner** Codex · **Checkpoint** 2 of 2 · **Status** Official snapshot published, verifying GitHub builds · **Verified checkpoints approved** 1 of 2.
- [ ] Dependency and export verification, official snapshot, and release workflow. [Plan and verification](changelog/2026-12-06-official-repository.md)

### Source art organization and repository split

- **Owner** Codex · **Checkpoint** 2 of 2 · **Status** Source art and browser published, game integration verified and awaiting review · **Verified checkpoints approved** 1 of 2. [Layout and export plan](changelog/2026-12-05-source-art-layout.md) · [Full layout verification](changelog/2026-12-05-source-art-layout.md#remaining-assets-and-full-inventory-on-2026-12-06) · [Repository cutover plan](changelog/2026-12-05-source-art-repository.md)
- [x] Inventory source files, Blender dependencies, and game export paths.
- [x] Record the nine Unreal assets to keep, verify their existing Scene Builder entries, and confirm the Woodland scripts belong in the game repo.
- [x] Complete the approved local folder moves and verify the exporters against the external art tree.
- [x] Remove the five retired Unreal meshes from the working tree and drop the exporter's legacy mesh inputs. Verify the nine retained catalog items after a clean import.
- [x] Verify the Woodland changes through both playable levels and a Windows release pack.
- [x] Record the user's approval to publish the verified Woodland cleanup in a dedicated commit.
- [x] Rehearse the Clover Bank and Valley Flora moves locally and verify all nine re-exported Scene Builder assets. [Pilot evidence](changelog/2026-12-05-source-art-layout.md#local-folder-pilot-on-2026-12-06)
- [x] Reorganize the remaining Woodland families in the local copy and verify the layout-driven exports and Scene Builder. [Woodland rehearsal](changelog/2026-12-05-source-art-layout.md#remaining-woodland-reorganization-on-2026-12-06)
- [x] Reorganize characters, wardrobe, and gear locally and verify the Blender links and export handoff. [Character rehearsal](changelog/2026-12-05-source-art-layout.md#characters-wardrobe-and-gear-on-2026-12-06)
- [x] Reorganize the remaining props, pickup, audio, concepts, and reviews, then verify every tracked source file. [Full layout verification](changelog/2026-12-05-source-art-layout.md#remaining-assets-and-full-inventory-on-2026-12-06)
- [ ] Approve the art repository setup, verify both clean checkouts, and review checkpoint 2 before publishing the cutover.

### Other active work


Add each active target here with its owner, status, and a short description. Check the current project and reread this file before editing. Update your own entry and preserve edits from other agents. When work is verified, move it to the relevant section below with the date and the checks that ran.

## Completed work

- **Rounded ledge shimmy · 2026-12-05** · User-approved after playtesting · Chibi follows the Rooftop mushroom cap with shorter reaches, keeps a hand on the outer bevel, and settles into a two-hand hang. Verified in both directions on desktop and simulated landscape touch. [Plan, verification, and approval](changelog/2026-12-05-rounded-ledge-shimmy.md#2026-12-05-playtest-approval-and-publication)
- **Roaming Atlas zoom · 2026-12-05** · User-approved · A vertical slider sits beside the open postcard, wheel zoom eases around the cursor, and pins and labels keep their size. Verified on desktop and simulated landscape touch. [Plan, verification, and approval](changelog/2026-12-05-roaming-atlas-zoom.md#2026-12-05-publication-approval)
- **Live companion markers on both maps · 2026-12-05** · User-approved · A friend's portrait follows their position on either map, clears when they leave, and returns at the destination spawn after following a region transfer. Verified on desktop and simulated landscape touch. [Plan, verification, and approval](changelog/2026-12-04-first-steps-player-map.md)
- **LAN for both levels and region transfers · 2026-12-05** · User-approved · The host can admit one friend in either level and change regions from the strawberry tab. Guests can follow to the destination spawn or disconnect to their Atlas. [Plan, verification, and approval](changelog/2026-12-04-level-lan.md)
- **Alt+B for Windows bug reports · 2026-12-05** · User-approved for publication · Players can open bug reporting during play or from the pause journal, then resume mouse look after closing it. [Plan, verification, and approval](changelog/2026-12-05-bug-reporter-alt-b.md#2026-12-05--publication-approval)
- **First Steps zipline reach · 2026-12-05** · User-approved after playtesting · Chibi can jump onto the Canopy Gap zipline from the swing landing after stopping or on a run-up. [Plan, verification, and approval](changelog/2026-12-05-first-steps-zipline-reach.md#2026-12-05-approval-for-publication)
- **Shared moss and flower response · 2026-12-05** · User-approved in both levels · Moss and flowers sway and bend as Chibi passes, then spring back while moss stays attached to solid surfaces. [Plan, verification, and approval](changelog/2026-12-05-shared-moss-flower-response.md#2026-12-05-approval-for-publication)
- **Shared low-poly journal map · 2026-12-05** · User-approved · Both levels have generated journal maps, with Chibi and landmark pins in First Steps and five Travel destinations on Rooftop Gym. [Plan, verification, and approval](changelog/2026-12-05-shared-journal-map.md#2026-12-05-approval-and-publication)
- **Rooftop fungus block and small growable response · 2026-12-05** · User-approved · Chibi can climb the Rooftop fungus block while small mushrooms and bellflowers bend in response. [Plan, verification, and approval](changelog/2026-12-05-rooftop-fungus-and-growable-response.md#2026-12-05-implementation-and-verification)
- **Rooftop Gym reactive grass field · 2026-12-05** · User-approved · A walk-up ramp leads into a Rooftop Gym field of reactive grass, moss, and a solid moss-capped stone. [Plan, verification, and approval](changelog/2026-12-05-rooftop-reactive-grass-field.md#2026-12-05-implementation-and-verification)
- **First Steps Valley nature and mechanics test level · 2026-12-05** · User-approved · First Steps now has meadow dressing and trail signs while keeping its logs, roots, Pip, and one-friend LAN. [Plan, verification, and approval](changelog/2026-12-05-first-steps-scenic-trees.md#2026-12-05-implementation-and-verification)
- **Rooftop Gym portrait and book repair · 2026-12-05** · User-approved · The journal map shows Chibi’s customized portrait and name beside separated waypoints, and the shared desktop book has a repaired binding. [Plan, verification, and approval](changelog/2026-12-04-player-map-portraits-book.md)

## History and retention

Pre-snapshot commits are in the [legacy repository](https://github.com/countnoobula/chibis-playground). In a fresh official clone, fetch the legacy main branch before using the historical git show commands below.

Older completed index entries have been removed. Recover the former index and any tracked record from baseline `2fa7d9b8de863998e4c920cc58741cacc035585f` with `git show 2fa7d9b8de863998e4c920cc58741cacc035585f:changelog.md` and `git show 2fa7d9b8de863998e4c920cc58741cacc035585f:changelog/2026-12-05-bug-reporter-alt-b.md`. See the [cleanup record](changelog/2026-12-05-changelog-cleanup.md).

The [documentation consolidation record](changelog/2026-12-05-changelog-docs-consolidation.md) covers the retired walkthrough and the second archive pass. Revision `584f281451ffe3c970cb56ead4f2e3baf0cb3d79` contains those source files.

Revision `82ae36bf3a46858702ca1c810cc5a2ac2ccc40f2` contains the completed index before the LAN entry was added. The [Windows debug bug reporter UI record](changelog/2026-12-04-pc-debug-bug-reporter-ui.md) remains in the archive.

Revision `5efe46dd9e53c2a1f50f9b7c65a3fdf0856f3243` contains the completed index before the [live companion marker checkpoint closed](changelog/2026-12-04-first-steps-player-map.md#2026-12-05-publication-approval). The [First Steps one-friend LAN record](changelog/2026-12-04-first-steps-lan-modes-reconnect.md) remains in the archive.

Revision `7fc546802d23f5113a485f7d0d92574d45a6637c` contains the completed index before the [Roaming Atlas zoom checkpoint closed](changelog/2026-12-05-roaming-atlas-zoom.md#2026-12-05-publication-approval). The [Shared Windows bug reports record](changelog/2026-12-04-shared-bug-reports.md) remains in the archive.

Revision `f897212e276b2e5b5e6a9904ac78e14099bae33d` contains the completed index before the rounded ledge shimmy checkpoint closed. The [Rooftop Gym map and waypoints record](changelog/2026-12-04-rooftop-gym-map-waypoints.md) remains in the archive.
