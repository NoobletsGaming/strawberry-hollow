extends Node

## Game-owned command registrations and permission policy for one gameplay HUD.
## The reusable registry and visible panel live in sh_console and GameConsoleHUD.

const RegistryScript := preload("res://addons/sh_console/sh_console_registry.gd")
const PermissionResultScript := preload("res://addons/sh_console/types/sh_console_permission_result.gd")
const WorldClockScript := preload("res://features/world_time/world_clock.gd")

signal developer_mode_changed

var registry: Object
var _hud: TouchControlsHUD
var _runner: Node
var _level_root: Node
var _teleport_handler: Object
var _time_handler: Object
var _lan_handler: Object
var _developer_policy: Node
var _world_designer_entry := Callable()
var _developer_build_entry := Callable()
var _world_authoring_permission := Callable()
var _world_authoring_command := Callable()


func setup(hud: TouchControlsHUD, runner: Node) -> void:
	_hud = hud
	_runner = runner
	_level_root = _find_level_root(runner)
	_developer_policy = get_node_or_null("/root/DeveloperConsolePolicy")
	if is_instance_valid(_developer_policy) and _developer_policy.has_signal("developer_mode_enabled"):
		var enabled := Callable(self, "_on_developer_mode_enabled")
		if not _developer_policy.is_connected("developer_mode_enabled", enabled):
			_developer_policy.connect("developer_mode_enabled", enabled)
	registry = RegistryScript.new()
	_register_time_commands()
	_register_world_designer_command()
	_register_developer_build_command()
	_register_world_authoring_command()
	if is_instance_valid(_developer_policy) and _developer_policy.has_signal("lan_enabled_changed"):
		var lan_changed := Callable(self, "_on_lan_enabled_changed")
		if not _developer_policy.is_connected("lan_enabled_changed", lan_changed):
			_developer_policy.connect("lan_enabled_changed", lan_changed)
	_on_lan_enabled_changed(_lan_enabled())
	if runner != null:
		_register_teleport_command()


func execute_line(line: String) -> void:
	if registry == null:
		return
	await registry.execute_line(line, self)


func can_run_teleport() -> bool:
	return teleport_denial_reason().is_empty()


## The handler asks for this again after streamed waits, before committing.
func teleport_denial_reason() -> String:
	var command_reason := developer_command_denial_reason()
	if not command_reason.is_empty():
		return command_reason
	if not is_instance_valid(_runner) or not is_instance_valid(_level_root):
		return "Teleport is unavailable because this level is changing."
	return ""


func developer_command_denial_reason() -> String:
	if not _developer_mode_enabled():
		return "Enable developer mode on the title screen by pressing the strawberry three times."
	if not is_solo_console_session():
		return "Developer commands are only available in a solo session."
	return ""


func is_developer_mode_enabled() -> bool:
	return _developer_mode_enabled()


## The level composition injects this without coupling the console to the editor.
## The callable takes no arguments and returns a ShConsoleResult.
func bind_world_designer_entry(entry: Callable) -> void:
	_world_designer_entry = entry


## The level supplies the same arranging entry used by its gameplay view.
func bind_developer_build_entry(entry: Callable) -> void:
	_developer_build_entry = entry


## The authored-world composition injects this without coupling the console to
## its editor host. Both callbacks are rechecked at command execution time.
func bind_world_authoring_commands(permission: Callable, command: Callable) -> void:
	_world_authoring_permission = permission
	_world_authoring_command = command


func is_touch_console_available() -> bool:
	return _developer_mode_enabled() and is_solo_console_session()


func is_solo_console_session() -> bool:
	return is_instance_valid(_hud) and _hud.is_solo_console_session()


func get_registry() -> Object:
	return registry


func _register_world_designer_command() -> void:
	var registered := bool(registry.call(
		"register_command",
		&"designer",
		Callable(self, "_execute_world_designer"),
		Callable(self, "_check_world_designer_permission"),
		"",
		"Open the authored-world designer for this solo session."
	))
	if not registered:
		push_error("Could not register the world designer command.")


func _register_developer_build_command() -> void:
	var registered := bool(registry.call(
		"register_command",
		&"build",
		Callable(self, "_execute_developer_build"),
		Callable(self, "_check_developer_build_permission"),
		"",
		"Open Arrange at Chibi's current position in this solo session."
	))
	if not registered:
		push_error("Could not register the build developer command.")


