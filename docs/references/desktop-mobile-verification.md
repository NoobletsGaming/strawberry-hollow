# Desktop and mobile verification

Use this reference to exercise the same gameplay actions across desktop and landscape touch, then measure exported builds on their target devices.

## Current project setup

[The project settings](../../project.godot) use a 1280 × 720 base viewport, `canvas_items` stretch with aspect expansion, and Godot's Mobile renderer. The project does not pin one Windows rendering driver: record the active renderer and driver from the actual run, along with the GPU. A Windows build may run on a different backend than the last tested machine. Godot describes the Mobile renderer and its platform tradeoffs in the [renderer overview](https://docs.godotengine.org/en/4.7/tutorials/rendering/renderers.html).

[ChibiInput](../../features/runner/movement/chibi_input.gd) gathers keyboard, mouse, gamepad, and touch values into the runner's shared movement and action interface. [TouchControlsHUD](../../ui/hud/touch_controls.gd) routes each finger to the control where that touch began. The HUD exposes movement, camera look, jump, slide, pickup, Pause, and [Expressions](../gameplay/expressions.md). It clears held touch state when the app loses focus.

The current touch HUD and title controls fit their interactive layout to the safe display area when available. `DisplayServer.get_display_safe_area()` returns a screen-space rectangle; convert it through the viewport screen transform before using it for `Control` layout. Touch event positions are handled in viewport coordinates, so compare them to HUD bounds in that same coordinate space. Chibi's `TouchControlsHUD._layout()` contains the working conversion for its stretched `canvas_items` viewport. The [DisplayServer reference](https://docs.godotengine.org/en/4.7/classes/class_displayserver.html#class-displayserver-method-get-display-safe-area) describes the safe rectangle, and [Godot's viewport transform guide](https://docs.godotengine.org/en/4.7/tutorials/2d/2d_transforms.html) explains screen/canvas conversion. Verify physical device cutouts and system bars on the target hardware.

## LAN developer checks

Normal desktop and touch checks cover solo play with LAN disabled. For LAN
inspection, press the title strawberry three times and turn on **Enable LAN** in
Title Options → Developer for each process. Run `tests/run_all.gd -- --lan` through Godot to
exercise the opt-in LAN tests. Use `-- --all` to include every test group.
Record the input layout and session state when reviewing the Atlas and journal.

## Desktop and touch flows

Run the title-to-game regression with mouse input, then repeat in the simulated touch layout.

```sh
godot --headless --path . --script res://tests/run_all.gd -- --only test_menu_level_flow
godot --headless --path . --script res://tests/run_all.gd -- --only test_menu_level_flow -- --mobile-menu
```

The `--mobile-menu` argument selects the mobile menu and HUD layouts and makes the test send touch input. It is a desktop simulation. It exercises the flow through Title, Atlas, level launch, pause, and Resume, along with focus restoration and atlas Back behavior. Use physical-device runs to check touch surfaces, system bars, thermals, and GPU timing.

On each playable map, open Expressions with **Shift+F** on desktop or the cream thought cloud below Pause on touch. Check that **F** opens the same picker during ordinary play. Check that the picker restores movement and camera input when it closes. Keep Pause and Expressions in separate tap targets inside the safe area, including on compact landscape displays.

For visual review, use the normal Godot entry point and inspect the same route at a recorded landscape resolution. Check that thumbs can steer and look while another finger activates an action. Keep important route landmarks visible around the active thumb areas. Check button states with focus, pressed, and disabled styles; touch users need the same selection and availability cues without relying on hover. The current menus already provide focus visuals for keyboard and controller navigation.

When adding a gameplay interaction, send the same gameplay request from both layouts. For a future colony upgrade, preview, rotate, cancel, and confirm with both mouse and touch. Make invalid placement and missing materials legible while the preview is active. A valid confirmation places one upgrade and spends the same materials in either layout. [Colony building](colony-building.md#preview-and-confirmed-validation)

## Graphics quality on phones

Phones start on **Low**: 60% 3D resolution, simpler lighting, no shadows and no MSAA. Computers start on High. A quality the player has chosen is kept on both.

On Low and Medium, [`WorldSky`](../../features/sky/world_sky.gd) swaps the shared sky to `world_sky_light.gdshader`, which works out the cloud shapes at a quarter of the width and height. The gradient, cloud colours, sun, moon and stars stay at full resolution. Both shaders include `world_sky.gdshaderinc`, so change the look there. The Mobile renderer keeps no usable alpha in its small sky passes, so the shapes travel in `COLOR`.

Low and Medium also spread the refresh of the sky's light over several frames (`Sky.PROCESS_MODE_INCREMENTAL`) in levels that refresh it every frame.

On Low, [`SimpleLighting`](../../features/graphics/simple_lighting.gd) works out light at mesh corners instead of at every pixel. It covers every level and restores the authored lighting when the quality goes up. Three things to know when adding content:

- A large flat face needs extra corners for a lamp to show on it. The bedroom splits its floor and walls about every 0.35 m.
- Code that gives an existing node a new material during play passes it to `SimpleLighting.cover_material()`. New nodes are covered on their own.
- Unshaded materials and see-through shaders such as water keep their own lighting.

Phone measurements are in [Low graphics on an entry-level phone](../benchmarks/low-graphics-phone-2026-12.md).

## Export presets

[The checked-in presets](../../export_presets.cfg) define Windows Desktop as x86_64 and export the executable plus its PCK to `builds/windows/Chibi.exe`. The Android and All build targets publish a signed, compact arm64 debug APK to `builds/android/Chibi.apk`. Release CI uses the same Android target. The macOS preset exports a universal (Intel and Apple silicon), ad-hoc signed app to `builds/macos/Chibi.app`. There is no Linux preset: Linux players build from source. The same Windows Desktop preset supports release and debug exports; `--export-debug` selects the debug template.

The build script’s default `All` target exports Windows release and Android debug. `WindowsDebug` exports the Windows debug build. The build script does not cover macOS yet; export it directly (below). Cross-platform build tooling and CI exports are tracked in [#201](https://github.com/NoobletsGaming/strawberry-hollow/issues/201).

The bug reporter opens in rendered Windows and macOS exports, release or debug, and in a rendered Linux build made from source. It stays off in the editor, in headless runs and on mobile. Press **Alt+B** on Windows and Linux, or **Cmd+B** on macOS. Check both modifier/B release orders: after the opening chord is released, B can be typed in the report notes. On Windows and Linux, also check that mouse look resumes if Alt is released while the dialog is open, and that the cursor stays visible if Alt remains held when it closes. On macOS, check that mouse look resumes after the dialog closes. When several Godot versions are installed, pass the 4.8 console executable explicitly. Android exports use the configured Android SDK and Java paths.

```powershell
.\tools\build.ps1 -Target WindowsDebug -GodotPath 'C:\Tools\Godot\Godot_v4.8-stable_win64_console.exe'
.\tools\build.ps1 -Target Windows
.\tools\build.ps1 -Target Android
```

The builder publishes the release executable and PCK to `builds/windows/` and the debug executable and PCK to `builds/windows-debug/`. Each Windows output includes `build_info.json` beside `Chibi.exe`. Schema version 1 records the target (`windows` or `windows-debug`), preset, export mode (`release` or `debug`), UTC build time, Godot version, Git revision, and worktree dirty state. Git values are null when unavailable. The game reads this sidecar to identify the build in diagnostics.

Saved reports go to the current account's usual app data folder, in a `strawberry-hollow\bug-reports` folder:

| OS | Report folder |
| --- | --- |
| Windows | `%LOCALAPPDATA%\strawberry-hollow\bug-reports\<report-folder>\` |
| macOS | `~/Library/Application Support/strawberry-hollow/bug-reports/<report-folder>/` |
| Linux | `~/.local/share/strawberry-hollow/bug-reports/<report-folder>/`, or under `$XDG_DATA_HOME` when it is set |

Save data and preferences stay in Godot's `user://` folder. The saved dialog shows the full report path and its copy button puts it on the clipboard. Each folder contains `screenshot.png`, `report.md`, and `diagnostics.json`. Rebuilding WindowsDebug moves any legacy `builds/windows-debug/bug-reports/` directory into the staged build so those reports stay beside the executable. If publication fails, the builder restores the legacy reports and prior build. If restoration fails, it keeps the staging directory and prints its recovery path. The builder checks for directory links before replacing `builds/windows-debug/`. Git ignores the `builds/` tree.

On Windows, [`tools/build.ps1`](../../tools/build.ps1) stages complete exports and publishes them after a successful Godot export. Its lock serializes invocations of that script. Godot editor imports and exports use the same project cache and are not covered by that lock, so avoid running a separate import/export against this checkout at the same time.

For Android, follow the [compact build setup](../../tools/compact/README.md) before running either target. Use the same signing key as the installed app to preserve update compatibility. Direct Godot exports skip compact packaging. The editor preset sends those diagnostic builds to `builds/android-raw/Chibi.apk`. Use the build script for distribution.

For a direct export, create the output directory first and install export templates matching the Godot editor. A direct Windows debug export can use the same preset:

```sh
godot --headless --path . --export-release "Windows Desktop" builds/windows/Chibi.exe
godot --headless --path . --export-debug "Windows Desktop" builds/windows-debug/Chibi.exe
godot --headless --path . --export-release macOS builds/macos/Chibi.app
```

macOS exports have no `build_info.json` yet, so the `build` entry in their `diagnostics.json` is empty. The macOS app is ad-hoc signed and not notarized. When it is copied from another Mac or downloaded, Gatekeeper blocks it; clear the quarantine flag before the first launch:

```sh
xattr -dr com.apple.quarantine builds/macos/Chibi.app
```

The build script is required to produce `build_info.json` for both Windows export modes and to retain an existing legacy `bug-reports/` directory when replacing the Windows debug output.

## Device performance checks

Profile the exported Android APK on physical Android hardware. Record the active renderer and driver from each run; a Windows run with the same renderer is a desktop comparison only when the driver and GPU are also recorded. Physical Android runs capture phone GPU throughput, memory pressure, battery policy, and thermal behavior.

Use a repeatable route, camera, movement inputs, graphics settings, warmup, and measurement interval. Record the Godot version, export preset, operating system, device and GPU, driver, renderer, viewport and display resolution, refresh rate, frame limit or VSync setting, and route duration. Capture CPU frame time, GPU frame time, frame pacing, and visible hitches. For a suspected shader/pipeline hitch, also record Godot pipeline-compilation monitor deltas and renderer logs using fresh caches; a hitch without a matching pipeline event needs CPU, GPU, resource-loading, and OS/driver investigation. GDScript does not have a periodic tracing-GC pause, though allocation churn may still consume CPU. Repeat each case and compare distributions and spikes as well as averages. The Godot [profiler](https://docs.godotengine.org/en/4.7/tutorials/scripting/debug/the_profiler.html) measures script and frame timing. The [Visual Profiler](https://docs.godotengine.org/en/4.7/tutorials/scripting/debug/debugger_panel.html#visual-profiler) helps identify rendering CPU and GPU costs. Use device profiling tools when exported-device GPU counters or frame-pacing details are needed.

### Recorded Chibi benchmark cases

The [initial device and rendering cases](../benchmarks/initial-cases-2026-12.md) record the setup, control and candidate, timing source, results, and limits for three historical measurements. Use each result in the context of its recorded hardware and renderer.

Godot 4.4+ Forward+/Mobile can use Ubershaders and pipeline precompilation, but hidden instancing is not a universal first-draw warmup. Read [pipeline compilation stages](https://docs.godotengine.org/en/4.7/tutorials/performance/pipeline_compilations.html): mesh/surface work may happen at load/instance time, while draw variants can still compile when rendered. When first draw is the measured issue, warm the exact variant under an opaque cover in the same viewport and rendering context, await a drawn frame, then compare counter deltas and first-use timing with fresh caches. Warmup is a measured trade-off, not a zero-hitch guarantee.

The current [Windows, macOS and Android presets](../../export_presets.cfg) and the `--mobile-menu` simulation cover build and interaction paths. Physical-device measurements complete the performance review. The pinned [Divergent AI desktop-to-mobile adaptation guide](https://github.com/thedivergentai/Game-Dev-Agentic-Skills/blob/db004d74c40686ca2f7a35fe067b119a9cda593e/skills/godot-adapt-desktop-to-mobile/SKILL.md) is a process reference for adapting and checking desktop workflows on touch devices.
