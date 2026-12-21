# sh_save

How everything in the game saves: at the same moments, through the same safe writes, with versions and a quarantine for what a build cannot read. It knows nothing about Chibi.

A feature describes its record as a **participant** and registers it in a **scope**. The scope reads, migrates, checks and writes the file. The feature never touches a file.

## Layout

```text
addons/sh_save/
  save_hub.gd          the SaveHub autoload: save moments, the app scope, world and player scopes
  save_scope.gd        SaveScope: one folder of records that live and save together
  save_participant.gd  SaveParticipant: the base class a record extends
  save_load.gd         SaveLoad: what a participant receives on load
  save_file.gd         SaveFile: safe JSON writing (temporary file, check, backup, set aside)
```

Tests live in `addons/sh_save/tests/` (`test_save_root.gd` covers the save root). `tests/test_world_save_scope.gd` covers the world scope inside a world session.

## Quick start

An app-wide record that loads when it registers and saves at every save moment:

```gdscript
extends Node  # an autoload, after SaveHub

class VolumeSave extends SaveParticipant:
	var owner_node: Node

	func _init(owner: Node) -> void:
		owner_node = owner
		key = &"volume"          # the file is user://app/volume.json
		version = 1

	func _save_data() -> Dictionary:
		return {"level": owner_node.level}

	func _load_data(data: Variant, loaded: SaveLoad) -> void:
		owner_node.level = float(data.level) if loaded.has_data() else 1.0

var level := 1.0
var _record := VolumeSave.new(self)

func _ready() -> void:
	(get_node("/root/SaveHub").app as SaveScope).register(_record)  # loads now

func set_level(value: float) -> void:
	level = value
	_record.save_now()  # or _record.request_save() for many changes a frame
```

## Scopes

| Scope | Folder | Lives | Owner |
| --- | --- | --- | --- |
| App | `user://app/` | the whole game | `SaveHub.app` |
| World | `user://worlds/<world_id>/` | one level visit | the world's owner, through `SaveHub.open_world` |
| Player | `user://players/<player_id>/` | reserved | `SaveHub.open_player`; nothing uses it yet |

Each participant has its own file, `<folder>/<key>.json`, so a damaged record never stops another from loading.

In Chibi the world scope belongs to the level's `WorldSession`: `features/living_world/world_save_service.gd` opens it when the session starts and closes it when the session closes. Register world records through `WorldSaveService.of(session).scope`.

## Save root

Every scope folder and path override that starts with `user://` is resolved against a save root, so one setting moves all of the addon's saves, the way a testing environment file points an app at another database.

| Set by | Example | Effect |
| --- | --- | --- |
| nothing (default) | | Saves stay in `user://`. |
| environment variable `SH_SAVE_ROOT` | `SH_SAVE_ROOT=/tmp/run-42 godot ...` | `user://app/clock.json` is written to `/tmp/run-42/app/clock.json`. |
| `SaveScope.root_override` in code | `SaveScope.root_override = "user://playtest"` | Wins over the environment variable. Set it before any scope opens, such as in the first autoload. |

The root may be an absolute folder or another `user://` folder. Paths that do not start with `user://`, and paths already under the root, are left alone. A scope resolves its folder when it is created, so `SaveHub.app_dir` and the other hub folders still read `user://...` while `SaveHub.app.dir` shows the real one.

`SaveScope.root()` returns the root in use and `SaveScope.resolve(path)` applies it. The root covers only what is saved through the addon; other `user://` files (engine logs, files a game writes itself) stay where they are. To isolate a whole run, start the process with its own platform data folder instead (HOME, APPDATA or XDG_DATA_HOME).

## SaveParticipant: what a record implements

Set these in `_init`:

