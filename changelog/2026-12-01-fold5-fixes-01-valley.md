# Fold5 fixes 1 · Restore Valley terrain · 2026-12-01

## Player intent

First Steps Valley shows its authored ground, paint, banks, and crossings on the unfolded Galaxy Z Fold5. The game still starts from Title and Atlas, and Chibi can traverse the same course on desktop and Android.

## Implementation and verification

1. Use the original Fold5 benchmark build at revision `34338c5`. Godot 4.7.2, Vulkan Forward Mobile, the signed arm64 debug preset, and the Fold5 at 2176 × 1812 and 60 Hz establish the initial comparison.
2. Compare the live [Valley controller](../levels/first_steps/scripts/first_steps_valley_controller.gd), the [Terrain3D entry scene](../levels/first_steps/terrain/creek_terrain.tscn), and the [creek material](../levels/first_steps/terrain/materials/creek_terrain_material.tres). In isolated diagnostic builds, test stock Terrain3D and isolate tessellation, relief and footprints, and caustics as needed. Compare matched captures and fresh app logs, and attribute errors to a variant only if the comparison reproduces them.
3. Implement the smallest confirmed change. Keep the current Terrain3D integration, terrain data, collision, paint, water gameplay, and desktop behavior. Record any rendering difference needed for device compatibility and request a design choice if the change would materially alter the Valley.
4. Run the standard gameplay suite, the affected terrain and river regressions, and desktop and simulated-touch menu flows. Compare a rendered Windows Forward Mobile view and export the final signed Android build. Launch it from Title → Atlas → First Steps on the Fold5, compare spawn and creek/crossing views, and record the renderer, display, app logs and any remaining failures. Confirm the region files and extension are packaged.
5. Record the final diff, APK hash, evidence paths, outstanding problems and user review. Stop for checkpoint review. Once approved, stage only related files, review the diff, commit and push to the current tracking branch, and verify the remote commit before proceeding.

## Review state

The user asked to implement the proposed improvements with Luna Max subagents on 2026-12-01. The Fold5 comparison confirmed that each custom terrain fragment patch produces pipeline failures and both together hide the terrain. The scoped workaround is implemented and verified on the Fold5 and Windows. The user approved checkpoint 1 and authorized its dedicated commit and push on 2026-12-01.

## Baseline reproduction · 2026-12-01

A fresh process on the signed baseline APK reproduced missing ground through Title → Atlas → First Steps. After about 40 seconds, trees, props and creek water were visible over a broad flat green field. The Fold5 was unfolded at 2176 × 1812 and 60 Hz. The process logged four Adreno shader-link failures and four Vulkan graphics pipeline creation errors (VkResult -13). The package contains the terrain data and the shader includes. [Matched baseline view](<C:/Users/count/Documents/chibi-fold5-valley-fix-evidence-20261201/device/04-baseline-valley-stable.png>) · [Fresh app log](<C:/Users/count/Documents/chibi-fold5-valley-fix-evidence-20261201/device/baseline-valley-app-log.txt>)

