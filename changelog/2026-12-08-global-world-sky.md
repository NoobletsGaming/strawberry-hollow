# Global world sky and clock · 2026-12-08

## Player intent

Every level shares the pastel sky and one time of day. Leaving Rooftop Gym at dusk and arriving in First Steps shows the same dusk. LAN guests see the host's time.

## Review state

Implemented and checked on macOS (Godot 4.7.2, Metal). The user approved it on 2026-12-08 after playtesting and asked for it to be committed and pushed.

## What changed

- The user asked that all systems be global and reusable unless they say otherwise. That rule is now in [AGENTS.md](../AGENTS.md) under World rules.
- The [Rooftop sky](2026-12-08-rooftop-pastel-sky.md) moved to [`features/sky/`](../features/sky/): `world_sky.gdshader`, `WorldSky` (formerly `RooftopSkyCycle`), `SkyPalette` and the shared palettes. The debug preview panel moved to `features/sky/debug/`, and the old Rooftop adapter is gone.
- New [`WorldClock` autoload](../features/world_time/world_clock.gd) owns the time of day, moon phase, day length (16 minutes) and cloud drift, so time carries across levels. A LAN host sends it to guests every 2 s over an authority-only RPC. Guests snap to the host when they drift more than 0.02 h.
- `WorldSky` follows the clock by default. A level can turn off `follow_world_clock` to hold its own fixed time. If a level's `palettes` list is empty it uses the shared palettes, and each level's sky material keeps its own cloud tuning. `WorldSky` connects underwater ambient sync and adds the L preview (`--debug-menu`) itself, so levels need no controller code. The preview changes only the view, never the clock.
- Rooftop Gym uses the shared palettes, and its generator matches. First Steps replaced its ProceduralSkyMaterial with the world sky and gained a `WorldSky` node driving its Sun. First Steps has no fill light.
- Added [world sky checks](../tests/world_sky_checks.gd) to the suite. The [world time reference](../docs/references/world-streaming-and-time.md) now describes the clock.

## Verification

- With a SceneTree script, captured Rooftop and First Steps at 17:30, 12:00 and 23:00 with the clock stopped. First Steps loaded showing the hour left in Rooftop (23:00), and both skies and suns followed the clock.
- `tests/run_tests.gd`: 493 passed, 0 failed, including the new world sky checks (headless, macOS).

## Open issues

- LAN sync has not been tested across two machines.
- The clock is not saved between launches, and offline advancement is undecided.
- Mobile cost of the live sky is still unmeasured on Fold5 and Tab S11. It now applies to First Steps too, where Terrain3D already costs more.
