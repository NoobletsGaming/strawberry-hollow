# Authored world loading

`AuthoredWorldLoader` resolves a portable, validated world revision through
Chibi's trusted game catalog and stages it in the reusable `AuthoredWorldRoot`.
World files describe shared assets by stable ID. The generic versioned manifest and
chunk codec lives in `addons/sh_world_format/`.

## Loader API

The loader is a static API at
`res://features/world_loading/authored_world_loader.gd`:

```gdscript
var prepared := AuthoredWorldLoader.prepare_pinned(pin)
if prepared.ok:
	var staged := await AuthoredWorldLoader.stage(prepared.data, get_tree())
	if staged.ok:
		var error := AuthoredWorldLoader.activate(staged.data, get_tree())
```

Preparation and staging return `SHWorldFormat.Result`, with `ok`, `code`,
`detail`, and `data` fields. `detail` is for diagnostics. Use
`user_message(code)` for safe player-facing text.

- `prepare_pinned(pin)` accepts exactly `source_key`, `level_id`,
  `revision_id`, and `manifest_sha256`. The source key selects
  `res://authored_worlds/<source_key>/world.json` and its sibling `chunks/`
  directory. The manifest hash and both identity IDs must match the pin.
- `prepare_local(root)` accepts only one directory directly below
  `user://authored_worlds/`. It requires `world.json` and `chunks/`, rejects
  symbolic links in the source path and indexed chunk files, and never accepts
  absolute paths or caller-supplied file paths.
- `local_revision_store(authorize_write = Callable())` opens the app-managed
  repository under `user://authored_worlds/local/`. Supply a live game authority
  callback for creation, rename or save. The default store is read-only.
- `prepare_local_revision(level_id, expected = null, revision_id = "")` opens
  a world under that repository by canonical level UUID. An empty revision ID
  selects its current complete working head, including a recovered head. Pass
  the stamp returned by `inspect_local(level_id).head` to reject a change since
  inspection. A seed or named revision ID selects that historical checkpoint.
  Preparation resolves the selected manifest and its shared payloads through
  the same catalog and game entry as a pinned source. The result includes the
  selected `revision_head`, its recovery flag and its `revision_source_kind`.
- Successful preparation returns validated `manifest` and `chunks`, plus the
  trusted `catalog`, loaded `asset_scenes`, and `environment_resources` needed
  for staging. Treat this dictionary as an immutable snapshot.
- `game_catalog()` returns a fresh data-only catalog for revision composition
  and format validation. It does not load game resources.
- `stage(prepared, tree)` builds an inactive entry and validates terrain,
  nearby placement cells, spawn support, and headroom. It does not start a
  `WorldSession` or open a SaveHub scope. Successful staged data exposes
  `root`, `identity`, `focus_position`, and `world_session` (null until
  publication). Failed staging disposes its candidate.
- `activate(staged, tree)` checks that the original current scene is still
  active before scheduling the new scene and returns a Godot `Error`.
  A candidate is freed if another scene superseded its origin.
- `discard_staged(staged)` safely cancels an unactivated candidate. It has no
  effect after activation and does not alter the active world or its save
  scope.

Atlas launchers may copy the prepared dictionary and add the opaque
`atlas_destination_id` context before calling `stage()`. The destination ID
preserves selection when leaving the world.

## Runtime entry

`AuthoredWorldRoot` owns the reusable Chibi runner, Woodland environment,
Terrain3D terrain, placement streamer, and the live `WorldSession`. It exposes:

- `world_session`, `runner`, `streamer`, and `terrain` for game-owned systems.
- `is_publication_ready()` to check that the live world session has started.
- `streaming_focus_changed(world_position)` when an explicit focus override
  is applied or cleared.
- `set_streaming_focus(position)` and `restore_runner_streaming_focus()` for
  camera fixtures and other trusted callers.
- `get_streaming_focus()`, `cell_for_world_position(position)`, and
  `is_streaming_cell_ready(cell)` for inspection.
- `retain_streaming_cell(cell)` and `release_streaming_cell(cell)` for bounded
  temporary cell leases.
- `authoring_context()` returns the live edit workspace, authority, `can_edit`
  and `edit_block_reason`, along with the revision head and save service when
  available. Read it when opening the shell. `authoring_context_changed`
  supplies a fresh context after a committed edit or playtest transition.
  Durable moves and saves require the effective local working source and the
  current host's developer opt-in. Pinned and historical sources open for play.
- `begin_playtest(prepared)`, `reset_playtest()` and `end_playtest()` operate on
  an in-memory workspace. Supply loader-validated data for the same level and
  terrain. Reset restores those exact placement records. End restores the
  previous live workspace and runner state. The context exposes the playtest
  edit workspace without the persistent revision save service.
- `return_to_atlas(destination_id = "", notice = "")` to leave the world and
  restore the stored Atlas destination when no explicit destination is passed.
- `configure_pause_atlas_return()` enables **Pause → Options → Return to Atlas**
  for a trusted local-world launch. It requires a canonical UUID in the staged
  Atlas destination and configures the root's typed runner entry.

The world reads Chibi's position through `ChibiRunnerReadView`. The runner's
level entry script owns the staged pose, capsule queries, and input activation.

The runtime currently supports the `environment.woodland` preset and the
shared `scenery.fungus_block`, `scenery.autumn_leaf_bridge`,
`station.balance_beam`, `station.balance_rope`, and
`station.balance_rope_post` assets. `WorldFixtureRuntime` applies the
game-owned beam settings and per-instance static scenery collision before a
staged chunk can publish. It indexes route references before initial staging,
then resolves only weak placement views as cells stream. Route geometry is
derived from its ordered post records and clears generated collision when a
linked view is missing. Terrain uses signed 64 m X/Z cells, with Y left in
world metres. A loaded revision may contain at most 64 indexed cells under the
game's terrain budget. The format codec owns the schema/version,
compatibility, anchor, placement, and boundary rules.

## Native staging lifecycle

Terrain3D's collision bodies are native PhysicsServer objects tied to a
`World3D`. Staging uses a private SubViewport world. Before moving the entry,
the loader destroys the staged collision bodies while their physics space is
still alive. The root keeps the staging host through publication, rebuilds
Terrain3D collision in the live world, reconnects its placement streamer,
waits for initial cells and physics readiness, and validates spawn support
again. Only then does it mount Chibi and start `WorldSession`. Chibi's
camera, HUD and station registry initialise in the live scene. The SaveHub
scope belongs to that published session.

Register new game assets and environment presets in `authored_world_catalog.gd`.
