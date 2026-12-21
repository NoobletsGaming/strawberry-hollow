# sh_world_editor

`sh_world_editor` is a portable runtime shell for a scene-scoped world editing
session. It provides an orbit camera, a themeable toolbar, desktop and touch
navigation, an injectable tool lifecycle, and a typed request surface for host
commands and history. The game supplies permissions, world readiness, edit
authority, streaming, lighting presentation, catalog content, and saving.

## Install and compatibility

Copy `addons/sh_world_editor/` into a Godot 4.8 project. The addon uses only
Godot's built-in GDScript, 3D nodes, and Controls. It has no plugin, autoload,
renderer, or external addon dependency. This release is **0.2.0** (`VERSION`);
the checked project uses Godot 4.8 stable.

No project setting is required. If the host enables **Emulate Touch From Mouse**,
the session filters the synthetic touch event and consumes it before GUI input,
so a desktop click does not activate a toolbar control twice. When mouse-from-touch
emulation is disabled, touch on a control forwards mouse events to the GUI for
buttons and the daylight slider.

The public API is in its initial 0.x release. A breaking API change increments
the minor version until 1.0. After 1.0, breaking API or request-data changes use
a new major version and include a migration note here.

## Quick start

Instance the session under the authored world's scene root. Configure callbacks
before adding it to the tree, connect the signals the host uses, then call
`begin()`. The addon never grants write access by itself; the host supplies and
rechecks policy before forwarding requests.

```gdscript
var session := preload(
	"res://addons/sh_world_editor/sh_world_editor_session.tscn"
).instantiate() as ShWorldEditorSession
var options := ShWorldEditorSessionOptions.new()
options.focus_query = Callable(self, "_focus_ready_world_point")
options.runner_position_query = Callable(self, "_current_player_position")
options.initial_lighting_hour = 17.5
options.initial_lighting_playing = false
options.return_button_label = "Return to Player"
session.configure(options)
add_child(session)
session.ground_focus_changed.connect(_on_editor_ground_focus_changed)
session.tool_operation_requested.connect(_on_editor_operation_requested)
session.session_closing.connect(_on_editor_closing)
session.session_closed.connect(_on_editor_closed)
session.lighting_hour_changed.connect(_preview_local_lighting_hour)
session.lighting_playback_changed.connect(_set_local_lighting_preview_playing)
session.begin()

func _focus_ready_world_point(screen_position: Vector2) -> ShWorldEditorFocusResult:
	var hit := query_ready_ground(screen_position)
	return ShWorldEditorFocusResult.hit(hit.position) if hit else ShWorldEditorFocusResult.miss()

func _current_player_position() -> Vector3:
	return player.global_position
```

The default focus query intersects the ground plane at world Y = 0. A game
should inject a readiness-aware query. Return `NOT_READY` or `MISS` while leaving
the current camera focus unchanged. The camera's `ground_focus_changed` signal
is a streaming interest hint, not a readiness claim: it emits for camera pan,
orbit-centred focus, return-to-player, and accepted focus hits.

## Public API

| Type | Public members |
| --- | --- |
| `ShWorldEditorSession` | `VERSION == "0.2.0"`; `configure(options) -> bool`, `begin() -> bool`, `close(reason = &"requested")`, `set_write_access(allowed, reason = "")`, `set_history_state(can_undo, can_redo, undo_label = "", redo_label = "")`, `report_command_result(result)`, `set_active_tool(tool) -> bool`, `cancel_active_tool(reason)`, `add_overlay_control(control) -> bool`, `remove_overlay_control(control)`, `register_interactive_control(control) -> bool`, `unregister_interactive_control(control)`, `focus_at_screen_position(position) -> ShWorldEditorFocusResult`, `focus_view_center()`, `return_to_runner() -> bool`, `toggle_top_view() -> bool`, and `set_lighting_preview_state(hour, playing)`. Read `camera`, `toolbar`, and `is_open`. Emits `focus_requested`, `ground_focus_changed(world_position)`, `top_view_changed(enabled)`, `return_to_runner_requested`, `pan_mode_changed(enabled)`, `undo_requested`, `redo_requested`, `lighting_hour_changed(hour)`, `lighting_playback_changed(playing)`, `exit_requested`, `tool_operation_requested(operation)`, `tool_cancelled(reason)`, `session_started`, `session_closing(reason)`, and `session_closed(reason)`. |
| `ShWorldEditorSessionOptions` | Theme and optional toolbar scene; `show_lighting_controls`, `show_history_controls`, `return_button_label`, safe-area insets (left, top, right, bottom in viewport pixels), initial preview hour/play state, touch Pan default, and bounded camera distance defaults. Set `focus_query(screen_position) -> ShWorldEditorFocusResult` and `runner_position_query() -> Vector3` callables. |
| `ShWorldEditorFocusResult` | `hit(position)`, `not_ready(reason)`, and `miss(reason)`. Read `status`, `world_position`, and `reason`. `HIT`, `NOT_READY`, and `MISS` are distinct; only `HIT` moves the camera. |
| `ShWorldEditorOperation` | `preview(payload)`, `apply(payload)`, and `cancel(payload = null, reason = &"cancelled")`; read `kind`, `payload`, and `cancellation_reason`. The payload is opaque to this addon. |
| `ShWorldEditorCommandResult` | `success(message = "", history_label = "")` or `failure(code, message)`. Codes are `SUCCESS`, `DENIED`, `STALE`, `UNAVAILABLE`, and `CANCELLED`; read `succeeded`, `code`, `message`, and `history_label`. |
| `ShWorldEditorTool` | Subclass and override `_on_activate(context)`, `_on_pointer_intent(intent)`, `_on_wheel_intent(screen_position, steps) -> bool`, `_on_cancel(reason)`, and `_on_deactivate()`. Use `handle_wheel(screen_position, steps) -> bool` to claim wheel input before camera zoom; return `false` when the cursor is outside the tool's interaction area. Use `request_operation(operation)`, `has_preview()`, `report_status(message)`, and `cancel(reason)`. Signals are `operation_requested(operation)`, `preview_active_changed(active)`, and `status_changed(message)`. The base class emits `CANCEL` with its preview payload during interruption. |
| `ShWorldEditorToolContext` | `camera`, `viewport`, and `focus_at(position) -> ShWorldEditorFocusResult` for the active session. |
| `ShWorldEditorPointerIntent` | Normalized `PRESS`, `MOVE`, `RELEASE`, or `CANCEL` with source, pointer ID, position, relative motion, and button. Tools receive only world-started pointers; captured UI pointers stay with the GUI. |
| `ShWorldEditorToolbar` | Default themeable Control with `focus_requested`, `top_view_toggled`, `return_to_runner_requested`, `pan_mode_toggled`, `undo_requested`, `redo_requested`, `lighting_hour_changed`, `lighting_playback_changed`, and `exit_requested` signals. It exposes `set_lighting_state`, `set_write_access`, `set_history_state`, `report_command_result`, `set_touch_pan_mode`, `set_top_view`, `set_return_button_label`, `set_safe_area_insets`, and visibility methods. |

