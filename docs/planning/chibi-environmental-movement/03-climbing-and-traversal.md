# Climbing and Traversal

[Tracker](TRACKER.md) · [World interactions](04-world-interactions.md) · [Verification plan](05-verification.md)

## Player outcome

Chibi reads the shape and stability of nearby surfaces, then moves with small,
clear shifts of weight and contact. Hands, shoes, shoulders, gaze, body momentum,
and the sound of a catch explain what she is supporting and where she intends to
move. Ordinary collision should be enough to discover a safe route. Optional anchors
can guide a special route within the same reach, clearance, and support limits.

Keep Chibi's movement cute and expressive through distinct anticipation, contact,
and recovery poses.

## Scope, ownership, and dependencies

This plan covers the environmental-movement course and its adaptive route
profile. The traversal rules remain in the shared Runner systems so other levels
can reuse them. Course scenes own fixture placement and local tuning. The
`ParkourController` owns movement-state transitions and capsule collision.
`WallClimbMotion` owns contact choice, support continuity, and transfer paths.
`WallClimbGeometry` owns collision queries. Pose and animation use the resulting contacts.

The current baseline attaches only to colliders beneath a `climbable_wall`
group root. Geometry queries hit static world collision, and the solver rejects
other unmarked colliders as occluders. Optional tower capabilities supply route
profiles, corner-point queries, and summit data. The implementation should
remove these as prerequisites for ordinary traversal while retaining optional
anchors, route hints, and exclusions where they help author exceptional shapes.
Every authored hint remains subject to live collision, reach, clearance, and
support validation.

## Dependencies

- Reuse the hand-to-hand transfer work from [issue #64](https://github.com/NoobletsGaming/strawberry-hollow/issues/64) when it is available.
- See the existing [ParkourController](../../../features/runner/movement/parkour_controller.gd), [WallClimbGeometry](../../../features/runner/climbing/wall_climb_geometry.gd), [WallClimbMotion](../../../features/runner/climbing/wall_climb_motion.gd), and [WallClimbCapability](../../../features/runner/climbing/wall_climb_capability.gd).
- The repeatable fixtures, comparison setup, and evidence are specified in the [verification plan](05-verification.md).

## Planned work

- [ ] **T1 — Discover and validate supports from geometry.** Ordinary collision works without climb tags, fixed anchors, or route hints. Find reachable lips, footholds, and wrap grips across mesh and body seams, including inside and outside corners. Let geometry determine slope and risk. Rank candidates by input intent and support continuity, keep valid current support when safe, and validate local support identity, surface normal, hand/foot approach and reach, body and wall clearance, and the full swept path. Optional anchors, hints, and exclusions can guide selection but cannot bypass those checks. Keep the Runner controller authoritative over capsule motion and state changes.
- [ ] **T2 — Reach and shimmy with visible load transfer.** Move along a face or around a valid grip in both directions without requiring repeated jumps. Deliberately shift weight toward the hand or foot that takes the load. Stagger gaze, shoulders, and free limbs around that shift, then follow with Chibi’s torso rotation and the changing wall angle. Let a catch settle before the next reach. Shoes provide the upward push where a shoe is planted. Before contact, cancel back to a still-valid source stance. After a new grip lands, finish the transfer. Fade into the existing mantle when its path and landing are clear.
- [ ] **T3 — Jump directionally from a loaded hang or shimmy.** A directional Jump searches for a reachable, supported target. Neutral Jump keeps the existing pull-up choice when a valid mantle is available. If no target is valid, preserve the source grip. Show the preload through the source hand and braced limbs, and allow cancel or reversal while that support is still secure. Commit with a push from the loaded hand and any braced shoe, then catch lead hand first and let the remaining momentum settle after contact. Scale the preload and catch to distance, height, and arrival speed. If the target disappears before takeoff, retain a valid source grip. If it disappears or a blocker intercepts the path after takeoff, resume normal airborne movement.
- [ ] **T4 — Climb real overhead lips and wrapping branches.** Allow a hand to catch a real hook lip or branch underside, transfer between reachable underside grips, and let gravity shape the hang. Feet brace only on actual supports. A smooth or unsupported underside must fail safely into the established fall/recovery path instead of creating an invisible hold.
- [ ] **T5 — Follow moving supports in their local frames.** Store dynamic contact points and frames relative to the moving support, and follow its translation and rotation. Recheck grip validity, limb reach, body clearance, and the route sweep during motion. Recover to another valid support or release cleanly when a hold moves out of reach or becomes blocked. Animation and IK read support data without authoring it. Movement retains normal capsule collision, including on reset and drop.

## Acceptance

- A plain, untagged collision wall can be approached and climbed where its geometry offers safe contacts. Unmarked collision still blocks Chibi, and no move passes through a wall or ceiling.
- Adjacent collision bodies and mesh seams can form one readable route. Both inside and outside wraps are discovered from actual reachable support, including when an authored hint is present.
- On a simple face, directional reach and shimmy work left and right without jumping. The player can read the loaded limb, the free limb's next target, a settled catch, and the completed transfer.
- An interrupted reach or preload returns to a still-valid source stance. Lose the destination in flight and Chibi resumes airborne movement. A valid mantle remains the smooth continuation when its full path is clear.
- Hook lips and branch undersides support a gravity-led hang only where the hand has real collision support. Chibi stops or releases when a smooth underside offers no grip.
- A moving hold carries the contact in its own frame while every capsule move remains collision-tested. Invalidated support releases or transfers safely.
- Existing vault, wall-run, jump, and landing entry rules continue to work from varied approach speeds and directions, including at the entry to a climbable route.
- Use the [verification cases](05-verification.md) and record setup, route, player-visible cues, outcomes, and capture links on the implementation issue.
