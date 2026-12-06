# Rooftop Gym map and waypoints · 2026-12-04

## Player intent

Open **Map** from the Rooftop Gym pause journal or press **M** to see the whole rooftop from directly overhead. The rendered deck, pool, towers, and apparatus show where the five practice areas are. Each existing shortcut destination has a named pin. Select a pin to see its name, then choose **Travel** to resume play at that practice area. The separate Travel button keeps a tap, focus change, or drag from moving Chibi by itself.

Scroll around the cursor or pinch around two fingers to zoom. Drag or swipe to pan in either direction as the map exceeds its frame. Start at the whole-rooftop view, with the close-up limited to 1.6× the opening scale to match the Atlas. Keep the journal tabs and Resume available while viewing the map.

## Starting point and dependencies

- The [pause journal](../ui/menu/journal/pause_journal.gd) drew the same woodland illustration and labels for both levels. [TouchControlsHUD](../ui/hud/touch_controls.gd) owns the pause state, **M** shortcut, and in-game touch forwarding. The [world architecture](../docs/references/world-architecture.md) places destination data and travel authority with the loaded Rooftop Gym.
- [RooftopGymController](../levels/rooftop_gym/scripts/rooftop_gym_controller.gd) stored five local spawn positions, polled Shift+1–5, and applied the runner, camera, and tower fall-meter reset on a physics tick. [Project input settings](../project.godot) defined the five debug actions. Gameplay checks already used `teleport_to_zone()` to reach fixtures.
- The [playable gym](../levels/rooftop_gym/rooftop_parkour_gym.tscn) and [its generator](../tools/build_parkour_scenes.gd) own the course geometry. Use a repeatable Godot orthographic render of this scene and record the projection bounds with the map. Display the exported texture in the journal to avoid a second 3D render or GPU readback during pause.
- The [Atlas preview](../ui/menu/atlas/atlas_preview.gd) supplies working zoom, pan, and pinch behavior. [MenuTouchPointer](../ui/hud/menu_touch_pointer.gd) promotes one finger to a GUI pointer. The [Atlas checkpoint](2026-12-04-atlas-zoom.md) documents why the native Android scroll deadzone must be handled for a symmetric pinch. Use Godot 4.7 and the existing Forward Mobile pipeline and input APIs. No plugin or new external dependency is needed.

## Plan and acceptance

- [x] Approve the player interaction. The pins provide fast travel on an explicit **Travel** action and replace the Rooftop Gym's Shift+1–5 shortcuts.
- [x] Bake the top-down map from the playable Rooftop Gym. Keep the roof and landmarks legible, exclude the runner and HUD, and document the regeneration command and framing. Use the same projection to place pin tips at their actual rooftop coordinates in desktop and landscape-touch layouts.
- [x] Bind the Rooftop map data through the HUD. Give Flow, Vaults & Slides, Wall-Run & Beveled Ledges, Dynamic Climb, Aerial Apparatus, and Swim Training Basin pins at the five existing arrival points. Use the level controller's queued travel/reset path, resume only after accepting a valid request, and remove the five Rooftop shortcuts. Keep First Steps debug station starts, the indexed gym test entry point, and the gym's fall recovery working. Document the approved map and travel controls in the gameplay docs and index.
- [x] Apply the Atlas interaction rules. Wheel and pinch anchor at the cursor or moving midpoint within bounds. Drag and swipe pan within the map frame. Keep pin targets readable, reveal focused pins for keyboard and controller, and cancel a pending pin press when a drag or pinch takes over. Clear gesture state on page exit, focus loss, and resume. Scope the native Android pinch handling to active map interaction.
- [x] Verify through the normal title and Atlas route in [menu-flow regression](../tests/test_menu_level_flow.gd) and run the [gameplay suite](../tests/run_tests.gd). Check all five pins against their projected arrivals and exercise travel to each, including runner and camera recovery. Check both zoom limits, bounded panning, drag and pinch cancellation, keyboard and controller focus, pause and resume, removed shortcuts, and First Steps Map routing. Capture opening and close-up views in Windows Forward Mobile desktop and simulated landscape touch. Verify the texture in an exported pack and exercise native Android pinch on an available device or emulator, recording platform, renderer, resolution, captures and any deferred checks.
- [ ] Present the integrated verification for user review. After acceptance, reread the tracker, review the scoped staged diff, publish a dedicated commit to the current tracking branch, and confirm the remote contains it.

## 2026-12-04 · Planning

