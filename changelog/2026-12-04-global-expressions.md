# Global Expressions menu · 2026-12-04

**Owner** Codex chat · **Status** Implemented, verified and player-approved.

## Player experience

Players can open Expressions while playing anywhere in Chibi. The touch button is easy to recognize, sits in the same safe-area position on every map, and fits the action controls around it. First Steps Valley and Rooftop Gym are the two enabled Atlas destinations today. New playable maps receive the menu through the shared local-player HUD composition.

## Baseline and starting files

- [Rooftop Gym controller](../levels/rooftop_gym/scripts/rooftop_gym_controller.gd) creates the only picker. [First Steps Valley](../levels/first_steps/scripts/first_steps_valley_controller.gd) already prepares the shared runner's face transitions. [Atlas destinations](../config/roaming_atlas.json) identify the currently playable maps.
- The [Expressions picker](../ui/emoji_picker.gd) uses a paper-colored pill with a full-color preview. It delegates requests to the runner-local [ExpressionDirector](../features/runner/expressions/scripts/expression_director.gd). [Touch controls](../ui/hud/touch_controls.gd) use the shared [round control treatment](../ui/hud/touch_control_circle.gd) and safe-area layout.
- Both maps use the [shared runner scene](../features/runner/chibi_runner.tscn). The [scene generator](../tools/build_parkour_scenes.gd) owns that scene. [World architecture](../docs/references/world-architecture.md) describes local actor state and scoped UI ownership.

## Work and acceptance

- [x] Approve the shared-HUD plan, button concept, and placement. The player chose the cream smiling thought cloud below Pause.
- [x] Give the shared local-player HUD one picker and bind it after the runner's expression director is ready. Retire the Rooftop-only instantiation. Reuse the picker, safe-area layout, input hints and HUD styling through the shared runtime scripts.
- [x] Integrate the chosen touch button with the Expressions accessibility name and desktop input. Verify Face, Cloud and Both, timed and held choices, Auto, input restoration, Pause, simulated Android Back, focus loss and map travel. Verify the local picker for the Valley host and the guest.
- [x] Verify through Title and Atlas into each map in the desktop and simulated landscape-touch routes. Check safe-area separation from Pause across the reference, Fold5 and tablet layouts. Run the core, menu-flow, manual expression and interruption tests. Verify the Windows release and the signed Android package. Physical Android play remains pending.
- [x] Update the gameplay, world architecture and desktop/mobile references to describe the common entry.
- [x] Record verification, player approval, and authorization for the dedicated commit and push to `origin/main`.

**Player-visible check.** Both current maps show one Expressions entry in the same touch HUD position. A player can open it, choose a face or thought cloud, and return to movement and camera control. On desktop, Shift+F opens the same picker, and F also opens it during ordinary play.

## 2026-12-04 · Design review

The user requested a better visual match for the in-game touch button and specified that Expressions is a global gameplay feature for all maps. The current Rooftop capture was inspected at 1280 × 720 and the simulated Fold5 cover layout at 2316 × 904. First Steps has no picker in the current source. The concepts use the top-right slot below Pause so the location can stay consistent across maps. Runtime review and approval are pending. [Button concepts and touch baseline](C:/Users/count/.codex/visualizations/2026/12/04/01a241c5-f583-7f53-a33b-3788c1e08c48/chibi-expressions.html)

## 2026-12-04 · Plan approval

The player approved the cream thought cloud below Pause and shared HUD ownership across all playable maps. Final runtime review follows verification.

First Steps already uses **F** to confirm placement while a preview is active. Preserve that command and provide **Shift+F** as the keyboard path to Expressions during placement.

## 2026-12-04 · Implementation

- The [shared HUD](../ui/hud/touch_controls.gd) creates one [picker](../ui/emoji_picker.gd) after [runner initialization](../features/runner/movement/parkour_controller.gd). The previous Rooftop-only creation was removed. The 64-unit touch circle uses the [shared control drawing](../ui/hud/touch_control_circle.gd) and sits 16 units below Pause at the standard scale. Both hit regions follow safe-area scaling.
- The desktop entry displays Shift+F. Plain F still opens the picker when placement does not consume it. The menu returns gameplay input on close, and the HUD handles the Android Back quit guard for the overlay.
- Local verification uses an isolated checkout of `dc7759f` with the Expressions changes so concurrent sprint, Atlas, terrain and theme edits stay in the working tree.

