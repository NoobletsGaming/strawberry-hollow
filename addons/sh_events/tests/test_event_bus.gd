extends "res://tests/sandboxed_test.gd"
## EventBus: typed delivery and the `announced` tap, unknown events refused,
## named and lambda connections told apart, `close()` releasing every
## listener and silencing the bus, and the live count for leak tests.
##
## godot --headless --path . --script res://tests/run_all.gd -- --filter event_bus


class Bus extends EventBus:
	signal thing_happened(id: int, name: StringName)
	signal other_happened

	func announce_thing_happened(id: int, name: StringName) -> bool:
		return _announce(&"thing_happened", [id, name])

	func announce_other_happened() -> bool:
		return _announce(&"other_happened")


class Listener extends RefCounted:
	var heard: Array = []
	var tapped: Array = []

	func on_thing(id: int, name: StringName) -> void:
		heard.append([id, name])

	func on_any(event: StringName, args: Array) -> void:
		tapped.append([event, args])


var _failed := false
var _count := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	_count += 1
	if not condition:
		_failed = true
		printerr("FAIL: " + message)


func _run() -> void:
	var before := EventBus.live_count()
	_delivery()
	_connections()
	_close()
	_check(EventBus.live_count() == before, "Every bus made here is freed (live %d, was %d)" % [EventBus.live_count(), before])
	print("=== EVENT BUS: %d checks, %s ===" % [_count, "FAILED" if _failed else "passed"])
	quit(1 if _failed else 0)


func _delivery() -> void:
	var bus := Bus.new()
	var listener := Listener.new()
	_check(EventBus.live_count() >= 1, "A new bus counts as live")
	_check(bus.events() == [&"other_happened", &"thing_happened"], "events() lists the declared signals, sorted, without announced: %s" % [bus.events()])
	bus.thing_happened.connect(listener.on_thing)
	bus.announced.connect(listener.on_any)
	_check(bus.announce_thing_happened(7, &"rose"), "An open bus announces")
	_check(listener.heard == [[7, &"rose"]], "The typed signal carries its arguments: %s" % [listener.heard])
	_check(listener.tapped == [[&"thing_happened", [7, &"rose"]]], "announced follows with the event and arguments")
	_check(bus.announce_other_happened() and listener.tapped.size() == 2, "An event without arguments announces too")
	_check(not bus._announce(&"nothing_here"), "An undeclared event is refused")
	_check(not bus._announce(&"announced", [&"x", []]), "announced cannot be announced as an event")
	_check(listener.heard.size() == 1 and listener.tapped.size() == 2, "A refused event reaches nobody")


func _connections() -> void:
	var bus := Bus.new()
	var listener := Listener.new()
	bus.thing_happened.connect(listener.on_thing)
	bus.other_happened.connect(func() -> void: listener.heard.append("lambda"))
	var found := bus.connections()
	_check(found.size() == 2 and bus.listener_count() == 2, "connections() lists every connection")
	var named := 0
	var lambdas := 0
	for connection in found:
		if connection.named:
			named += 1
			_check(connection.event == &"thing_happened" and connection.target == listener and connection.method == &"on_thing",
				"A named connection reports its event, target and method")
		else:
			lambdas += 1
	_check(named == 1 and lambdas == 1, "A lambda is told apart from a named method (%d named, %d not)" % [named, lambdas])
	bus.close()


func _close() -> void:
	var bus := Bus.new()
	var listener := Listener.new()
	bus.thing_happened.connect(listener.on_thing)
	bus.announced.connect(listener.on_any)
	_check(bus.close() == 2, "close() releases every connection, announced included")
	_check(bus.is_closed() and bus.listener_count() == 0, "A closed bus has no listeners")
	_check(not bus.announce_thing_happened(1, &"x") and listener.heard.is_empty(), "A closed bus announces nothing")
	_check(bus.close() == 0, "Closing twice is harmless")
