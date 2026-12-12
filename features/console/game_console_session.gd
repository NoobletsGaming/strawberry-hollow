extends Node

## Game-owned command registrations and permission policy for one gameplay HUD.
## The reusable registry and visible panel live in sh_console and GameConsoleHUD.

const RegistryScript := preload("res://addons/sh_console/sh_console_registry.gd")
const PermissionResultScript := preload("res://addons/sh_console/types/sh_console_permission_result.gd")

var registry: Object
var _hud: TouchControlsHUD
var _runner: Node
var _level_root: Node
var _teleport_handler: Object
var _developer_policy: Node


func setup(hud: TouchControlsHUD, runner: Node) -> void:
	_hud = hud
	_runner = runner
	_level_root = _find_level_root(runner)
	_developer_policy = get_node_or_null("/root/DeveloperConsolePolicy")
	registry = RegistryScript.new()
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
	if not _developer_mode_enabled():
		return "Enable developer mode on the title screen by pressing the strawberry three times."
	if not is_solo_console_session():
		return "Teleport is only available in a solo session."
	if not is_instance_valid(_runner) or not is_instance_valid(_level_root):
		return "Teleport is unavailable because this level is changing."
	return ""


func is_developer_mode_enabled() -> bool:
	return _developer_mode_enabled()


func is_solo_console_session() -> bool:
	return is_instance_valid(_hud) and _hud.is_solo_console_session()


func get_registry() -> Object:
	return registry


func _register_teleport_command() -> void:
	var handler_script := load("res://features/console/teleport_handler.gd") as Script
	if handler_script == null:
		push_error("The teleport command handler could not be loaded.")
		return
	_teleport_handler = handler_script.new()
	_teleport_handler.call(
		"bind",
		_level_root,
		_runner,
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


func _check_developer_permission(
	_context: Variant, command: StringName, _arguments: PackedStringArray
) -> Object:
	if command == &"teleport":
		var reason := teleport_denial_reason()
		if not reason.is_empty():
			return PermissionResultScript.deny(reason)
	return PermissionResultScript.allow()


func _developer_mode_enabled() -> bool:
	if not is_instance_valid(_developer_policy):
		_developer_policy = get_node_or_null("/root/DeveloperConsolePolicy")
	return is_instance_valid(_developer_policy) \
		and bool(_developer_policy.call("is_developer_mode_enabled"))


func _find_level_root(runner: Node) -> Node:
	if not is_instance_valid(runner):
		return null
	var result: Node
	var ancestor := runner.get_parent()
	while ancestor != null:
		var scene_path := str(ancestor.get("scene_file_path"))
		if scene_path.begins_with("res://levels/"):
			result = ancestor
		ancestor = ancestor.get_parent()
	return result
