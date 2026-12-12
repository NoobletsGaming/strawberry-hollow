class_name EventBus
extends RefCounted

## A scoped bus of typed announcements. A game subclasses it once per scope
## (a loaded world, later a player), declares one typed signal per event and
## one typed `announce_*()` method that calls `_announce()`. Its owner creates
## it with the scope and calls `close()` when the scope ends, which releases
## every listener, so nothing is left connected after the scope is gone.
##
## Rules for what goes on a bus:
## - Announcements only: something that has already happened and been
##   committed by its owner, named in the past tense. Requests are direct
##   calls that can be refused; questions read the owner's state.
## - Nothing may depend on hearing an event. A listener that arrives late reads
##   the owner's current state; it never relies on an earlier event.
## - Payloads are plain data and stable IDs, never nodes, so an event keeps
##   nothing alive and could be serialized.
## - No frequent data (per-frame or per-tick changes): those go to their own
##   owner or a change list.
##
## Listeners connect to the typed signals with named methods, not capturing
## lambdas, so `connections()` can show who listens and `close()` can release
## them. Delivery is Godot's: synchronous, in connection order.

## Every event, after its own signal: for tools such as an inspector's log.
signal announced(event: StringName, args: Array)

static var _live := 0

var _closed := false


## Buses not yet freed, in this process, for leak tests.
static func live_count() -> int:
	return _live


func _init() -> void:
	_live += 1


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_live -= 1


func is_closed() -> bool:
	return _closed


## The events this bus declares: its script's signals, without `announced`.
func events() -> Array[StringName]:
	var found: Array[StringName] = []
	var script := get_script() as Script
	if script == null:
		return found
	for entry in script.get_script_signal_list():
		var name := StringName(entry.name)
		if name != &"announced" and not found.has(name):
			found.append(name)
	found.sort_custom(func(a: StringName, b: StringName) -> bool: return String(a) < String(b))
	return found


## Every current connection, `announced` included, sorted by event:
## `{event, target, method, named}`. `named` is false for a capturing lambda
## or any callable whose method its target does not have.
func connections() -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for event in _all_signals():
		for connection in get_signal_connection_list(event):
			var callable: Callable = connection.callable
			var target := callable.get_object()
			var method := callable.get_method()
			found.append({
				"event": event,
				"target": target,
				"method": method,
				"named": target != null and method != &"" and target.has_method(method),
			})
	return found


## How many connections are open, `announced` included.
func listener_count() -> int:
	var count := 0
	for event in _all_signals():
		count += get_signal_connection_list(event).size()
	return count


## End the scope: disconnect every listener and announce nothing more.
## Returns how many connections were released. Safe to call twice.
func close() -> int:
	var released := 0
	for event in _all_signals():
		for connection in get_signal_connection_list(event):
			var callable: Callable = connection.callable
			if is_connected(event, callable):
				disconnect(event, callable)
				released += 1
	_closed = true
	return released


## Emit `event` with `args`, then `announced`. For a subclass's typed
## `announce_*()` methods. Returns false, emitting nothing, once closed or if
## the bus declares no such event.
func _announce(event: StringName, args: Array = []) -> bool:
	if _closed:
		return false
	if event == &"announced" or not has_signal(event):
		push_error("EventBus: no event named %s" % event)
		return false
	var call := [event]
	call.append_array(args)
	callv(&"emit_signal", call)
	announced.emit(event, args)
	return true


func _all_signals() -> Array[StringName]:
	var names := events()
	names.append(&"announced")
	return names
