# First Steps Valley

Open First Steps Valley from the Atlas to explore a sunlit woodland grove at Chibi’s scale. Start beneath the shelter leaf at the **Trailhead**, step out into open root paths, and test exploration, climbing, footing, water wading, and camera control across high and low routes.

From **Leaf Walk**, choose the low shaded hollow along the runnel stone pool, cross open ground toward the **Clearing**, or take the west spur up to **Root Rise** to catch a climbable bark corner, traverse around its beveled turn, and crest the mossy summit shelf before descending back into the clearing. After any out-of-bounds fall, Chibi returns safely to the **Trailhead**. Pause, detour, or return whenever you like—ambient life carries on without locking your camera or controls.

Walk through meadow grass and mossy boulders to test reactive foliage sway, rooted wind motion, and soft moss response on both desktop controls and landscape touch. For an isolated movement and camera controls check without story pacing, launch `res://levels/first_steps/grove_neutral_review.tscn`. [Interactive Meadow](first-steps-meadow.md) · [Art direction](../art-direction/README.md)

## Journal map

Open **Map** in the in-game journal or press **M** to view the Valley overhead. Scroll or pinch to zoom, use the zoom slider with a pointer or controller, and drag or swipe to pan when zoomed in. Hover, focus, or tap Chibi’s face to reveal her saved name.

The **Trailhead** pin marks where Chibi returns after a fall. Select **Leaf Walk**, **Root Rise**, or **Clearing** to locate the main landmarks.

When a friend joins you, their portrait follows their live position on the map while your journal is open. A distinct ring identifies their portrait. Hover, focus, or tap it to see their character name. When portraits meet or cross a landmark, a short leader shows each displaced portrait's position. The companion portrait clears if they leave the region or lose connection and returns as soon as their next live position arrives.

## Play with one friend

Open the strawberry tab beside **Gear** in the pause journal to see who is in the Valley. The host can open access to one friend or choose **Change Region**. Both players keep independent local camera control and movement while shared world events replicate smoothly by host snapshot, including mid-visit or late reconnection. A friend who follows a transfer to First Steps Valley arrives at the Trailhead. [LAN access and region transfers](roaming-atlas.md#play-with-one-friend)

## Authoring and test coverage

`levels/first_steps/first_steps_valley.tscn` hosts the resident grove layout, terrain (`GroveTerrain`), shallow pool (`CreekWater`), climbable bark corner, ambient audio, and shared session state (`GroveMorningDirector`). Shared river/waterfall physics and vegetation streaming regression coverage remain preserved in isolated test fixtures (`tests/fixtures/river_course_fixture.tscn` and `tests/test_world_chunk_streaming.gd`). [Scene Builder](../../Data/scene_builder/README.md) · [Streaming](../references/world-streaming-and-time.md)
