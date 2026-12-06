# Strawberry Hollow source art and official repository

**Owner** Codex · **Status** Completed and verified on official main on 2026-12-06

Players should reach both levels from a clean game checkout and package with the shipped Godot assets. Artists should be able to regenerate those assets from the separate source-art checkout.

## Checkpoint 1 · Resource cutover and official snapshot

- [x] Restore the two self-contained moss variant Blender masters with Git LFS to the art checkout. Verified both masters in an independent checkout at the published art revision.
- [x] Update the game exporters and current authoring references to the sibling checkout's resources directory. Confirm explicit source-root overrides and export representative output from each changed entry point.
- [x] Remove the tracked top-level source_art tree. Verify a clean game-only import, gameplay suite, Scene Builder collection, desktop and simulated-touch menus, Windows release and signed Android debug package.
- [x] Official main was seeded and an independent clone verified the one-commit snapshot at [42cd4ab](https://github.com/NoobletsGaming/strawberry-hollow/commit/42cd4ab5d53b9c4b9a05ecf043a3e2872771fb37).

Keep Git history at the former repository rather than importing it into the new root commit. The tracked game baseline is [c88df46](https://github.com/countnoobula/chibis-playground/tree/c88df468a48514c52b22405002e03b3f4a91a2aa). The original source_art tree is recoverable from that revision. [Prior art cutover](2026-12-05-source-art-repository.md)

## Checkpoint 2 · Tag-to-release

- [x] Install the verified Godot toolchain in CI and run the game checks from a clean checkout of the official repository.
- [x] Package a Windows ZIP and a signed Android test APK. Verify the packages and generate SHA-256 checksums.
- [x] Validate version tags and upload complete builds through a draft release. Confirm a successful manual build-only run and record its artifact. Keep the first publishing tag for the user.

The release workflow's acceptance is a completed build-only run with both validated downloads and the checksum file. The live publishing path is reserved for a version tag.

## Verification on 2026-12-06

- A fresh game tree with the top-level source directory removed imported in Godot 4.7.2. The Phantom Camera updater logged its known headless editor startup error. The gameplay suite passed 425 checks. Scene Builder passed its collection regression, and the rendered probe resolved all nine keeper UIDs, generated their previews, and placed all nine at 1280 × 720 on Forward Mobile/Vulkan. A rerun on an isolated LAN port passed with no collision.
- The 60 fps desktop and simulated-touch menu checks reached First Steps and Rooftop Gym from the Atlas and passed pause, resume, and replay. Godot reported known shutdown cleanup warnings. The Windows release executable started headless. The Android debug APK passed signature verification, carried the existing package ID and arm64 ABI, and contained the Terrain3D library and First Steps resources. Physical Android launch awaits a device.
- The new dive gear export matched the earlier baseline structure and buffers within 0.000000060 float rounding. The three boulder and three mound GLBs matched the earlier scratch exports byte for byte. Collision generation produced all three fitted static collision resources. Blender 5.3 was used.
- Woodland matched the baseline across 52 model recipes, GLB layouts and indices, and 57 byte-identical texture maps. Maximum tangent rounding was 0.000100017. Runner with 36 actions and all 16 WAVs, all four scarf outputs, and the three wardrobe presets matched the earlier outputs byte for byte. Pip matched the published asset. The mixed wardrobe proof passed mouth validation and exported 24 animations.
- The restored self-contained moss masters are recorded in source-art commit [5e6bd4e](https://github.com/NoobletsGaming/source-art/commit/5e6bd4e523bb36f99f899fedf51655607542818d).

The working checkout tracks official main and the former repository is available as legacy. The local project.godot edit survived the switch with the same file hash. The sibling art checkout passed git lfs fsck with all 359 files materialized.

## Hosted build verification on 2026-12-06

- The approved game snapshot and workflow are on official main. The build-only run on windows-2025 installed the pinned Godot 4.7.2 toolchain, imported the clean checkout and passed all 425 gameplay checks. It exported and smoke-launched the complete Windows x64 ZIP, exported the Android arm64 test APK with the dedicated CI certificate, and uploaded both with SHA256SUMS. The manual run skipped the publish job. [Successful Actions run](https://github.com/NoobletsGaming/strawberry-hollow/actions/runs/47701543591)
- Downloaded artifact strawberry-hollow-v0.1.0-ci.1-run3. Both SHA-256 hashes matched. Windows build metadata identified the tested revision, the DLL was in the ZIP, and the Android signer fingerprint matched. The APK version was 0.1.0-ci.1+build.3 with version code 3.
- Earlier hosted attempts identified an obsolete SDK setup dependency and a verifier mismatch. The workflow now uses the runner SDK and explicitly selects the checked Android build tools. A local fixture passed annotated prerelease admission, off-main rejection, fresh draft publication, empty draft recovery, and already-published retry. The draft tests used a mock GitHub CLI. The first public release is reserved for the user's version tag.

Tested game revision: 2b1e21e919522b06714401c422c850460bb683c3.
