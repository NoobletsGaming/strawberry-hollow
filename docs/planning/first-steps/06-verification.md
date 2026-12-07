# Verification and handoff to the player
The test is the experience from installed game startup. A run from the edited scene is a development convenience. Keep raw evidence with the private production record. Owner gets the build, launch route, input tips and neutral questions.

## Build and regression pass
Use the configured Godot 4.7.2 executable from the game root. Follow docs/references/desktop-mobile-verification.md for export template, platform, signing and output setup. Record exact commands, exit code and meaningful assertions or errors. Never supply credentials in a log. Example invocations:

```sh
godot --headless --path . --import
godot --headless --path . --script res://tests/run_tests.gd
godot --headless --path . --script res://tests/test_menu_level_flow.gd
godot --headless --path . --script res://tests/test_menu_level_flow.gd -- --mobile-menu
godot --headless --path . --fixed-fps 60 --script res://tests/test_first_steps_full_journey.gd
godot --headless --path . --fixed-fps 60 --script res://tests/test_first_steps_root_ledges.gd
godot --headless --path . --script res://tools/generate_journal_map.gd -- --scene res://levels/first_steps/first_steps_valley.tscn --chunks res://config/first_steps_chunks.json
```

Run map generation after editing map source, then verify regenerated artifact and a second run in scratch. Run tests against the regenerated map. At final, build to empty output dirs with both checked-in presets per platform guide. Boot the exported game using packaged data, with source-art absent and clean import cache on the build machine. Check for missing resources, shader compilation failures, empty chunk payloads and lost import dependencies. Use a disposable player profile or isolated test user directory; avoid clearing a player's normal user://.

### Migration tests to carry forward
- tests/run_tests.gd embeds test_first_steps_creek.gd and first_steps_river_regressions.gd. Split shared water logic into its proper fixture and replace old-layout assertions with actual runnel/terrain checks. See also tests/test_first_steps_{river,creek_lookout,dry_crossing,station_starts,retry_hud,streamed_clearing,foliage_response,breeze,canopy,wind}.gd. For each identify retained behavior, new location/fixture or owner-reviewed retirement. Inspect inheritance before changing a journey driver.
- tests/test_first_steps_full_journey.gd uses normal controls through startup and the old course. Update to walk the new route, witness title once, complete ceremony and transfer to Gym. Keep a separate variant through the climb; assert actual hang, traversal, summit and grounded landing using the existing input path. No teleports to pass the end-to-end route.
- tests/test_first_steps_lan_game.gd hardcodes the old valley spawn. Update expected landmarks from the agreed new layout with independent tolerances. Use its two-process procedure and a separate temporary test directory. Exercise private/public admission, join before and after ceremony, disconnect during reveal, follow host to Gym and back. The solo story must run without network access.
- tests/test_menu_level_flow.gd has existing Valley IDs and labels. Replace stale geometry/pins, keep portrait update, focus, atlas Back and pause/Resume coverage. tests/test_world_chunk_streaming.gd remains the shared streamer contract. Verify failure of a disposable optional chunk never breaks resident play.

### Manual matrix
| Pass | Inputs and conditions | Acceptance and evidence |
|---|---|---|
| Fresh walk | Clear visit; Title → Play → Atlas → First Steps; normal keyboard/mouse | First playable control in shelter, one title, free approach, invitation, settled world. Record time-to-control, first/last cues and any confusion. |
| Alternate trip | Gamepad or real/simulated landscape touch; take west route and return east | Same necessary beats, ledge catch/sideways reach/corner/top-out and optional drop all feel intentional. Record uninterrupted input clip. |
| Fast traveller | Sprint, jump past B, visit K before D, turn away, return | Reachable fallback title once; physically coherent morning and invitation; none depend on visiting optional discoveries. |
| Observer | Idle in shelter and square, decline invitation, return much later | No time penalty, no repeated barks to hurry up, approachable child and settled birth state. |
| Interruption | Pause/resume, open journal during title/birth, Alt-Tab, fall, cancel camera, map then back | No duplicate title/characters, stolen control, stale stick, locked camera, or catch-up burst. Safe spawn and clear route rediscovered. |
| Sensory | Sound muted; camera assist off; turn subtitles on; normal volume replay | Critical direction and welcome stay legible; captions fit UI safe areas; positional mix does not mask speech or grab feedback. |
| Resolution | 1280×720, simulated 844×390 landscape, ultrawide 5120×1440 where available, plus physical device | Title/caption safe area, horizon and hands readable, thumbs clear essential cues, no abrupt composition loss. List actual hardware and sizes. |
| Art integrity | Close view, reverse walk, low light, early/late actor poses, fast pan across canopy | No exposed proxy or missing texture, floating prop, severe clipping, flat card wall, culling pop or shadow shimmer that distracts in play. |
| LAN | Host plus one guest, split routes, late join, guest alone in K, reconnect | One shared birth, both clients retain local control; accepted shared state reconstructed; markers, admission, transfer and respawn work. |
| Export | Fresh Windows build and physical Android where available | Both load new layout, maps, water/terrain, FX, captions and Blender-made characters. Log actual versus untested coverage. |
| Closeout | Return after birth; revisit all stations and optional finds; move around outside route | All 12 discovery IDs visibly exist in ordinary play, settled world responds, map readable and every reachable low point has a way out. |

### Performance evidence and triage
Use docs/benchmarks/README.md and initial-cases-2026-12.md as comparison context. Before adding art take an old-level sample and a greybox sample on the same machine, settings, renderer and resolution. Suggested production targets for discussion at CP1: 60 fps desktop (16.7 ms) and 30 fps physical Android (33.3 ms); retain higher established device goals when known. Targets are provisional, never pass/fail claims about untested hardware. Warm the shaders, take three identical 60 s samples on the B→E→J path and during the gathering, then log median and p95 frame time, worst hitch and location, CPU/GPU timers if available, draw calls, triangles, active skinned actors, particle peaks and reported memory. Include cold load and first encounter separately. Profile transparent fill at B, bark texel density at F, and simultaneous actors at K. Reduce overdraw, merge distant canopy and gate off-screen gestures before sacrificing handhold or face readability. Repeat on thermally stable and warmed physical Android. Record a desktop touch simulation as such.

### Invitation to play
“Checkpoint __ is ready on __. Launch __ and enter First Steps through the Atlas. Input __. This build lets you test __. You can use the neutral review start for a first look at controls or explore from the ordinary entrance. What drew your eye? Where did you hesitate? Did any movement feel like the game took over? Tell me whether to revise or accept this checkpoint.”

At final ask the player for their recollection before offering a map, screenshots or a director's explanation. Record the route they remember, what they chose to revisit, emotional high and any missed essential cue. Optional details can stay undiscovered.