func _check_developer_build_permission(
	_context: Variant, _command: StringName, arguments: PackedStringArray
) -> Object:
	if not arguments.is_empty():
		return PermissionResultScript.deny("Usage: /build")
	var reason := developer_command_denial_reason()
	if not reason.is_empty():
		return PermissionResultScript.deny(reason)
	if not is_instance_valid(_hud) or _hud.is_gameplay_input_suppressed():
		return PermissionResultScript.deny("Arrange is unavailable while another view is open.")
	if not _developer_build_entry.is_valid():
		return PermissionResultScript.deny("Arrange is unavailable in this world.")
	return PermissionResultScript.allow()


func _execute_developer_build(_context: Variant, arguments: PackedStringArray) -> Object:
	var permission: Variant = _check_developer_build_permission(null, &"build", arguments)
	if not permission.allowed:
		return ShConsoleResult.failure(permission.reason)
	var outcome: Variant = await _developer_build_entry.call()
	if outcome is ShConsoleResult:
		return outcome
	return ShConsoleResult.failure("Arrange did not return a command result.")


func _register_world_authoring_command() -> void:
	var registered := bool(registry.call(
		"register_command",
		&"author",
		Callable(self, "_execute_world_authoring_command"),
		Callable(self, "_check_world_authoring_permission"),
		"catalog [filter] | cell <x> <z> | position <x> <z> | dry-run place|terrain ... | apply <token> | cancel <token>",
		"Inspect or explicitly edit a bounded local authored world in a solo developer session."
	))
	if not registered:
		push_error("Could not register the world authoring command.")


func _check_world_authoring_permission(
	_context: Variant, _command: StringName, arguments: PackedStringArray
) -> Object:
	var reason := developer_command_denial_reason()
	if not reason.is_empty():
		return PermissionResultScript.deny(reason)
	if not _world_authoring_permission.is_valid():
		return PermissionResultScript.deny("Authored-world commands are unavailable in this world.")
	var decision: Variant = _world_authoring_permission.call(arguments)
	if not decision is ShConsolePermissionResult:
		return PermissionResultScript.deny("The authored-world permission check returned no valid decision.")
	return decision


func _execute_world_authoring_command(
	_context: Variant, arguments: PackedStringArray
) -> Object:
	var reason := developer_command_denial_reason()
	if not reason.is_empty():
		return ShConsoleResult.failure(reason)
	if not _world_authoring_command.is_valid():
		return ShConsoleResult.failure("Authored-world commands are unavailable in this world.")
	var permission: Variant = _check_world_authoring_permission(null, &"author", arguments)
	if not permission.allowed:
		return ShConsoleResult.failure(permission.reason)
	var outcome: Variant = await _world_authoring_command.call(arguments)
	if outcome is ShConsoleResult:
		return outcome
	return ShConsoleResult.failure("The authored-world command did not return a command result.")


func _check_world_designer_permission(
	_context: Variant, _command: StringName, arguments: PackedStringArray
) -> Object:
	if not arguments.is_empty():
		return PermissionResultScript.deny("Usage: /designer")
	var reason := world_designer_denial_reason()
	if not reason.is_empty():
		return PermissionResultScript.deny(reason)
	return PermissionResultScript.allow()


## Rechecked both by command dispatch and immediately before the injected entry.
func world_designer_denial_reason() -> String:
	if not _developer_mode_enabled():
		return "Enable developer mode on the title screen by pressing the strawberry three times."
	if not is_solo_console_session():
		return "Designer mode is only available in a solo session."
	if not _world_designer_entry.is_valid():
		return "Designer mode is unavailable in this world."
	return ""


func _execute_world_designer(_context: Variant, arguments: PackedStringArray) -> Object:
	if not arguments.is_empty():
		return ShConsoleResult.failure("Usage: /designer")
	var reason := world_designer_denial_reason()
	if not reason.is_empty():
		return ShConsoleResult.failure(reason)
	var outcome: Variant = await _world_designer_entry.call()
	if outcome is ShConsoleResult:
		return outcome
	return ShConsoleResult.failure("The world designer did not return a command result.")


func _register_teleport_command() -> void:
	var teleport_actor := _runner as Node3D
	if teleport_actor == null or not teleport_actor.has_method("get_read_view"):
		return
	var handler_script := load("res://features/console/teleport_handler.gd") as Script
	if handler_script == null:
		push_error("The teleport command handler could not be loaded.")
		return
	_teleport_handler = handler_script.new()
	_teleport_handler.call(
		"bind",
		_level_root,
		teleport_actor,
		Callable(self, "is_developer_mode_enabled"),
		Callable(self, "is_solo_console_session")
	)
	var registered := bool(registry.call(
		"register_command",
		&"teleport",
		Callable(_teleport_handler, "execute"),
		Callable(self, "_check_developer_permission"),
		"x z | x y z",
		"Move to a safe surface or an exact clear position in this level."
	))
	if not registered:
		push_error("Could not register the teleport developer command.")


