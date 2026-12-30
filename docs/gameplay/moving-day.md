# Moving day

The opening begins with the family in the hatchback. The camera follows the ride through the entrance and settles onto the driveway. Chibi can explore, kick the ball and join the family photo. The invitation remains open, and the pose picker supports keyboard, controller, mouse and touch.

Inside, approach the strawberry box and open it to find the dormouse. The bedroom window offers a view of the park. Lunch introduces the family’s plans and ends with the map on the door. Afterward, explore the quiet house or get ready to leave. The bedroom, television and dormouse have optional interactions.

In the park, the butterfly greets Chibi and leads along a fixed route. It comes back when she strays, and the football can be kicked on the pitch. Follow the path to the fallen log and use the climb prompt at the saddle. The route continues to the bank.

## Implementation

`arrival_record.gd` stores validated checkpoints for home, bedroom, quiet house, ready, porch and park. Version 2 preserves individual packing choices and the goggles state. Version 1 records still load. Each checkpoint has a safe starting position. The owning adventure save handles the photo separately. Transient animation positions and camera transforms are deliberately excluded.

`ball_motion.gd` drives the same rolling behaviour on the driveway and pitch. `field_trail.gd` owns the route, greeting and climb. The detailed woodland replaces the lightweight crossing set when its backdrop is ready.

The scene tests live in `tests/test_act_i_*.gd`, the world-route check in `tests/test_hollow_guide_in_sight.gd`, and the checkpoint, resume and butterfly checks in `tests/test_moving_day_*.gd`.

The moving crew carry a box and folded blanket to separate spots on the porch. The lead greets the family and shakes Dad's hand during the departure. A neighbour walks a terrier along the verge with a red lead attached to its harness. `moving_crew.gd`, `moving_load.gd` and `street_dog.gd` provide their articulated figures and props. `test_moving_day_crew.gd` checks the set-down, doorway clearance and lead attachment.

The photo sheet previews the same hand poses and facial controls used at the shutter. Dad squints and tilts his head when Chibi chooses the silly face. Closing the sheet releases the expression and returns Chibi to her original position. Ride and lunch captions accompany the temporary wordless voice cues, so the conversation remains readable with sound off.

The butterfly's greeting brings the lens around Chibi's shoulder. Near the fallen log it settles on the crown of the wood before opening its wings and leading her onward. The landing point remains fixed to the log as the player turns. `test_hollow_guide_in_sight.gd` checks the lens path, the landing and the return from a detour.