Owner Rooftop Gym map Codex chat. Inspected the current pause map, Atlas navigation, gym generator and travel controller, input bindings, and menu-flow coverage. The player approved the overhead render, Atlas-style zoom and pan, and replacement of the Rooftop Shift+1–5 shortcuts with five pins and an explicit Travel button.

## 2026-12-04 · Implementation

The [gym controller](../levels/rooftop_gym/scripts/rooftop_gym_controller.gd) exposes the five existing destinations and queues travel on the normal physics path. The [HUD](../ui/hud/touch_controls.gd) binds map data and lets the active map claim raw touches before the single-pointer bridge. Rooftop no longer polls the debug shortcuts. The first four actions also drive the debug-only First Steps station starts and still serve that purpose. The unused fifth action was removed from [project settings](../project.godot). [Rooftop map controls](../docs/gameplay/rooftop-gym-map.md)

The [map baker](../tools/bake_rooftop_gym_map.gd) rendered the playable gym from directly overhead at 2160 × 1600 on Windows with Godot 4.7.2, Forward Mobile, Vulkan 1.4.357, and an RTX 4070 Ti SUPER. It excludes Chibi, pickups, particles, and in-world text. Bake-only lighting gives the apparatus short shadows. The [projection](../levels/rooftop_gym/map/rooftop_map_projection.gd) covers 105.3 × 78 m centered at XZ (6, −10), with −Z toward the top. [Rendered map](../levels/rooftop_gym/map/rooftop_gym_map.png)

Rebuild the texture from the project root with the installed graphical Godot executable and import it with the editor.

```powershell
godot --path . --script res://tools/bake_rooftop_gym_map.gd
```

The [map view](../ui/menu/journal/rooftop_map_view.gd) clips the baked map and its named pins to the left page and keeps the selection and Travel control on the right. Focus reveals clipped pins during keyboard and controller navigation. The journal keeps the First Steps woodland map and gives the active Rooftop view the same [Android pinch handling](../ui/hud/android_map_touch.gd) as the Atlas. [Journal integration](../ui/menu/journal/pause_journal.gd)

## 2026-12-04 · Verification

### Windows desktop and landscape touch

The normal startup, Atlas, and Rooftop route passed in Godot 4.7.2 Forward Mobile on Windows with Vulkan 1.4.357 and an RTX 4070 Ti SUPER. Rendered runs used 1280 × 720 desktop and 844 × 390 simulated landscape touch. Headless desktop and responsive-layout touch runs also passed. The route verified projected pin tips, travel and camera recovery for all five areas, both zoom limits, pan bounds, drag and pinch cancellation, keyboard and controller focus, and the absence of the old Rooftop shortcuts. It also checked the First Steps Map illustration. A baseline comparison reproduced the menu harness's exit-time ObjectDB warning. All 23 First Steps developer-start checks passed. [Desktop opening](/C:/Users/count/AppData/Local/Temp/chibi-rooftop-review/desktop-rooftop-map-opening.png) · [Desktop close-up](/C:/Users/count/AppData/Local/Temp/chibi-rooftop-review/desktop-rooftop-map-1_6x.png) · [Touch opening](/C:/Users/count/AppData/Local/Temp/chibi-rooftop-review/touch-rooftop-map-opening.png) · [Touch close-up](/C:/Users/count/AppData/Local/Temp/chibi-rooftop-review/touch-rooftop-map-1_6x.png)

The final full gameplay suite reported 420 passed and zero failed. `git diff --check` passed. [Gameplay log](/C:/Users/count/AppData/Local/Temp/chibi-rooftop-review/gameplay-final.log)

### Signed Android debug export

The packaged map texture loaded through Title → Atlas → Rooftop Gym → Pause → Map on an Android 17 emulator at 1200 × 540. Godot 4.7.2 used Forward Mobile through Vulkan 1.2.0 on Goldfish GFXStream and SwiftShader. Two indexed Android touchscreen contacts spread and contracted around a fixed midpoint. All 3,942 sampled map pixels matched after contraction to 100% and after repeating the 160% limit. A one-finger swipe panned at 160%. Tapping the Swim Training Basin pin selected it and Travel returned Chibi to its dry approach. Physical-device coverage remains pending. [Android opening](/C:/Users/count/AppData/Local/Temp/chibi-rooftop-review/android-final-rooftop-map-opening.png) · [Android close-up](/C:/Users/count/AppData/Local/Temp/chibi-rooftop-review/android-final-rooftop-map-zoomed.png) · [Android panned](/C:/Users/count/AppData/Local/Temp/chibi-rooftop-review/android-final-map-panned.png) · [Basin arrival](/C:/Users/count/AppData/Local/Temp/chibi-rooftop-review/android-final-rooftop-map-travel.png)

