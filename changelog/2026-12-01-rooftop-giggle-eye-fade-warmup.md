# Rooftop giggle eye-fade warmup · 2026-12-01

## Player intent

The Atlas clouds reveal the usual Rooftop spawn. Chibi plays the first idle giggle at its authored cue with the same facial animation and sound. The player can keep control as the scene opens without the measured first-use eye-fade hitch.

## Baseline and starting files

The face bake in `f577f20` removed the measured Rooftop running hitches. Six S11 Ultra captures tied the remaining 354–435 ms presentation gap to the first idle giggle after reveal. Windows isolated the first use of transparent eye material. A 76–78 ms control gap fell to 16–17 ms when the same fade rendered in the live viewport while the Atlas clouds were closed. [Face bake and S11 Ultra benchmark](2026-12-01-tab-s11-ultra-rooftop-running-hitches.md#s11-ultra-verification--2026-12-01)

- [Atlas reveal owner](../ui/menu/scripts/main_menu.gd) owns the covered scene handoff and waits for the first rendered gameplay frame. [Rooftop controller](../levels/rooftop_gym/scripts/rooftop_gym_controller.gd) binds the runner and the automatic reactions.
- [Expression face](../features/runner/expressions/scripts/expression_face.gd) owns the prepared giggle mesh and per-runner eye materials. [ChibiJuice](../features/runner/vfx/chibi_juice.gd) owns the normal idle cue and sound.
- Use the existing Godot 4.7.2 Forward Mobile/Vulkan renderer and Atlas cover. Confirm the normal draw pipeline counters in the game viewport. [Godot pipeline compilation guidance](https://docs.godotengine.org/en/4.7/tutorials/performance/pipeline_compilations.html)

## Approved work and verification

1. At the covered Rooftop entry, render the prepared gentle-neutral-to-giggle eye fade in the same viewport and graphics context as the real cue. Keep the work visual only and restore the original face before reveal. Keep the wait bounded and handle a scene exit or unavailable rendering path.
2. Launch from Title through Atlas on Windows with real Forward Mobile/Vulkan. Compare a control and the warmup with fresh Godot caches and identical graphics settings. Record when the pipelines appear, the first visible giggle frame interval, and Atlas Play-to-reveal time.
3. Verify the first visible giggle selects the intended face, closes the eyes, and plays the original sound. Verify the cover releases cleanly, Rooftop remains playable, and the other Atlas destination and headless menu paths still work. Run the existing gameplay, expression, and menu checks. A desktop pass has no 50 ms gap at the first visible giggle and no extra visual or audio cue while covered.

## Implementation and desktop checks

The Rooftop Atlas handoff gives a temporary skinned face instance up to two rendered frames under the closed clouds. It uses the prepared giggle transition at its midpoint with private copies of the actual eye-fade materials. The handoff hides and releases the temporary instance before reveal, including when the viewport stops drawing or the scene changes. The regular idle cue stays with Rooftop's expression reaction and the runner's voice player. The covered warmup runs on the Vulkan Mobile renderer when the active face uses the eye-fade materials. [Atlas handoff](../ui/menu/scripts/main_menu.gd) · [Expression director](../features/runner/expressions/scripts/expression_director.gd) · [Eye-fade draw](../features/runner/expressions/scripts/expression_face.gd)

Godot 4.7.2 passed all 397 headless gameplay assertions. The existing Rooftop reaction, expression-interruption, and desktop and simulated-touch menu regressions passed. [Gameplay](../.godot/giggle-warmup-verification/host-gameplay.log) · [Desktop menu](../.godot/giggle-warmup-verification/host-menu-desktop.log) · [Touch menu](../.godot/giggle-warmup-verification/host-menu-touch.log)

The rendered integration run opened Rooftop using the Title and Atlas controls on Windows at 1920 × 1200 with Forward Mobile/Vulkan on an RTX 4070 Ti SUPER. The temporary face drew exactly twice with the clouds closed. The first normal giggle arrived after reveal, reached its closed-eye pose, played `SFX_Chibi_Giggle.wav`, and returned to gentle neutral. Its first draw interval was 18.96 ms in this functional run. [Rendered integration log](../.godot/giggle-warmup-verification/integration-sound-smoke.log)

## Fresh-cache Windows comparison · 2026-12-02

Both variants used the shared face bake from `f577f20`. The candidate applied only the warmup to that baseline. Each process started with a separate empty Godot user directory and followed the normal Title → Atlas → Rooftop controls in the simulated touch layout. All runs used the RTX 4070 Ti SUPER at 1920 × 1200 and Godot 4.7.2 Forward Mobile on Vulkan 1.4.357. Timings are Godot post-draw intervals. The first-giggle measurement is the worst interval from the cue frame through the next 250 ms.

| Windows run | First giggle | Atlas Play to full reveal | Covered warmup draws |
| --- | ---: | ---: | ---: |
| Control 1 | 74.725 ms | 1,987 ms | 0 |
| Control 2 | 74.710 ms | 2,021 ms | 0 |
| Warmup 1 | 19.986 ms | 2,289 ms | 2 |
| Warmup 2 | 18.817 ms | 2,290 ms | 2 |

The first visible giggle reached the closed-eye pose, played the original voice stream, and settled to gentle neutral in all four runs. The candidate drew the temporary face only under the closed cover and played no giggle during loading. It added about 0.29 seconds to Atlas Play-to-reveal time. The candidate had reached the control's first-giggle Surface/Draw/Specialization counts by reveal (58/15/28). Additional pipeline work still occurred at its visible cue (60/16/29), while its frame interval stayed below 20 ms. The S11 Ultra was disconnected for this checkpoint. A matching tablet run is needed to measure its remaining pipeline cost and loading trade-off. [Control 1](../.godot/giggle-warmup-verification/fresh-control-1.log) · [Control 2](../.godot/giggle-warmup-verification/fresh-control-2.log) · [Warmup 1](../.godot/giggle-warmup-verification/fresh-warmup-1.log) · [Warmup 2](../.godot/giggle-warmup-verification/fresh-warmup-2.log)

## Review state

The user approved implementation on 2026-12-01 and requested Luna Max subagents and desktop verification while the S11 Ultra was disconnected. On 2026-12-02, the user approved the verified desktop checkpoint and authorized publishing it on `origin/main`. Device profiling is a follow-up.
