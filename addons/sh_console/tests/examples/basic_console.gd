extends SceneTree
## Standalone sh_console example.
## godot --headless --path . --script res://tools/launch.gd -- -- --headless --script res://addons/sh_console/tests/examples/basic_console.gd

class ExampleContext extends RefCounted:
	var may_greet := true


var _registry := ShConsoleRegistry.new()


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_registry.register_command(&"greet", _greet, _may_greet, "/greet <name>", "Greet a name.")
	var context := ExampleContext.new()
	var allowed := await _registry.execute_line("/greet \"strawberry hollow\"", context)
	print("ALLOWED [%s]: %s" % [allowed.command_name, allowed.message])
	context.may_greet = false
	var denied := await _registry.execute_line("/greet friend", context)
	print("DENIED [%s]: %s" % [denied.command_name, denied.message])
	quit(0)


func _may_greet(context: Variant, _command: StringName, _arguments: PackedStringArray) -> ShConsolePermissionResult:
	var example_context := context as ExampleContext
	if example_context == null or not example_context.may_greet:
		return ShConsolePermissionResult.deny("Greeting is disabled for this session.")
	return ShConsolePermissionResult.allow()


func _greet(_context: Variant, arguments: PackedStringArray) -> ShConsoleResult:
	await create_timer(0.01).timeout
	if arguments.size() != 1:
		return ShConsoleResult.failure("Usage: /greet <name>")
	return ShConsoleResult.success("Hello, %s!" % arguments[0])
