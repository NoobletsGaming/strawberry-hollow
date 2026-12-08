# Bedroom and garden building

**Date** 2026-12-08 · **Owner** Claude · **Status** Complete. All 6 slices approved by the user.

Source pack: `../Bedroom-Garden/` (beside the game repository). Its measured plan, catalogue sizes and placement rules are the spec except where this record changes them.

## Player intent

Arranging Chibi's room should be a pleasure in itself, in the spirit of The Sims: pick something up, see exactly where it will go, set it down with a satisfying tap, try again freely. Then walk in on foot and see the room you made.

## Changes from the pack

- The Atlas title stays **Change can be scary...**.
- Keyboard and mouse only. Touch and controller come later. The builder takes intentions (aim, rotate, confirm, cancel) so they can be added without changing the rules.
- No Blender work. Art is temporary and CC0 until the real assets arrive.
- Work stops for review after every slice.

## Temporary art

Everything temporary lives in `assets/temp_placeholder/`, one subfolder per source, with a `README.md` listing each file, its source, licence and what it stands in for. Each catalogue item has one wrapper scene under `features/building/items/`; replacing art means changing the model in that scene. Sizes, footprints and surfaces come from catalogue data, so real art swaps in without changing rules.

### Packs to approve (all CC0, free tier)

| Pack | Download | Used for |
| --- | --- | --- |
| [KayKit Furniture Bits](https://kaylousberg.itch.io/furniture-bits) | 3.6 MB | Bed, stool, rug, lamp, picture frames |
| [Tiny Treats House Plants](https://tinytreats.itch.io/house-plants) | 17 MB | Pots, watering can |
| [Tiny Treats Pleasant Picnic](https://tinytreats.itch.io/pleasant-picnic) | 3.4 MB | Cushion, mug |
| [Tiny Treats Pretty Park](https://tinytreats.itch.io/pretty-park) | 2.8 MB | Garden bench, small flowers |
| [Tiny Treats Homely House](https://tinytreats.itch.io/homely-house) | 3.1 MB | Moving crate (its parcel box) |
| [Kenney Interface Sounds](https://kenney.nl/assets/interface-sounds) | size not shown on page | Pick up, turn, place, reject sounds |

Licences and sizes were read from each page on 2026-12-08. The model choices come from the preview pictures; exact files are confirmed after download.

### Item coverage

| Item | Stand-in |
| --- | --- |
| Writing desk, book, tray, fence bay, fence post | The five models supplied in the pack |
| Bed, round stool, rug, lamp | Furniture Bits (stool and lamp shapes differ from the brief) |
| Garden bench, daisy plug | Pretty Park |
| Moving crate | Homely House |
| Watering can | House Plants |
| Mug, cushion | Pleasant Picnic |
| Potted strawberry | House Plants pot with the game's `valley_strawberry.glb` |
| Lavender plug, framed keepsake | Simple shapes made in Godot |
| Daisy vase | Small pot plus a park flower |
| Cubby cabinet, planter box | Simple shapes made in Godot (no pack match) |
| Floor, walls, roof, door, window, lawn, pegs, sign badge | Simple shapes made in Godot; sign reuses the woodland waymark |

## What makes it feel like The Sims

In the pack already: live ghost under the cursor, clear valid or invalid footprint with a reason, grid and free placement, moving furniture with its contents, undo and redo.

Added by this plan:

- **Hover and lift.** The item under the cursor highlights. Picked-up items rise slightly over a soft shadow and settle with a small bounce and sound.
- **Sims camera** (changed on 2026-12-08 at the user's request, replacing 90° steps): free pan, rotate, tilt and zoom, walls up / cutaway / down, top-down view and an in-game controls card.

## Controls

Camera (built in slice 1): WASD, arrows or right-drag to move; wheel-drag or `Ctrl`+right-drag to rotate and tilt; `,` / `.` to turn; wheel or `Z` / `X` to zoom; `Home` / `End` for walls; `T` for top-down; `Esc` or Done to finish.

Objects (slices 2 to 5, Sims keys): left click to pick up and place; `,` / `.` to turn a held item; right click or `Esc` to cancel; `Alt` to place off the grid; `G` to toggle the grid; `Shift`+click to keep placing; `E` eyedropper to copy; `K` or `Delete` to remove; `R` to change colour; `Ctrl`/`Cmd`+`Z` and `Ctrl`/`Cmd`+`Y` to undo and redo.

## How it is built

- `features/building/`: item definitions, surfaces and sockets, placement rules, edit history, save, build camera and UI. Reusable by later levels.
- `levels/intro_home/`: room, garden, protected routes, seeded desk, allowed catalogue, save name.
- The layout is plain data (stable IDs, support, local position, finish). Scene nodes only display it. This is in place from slice 2 so undo and save do not need a rewrite.

## Slices

Each slice ends with tests, screenshots, your playtest and, once you approve, a commit and push.

### 1. Walk in
- [x] Add temporary art and its README
- [x] Block out the measured room, doorway, garden and fence with collision
- [x] Enable the Intro pin, solo only
- [x] Spawn Chibi; add the Arrange sign and prompt
- [x] Switch to the overhead camera and back, with Sims camera controls and wall modes

**You check:** from the title screen, walk the room and garden, enter and leave Arrange. You cannot escape the fence.

### 2. The feel (most important review)
- [x] Layout data, surfaces and placement rules
- [x] Desk, tray and book: ghost, pick up, turn, place, cancel
- [x] Moving a support carries what is on it
- [x] Hover, lift, settle, sounds, footprint and reason text

**You check:** put a book on a tray on the desk, move and turn the desk, walk in and look. Tell me what feels wrong; we tune before adding items.

### 3. Safe to play with
- [x] Undo, redo, delete, keep placing, copy
- [x] Save and restore, with backup recovery
- [x] Protected doorway, spawn and sign; furniture collision on foot

**You check:** rearrange, undo, quit and restart. Everything is where you left it.

### 4. The catalogue
- [x] Four tabs with picture cards
- [x] All flat-surface items, including bench, stool, mug, pot, lamp, vase, cushion, watering can

**You check:** furnish the room and garden. Look for items that sit or collide badly.

### 5. Special items
- [x] Rug under furniture
- [x] Picture pegs and planter hollows
- [x] Cubby with Inside view; two-crate stacking limit
- [x] Colour finishes

**You check:** the six arrangements and their deliberate failures from the pack.

### 6. Finish
- [x] Exported build loads the level and art (data pack on macOS; see the record)
- [x] First Steps and Rooftop menu and LAN flows unchanged
- [x] Gameplay documentation and replacement list for the real assets

**You check:** one full run from a fresh save.

## Verification

Godot 4.7.2, Mobile renderer. Headless tests for placement geometry, support transforms and save round trips; an entry-to-sign-to-desk test; the existing `run_tests.gd`, atlas and menu-flow tests (the menu test's Intro expectation changes). Touch and controller are not tested.

## Open decisions

1. Intro pin: open its postcard with Play, like other pins (recommended), or load on one click as the pack asks.
2. Approve the added Sims-style controls, including turning the view.
3. Approve the packs above.

## Review

- 2026-12-08: user approved the plan and the packs.
- 2026-12-08: user did not like the fixed angle and quarter turns, and asked for The Sims' camera shortcuts with a reminder. Implemented.
- 2026-12-08: user approved slice 1 for commit and push. Before the commit, `test_intro_home.gd`, `run_tests.gd`, `test_atlas_catalog.gd` and `test_menu_level_flow.gd` (desktop) passed again, headless.

## Slice 1 record, 2026-12-08

**Paths:** `levels/intro_home/`, `features/building/` (view, arrange sign, model fit), `assets/temp_placeholder/`, `tests/test_intro_home.gd`, `docs/gameplay/intro-home.md`. Changed: atlas config, catalogue and postcard (`solo`), main menu and LAN region gates, HUD `set_world_modal`, physics layer 6 `PlayerBoundary`.

**Checks** (Godot 4.7.2, macOS, Apple M1, Forward Mobile, 1280x720; input injected by script):

| Check | Result |
| --- | --- |
| `test_intro_home.gd`: door, sign, camera controls, walls, exit, 11 sprint-and-jump escape attempts, LAN travel gate | Pass |
| Title, Play, Intro pin, postcard Play, arrive in bedroom (windowed) | Pass |
| `run_tests.gd`, `test_atlas_catalog.gd`, `test_valley_lan_transport.gd` | Pass |
| `test_menu_level_flow.gd`, desktop and `--mobile-menu` | Pass |
| `test_first_steps_lan_game.gd`, host and guest | Pass |
| `test_atlas_join_by_ip_ui.gd` | Fails: it expects no Join by IP on Rooftop Gym. By reading the code this predates the slice (Rooftop has supported LAN since 2026-12-05); not run on unchanged main, not fixed. |

The LAN and older suites ran before the camera rework; it touched only the build view.

**Not done:** Mac trackpad gestures and a real mouse have not been tried by hand. Exported build not checked (slice 6). Furniture cannot be placed yet.

**Temporary art notes:** the stand-in bed is blue, not the brief's red quilt. The user supplied Kenney Interface Sounds on 2026-12-08; six are in the temporary folder for slice 2, picked by filename and not yet auditioned.

**Published:** commit `3ccdb61` pushed to `origin/worktree-main-feature` on 2026-12-08 and confirmed on the remote. `main` is unchanged.

## Slice 2 record, 2026-12-08

**Paths:** `features/building/layout/` (item and surface definitions, layout data with the rules, world display), `features/building/builder/`, `features/building/items/` (desk, tray, book), `tests/test_building.gd`. Changed: `build_view.gd` (offers input to the builder, shelf buttons, controls card), `intro_home.gd` (surfaces, protected space, seeded desk), `docs/gameplay/intro-home.md`.

**Choices to review:**
- Three shelf buttons stand in for the catalogue until slice 4.
- The doorway path and sign space are protected now, ahead of slice 3, so the desk cannot trap Chibi.
- Furniture within 13 cm of a wall slides flush.
- Furniture follows the floor under the pointer; small things go on whatever is visibly under it.
- `,` / `.` turn the held item; with empty hands they still turn the view.

**Checks** (Godot 4.7.2, macOS, Apple M1, Forward Mobile, 1280x720; input injected by script):

| Check | Result |
| --- | --- |
| `test_building.gd`, headless and windowed: art sizes, edges, scenery, book and tray and desk handling, refusals, wall catch, grid, drag-turn, Done | Pass |
| `test_intro_home.gd`, `run_tests.gd`, `test_atlas_catalog.gd` | Pass |
| `test_menu_level_flow.gd`, desktop | Failed once ("First Steps Play should launch the creek bend"), then passed three runs in a row. Slice 2 does not touch that route; cause not found. |

LAN and mobile menu tests were not re-run.

**Not verified:** the feel by hand with a real mouse or trackpad, and the sounds by ear. No exported build.

**Not done yet:** delete, undo, save (slice 3).

**Playtest feedback, 2026-12-08:** the user is "loving it", and noted that indoors the sunlight looked as if there were no roof. Cause: shadow casting was off for the ceiling and roof (from slice 1). Turned on, so on foot the sun reaches indoors only through the door and window; building hides the roof and stays fully lit. Also fixed a flickering patch inside the door frame (plaster and trim shared a face). Compared fixed views before and after in Forward Mobile; `test_building.gd`, `test_intro_home.gd`, `run_tests.gd`, `test_atlas_catalog.gd` and `test_menu_level_flow.gd` pass.

**Approved:** 2026-12-08, after the user's playtest and the lighting fix ("Looks good").

**Published:** commit `de3a676` pushed to `origin/worktree-main-feature` on 2026-12-08 and confirmed on the remote. `main` is unchanged.

## Slice 3 record, 2026-12-08

**Paths:** new `features/building/layout/build_save.gd` and `tests/test_building_save.gd`. Changed: `build_layout.gd` (history, remove, save data), `builder.gd`, `build_view.gd` (Undo, Redo and Remove buttons, controls card), `intro_home.gd` (load, autosave, warnings), the two earlier tests (no save file), `docs/gameplay/intro-home.md`.

**Behaviour:** every accepted change saves to `user://homes/intro_home.json`, keeping the previous good file as `.bak`. A damaged file is set aside as `.damaged`. Copy duplicates one item, not what is on it. Remove acts on what is held, as the pack specifies.

**Checks** (Godot 4.7.2, macOS, Apple M1; input injected by script):

| Check | Result |
| --- | --- |
| `test_building_save.gd`: history, keep placing, copy, remove, reload, damaged and unwritable saves, removed desk stays removed, Chibi blocked by a desk | Pass |
| `test_building.gd`, `test_intro_home.gd`, headless and windowed | Pass |
| `run_tests.gd`, `test_atlas_catalog.gd`, `test_menu_level_flow.gd` (desktop) | Pass |

**Not done from the pack:** edit receipts with repeat and stale-edit rejection. Edits are applied directly in one process today; add this with networked building.

**For slice 4:** once things can stand in the garden, stop them being placed on top of Chibi waiting beside the pad.

**Not verified:** a restart of the actual game by hand, Cmd key shortcuts on a real keyboard, and an exported build.

**Approved:** 2026-12-08, after the user's playtest ("Looks good").

**Published:** commit `49b1183` pushed to `origin/worktree-main-feature` on 2026-12-08 and confirmed on the remote. `main` is unchanged.

## Slice 4 record, 2026-12-08

**Paths:** eight new folders in `features/building/items/`, `features/building/fitted_model.gd`, `features/building/view/build_catalogue.gd`, `tests/test_catalogue.gd`. Changed: item and surface definitions (catalogue tab, contact base, round top, backrest), `build_layout.gd`, `build_view.gd` (taller bar), `builder.gd`, `intro_home.gd`, the earlier building tests, `docs/gameplay/intro-home.md`.

**Behaviour:** card pictures are rendered from each item's own scene. Nothing can be placed where Chibi is waiting. Refusals now read "The bench doesn't go on the floor".

**Stand-in art:** the vase and strawberry pot are assembled from two models each; the mug is teal, the watering can grey and the lamp cream rather than the pack's colours; the stool is square-topped although its usable top is round.

**Checks** (Godot 4.7.2, macOS, Apple M1, Forward Mobile, 1280x720; input injected by script):

| Check | Result |
| --- | --- |
| `test_catalogue.gd`, headless and windowed: tab contents, bench picking, where items may go, a pot moved grass to bench to desk, jumping from a bench at the fence | Pass |
| `test_building.gd`, `test_building_save.gd`, `test_intro_home.gd` | Pass |
| `run_tests.gd`, `test_atlas_catalog.gd`, `test_menu_level_flow.gd` (desktop) | Pass |
| `test_building.gd`, windowed | Failed once at setting the desk down, then passed three runs in a row. Possibly the real pointer disturbing the injected one; not confirmed. |

**Not verified:** by hand with a real mouse, screens narrower or wider than 1280x720, and an exported build.

**Approved:** 2026-12-08, after the user's playtest ("Looks good").

**Published:** commit `1564057` pushed to `origin/worktree-main-feature` on 2026-12-08 and confirmed on the remote. `main` is unchanged.

## Slice 5 record, 2026-12-08

**Paths:** seven new folders in `features/building/items/` (cabinet, crate, keepsake, rug, planter, daisy, lavender), `features/building/layout/build_finish_def.gd`, `tests/test_special_items.gd`. Changed: item and surface definitions (finishes, rug, stack limit, sockets, shelf headroom), the book, bench and cushion definitions (finishes), `build_layout.gd`, `build_world.gd`, `builder.gd`, `build_view.gd`, `build_catalogue.gd`, `intro_home.gd`, `test_building.gd`, `test_catalogue.gd`, `docs/gameplay/intro-home.md`.

**Choices to review:**
- Clicking a colour name for something already placed recolours it at once, as one undoable edit. The pack asks for preview then confirm; `R` does that. Reaching for the button would otherwise drag the item off its spot.
- The Look inside button appears whenever a cabinet is placed, and `I` does the same.
- Colours on stand-in art paint over the whole model, except the book, where only the cover changes.

**Checks** (Godot 4.7.2, macOS, Apple M1, Forward Mobile, 1280x720; input injected by script):

| Check | Result |
| --- | --- |
| `test_special_items.gd`, headless and windowed: the pack's six arrangements and their deliberate failures, colours, reload, jumping from stacked crates at the fence | Pass |
| `test_catalogue.gd`, `test_building.gd`, `test_building_save.gd`, `test_intro_home.gd` | Pass |
| `run_tests.gd`, `test_atlas_catalog.gd`, `test_menu_level_flow.gd` (desktop) | Pass |

**Known gap:** the walls are checked for things standing on the floor, not for a handle or spout overhanging furniture, so one on a desk pushed flush could poke into the wall.

**Not verified:** by hand with a real mouse, other screen sizes, and an exported build.

**Approved:** 2026-12-08, after the user's playtest ("Looks good").

**Published:** commit `7e9da6c` pushed to `origin/worktree-main-feature` on 2026-12-08 and confirmed on the remote. `main` is unchanged.

## Merge to main, 2026-12-08

The user asked for slices 1 to 5 to be pushed to `main`, ahead of slice 6, with a note that the borrowed assets must be replaced. Added that note to `README.md` and `assets/temp_placeholder/README.md`. Still open from slice 6: an exported build has not been checked.

## Slice 6 record, 2026-12-08

**Export check** (Godot 4.7.2, macOS, Apple M1): exported the data pack with the `Windows Desktop` preset (`--export-pack`) and ran it from an empty folder, with only the Terrain3D library beside it as a real export would have. No export templates are installed here, so no executable or APK was built.

| Check | Result |
| --- | --- |
| From the pack, headless: `test_intro_home`, `test_special_items`, `test_catalogue`, `test_building`, `test_building_save`, `test_menu_level_flow` | Pass |
| From the pack, drawn (Forward Mobile): models, catalogue pictures and colours seen in screenshots | Pass |
| In the project: the building tests, `run_tests`, `test_atlas_catalog`, `test_menu_level_flow` desktop and `--mobile-menu`, LAN transport, First Steps host and guest | Pass |

**Fixed:** repainting rebuilt colour materials on every change and logged `Parameter "material" is null`. Each colour now shares one material (`build_world.gd`); the message is gone.

**Windowed tests are not reliable on a machine in use:** some runs stalled or failed. One screenshot showed the real mouse had moved the held item away from where the test pointed; screenshots also stalled for up to a minute or more. The same tests passed headless every time.

**Gameplay page and asset list:** reviewed. `pictureframe_medium.gltf` and `flower_B.gltf` in the temporary folder are unused.

**Still open:** Windows and Android builds on real devices; `test_atlas_join_by_ip_ui` (fails, predates this work by code reading); handles or spouts overhanging furniture can enter a wall; screen sizes other than 1280x720; touch and controller building.

**Approved:** 2026-12-08, the user asked for slice 6 to be pushed to `main` ("Yes, push to main").
