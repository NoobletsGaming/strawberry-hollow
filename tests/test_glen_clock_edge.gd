extends "res://tests/sandboxed_test.gd"
## A level can close before the app announces a scene change.
const PAGE := preload("res://features/hollow/glen/record.gd")

class Timepiece:
	var world_minutes := 303.2
	var durable := 303.2
	var fail := false
	func save() -> bool:
		if fail:
			return false
		durable = world_minutes
		return true

class Session:
	signal saving(reason: StringName)

class Journey extends SaveParticipant:
	var _chibi := "Reed"
	var _home := "Clay"
	var _clock := Timepiece.new()
	var _session := Session.new()
	var chosen := true
	func _init() -> void:
		key = &"trip"
	func _owns_slot() -> bool:
		return chosen
	func _safe(_item: SaveParticipant) -> bool:
		return true

var bad := 0
func _check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		bad += 1
	else:
		print("PASS ", label)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var journey := Journey.new()
	var page := PAGE.new()
	var scope := SaveScope.new("user://reed_clock")
	_check(scope.register(journey) and page.mount(journey), "one clock and page")
	var clock := journey._clock
	var path := scope.path_of(page)
	_check(page.commit("arrive").length()>0, "first moment saved")
	var prior := FileAccess.get_file_as_string(path)
	clock.world_minutes += 5.125
	_check(page.sync() and not page.save_now(), "no passive write ahead of the clock")
	clock.fail = true
	journey._session.saving.emit(&"level_exit")
	_check(not page.save_now() and FileAccess.get_file_as_string(path)==prior,
		"failed clock cannot overwrite garden")
	clock.fail = false
	journey.chosen = false
	journey._session.saving.emit(&"level_exit")
	_check(clock.durable==303.2 and not page.save_now(), "switched slot never saves old time")
	journey.chosen = true
	journey._session.saving.emit(&"level_exit")
	scope.close()
	_check(clock.durable==clock.world_minutes and FileAccess.get_file_as_string(path)!=prior,
		"level exit saves clock before passive growth")
	var next := SaveScope.new("user://reed_clock")
	var again := PAGE.new()
	clock.world_minutes = clock.durable
	_check(next.register(journey) and again.mount(journey) and again.state.minute==308 and again.state.seen,
		"passive state reopens with its real time")
	next.close()
	quit(1 if bad else 0)
