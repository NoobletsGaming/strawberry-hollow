# Rooftop Gym portrait and book repair

Owner: Codex. Checkpoint 1 of 3. Plan approved on 2026-12-04. Implementation verified and checkpoint approved on 2026-12-05.

## Player experience

The Rooftop Gym map shows the active character's customized face at their current position. Hovering reveals their in-game name. The existing map zoom, pan, and waypoint Travel flow continue to work when a player stands near a waypoint. The journal's binding and top edge look continuous around the tabs.

## Starting points and dependencies

- The [Atlas postcard](../ui/menu/atlas/atlas_postcard.gd) and [portrait renderer](../ui/menu/character/chibi_thumbnail.gd) already render saved styles and colors. The [runner's rig binder](../features/runner/animation/chibi_rig_binder.gd) resolves the appearance applied in the level.
- [Rooftop map](../ui/menu/journal/rooftop_map_view.gd), [map projection](../levels/rooftop_gym/map/rooftop_map_projection.gd), and [Rooftop controller](../levels/rooftop_gym/scripts/rooftop_gym_controller.gd) own map presentation, coordinate conversion, and gameplay travel.
- The shared [desktop book](../ui/menu/art/pause_journal/desktop_book.png) already shows the doubled edge near the top of the center binding in the source image. [Book art selection](../ui/menu/options/options_content.gd) also serves Title Options and the compact journal.

## Tasks and acceptance

- [x] Reuse the Atlas face renderer and cache. Bind the runner's resolved appearance and character name to a reusable map marker. Resolve its position through the existing map projection on open and after travel.
- [x] Keep the marker a readable size at different zoom levels. Let hover, keyboard focus, and touch reveal the name through the corresponding map interaction. Check that both the player name and the waypoint remain reachable where the markers meet.
- [x] Repair the damaged pixels and alpha at the top of the shared desktop book. Preserve the original fold and tab spacing. Check the compact variant for the same artifact.
- [x] Verify from Title → Play → Atlas → Rooftop Gym → Map with a recognizable customized character. Compare the pre-repair and repaired book at the same viewport in Map, Gear, and Title Options. Exercise hover, drag, zoom, a nearby pin, and Travel. Run the gameplay suite and menu flow checks.

## Evidence and review

The user approved the plan on 2026-12-04 and approved the verified result for commit and push on 2026-12-05. The dedicated checkpoint commit containing this record is **Add Rooftop map portraits and repair journal art**, with `origin/main` as its push destination. [Per-level LAN](2026-12-04-level-lan.md) is the next checkpoint.

### 2026-12-04 desktop book repair

The [shared desktop PNG](../ui/menu/art/pause_journal/desktop_book.png) now has a local repair over the duplicated notch. The decoded 1280 × 720 image differs by 544 pixels within x=606–637 and y=104–120, including 13 alpha changes. The fold and floral art outside that area retain their original pixels. The compact book top showed a clean binding in source and in the original landscape-touch screenshot. Godot 4.7.2 imported the repaired texture. [Original detail](/C:/Users/count/AppData/Local/Temp/chibi_desktop_book_top_before_zoom.png) · [Repaired detail](/C:/Users/count/AppData/Local/Temp/chibi_desktop_book_top_after_raw_zoom.png)

### 2026-12-05 rendered and gameplay verification

The [Rooftop controller](../levels/rooftop_gym/scripts/rooftop_gym_controller.gd) supplies the runner's actual position, display name, and resolved appearance. The [map view](../ui/menu/journal/rooftop_map_view.gd) reuses the Atlas portrait renderer and uses the same projection as the waypoints. At the spawn and subsequent arrivals the badge moves aside when needed and a leader connects it to its location. The badge retains its size during zoom. Hover, keyboard focus, and tap reveal the saved name. A blank touch dismisses the name. [Player-facing map controls](../docs/gameplay/rooftop-gym-map.md)

The normal [menu and level route](../tests/test_menu_level_flow.gd) passed with Juniper, a saved custom character with Jade's face and blue Shaun hair. The test exercised the name reveal, zoom, pan, the Flow overlap, the directional path from Swim to Zoom and Travel, and all five travels with position refresh on reopen. Rendered tests used Windows, Godot 4.7.2, Forward Mobile, Vulkan 1.4.357, and an RTX 4070 Ti SUPER at 1280 × 720 desktop and 844 × 390 simulated landscape touch. [Desktop portrait](/C:/Users/count/AppData/Local/Temp/chibi-map-portraits-checkpoint/after/desktop-rooftop-map-player-name.png) · [Touch portrait](/C:/Users/count/AppData/Local/Temp/chibi-map-portraits-checkpoint/after/touch-rooftop-map-player-name.png) · [Desktop run](/C:/Users/count/AppData/Local/Temp/chibi-map-portraits-checkpoint/after/desktop-final.log) · [Touch run](/C:/Users/count/AppData/Local/Temp/chibi-map-portraits-checkpoint/after/touch.log)

The repaired top edge was checked against the original at matching viewport sizes in Map, Gear, and Title Options. The desktop binding looks continuous beneath the tabs and on the title book. The compact art retains its own top edge. [Original Title Options](/C:/Users/count/AppData/Local/Temp/chibi-map-portraits-checkpoint/before/title-desktop-audio.png) · [Repaired Title Options](/C:/Users/count/AppData/Local/Temp/chibi-map-portraits-checkpoint/after/title-desktop-audio.png) · [Repaired Gear](/C:/Users/count/AppData/Local/Temp/chibi-map-portraits-checkpoint/after/desktop-journal-gear.png)

The headless menu route passed and the final isolated gameplay run passed all 420 checks. The baseline and checkpoint rendered menu runs both reported the existing Godot ObjectDB cleanup warning after exit. [Final gameplay run](/C:/Users/count/AppData/Local/Temp/chibi-map-portraits-checkpoint/after/gameplay-final-solo.log)
