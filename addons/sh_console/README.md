# sh_console

`sh_console` is a standalone command registry, line parser, execution result
log, and optional themeable Control panel for Godot. It contains no game rules.
The project supplies command handlers, permission policy, callback context,
and any custom presentation it needs.

## Install and compatibility

Copy `addons/sh_console/` into the same path in a Godot 4.7.x project. Godot
registers its `class_name` scripts on project scan. No plugin enablement,
autoload, external dependency, renderer feature, or project setting is needed.
The addon uses built-in GDScript and Controls only. Its version is **0.1.0**.

This is the initial 0.x public API. Until 1.0, a breaking API change increments
the minor version and this section will include a migration note. From 1.0,
versions follow semantic versioning; breaking API or result-data changes use a
new major version and include migration steps here.

## Quick start

Create one registry for the lifetime of a console session. Pass any caller
context through to permission and handler callbacks. Handler callbacks may
await signals or timers before returning a result.

```gdscript
var console := ShConsoleRegistry.new()
console.register_command(&"echo", _echo, _can_echo, "/echo <text>", "Print text.")
console.result_added.connect(_on_console_result)

func _can_echo(_context: Variant, _command: StringName, _arguments: PackedStringArray) -> ShConsolePermissionResult:
	return ShConsolePermissionResult.allow()

func _echo(_context: Variant, arguments: PackedStringArray) -> ShConsoleResult:
	return ShConsoleResult.success(" ".join(arguments))

func _on_console_result(result: ShConsoleResult) -> void:
	print(result.input_line, " → ", result.message)

# A custom HUD can use the same signal and history without using the panel.
var result: ShConsoleResult = await console.execute_line("/echo hello")
```

For a synchronous permission decision, return an explicit allow or a denial
with a local explanation:

```gdscript
func _can_teleport(context: Variant, _command: StringName, _arguments: PackedStringArray) -> ShConsolePermissionResult:
	if not context.developer_mode:
		return ShConsolePermissionResult.deny("Developer mode is disabled.")
	return ShConsolePermissionResult.allow()
```

The registry checks permission before calling a handler. A handler that awaits
work with later side effects should repeat any time-sensitive policy check
immediately before committing those effects.

To use the default view, instance
`res://addons/sh_console/sh_console_panel.tscn`, call
`bind_registry(console, context)`, and add it to a Control tree. The view uses
the inherited Godot Theme for its controls. Set a custom Theme on the panel or
any child to change its appearance. Call `focus_command_input()` when opening
it and handle `close_requested` to close it. Projects can replace the entire
view and consume `result_added` plus `get_log()` directly.

## Public API

| Type | Public interface |
| --- | --- |
| `ShConsoleRegistry` | `VERSION == "0.1.0"`; `new(history_capacity: int = 64)`. `register_command(name: StringName, handler: Callable, permission: Callable = Callable(), usage: String = "", description: String = "") -> bool`. `unregister_command(name) -> bool`, `has_command(name) -> bool`, `command_names() -> Array[StringName]`, `command_details(name) -> Dictionary`, `get_log() -> Array[ShConsoleResult]`, `clear_log() -> void`, and `execute_line(line: String, context: Variant = null) -> ShConsoleResult`. Emits `result_added(result)` once per submitted line, including parse, unknown-command, permission, and handler failures; emits `log_cleared` when history is cleared. |
| `ShConsoleParser` | `parse_line(line: String) -> ShConsoleParseResult`. |
| `ShConsoleParseResult` | Read-only `valid`, `command_name`, copied `arguments`, and `error`. |
| `ShConsolePermissionResult` | `allow()` or `deny(reason: String)`. Read-only `allowed` and `reason`. Permission callback signature: `(context, command_name, arguments) -> ShConsolePermissionResult`. It is synchronous. |
| `ShConsoleResult` | `success(message: String = "")` or `failure(message: String)`. Read-only `succeeded`, `message`, `command_name`, and `input_line`. Handler callback signature: `(context, arguments) -> ShConsoleResult`; handlers may be asynchronous. |
| `ShConsolePanel` | `bind_registry(registry, context = null)`, `focus_command_input()`, `command_completed(result)` and `close_requested`. A custom view can use the registry signal instead. |

Register lowercase command names containing letters, digits, `_` or `-`, with
a letter first. Each command has one handler and optional permission callback.
`usage` and `description` are retained in `command_details()` for caller-built
help views.

The parser trims surrounding whitespace, accepts one optional leading `/`,
and splits arguments on whitespace. Single and double quotes keep whitespace
inside one argument. A backslash escapes the following character. Unclosed
quotes and a trailing backslash are rejected. Command names are case
insensitive and are normalized to lowercase. It does not evaluate shell
expressions, separators, pipes, or substitutions. A second leading slash is
invalid rather than another command prefix.

`command_names()` returns names in ascending order. `execute_line()` invokes
permission first and awaits a handler if it suspends.
The handler must return `ShConsoleResult`. A missing or invalid permission
decision fails closed. The result log keeps at most `history_capacity` recent
outcomes in oldest-first order; zero or a negative capacity disables stored
history but not the live signal. The registry and log are in-memory only and
are not persisted.

## Example and checks

The runnable example demonstrates an allowed asynchronous command and a
permission denial:

```sh
godot --headless --path . --script res://tools/launch.gd -- -- --headless --script res://addons/sh_console/tests/examples/basic_console.gd
```

The standalone suite and portability check run from the Strawberry Hollow
project root:

```sh
godot --headless --path . --script res://tests/run_all.gd -- --only addons/sh_console/tests/test_sh_console.gd
godot --headless --path . --script res://tests/run_all.gd -- --only addons/sh_console/tests/test_sh_console_portability.gd
```

The portability check copies only the addon and its tests into clean temporary
Godot projects, imports them, runs the example and boundary check, and removes
the temporary projects. `addons/sh_console/tests/test_sh_console_boundary.gd` scans
addon scripts for game code and paths outside the addon.

## Files and runtime behavior

Public runtime scripts and the optional packed panel scene live under
`addons/sh_console/`. The addon reads no project files, autoloads, game
resources, or external services. It writes no runtime files. Godot may create
its normal project scan cache. Commands, callback context, and result history
remain in memory for the lifetime of the registry. Tests and the runnable
example live under `addons/sh_console/tests/`.