| Member | Meaning |
| --- | --- |
| `key: StringName` | The record's stable name and file name. Never rename one that has shipped. |
| `version: int` | The schema version this build writes, from 1. |
| `host_only: bool` | Skipped in a scope without authority (a LAN guest's world): neither read nor written. |
| `path_override: String` | Use this file instead of `<folder>/<key>.json`. For tests and isolated runs. A `user://` path follows the save root. |
| `compact: bool` | Write without indentation, for large records. |

Override what you need:

| Callback | When | Meaning |
| --- | --- | --- |
| `_save_data() -> Dictionary` | each save moment, `save_now`, `request_save` | **Provide.** The record as plain data. |
| `_load_data(data: Variant, loaded: SaveLoad)` | once, in `register` (and `reload`) | **Receive.** `data` is the record at the current `version`, or null to start fresh. |
| `_check(data: Dictionary) -> String` | every read, and every new file before it replaces the old | `""` if this build can load it, otherwise why not. Default: any Dictionary. |
| `_migrations() -> Array[Callable]` | on read, before `_check` | Entry *i* turns version *i*+1 data into version *i*+2. Return the new Dictionary, or null to refuse the file. |
| `_should_write() -> bool` | before each write | False skips this moment and leaves the file alone. |
| `_written(ok: bool)` | after each write attempt | False means the previous file is still the one on disk. |

Helpers: `scope()`, `save_now() -> bool`, `request_save()`, and `load_result` (how the last load went).

## SaveLoad: what `_load_data` receives

- `result`:
  - `FRESH`: no save yet.
  - `SAVE`: the save loaded.
  - `BACKUP`: the save was unusable, so the backup loaded.
  - `UNREADABLE`: neither file was usable. Both stay on disk until the next write sets them aside.
  - `NO_AUTHORITY`: host-only in a guest scope.
- `has_data()`: true for `SAVE` and `BACKUP`.
- `path`: the file.
- `set_aside(entry, why)`: **quarantine.** Keep an entry this build cannot use, such as an unknown definition. It is stored verbatim in the record's `set_aside` list and written back on every save, so it is never lost.
- `previously_set_aside() -> Array`: what earlier loads set aside. Take back what this build understands, and set the rest aside again. Anything not set aside again is dropped.

## SaveScope: what an owner calls

`SaveScope.new(folder: String, authority := true)`: `folder` is resolved against the save root.

| Member | Meaning |
| --- | --- |
| `register(p) -> bool` | Add a record and load it straight away. False if the scope is closed, `p` has no key, is already registered, or another record here uses its file. |
| `unregister(p, write_last := true) -> bool` | Write it a last time, then release it. |
| `reload(p) -> SaveLoad.Result` | Read its file again and call `_load_data`. |
| `save(reason) -> bool` | A save moment: write every record once. A second call in the same frame does nothing. |
| `write(p) -> bool` | Write one record now. True when the file holds the record afterwards. |
| `request(p)` | Write one record at the end of this frame. Many requests in one frame make one write. |
| `close(reason)` | Save a last time (or flush pending requests if this frame already saved), then release everyone. A closed scope refuses everything. |
| `authority: bool` | False: host-only records are neither read nor written. |
| `dir`, `participants()`, `has(key)`, `path_of(p)`, `is_closed()` | Lookups. |
| signals `loaded(p, result)`, `written(p, ok)`, `closed` | For HUD messages and tests. |
| `static live_participants() -> int` | Records registered anywhere, for leak tests. |
| `static root()`, `static resolve(path)`, `static root_override`, `ROOT_ENV` | The save root; see [Save root](#save-root). |

A record that has not changed since it was loaded or last written is not rewritten.

## SaveHub: the autoload

Register `res://addons/sh_save/save_hub.gd` as the autoload `SaveHub`, first in the list, so other autoloads can register in their `_ready`. It has no `class_name`, because an autoload's name may not also be a class. Type it with `preload("res://addons/sh_save/save_hub.gd")`.

| Member | Meaning |
| --- | --- |
| signal `moment(reason)` | A save moment. `reason` is one of `scene_changed`, `interval`, `close`, `background` (Android) or `exit`. |
| `request_moment(reason)` | Announce a moment: listeners hear it, then the app scope saves. |
| `app: SaveScope` | The app scope. It saves at every moment. |
| `open_world(world_id, authority := true) -> SaveScope` / `close_world(scope)` | A world's scope. Its owner decides which moments reach it. |
| `world_scopes()` | World scopes open now. |
| `open_player(player_id, authority := true)` / `close_player(scope)` | Reserved for inventory, XP and unlocks. |
| `interval_sec`, `app_dir`, `worlds_dir`, `players_dir` | Settable. Set the folders before scopes open. Folders under `user://` follow the [save root](#save-root). |

## On disk

```json
{ "sh_save": 1, "key": "world_clock", "version": 1,
  "data": { "world_minutes": 1051.5, "moon_phase": 0.5, "day_length_minutes": 16.0 },
  "set_aside": [] }
```

- **Writing:** `<file>.tmp` is written, read back and checked (envelope, migrations, `_check`), then renamed into place. The previous good file becomes `<file>.bak`.
- **A file that fails the check** (garbled, truncated, another key, a newer version, or refused by a migration) is moved to `<file>.damaged`, numbered `-2`, `-3` and so on. It is never written over and never copied into the backup.
- **Reading:** the file, then the backup, then a fresh start. Looking around writes nothing.
- **Exact numbers:** floats are written at full precision, but Godot reads about one float64 in ten back from that text one unit off in the last place (`JSON`, `to_float` and `str_to_var` alike). Integers are exact only up to 2^53. A record that must come back bit for bit stores those values as strings: a 64-bit generator state as a decimal string, and floats the way `SimSave.exact` does (`"f64:<hex>"` for each one the text would not carry).
- **Values:** only JSON values. Convert colours, vectors and the like to strings or arrays in `_save_data`.

## Not here

- An atomic commit across several records: that needs a journal.
- Cloud saves.
- What each record holds. That belongs to its feature.

## Dependency rule

Nothing in the addon may name a path outside it, one of the game's autoloads or classes, or `sh_sim`'s classes. The game joins scopes to its own owners in `features/`. `addons/sh_save/tests/test_save_boundary.gd` fails on any of these, and on a missing README.