The command and history methods are request/status surfaces only. The host must
recheck its bound world and permissions at preview, apply, undo, and redo. A
missing write capability fails closed. The addon does not create a transaction,
persist a revision, or keep an authoritative undo stack.

`session_closing(reason)` is the sole synchronous pre-close hook. It runs before
the addon restores the previously current camera, GUI focus, and mouse mode. A
host can restore runner streaming interest, release its bounded camera lease,
arm a native Back guard, and clear input locks there. `session_closed(reason)`
runs after local restoration. Close is idempotent. Access revocation, application
focus loss, exit controls, cancel keys, system Back, and scene teardown cancel a
pending tool preview.

The session disables `SceneTree.quit_on_go_back` only while open. It consumes
`ui_cancel` and `NOTIFICATION_WM_GO_BACK_REQUEST`; the previous tree policy is
restored after the Back event finishes. The game should keep its own world-modal
and pause guards in place through `session_closing` and clear them after
`session_closed`.

## Default interaction

- Desktop: right-drag orbits and tilts, middle-drag pans across the current
  ground plane, and the wheel zooms. Focus, Top View, Return to Player, Undo,
  Redo, Exit, and daylight controls are visible.
- Touch: one-finger Pan starts enabled; turn it off to use the active tool. Two
  fingers pan by centroid, pinch to zoom, and twist to orbit. A second contact
  cancels an active preview immediately, even if that contact begins over a
  toolbar control. Captured fingers cannot start or finish a tool action after
  multitouch takes over. All fingers must lift before the next tool press.
- UI: interactive toolbar contacts and registered overlay rectangles receive
  touch through the GUI and are excluded from single-finger camera and
  tool gestures. `add_overlay_control()` attaches a game-owned Control to the
  session's CanvasLayer and registers it for touch, wheel, and world-tool
  isolation. Call `remove_overlay_control()` when the host removes that UI.
  The host can pass safe area insets and a theme for the target device.
- Lighting: the slider and Play/Pause buttons emit local preview intents. The
  game binds them to its presentation layer and clears that preview on close.
  They never mutate a world clock or save lighting.

The default view contains only camera and status controls. There is no catalog,
selection model, asset loader, level format, save implementation, or game policy
inside this addon. A custom toolbar scene must extend `ShWorldEditorToolbar` so
the session can bind the same signals. Alternatively, theme the default scene
through `options.theme`.

## Standalone example and verification

The self-contained example injects a test tool and exercises preview, apply,
history reporting, focus, and camera restoration:

```sh
godot --headless --path . --script res://tools/launch.gd -- -- --headless --script res://addons/sh_world_editor/tests/examples/basic_session.gd
```

From this repository, run the addon-only portability proof and its isolated
runtime coverage:

```sh
godot --headless --path . --script res://tests/run_all.gd -- --only addons/sh_world_editor/tests/test_sh_world_editor_portability.gd
```

The proof copies only this addon and its example/tests into fresh projects,
imports them, exercises native touch GUI routing with mouse-from-touch disabled,
checks camera and tool lifecycles, runs the boundary scanner, and verifies that
a seeded game dependency fails. It removes its temporary projects afterward.

## Files and runtime behavior

The addon has no file writes, plugin settings, project setting changes, or
autoloads. Runtime state is scene scoped and in memory. Godot may write normal
project import metadata. The independent `VERSION` file and all public runtime
scripts and scenes live under `addons/sh_world_editor/`; its runnable example,
boundary check, and portability proof live under `addons/sh_world_editor/tests/`.