Android already runs Valley with Terrain3D tessellation disabled. The remaining generated surface changes are the footprint fragment and water caustics patches. The baseline material already uses the plugin's minimum 64-region shader setting. Keep the project's Terrain3D 1.1.0 integration and use isolated APK variants to compare shader effects. [Terrain3D 1.1.0 material implementation](https://github.com/TokisanGames/Terrain3D/blob/v1.1.0-stable/src/terrain_3d_material.cpp)

The baseline's separate river test passed 24 checks. Dry Crossing passed 28 checks and failed the log-to-DryExit continuous-forward-input assertion in both a parallel run and an isolated rerun. This predates the Android render change. [River baseline log](<C:/Users/count/Documents/chibi-fold5-valley-fix-evidence-20261201/host/baseline/test_first_steps_river.log>) · [Isolated Dry Crossing baseline log](<C:/Users/count/Documents/chibi-fold5-valley-fix-evidence-20261201/host/baseline/test_first_steps_dry_crossing-serial.log>)

## Device shader comparison · 2026-12-01

The detached diagnostic build changed the terrain shader setup per launch and preserved the installed app data. The signed diagnostic APK SHA-256 was `94C2C25CA5B09E55DA9CA110A308145DA81826D7A30F6171F2CB6E3817106EEA`. Each comparison used the normal Title → Atlas → First Steps route and the same stabilized spawn view on Vulkan Forward Mobile. The project continued using its existing Terrain3D 1.1.0 dependency. [Diagnostic export log](<C:/Users/count/Documents/chibi-fold5-valley-fix-evidence-20261201/host/diagnostics/android-diagnostic-export.log>)

| Terrain effects | Displacement buffer override | Result | Pipeline errors |
| --- | --- | --- | ---: |
| Stock | On | Ground renders with authored paint and normal shading | 0 |
| Footprints only | On | Ground renders with severe patterned shading | 3 |
| Water caustics only | On | Ground renders with severe patterned shading | 3 |
| Footprints and caustics | On | Ground fails to render | 4 |
| Footprints and caustics | Off | Ground fails to render | 4 |

Stock rendering resolves the reproduced failure with the same terrain data, projection and displacement buffer configuration. The evidence supports leaving the generated surface shader active for Vulkan Forward Mobile on Android Adreno 740. Both terrain-only fragment patches require that workaround, while the ordinary mesh caustic receivers can still use the existing water pipeline. [Stock](<C:/Users/count/Documents/chibi-fold5-valley-fix-evidence-20261201/device/variants/stock-true-default/valley-spawn.png>) · [Footprints only](<C:/Users/count/Documents/chibi-fold5-valley-fix-evidence-20261201/device/variants/footprints-true-default/valley-spawn.png>) · [Caustics only](<C:/Users/count/Documents/chibi-fold5-valley-fix-evidence-20261201/device/variants/caustics-true-default/valley-spawn.png>) · [Both effects](<C:/Users/count/Documents/chibi-fold5-valley-fix-evidence-20261201/device/variants/both-true-default/valley-spawn.png>) · [Both with DBuffer off](<C:/Users/count/Documents/chibi-fold5-valley-fix-evidence-20261201/device/variants/both-false-default/valley-spawn.png>)

## Candidate implementation · 2026-12-01

Updated [First Steps Valley setup](../levels/first_steps/scripts/first_steps_valley_controller.gd) to leave the generated Terrain3D surface shader active on Android Adreno 740 when Godot is running Vulkan Forward Mobile. The Valley continues to register caustics for separate mesh props. [Valley footsteps](../levels/first_steps/terrain/valley_footsteps.gd) still produce dirt and grass particles where appropriate and skip the trail, moss ripples, and shader parameter writes that require the custom terrain shader. The scope follows the exact GPU, renderer, and driver tested on the Fold5. Godot's APIs supply the active values. [RenderingServer reference](https://docs.godotengine.org/en/4.7/classes/class_renderingserver.html#class-renderingserver-method-get-current-rendering-driver-name)

No Terrain3D data, terrain collision, terrain paint, or game rules changed. The signed arm64 debug APK was generated from the working copy based on `34338c5` with Godot 4.7.2 stable. Its SHA-256 is `DDC4545E0B8E1B5BBF2AEE1F4AAEF689B6846AA9FB0FB6A5144A239D0F70927A`. All four terrain region files and the Terrain3D arm64 library match their working copies byte for byte. [APK](<C:/Users/count/Documents/chibi-fold5-valley-fix-evidence-20261201/host/Chibi-valley-stock-surface-fold5.apk>) · [Export log](<C:/Users/count/Documents/chibi-fold5-valley-fix-evidence-20261201/host/candidate-android-export.log>) · [Terrain package audit](<C:/Users/count/Documents/chibi-fold5-valley-fix-evidence-20261201/host/terrain-apk-content-audit.txt>)

## Windows verification · 2026-12-01

Godot 4.7.2 passed 397 gameplay checks, 24 river checks, 31 normal footsteps checks, and 14 unsubdivided footsteps checks. Desktop and simulated-touch menu flows passed Title, Atlas, both launches, pause and resume, and replay. The separate Dry Crossing run reproduced the baseline result of 28 passes and the same log-to-DryExit failure. The known wading-IK and menu/exit warnings remain. [Gameplay](<C:/Users/count/Documents/chibi-fold5-valley-fix-evidence-20261201/host/gameplay-suite-final.log>) · [River](<C:/Users/count/Documents/chibi-fold5-valley-fix-evidence-20261201/host/test-first-steps-river-final.log>) · [Dry Crossing](<C:/Users/count/Documents/chibi-fold5-valley-fix-evidence-20261201/host/test-first-steps-dry-crossing-final.log>) · [Footsteps](<C:/Users/count/Documents/chibi-fold5-valley-fix-evidence-20261201/host/test-footstep-trails-normal.log>) · [Unsubdivided footsteps](<C:/Users/count/Documents/chibi-fold5-valley-fix-evidence-20261201/host/test-footstep-trails-footprint-fallback.log>) · [Desktop menu](<C:/Users/count/Documents/chibi-fold5-valley-fix-evidence-20261201/host/menu-flow-desktop-final.log>) · [Simulated-touch menu](<C:/Users/count/Documents/chibi-fold5-valley-fix-evidence-20261201/host/menu-flow-mobile-menu-final.log>)

The rendered creek route entered through Title and Atlas on Windows Forward Mobile with Vulkan, RTX 4070 Ti SUPER, and a 960 × 540 viewport. The fixed captures show the desktop terrain, creek and meadow. The route completed and reentry passed. [Capture](<C:/Users/count/Documents/chibi-fold5-valley-fix-evidence-20261201/host/windows-forward-mobile-960x540/0000.png>) · [Run log](<C:/Users/count/Documents/chibi-fold5-valley-fix-evidence-20261201/host/windows-forward-mobile-capture.log>)

## Fold5 verification · 2026-12-01

Installed the signed candidate as an update and removed the diagnostic config. Launched First Steps through Title and Atlas twice. The unfolded Android 17 Fold5 used a 2176 × 1812 landscape surface at 60 Hz on Vulkan 1.3.128, Forward Mobile, Adreno 740. The fresh log confirms the generated Terrain3D surface shader branch ran. At spawn and along the approach the authored path and meadow, sloped banks, rocks, and creek channel and water rendered. Sequential touch moved Chibi from spawn to the bank and into the swim area beside the crossing log. The full dry log traverse remains unverified on the phone. The water and mesh-prop scene rendered, with no way to separate mesh caustic light from water shading in the capture. [Before](<C:/Users/count/Documents/chibi-fold5-valley-fix-evidence-20261201/device/04-baseline-valley-stable.png>) · [Restored spawn](<C:/Users/count/Documents/chibi-fold5-valley-fix-evidence-20261201/device/06-final-valley-spawn.png>) · [Creek and crossing view](<C:/Users/count/Documents/chibi-fold5-valley-fix-evidence-20261201/device/16-final-route-creek-diagonal.png>) · [Swim area](<C:/Users/count/Documents/chibi-fold5-valley-fix-evidence-20261201/device/17-final-route-creek-bank.png>)

The final Valley route process logged zero Vulkan graphics pipeline failures, shader-link failures, or fatal exceptions. The Android startup log still has nonfatal system gralloc and libpenguin messages. The candidate is installed and open in First Steps Valley. Rooftop frame stalls and sustained rebenchmarking remain queued for their checkpoints. [Final device record](<C:/Users/count/Documents/chibi-fold5-valley-fix-evidence-20261201/device/final-device-status.txt>) · [Final route log](<C:/Users/count/Documents/chibi-fold5-valley-fix-evidence-20261201/device/final-route-app-log.txt>)

The dedicated commit `77550665248cd192841471a2ec9e56625693d5f9` was pushed to `origin/main` on 2026-12-01. Verified the remote tip with `git ls-remote` before starting checkpoint 2.