func _register_time_commands() -> void:
	var clock := get_node_or_null(^"/root/WorldClock") as WorldClockScript
	var handler_script := load("res://features/console/time_handler.gd") as Script
	if clock == null or handler_script == null:
		push_error("The time and moon command handler could not be loaded.")
		return
	_time_handler = handler_script.new()
	_time_handler.call("bind", clock)
	var time_registered := bool(registry.call(
		"register_command",
		&"time",
		Callable(_time_handler, "execute_time"),
		Callable(self, "_check_developer_permission"),
		"set HHMM | add HHMM | sub HHMM | get | freeze | resume",
		"Inspect and adjust the solo session's transient sky and weather presentation time."
	))
	var moon_registered := bool(registry.call(
		"register_command",
		&"moon",
		Callable(_time_handler, "execute_moon"),
		Callable(self, "_check_developer_permission"),
		"set <phase> | get",
		"Inspect and adjust the solo session's transient normalized moon phase."
	))
	if not time_registered or not moon_registered:
		push_error("Could not register the time and moon developer commands.")


func _register_lan_command() -> void:
	var handler_script := load("res://features/console/lan_handler.gd") as Script
	if handler_script == null:
		push_error("The LAN command handler could not be loaded.")
		return
	_lan_handler = handler_script.new()
	_lan_handler.call("bind", _hud, get_node_or_null(^"/root/ColonyLan"))
	var registered := bool(registry.call(
		"register_command",
		&"lan",
		Callable(_lan_handler, "execute"),
		Callable(self, "_check_lan_permission"),
		"status | open | close",
		"Inspect, open or close LAN hosting, like the Strawberry tab."
	))
	if not registered:
		push_error("Could not register the LAN developer command.")


func _lan_enabled() -> bool:
	return is_instance_valid(_developer_policy) and _developer_policy.has_method("is_lan_enabled") \
		and bool(_developer_policy.call("is_lan_enabled"))


func _on_lan_enabled_changed(enabled: bool) -> void:
	if registry == null:
		return
	if enabled:
		if not bool(registry.call("has_command", &"lan")):
			_register_lan_command()
	elif bool(registry.call("has_command", &"lan")):
		registry.call("unregister_command", &"lan")


## Unlike /time, /lan stays usable while a guest is connected so the host can
## close LAN; guests are refused at execution time by the handler too.
func _check_lan_permission(
	_context: Variant, _command: StringName, _arguments: PackedStringArray
) -> Object:
	if not _lan_enabled():
		return PermissionResultScript.deny("Enable LAN in developer Options first.")
	if not _developer_mode_enabled():
		return PermissionResultScript.deny(
			"Enable developer mode on the title screen by pressing the strawberry three times.")
	var reason := str(_lan_handler.call("denial_reason")) if _lan_handler != null else "LAN is unavailable."
	if not reason.is_empty():
		return PermissionResultScript.deny(reason)
	return PermissionResultScript.allow()


func _check_developer_permission(
	_context: Variant, command: StringName, _arguments: PackedStringArray
) -> Object:
	if command == &"teleport":
		var reason := teleport_denial_reason()
		if not reason.is_empty():
			return PermissionResultScript.deny(reason)
	else:
		var reason := developer_command_denial_reason()
		if not reason.is_empty():
			return PermissionResultScript.deny(reason)
	return PermissionResultScript.allow()


func _developer_mode_enabled() -> bool:
	if not is_instance_valid(_developer_policy):
		_developer_policy = get_node_or_null("/root/DeveloperConsolePolicy")
	return is_instance_valid(_developer_policy) \
		and bool(_developer_policy.call("is_developer_mode_enabled"))


func _on_developer_mode_enabled() -> void:
	developer_mode_changed.emit()


func _find_level_root(runner: Node) -> Node:
	if not is_instance_valid(runner):
		return null
	var result: Node
	var ancestor := runner.get_parent()
	while ancestor != null:
		var scene_path := str(ancestor.get("scene_file_path"))
		if scene_path.begins_with("res://levels/") or ancestor.has_method("is_publication_ready"):
			result = ancestor
		ancestor = ancestor.get_parent()
	return result
