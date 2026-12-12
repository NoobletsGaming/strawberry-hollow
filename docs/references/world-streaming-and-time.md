# World Streaming and Time

First Steps keeps four Terrain3D regions resident under one continuous terrain surface. It streams the clearing and Creek Lookout as two gameplay chunks over that terrain. This reference records the current streaming behavior and the clock and persistence rules for future time-based systems. [Current Valley gameplay](../gameplay/first-steps-valley.md)

## Terrain and gameplay chunks

Keep gameplay chunks as the default content streaming unit over a continuous Terrain3D surface. A gameplay chunk owns its local placements, reusable feature instances, and nearby actors. Shared feature scenes remain in the feature library. The level or chunk owns the placement records and tuning. Scene Builder remains the editor catalog for shared scenes and Rooftop Gym fixtures, while player build eligibility stays in the in-game build rules.

Keep terrain residency and gameplay object residency as separate budgets. Terrain3D 1.1 stores sparse region data and loads allocated regions into memory and VRAM. Its `max_regions` setting limits the regions rendered by its shader. The installed release has no runtime region-residency streaming workflow. Keep a continuous Terrain3D node while gameplay chunk scenes load and unload, and measure terrain RAM and VRAM separately. Revisit Terrain3D region residency after the project verifies a compatible release and workflow. See the pinned [Terrain3D 1.1 performance guide](https://terrain3d.readthedocs.io/en/1.1/docs/performance.html) and [Terrain3D region model](https://terrain3d.readthedocs.io/en/1.1/docs/introduction.html).

Align gameplay chunk coordinates with the world’s chosen terrain region grid when that keeps placement, collision, and persistence straightforward. Store the world identifier alongside the grid coordinate so separate levels can reuse the same coordinate space safely. A chunk’s root scene is its entry point. Keep private support scenes beneath the chunk folder.

## Stream scenes in bounded work

Use `ResourceLoader.load_threaded_request()` for chunk resources. Poll `load_threaded_get_status()` across frames. Call `load_threaded_get()` after the resource reports completion because retrieving it early can block. Create or remove nodes on the main thread. Queue resource preparation in the background, then add chunk nodes in bounded batches across frames. The [Godot background loading guide](https://docs.godotengine.org/en/4.7/tutorials/io/background_loading.html) documents these APIs and their blocking behavior.

Keep threaded loading bounded. Load two adjacent gameplay chunks over one continuous Terrain3D data set, poll readiness across frames, and attach nodes in small main-thread batches. Exercise both boundary directions. Unload and reload a far chunk after saving its durable changes. Capture load progress, frame time, object counts, collision readiness, RAM, and VRAM. Use those measurements to set later budgets for neighbor radius, concurrent resource requests, active chunks, and node creation per frame.

[WorldChunkStreamer](../../features/world_streaming/world_chunk_streamer.gd) accepts a cell-to-scene-path index and a level-owned chunk root. It floors X/Z to a cell, applies separate load and unload distances, and attaches one scene per process frame. It emits `chunk_activated` after one completed physics step and pairs that signal with `chunk_retiring` before freeing the published view. Work that finishes outside interest is collected without publishing a view. Scene paths stay strings until requested, so the level resource can load independently.

The world owner supplies runner and peer positions and keeps the saved records. Pair `retain_cell()` with `release_cell()` when an operation explicitly needs a destination. That retention adds to normal position-based interest. Refresh the runner's position after a successful teleport and before releasing the retained cells. The streamer gives a transient failure one delayed retry while the cell remains wanted. Call `has_chunk_failed()` to end a readiness wait at a terminal failure, `retry_failed_cell()` to reattempt a failed cell, and `is_chunk_unavailable()` to identify a confirmed asset problem that can be presented to the player.

Run the [streaming fixture](../../tests/test_world_chunk_streaming.gd) with `godot --headless --path . --script res://tests/test_world_chunk_streaming.gd`. Append `-- --eager` to run its eager-loading control. The fixture uses two adjacent copied Valley terrain regions, the playable runner, and test collision and saved-object records. This exercises streamed scene loading on a compact test terrain. Keep fixture results separate from the four-region production footprint.

The Valley reads its [chunk index](../../config/first_steps_chunks.json) at runtime. The clearing uses 64 m cell `(0, 0)` and Creek Lookout uses `(0, -1)`. The index sets `load_distance_m` to 64 and `unload_distance_m` to 88, measured horizontally from each cell center. The wider range brings the Lookout in before the clearing exit and retains the clearing for the high return trail. Both gameplay cells sit over the four resident regions in the [Valley terrain data](../../levels/first_steps/terrain/README.md). The [Valley controller](../../levels/first_steps/scripts/first_steps_valley_controller.gd) reads the index and starts the streamer. Keep chunk scenes directly openable in the editor and use local coordinates relative to each indexed cell origin. Include the index in platform exports so the loader can resolve each scene path.

The Valley shows a brief top-left HUD alert after the streamer confirms that a requested chunk asset is unavailable. Transient load failures get one delayed retry. The level controller watches for Chibi falling below its fall limit, teleports her to `SafeSpawn`, resets her camera and physics interpolation, then refreshes position-based streaming interest at the restored position. See the [Valley controller](../../levels/first_steps/scripts/first_steps_valley_controller.gd), [chunk streamer](../../features/world_streaming/world_chunk_streamer.gd), and [HUD alert](../../ui/hud/touch_controls.gd).

The December 2 S11 Ultra playable Valley route passed 20 checks with two gameplay chunks over four resident terrain regions. A separate fixed-view terrain-only comparison sampled four, six, and eight regions. Use the six- and eight-region cases to plan a separate terrain investigation. Use playable-route evidence to set the production footprint. See the pinned [playable-route record](https://github.com/countnoobula/chibis-playground/blob/8a1fe3e5fb3d1cac34955a912546603f48a33ef1/changelog/2026-12-02-first-steps-map-expansion.md#s11-ultra-route-check-on-2026-12-02) and [terrain-only comparison](https://github.com/countnoobula/chibis-playground/blob/8a1fe3e5fb3d1cac34955a912546603f48a33ef1/changelog/2026-12-02-first-steps-map-expansion.md#terrain-only-footprint-comparison). Keep the production footprint at four resident regions until wider terrain has playable-route evidence.

The pinned [Divergent AI open-world guidance at revision `db004d74c40686ca2f7a35fe067b119a9cda593e`](https://github.com/thedivergentai/Game-Dev-Agentic-Skills/blob/db004d74c40686ca2f7a35fe067b119a9cda593e/skills/godot-genre-open-world/SKILL.md) calls for background loading, spatially bounded activity, and persistent deltas for unloaded regions. Chibi’s initial scale and single continuous terrain surface make a two-chunk experiment the right place to measure those patterns before choosing broader budgets.

## Stable world records

Use stable identifiers for worlds, chunks, feature definitions, players, and persistent objects. A persistent object ID must survive scene reloads and should come from authored data or a generated identifier saved with that data. Do not derive it from a NodePath or a runtime instance ID.

Keep authored layout and player changes as world records. A chunk scene or resource stores its designed placements and local tuning. A saved world delta stores player or host actions such as a planting, a placed structure, a harvested object, or a changed state. Key each delta by its world, chunk, and stable object ID. Store a definition ID, owner where relevant, transform or state fields, schema version, and the authoritative world time of the change. A deletion record can suppress an authored item when the design permits player removal.

Live nodes are runtime views of those records. On chunk load, build the authored layout and apply saved deltas. Before unload, release transient node references. The loaded world owns durable records when a feature needs them. Do not serialize the live node tree. Keep static world content in authored scenes or data, and save only changes that must survive a reload.

## Authoritative world clock

Give the shared world one continuous authoritative time value when a feature needs gameplay time. Store planting times and schedules against that clock and derive age from saved timestamps. The loaded world owns time so a chunk unload leaves its rate alone. Evaluate one-time outcomes once across repeated loads.

Choose offline advancement when designing the feature. In LAN play the host owns the clock. Live clock updates and save acknowledgments have separate lifetimes. Keep editor time preview isolated from gameplay, using a requested time to evaluate visuals or derived values. The sky preview panel is an existing example. [World architecture](world-architecture.md)

The [`WorldClock` autoload](../../features/world_time/world_clock.gd) is the one world clock. It keeps a single count, `world_minutes`, that only goes up. The hour (`time_of_day`) and the `day` are derived from it, and `day_started(day)` fires once for each new day. A new world starts on day 0 at 17:30. Assigning an hour, or calling `advance_to_hour()`, moves forward to the next time that hour comes round; nothing winds the count back. It also holds the moon phase, day length (16 real minutes per day) and cloud drift. Each level's [`WorldSky`](../../features/sky/world_sky.gd) node reads the presentation getters, `presentation_time_of_day` and `presentation_moon_phase`, while simulation and persistence continue to use `time_of_day`, `moon_phase` and `world_minutes`.

Developer console time and moon controls are transient presentation overrides for solo play. `set_presentation_time(hour)` shifts the displayed hour without changing simulation time; `adjust_presentation_time_minutes(minutes)` applies a wrapping offset. `freeze_presentation_time()` holds only the displayed hour while world minutes, day events and cloud drift continue; `resume_presentation_time()` resumes at the normal rate from the held hour. `set_presentation_moon_phase(phase)` accepts a normalized phase in `[0, 1)`; 1 wraps to 0. `reset_presentation_overrides()` clears the transient values. `set_presentation_multiplayer_active(active)` mirrors the playable HUD's combined multiplayer and network-waiting policy. The presentation getters fall back to authoritative clock values in the editor, during active multiplayer or while following a host. Overrides are not part of the save record or LAN clock protocol and reset when the app closes. `WorldSky` applies the presentation phase and lighting to its shader; the shader's cubemap pass uses the same phase-dependent brightness for sky radiance and reflections. This shared readout also gives future presentation systems, such as weather, a non-authoritative time source.

`WorldSky.daylight()` gives 0 at night and 1 in full day, from the sun's height. A light that should follow it uses the [`SkyLinkedLight`](../../features/sky/sky_linked_light.gd) script: a night light, such as the Mushroom lamp, fades in at sunset, and a day light, such as the bedroom's window glow, fades out. It only reads the sky in its own viewport, so a lamp in a catalogue picture stays off.

Time passes only while the current scene is a playable level. A level opts in by putting its root node in the `world_time_level` group, as the Rooftop Gym, First Steps and the bedroom and garden do. The title, Atlas and loading screens don't count. Pausing the game stops the clock because the autoload pauses with the tree.

The clock is the app-scope record `world_clock` of the [`sh_save` addon](../../addons/sh_save/README.md) (`user://app/world_clock.json`). It is written at every `SaveHub` moment: changing scene, closing the window, quitting, Android backgrounding, and once a minute during play. Other durable features register their own records rather than adding their own hooks. Every record is written beside the old file, read back and checked, then swapped in, with a backup; a file that cannot be loaded is set aside, never overwritten. The world waits while the game is closed: the save holds no real-world time, and loading restores the saved count with no catch-up.

Each simulated level's living world is the world record `sim` (`user://worlds/<world_id>/sim.json`, see [living world](../../features/living_world/README.md#the-simulations-save)). When a level loads, its world catches up on the clock time since it was saved, which is time the player spent in other levels, up to 7 game days. It runs through the same rules, so it matches having stayed.

In LAN play the host sends its count to guests every two seconds, and a guest snaps to the host's time when it drifts. A guest shows the host's day and time but never saves it. When the session ends, the guest reloads its own saved count, so visiting cannot change a world's age. The clock message is part of LAN protocol version 4.

## Two-region prototype acceptance

Start from the existing Terrain3D materials and shared feature library. For durable-world and time-system work, build a separate fixture with two adjacent data regions in one continuous Terrain3D node and two corresponding gameplay chunk entry scenes. Place one persistent object and one time-based object in each chunk. Keep this fixture separate from the saved Valley terrain until boundary and persistence behavior is understood.

The prototype is ready to guide a larger implementation when it demonstrates all of the following:

- The player crosses the shared boundary in both directions without a visible terrain seam or a gap in collision.
- Background resource loading completes without a blocking retrieval. Chunk nodes become active in measured batches on the main thread.
- The unloaded chunk releases its transient nodes. Returning to it restores the same stable object IDs, placement changes, worker job phase, and deleted-item records without duplication.
- A crop calculates the same stage for the same time and saved inputs after returning to its chunk and after restarting from a save. Time continues while its chunk is unloaded.
- An editor time preview changes its requested preview result without changing the persistent gameplay clock.
- Measurements record the renderer, resolution, device, region count, chunk count, frame time, collision behavior, RAM, and VRAM. Terrain memory results remain separate from gameplay chunk streaming results.

## Further reading

- [World authoring and editor previews](world-authoring-and-editor.md) for shared feature ownership, Scene Builder, and editor preview limits.
- [First Steps Terrain3D guide](../../levels/first_steps/terrain/README.md) for region layout, current data directories, and the two current terrain scenes.
- [Terrain3D vendor record](../../addons/terrain_3d/VENDOR.md) for the installed 1.1.0 release, its declared Godot compatibility, and license.
- [Godot background loading](https://docs.godotengine.org/en/4.7/tutorials/io/background_loading.html) for threaded resource requests and status polling.
- [Terrain3D 1.1 performance](https://terrain3d.readthedocs.io/en/1.1/docs/performance.html) for region memory, VRAM use, and the state of region streaming in that release.