## 2026-12-04 · Player review

The first pass was implemented and verified. The player reviewed it and requested layout and marker changes before checkpoint acceptance. The dedicated commit and push follow acceptance of the revision.

## 2026-12-04 · Two-page map revision

### Player intent

Open a single continuous Rooftop map across both journal pages, below the top flowers. Center the **Rooftop Gym** title above the left page. See the whole roof at 100%, with clouds filling the visible space outside the rendered roof. Pan with a drag or swipe and zoom up to 160% with the wheel, pinch, or a vertical slider in the bottom right.

The five destinations start as small faded-pink dots with circular outlines. Hovering deepens a marker to the warmer red from the journal buttons and reveals its area name in a tooltip. Selecting a marker turns just that marker into a pin and opens a parchment card at the lower right with the selected area name and **Travel**. The slider stays reachable beside the card, with **Resume** below the map. Touch users see the name as soon as they tap to select.

### Starting point and dependencies

- The [current map view](../ui/menu/journal/rooftop_map_view.gd) puts the map on the left, uses an always-visible selection panel and horizontal zoom buttons on the right, and enlarges all five pins with map zoom. Each pin already has a tooltip label, which can supply the hover text. The [journal layout](../ui/menu/journal/pause_journal.gd) owns the responsive book frame, tabs, and Resume safe area.
- Keep the orthographic [map projection](../levels/rooftop_gym/map/rooftop_map_projection.gd) and existing waypoint coordinates. Use an Atlas-style stationary cloud layer beneath the map, with cloud color reaching the roof edge through transparent margins in the bake. Keep the layer inside the same clip as the map and use the [journal paper style](../ui/hud/paper_status_card.gd) for the selection card and tooltip.
- Use Godot 4.7 Controls and the existing Forward Mobile and touch-pointer paths. A vertical slider can call the same bounded zoom operation as wheel and pinch. Route contacts that begin on the slider or parchment through the GUI first and keep a map drag or pinch owned by the map until release. No additional plugin is needed.

### Plan and acceptance

- [x] Approve the revised two-page framing, cloud treatment, slider placement, and marker states.
- [x] Refit the clipped map across the book below both top flowers on desktop and landscape touch, with the title centered on the left page. Keep the entire roof visible at 100% and fill exposed map margins with clouds. Bound the zoomed pan using the two-page map area so both axes can move where there is room and a pan cannot lose the roof entirely. Keep the map image and the waypoint anchors on the same projection.
- [x] Put the vertical zoom slider in the lower right and synchronize it with the existing 100–160% wheel and pinch range. Draw small dot-and-ring markers at a consistent screen size while zooming. Use faded button pink at rest and saturated button red on hover, and show the waypoint name in a tooltip that stays inside the available view. Show the pin shape only for the selected marker. Use an accessible focus cue for keyboard and controller users and keep touch selection easy.
- [x] Put a parchment card beside the slider when a marker is selected. Fit the longest waypoint label and Travel while keeping the slider, Resume, and map controls reachable. Give the card and slider priority over map gestures within their bounds. Keep selection separate from travel and keep the existing destination and camera recovery behavior. Update the gameplay controls page.
- [x] Rerun the [normal menu route](../tests/test_menu_level_flow.gd) on desktop and simulated landscape touch and repeat the [gameplay suite](../tests/run_tests.gd). Verify flower clearance, two-page framing, cloud margins, slider limits and synchronization, marker hover and selection, tooltip at viewport edges, overlay input ownership, focus and travel to all five areas. Capture no-selection, hover, selection, and panned close-up views in Forward Mobile. Check native touch slider and pinch on an available Android target and record any remaining device coverage.
- [x] Review the accepted visual direction against the rendered implementation, review the staged checkpoint, and publish the dedicated commit to the current tracking branch.

The player reviewed the updated mockup with the title centered on the left page and approved shipping that design. This is the visual reference for implementation. The review frame shows hover and selection together. [Approved desktop mockup](/C:/Users/count/.codex/generated_images/01a242a8-41dc-7d12-a72e-ed03b6390246/exec-320c2878-ed88-495f-ad81-50882a78ba0a.png)

### Map artwork

The existing [bake tool](../tools/bake_rooftop_gym_map.gd) now renders transparent margins around the roof. A graphical bake passed in Godot 4.7.2 Forward Mobile on Windows with Vulkan 1.4.357 and an RTX 4070 Ti SUPER. The 2160 × 1600 roof retained its projection, lighting, and landmarks. Samples outside the roof had alpha 0, with alpha 255 on the deck and pool. The new 1672 × 941 static backdrop was generated with built-in ImageGen using the approved mockup as the style reference. [Cloud artwork](../levels/rooftop_gym/map/rooftop_map_cloud_cover.png) · [Transparent roof render](../levels/rooftop_gym/map/rooftop_gym_map.png)

