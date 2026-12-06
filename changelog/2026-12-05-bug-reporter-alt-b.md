# Alt+B for Windows bug reports

## Player intent

Open **Report a Bug** with **Alt+B** during live play, in the in-game journal, or on the title screen. Capture the moment in the game, then save the screenshot, notes, and diagnostics in the existing shared report folder. After closing the reporter, mouse look works again in live play and the cursor remains available in a paused menu.

## Plan

- [x] Change the Windows reporter action to **Alt+B** in [project settings](../project.godot) and update the [desktop verification guide](../docs/references/desktop-mobile-verification.md). Keep the existing rendered Windows export gate and the report workflow. Check that holding B generates one dialog and that typing B after release works in report notes.
- [x] Coordinate temporary Alt pointer release with input restoration between [ChibiInput](../features/runner/movement/chibi_input.gd) and the [reporter](../settings/debug_bug_reporter.gd). Account for releasing Alt while the report owns input, including both release orders. Preserve Alt alone for interacting with the HUD, and preserve the pause journal's cursor and focus.
- [x] Run the gameplay suite. In Godot 4.7.2 on Windows Forward Mobile, build debug and release and use Title → Play → Atlas to verify the shortcut in live Rooftop Gym and First Steps Valley and in the pause journal. Check screenshot content, one save in a scratch report folder, cancel and close, mouse look after returning to play, and Alt alone. Record the actual renderer, driver, viewport, build, and results. Provide the debug build for user review before closing the checkpoint.

Godot's existing input map and runner input cover this change. The current Windows exports and report bundles provide the verification entry points.

## 2026-12-05 · Planning

At main revision 6fa18cd, the user reported that Shift+B works from the journal and fails in active play on their keyboard. A simulated Windows key chord opened the reporter during their Rooftop Gym session, so the input failure and Shift sprint involvement are unconfirmed. Alt already reveals the cursor in ChibiInput. The reporter snapshots the mouse mode and suspends runner input, so this rebind needs to account for the Alt release while the dialog is open. The user proposed Alt+B. Awaiting approval to implement, then user review of the verified build.

## 2026-12-05 · Implementation approval

The user approved Alt+B and asked to try a new build after verification in gameplay. Build the review exports in separate local folders so the existing playtest session can stay available.

## 2026-12-05 · Implementation and verification

- Set Alt+B in the Windows bug report action. ChibiInput checks whether Alt is held when the dialog gives back control. The reporter restores its saved mouse mode on screens without active runner input. [Project settings](../project.godot) · [Runner input](../features/runner/movement/chibi_input.gd) · [Reporter](../settings/debug_bug_reporter.gd) · [Windows verification guide](../docs/references/desktop-mobile-verification.md)
- Exported local Windows debug and release review builds from the 6fa18cd checkout with this change. On Godot 4.7.2, Windows Forward Mobile, Vulkan 1.4.357, RTX 4070 Ti SUPER, 1280 × 720, Alt+B opened from the debug title, live First Steps Valley, and the Valley pause journal. The debug report captured and saved the Valley screenshot with a note and diagnostics in a scratch folder. Cancel returned to the still-paused journal. The release build opened from live Rooftop Gym and gave back camera input after closing. Both levels were entered through the Atlas. The Valley used a temporary solo QA override to avoid opening its LAN listener during this check. Both review builds have the original LAN settings.
- A temporary rendered fixture checked holding B, note entry, both key-release orders, Alt alone, and dismissing while Alt was still down. It invoked the reporter for the opening chord while the native exports exercised Windows input dispatch. The headless gameplay suite passed 419 checks. Verified that the 12 existing report files remained byte-identical.
- The debug build is ready at `builds/windows-debug-alt-b/Chibi.exe` and the release build is at `builds/windows-alt-b/Chibi.exe`. The user asked to end Windows UI interaction and will launch the review build. The build was available for the user to try on their keyboard.

## 2026-12-05 · Publication approval

The user approved publication and requested a commit and push. This record accompanies the dedicated Alt+B commit on the tracking branch, origin/main. The Windows verification results above apply to the published change.
