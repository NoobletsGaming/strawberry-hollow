class_name ShConsolePanel
extends PanelContainer
## A small, themeable command entry panel for projects without a custom view.

signal command_completed(result: ShConsoleResult)
signal close_requested

var _registry: ShConsoleRegistry
var _execution_context: Variant

@onready var _log: RichTextLabel = %Log
@onready var _command_input: LineEdit = %CommandInput
@onready var _run_button: Button = %RunButton


func _ready() -> void:
	focus_mode = Control.FOCUS_ALL
	_command_input.text_submitted.connect(_on_text_submitted)
	_run_button.pressed.connect(_on_run_pressed)
	_connect_registry()
	_render_log()


## Binds a registry and the opaque value passed to callbacks.
func bind_registry(registry: ShConsoleRegistry, context: Variant = null) -> void:
	if _registry != null and _registry.result_added.is_connected(_on_result_added):
		_registry.result_added.disconnect(_on_result_added)
	if _registry != null and _registry.log_cleared.is_connected(_on_log_cleared):
		_registry.log_cleared.disconnect(_on_log_cleared)
	_registry = registry
	_execution_context = context
	if is_node_ready():
		_connect_registry()
		_render_log()


## Focuses the command field. Opening and closing policy belongs to the caller.
func focus_command_input() -> void:
	if is_node_ready():
		_command_input.grab_focus()


func _connect_registry() -> void:
	if _registry == null:
		return
	if not _registry.result_added.is_connected(_on_result_added):
		_registry.result_added.connect(_on_result_added)
	if not _registry.log_cleared.is_connected(_on_log_cleared):
		_registry.log_cleared.connect(_on_log_cleared)


func _on_text_submitted(line: String) -> void:
	_submit(line)


func _on_run_pressed() -> void:
	_submit(_command_input.text)


func _submit(line: String) -> void:
	if _registry == null:
		return
	_command_input.clear()
	var result: ShConsoleResult = await _registry.execute_line(line, _execution_context)
	command_completed.emit(result)


func _on_result_added(_result: ShConsoleResult) -> void:
	_render_log()


func _on_log_cleared() -> void:
	_render_log()


func _render_log() -> void:
	if not is_node_ready():
		return
	_log.clear()
	if _registry == null:
		return
	for result in _registry.get_log():
		var status := "OK" if result.succeeded else "ERROR"
		_log.append_text("> %s\n[%s] %s\n\n" % [result.input_line, status, result.message])


func _gui_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		close_requested.emit()
		accept_event()