Cloud artwork prompt

> Create only a soft cloud-cover background for a cozy rooftop gym map. Use the supplied image only as a style and palette reference for the clouds at the far left and far right sides of the map aperture. Polished soft digital painting with gentle watercolor-like blending; puffy rounded cloud shapes; pastel and airy. Wide landscape canvas with layered rounded cloud banks mainly along the left and right edges, smaller wisps reaching inward, and a mostly clear, softly luminous center for the rooftop map. Diffuse warm daylight. Cream, blush pink, pale peach, and faint lilac with soft shaded transitions. Entire canvas fully opaque and static. No map, roof, buildings, scenery, plants, objects, border, horizon, sun, stars, interface, paper, journal, text, labels, markers, pins, slider, controls, cursor, or watermark.

### Implemented layout and input

The map uses a single clipped viewport across the pages. The actual orthographic roof keeps its proportions and waypoint alignment, and clouds fill the exposed space. The book crease, slider, and Travel card stay in page space while the roof pans. Markers maintain a consistent visible size as the map zooms, and focus reveals markers clipped by the viewport or an overlay. The journal activates map input when the map becomes visible after the pause-backdrop capture, including when **M** opens it directly. [Map view](../ui/menu/journal/rooftop_map_view.gd) · [Journal binding](../ui/menu/journal/pause_journal.gd) · [Gameplay controls](../docs/gameplay/rooftop-gym-map.md)

### Revision verification · Windows

Rendered normal-entry routes passed at 1280 × 720 desktop and 844 × 390 simulated landscape touch in Godot 4.7.2 Forward Mobile on the RTX 4070 Ti SUPER with Vulkan 1.4.357. Desktop headless and responsive-layout headless routes also passed. The tests exercised the direct **M** shortcut, centered slider zoom, wheel and moving-midpoint pinch anchors, both pan axes, clipped focus and hover, overlay input handling, and all five waypoint arrivals. The full suite passed all 420 checks, and all 23 First Steps developer-start checks passed. The menu route reproduced its baseline exit-time ObjectDB warning. One gameplay run reported an exit-time cleanup warning after passing all checks. A verbose fixed-60-FPS rerun passed all 420 checks and completed without that ObjectDB/resource warning. [Desktop opening](/C:/Users/count/AppData/Local/Temp/chibi-rooftop-review/two-page/desktop-rooftop-map-no-selection.png) · [Desktop hover and selection](/C:/Users/count/AppData/Local/Temp/chibi-rooftop-review/two-page/direct-selected-hover.png) · [Desktop panned view](/C:/Users/count/AppData/Local/Temp/chibi-rooftop-review/two-page/desktop-rooftop-map-panned-close-up.png) · [Landscape touch selection](/C:/Users/count/AppData/Local/Temp/chibi-rooftop-review/two-page/touch-rooftop-map-selected.png) · [Gameplay log](/C:/Users/count/AppData/Local/Temp/chibi-rooftop-review/two-page/gameplay-final.log)

### Revision verification · Android

A signed debug APK ran on an Android 17 emulator at 1200 × 540 using Godot 4.7.2 Forward Mobile, Vulkan 1.2.0, and Goldfish GFXStream with SwiftShader. The **M** route opened the live map after launch through the Atlas. A native touchscreen drag reached 160% on the slider, a one-finger swipe panned the roof, and a two-finger pinch restored 100%. All 8,690 sampled map pixels matched the opening view after the pinch. Tapping the basin marker and **Travel** reached its dry approach. Physical Android device coverage remains pending. [Android slider](/C:/Users/count/AppData/Local/Temp/chibi-rooftop-review/two-page/android-final-slider-max.png) · [Android panned view](/C:/Users/count/AppData/Local/Temp/chibi-rooftop-review/two-page/android-final-panned.png) · [Android selection](/C:/Users/count/AppData/Local/Temp/chibi-rooftop-review/two-page/android-final-selected.png) · [Basin arrival](/C:/Users/count/AppData/Local/Temp/chibi-rooftop-review/two-page/android-final-arrival.png)

### Release

The player approved the updated mockup and authorized shipment. The dedicated `Add the Rooftop Gym waypoint map` commit records this checkpoint for the `origin/main` tracking branch.
