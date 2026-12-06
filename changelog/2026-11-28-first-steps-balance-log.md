# First Steps BalanceLog birch dressing

**2026-11-28 · Owner** Codex · **Review** fallen birch and close-range scar relief verified and user-approved as checkpoint 3 of 3.

Use the [supplied log reference](../source_art/concept_art/Maps/FirstSteps-BalanceLog-reference.png) for a gently tapering fallen birch with pale bark, dark horizontal marks, a strip of exposed wood, short broken branches, and visible end grain. Keep the branch stubs to the side of the readable walking line.

- [x] Build the log dressing as editable art and compare it with the current cylinder, at the same crossing angle and at gameplay distance. Inspect the existing woodland Birch Branch material for reusable bark detail.
- [x] Fit the new art to `BalanceLog/LogDressing` in `levels/first_steps/dry_crossing.tscn`. Align the top of the log and its endpoints with the existing 8 m balance path and approach heights. Reuse the shared `ParkourBalanceBeam` behavior. Walk across from the normal First Steps entry and run `tests/test_first_steps_dry_crossing.gd`. Record renderer, resolution, captures and review outcome.
- [x] Derive a scar depth texture from `build_birch_log.py` and apply it to the trunk and stubs' paper bark with the same proximity fade as VaultRoot. Confirm full relief up to 3 m, a smooth fade through 6 m, and an undistorted bark texture beyond 6 m. Verify in Forward Mobile with identical framing at several distances and recheck the crossing.

2026-11-28 · User supplied a birch log image and set this as checkpoint 3. Saved the image in the concept art folder. Confirmed LogDressing is a cylinder with separate end grain meshes parented to the shared balance beam. Next action is user adjustments to checkpoint 1, followed by checkpoint 2.

2026-11-28 · Checkpoint 2 was published and the user authorized the fallen birch. Built `source_art/FirstStepsBirchLog/FirstSteps-BalanceLog.blend` with a tapered trunk, eight editable side stubs, and dedicated paper bark and growth ring textures. The woodland Birch Branch material uses generic longitudinal grooves. The new bark uses crosswise lenticels, rough normal detail, and a peeled section exposing warm wood. Rebuild with Blender 5.3 and `source_art/FirstStepsBirchLog/build_birch_log.py`.

2026-11-28 · Instanced `levels/first_steps/art/balance_log/fallen_birch.glb` as `BalanceLog/LogDressing` and hid the default cylinder for this instance. The 0.28 × 0.28 × 8 m collider passed its size check. All 237 samples across the center walking strip hit the model within 9.75 mm of the station's foot surface, and zero rays hit a branch stub. The visible ends are within 13 mm of their crossing endpoints.

2026-11-28 · The working project reimported without errors and launched First Steps via Title → Play → Atlas. Inspected the [matched before-and-after captures](../source_art/FirstStepsBirchLog/FirstSteps-BalanceLog-Comparison.png) through the same entry point in an isolated copy, using Godot 4.7.2 Forward Mobile on Vulkan at 1280 × 720 per source frame. Dry Crossing passed 29 checks, Full First Steps Journey passed 70 checks, and `tests/run_tests.gd` passed 370 checks in that copy. The next action is the checkpoint 3 visual review, followed by its commit and push upon approval.

2026-11-28 · User requested close-range indentation in the log scars. Generated `levels/first_steps/art/balance_log/birch_scar_height.png` from the same scar masks as the bark color, with deeper recesses in the broad scars and shallower ones in the fine marks. Extended `levels/first_steps/root_bark_relief.gd` to apply the height texture to the birch's nine bark surfaces. The birch keeps its paper grain normal when the height effect is off.

2026-11-28 · Verified by launching First Steps through Title and Atlas in Godot 4.7.2 Forward Mobile on Vulkan. The scale measured 1.20 at 2–3 m, 0.60 at 4.5 m, and 0.00 at 6–7 m, including after retreat. Inspected [fixed-camera scar crops](../source_art/FirstStepsBirchLog/FirstSteps-BirchScarDepth.png) from 1280 × 720 captures, using Chibi's distance from the trunk bounds. VaultRoot and NaturalGate passed all eight shared fade checks. The 237 walk-line samples still passed, as did all 29 Dry Crossing and 70 journey checks in the isolated copy. Checkpoint 3 awaits visual approval.

2026-11-28 · User approved checkpoint 3 and requested publication on `main`. The dedicated BalanceLog commit includes the editable birch, the runtime model and scar relief, and the verification captures. This closes all three woodland prop art checkpoints.