## 2026-12-04 · Verification

- Godot 4.7.2 ran in Windows Forward Mobile on an NVIDIA GeForce RTX 4070 Ti SUPER with Vulkan 1.4.357 and driver 621.24. The rendered desktop route passed at 1280 × 720. Simulated landscape touch passed at 1280 × 720, 2316 × 904, 2176 × 1812 and 2960 × 1848, with separate padded touch targets below Pause. The normal route opened both maps from Title and Atlas. [Desktop capture](C:/Users/count/.codex/visualizations/2026/12/04/01a241c5-f583-7f53-a33b-3788c1e08c48/expressions-verification/desktop/desktop-rooftop_gym-expressions-open.png) · [Rooftop touch capture](C:/Users/count/.codex/visualizations/2026/12/04/01a241c5-f583-7f53-a33b-3788c1e08c48/expressions-verification/touch/touch-rooftop_gym-expressions-open.png) · [Valley touch capture](C:/Users/count/.codex/visualizations/2026/12/04/01a241c5-f583-7f53-a33b-3788c1e08c48/expressions-verification/touch/touch-first_steps_valley-expressions-open.png) · [Landscape touch log](C:/Users/count/.codex/visualizations/2026/12/04/01a241c5-f583-7f53-a33b-3788c1e08c48/expressions-verification/touch-rendered-final.log)
- The gameplay suite passed 412 checks. The desktop and touch headless menu routes, manual expression and interruption checks passed. The Valley keyboard check verified F for placement and Shift+F for Expressions with the preview active. Simulated Android Back closed only Expressions, restored the quit policy after the guard, and focus loss restored gameplay input. The two-process LAN route verified one local picker for the host and one for the guest. The menu and gameplay runs logged the known Godot shutdown cleanup diagnostics. [Gameplay](C:/Users/count/.codex/visualizations/2026/12/04/01a241c5-f583-7f53-a33b-3788c1e08c48/expressions-verification/gameplay-final.log) · [Manual expressions](C:/Users/count/.codex/visualizations/2026/12/04/01a241c5-f583-7f53-a33b-3788c1e08c48/expressions-verification/manual-final.log) · [Interruptions](C:/Users/count/.codex/visualizations/2026/12/04/01a241c5-f583-7f53-a33b-3788c1e08c48/expressions-verification/interruptions-final.log) · [LAN host](C:/Users/count/.codex/visualizations/2026/12/04/01a241c5-f583-7f53-a33b-3788c1e08c48/expressions-verification/lan-final/host.log) · [LAN guest](C:/Users/count/.codex/visualizations/2026/12/04/01a241c5-f583-7f53-a33b-3788c1e08c48/expressions-verification/lan-final/guest.log)
- The Windows release started at Title. The isolated export-pack probe opened each map and exercised its 20-choice picker. The Android arm64 debug APK verified with v2 and v3 signing and contains the shared HUD scripts and 20 preview resources. Physical Android play remains pending because no device was connected. [Windows review build](C:/Users/count/.codex/visualizations/2026/12/04/01a241c5-f583-7f53-a33b-3788c1e08c48/expressions-verification/exports/windows/Chibi.exe) · [Windows pack probe](C:/Users/count/.codex/visualizations/2026/12/04/01a241c5-f583-7f53-a33b-3788c1e08c48/expressions-verification/exports/windows-pack.log) · [Android package verification](C:/Users/count/.codex/visualizations/2026/12/04/01a241c5-f583-7f53-a33b-3788c1e08c48/expressions-verification/exports/android-apk-verification.log)

## 2026-12-04 · Player approval

The player approved the verified shared Expressions menu and cream thought cloud below Pause. They authorized the dedicated commit and push to `origin/main`. Physical Android play remains pending.
