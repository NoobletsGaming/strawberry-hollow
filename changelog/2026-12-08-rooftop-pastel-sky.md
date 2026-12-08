# Rooftop pastel sky and time of day · 2026-12-08

## Player intent

The Rooftop Gym sky matches the user's "Mint Street" reference: a soft teal-to-peach dusk with puffy cream clouds that have lilac undersides and thin wisps. Clouds drift overhead, and the time of day moves slowly through dawn, day, golden hour, dusk and night.

## Review state

Implemented and checked on macOS (Godot 4.7.2, Metal). The user approved it on 2026-12-08 after playtesting and asked for it to be committed and pushed. Shadows were confirmed to depend on the graphics quality setting: Low turns them off, Medium and above show them.

## What changed

- [Sky shader](../features/sky/world_sky.gdshader) rewritten. A three-stop gradient with a sunward horizon glow and sun halo. Cumulus clouds come from fBm clumps, cellular puffs and detail on a flat cloud deck, so they shrink toward the horizon. Two-tone lighting compares each point against the cloud a step up-screen and toward the sun, giving cream tops and lilac undersides. Stretched ridged-noise wisps move faster than the cumulus. Also sun disc, moon disc with phase, and stars. Every look parameter is a grouped uniform in the inspector.
- [RooftopSkyCycle](../features/sky/world_sky.gd) is the `SkyCycle` node in the scene. It owns `time_of_day` (hours), `auto_advance`, `day_length_minutes` (default 16 real minutes per day), `moon_phase` and the cloud drift clock. Each frame it blends palettes and drives the sky uniforms, the sun light (handing over to the moon at night), the fill, ambient light and fog color. It is a `@tool` script, so the editor shows the chosen hour; turn on `animate_in_editor` to watch it move there.
- [RooftopSkyPalette](../features/sky/sky_palette.gd) resources in [sky_palettes](../features/sky/palettes/): night, dawn, day, afternoon, golden hour (the reference and the previous authored look) and dusk. Each palette holds for `hold_hours` and then blends to the next.
- The sky now uses `Sky.PROCESS_MODE_REALTIME` because it changes every frame. The cubemap pass draws only the gradient with an average cloud tint.
- The debug sky preview (`--debug-menu`, key L) now drives the cycle through [the adapter](../features/sky/debug/sky_preview.gd). The old celestial preview shader and the volumetric cloud include stay on disk for reuse, as the Fold5 record asked.
- [Scene generator](../tools/build_parkour_scenes.gd) creates the `SkyCycle` node and uses the real-time sky mode. The scene was edited by hand to match, without regenerating.

- Moon phase now sets night brightness. Under a new moon the night ambient, fill and sky/cloud brightness drop to 45%, the moonlight key to 6%, and stars get brighter. A full moon gives the full night palette. Checked at 23:00: key 0.023 / 0.173 / 0.380, ambient 0.16 / 0.26 / 0.36 for new, quarter and full moon.

## Verification

- Captured the spawn view and an upward view at 07:00, 12:00, 17:30, 19:18, 20:00 and 23:00. Also captured a drift check 20 s later. The palette, sun, ambient and fog change with the hour.
- A half-resolution cloud pass (`use_half_res_pass`) gave hard, stair-stepped cloud edges on Metal, so the clouds render in the main pass.
- `tests/run_tests.gd`: 485 passed, 0 failed (headless, macOS).

## Open issues

- Mobile cost is unmeasured. The Fold5 checkpoint removed live clouds while tracing hitches (the cause turned out to be facial transitions). Profile on Fold5 and Tab S11 before shipping. The cheapest options are lowering `cloud_detail`, removing wisps, or baking a cloud texture.
- The clock is local to the level. It is not yet the shared authoritative world clock described in [world streaming and time](../docs/references/world-streaming-and-time.md), so LAN guests are not in sync.

Files moved to `features/sky/` on 2026-12-08 when the sky became global. See [Global world sky and clock](2026-12-08-global-world-sky.md).
