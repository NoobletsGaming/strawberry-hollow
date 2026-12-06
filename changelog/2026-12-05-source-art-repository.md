# Separate Chibi art repository

**Checkpoint 2 of 2 · Owner Codex · Proposed for later review**

An artist can clone the art library and work in Blender. A player or developer can launch and export the game from a game-only checkout. The game revision records the art revision used when someone needs to regenerate a shipped file. [Layout and exporter checkpoint](2026-12-05-source-art-layout.md)

## Recommended repository setup

Use a sibling checkout named `source-art` with [NoobletsGaming/source-art](https://github.com/NoobletsGaming/source-art) as its eventual remote. The user approved the two-repo workflow on 2026-12-06 and asked for it in the art repo’s root `AGENTS.md`. Document where to edit masters, how to export from the game repo to scratch, how to verify in Godot, and how to record the art commit that produced shipped assets. The game uses its checked-in runtime assets for startup, tests, and builds.

Keep the Woodland exporter and Godot post-import script with the game. The nine GLBs belong to named Woodland asset records in Clover Bank and Valley Flora. Catalog each model as original Chibi artwork with a stable ID and its available file formats. Track the game integration independently. The existing Scene Builder entries resolve to the Godot variants built from the Clover Bank and Valley Flora FBXs. [Woodland asset identities](2026-12-05-source-art-layout.md#original-chibi-woodland-assets)

Seed a new private repository with the reviewed snapshot and note the game commit it came from. Keep original revisions available in the game history and preserve historical review links against those revisions. Filtering source-only history into the art repo is an alternative if artists need day-to-day access to the old versions there. The source path has about 0.98 GiB of reachable uncompressed blobs from current `HEAD`, including revisions absent from the current folder. A normal cutover commit removes the live folder from the game checkout. Existing game Git history retains its blobs.

Track authored Blender masters and selected large, actively revised binaries with Git LFS from the first art import. Keep Blender autosaves, scratch exports, temporary renders, and disposable capture frames out of the index. Review game-specific `.import` companions as part of the source file map. Decide which `LayoutReview` and moss comparison media belong in the curated art repo and which can be linked by historical revision. On GitHub, every revision of an LFS object occupies its full size in storage, and LFS downloads count toward bandwidth usage. [GitHub LFS billing](https://docs.github.com/en/billing/concepts/product-billing/git-lfs)

## Tasks and verification

### Local catalog proposal

- Organize the asset folders before building the catalog. Derive the browse tree and breadcrumbs from the path to each asset family’s metadata record. Keep support directories such as `textures/` and `inputs/` visible as files on the family page. Use metadata for display names, search, and stable asset links across moves.
- Use Astro for Markdown workflow guides and a catalog generated from one metadata record per asset. Put the site under `site/` and keep each record beside its asset family. Generate set grids and asset detail pages from those records. Include a stable ID, set, source paths, thumbnail, and optional preview GLB.
- Use Three.js to load a lightweight GLB on the asset detail page. Use thumbnails on set grids. Label studio previews and show a Godot screenshot when game-specific materials or shaders matter. Start with the nine retained Woodland assets.
- Test the folder moves, Blender dependencies, `npm run dev`, and the static build locally. Test the build at the `/source-art/` base path and check navigation, previews, and links before approving publication.
- After local review and explicit approval, configure GitHub Actions to validate and build on pushes and deploy successful `main` builds through GitHub Pages. Publish the built site with its selected preview media. Confirm audience and preview visibility first. A privately published Pages site requires GitHub Enterprise Cloud. [Astro Pages deployment](https://docs.astro.build/en/guides/deploy/github/) · [Pages visibility](https://docs.github.com/en/pages/getting-started-with-github-pages/changing-the-visibility-of-your-github-pages-site)

- [ ] Confirm the repository owner, name, visibility, snapshot versus source-only history, and historical media policy after checkpoint 1. Resolve provenance for any imported or externally supplied artwork before choosing the publication contents. Check the approved source map against Git and the optional local archive. Record the approved decisions here.
- [ ] Set up a local art repository with the reviewed files, source index, ignore patterns, LFS attributes, and import provenance. Record the originating game revision and check that the LFS-tracked files resolve to actual binaries. Verify active links in a clean art clone and restore missing dependencies before the game cutover. Capture the tested art revision and the local verification results.
- [ ] With publication authorized, verify the remote art commit and LFS downloads from a clean clone. Update live links and the documented art revision in the game. Stage the game cutover only after the remote art clone is verified and the tracked source can be recovered by revision. Preserve existing game history.
- [ ] In a clean game-only checkout, import with Godot 4.7 on Forward Mobile, run the gameplay suite and title-to-rooftop menu flow with pause and resume, open First Steps through the Atlas, and verify the shipped Windows pack and dynamic woodland textures. With an optional sibling art checkout, open the relinked lineup and re-export the runner, scarf, and representative woodland inputs to scratch through the documented entry points. Capture both clone revisions, LFS check, renderer, resolution, test results, and open issues.
- [ ] Show the verified two-checkout workflow to the user. Record review and approval before closing the cutover with a dedicated game commit and verified push to the current tracking branch.

**Acceptance** A fresh game-only clone reaches both levels through the Atlas and runs and exports with its shipped assets. A fresh art clone opens the required Blender masters and regenerates representative assets into scratch output from the recorded revision.

**Review state** Local planning and testing only. The user paused pushes while the folder layout and catalog are being planned and tested.

## Local cutover and publishing on 2026-12-06

The public source-art repository was seeded at https://github.com/NoobletsGaming/source-art from game revision a7a6e27. Its initial art snapshot is 8ec0f5eb7a2fbd599365dba306dce588ba7b22da and the setup documentation is at 5cd51f2da57833b8944bfa2faf1029b4bdc67a3c. A fresh GitHub clone restored all LFS objects and passed git lfs fsck. Blender 5.3 opened all 37 masters in a separate clean clone with three libraries and nine external images resolving. The game-side Woodland exporter rebuilt 52 models and 57 maps from the GitHub clone. The local Pages production build served under /source-art/. The live Pages workflow and game integration review are tracked separately below.
GitHub Actions built and deployed the public browser at https://noobletsgaming.github.io/source-art/. Search and the textured Valley Strawberry preview were verified on the published site. GitHub Pages required enabling the Actions deployment source before the retry succeeded.
The game checkout uses the separately versioned source tree through its revised Woodland, runner, scarf and dive-gear exporters. Wardrobe and Woodland integration tools remain in the game. Godot 4.7.2 headless gameplay suite passed 425 checks with zero failures. The old source_art folder is ignored and remains locally present for the existing working checkout.
The desktop headless title and Atlas flow passed both level launches, pause and resume, Gear, return to Title and replay at 60 fps. Godot logged an ObjectDB cleanup warning on shutdown. Review remains open.
