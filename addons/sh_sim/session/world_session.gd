class_name WorldSession
extends Node

## The owner of one loaded world's shared runtime services, for exactly as
## long as the level it belongs to. It is a child of the level, created by the
## level's own script, and freed with it on any scene change, so nothing it
## owns can outlive the visit. It is not an autoload and holds no gameplay
## state itself: the services it owns do (`SimService` holds the simulation).
##
## Hand it down from the level to whatever needs it, for example through a
## `bind_world_session(session)` method. Nothing should find it through
## `get_parent()`, a group or a fixed path.
##
## Lifecycle: create it, set `world_id`, `time` and `role`, `add_service()` each
## service, add it to the level and call `start()`. On leaving the tree it saves
## once more (`level_exit`), emits `closing`, closes its services in reverse
## order and releases them. It must not be moved to another parent.

enum Role {
	## Solo: this machine owns and saves the world.
	LOCAL,
	## Hosting a LAN visit: owns and saves the world, and others see it.
	HOST,
	## Visiting someone else's world: must not save it as its own.
	GUEST,
}

enum State { NEW, RUNNING, CLOSED }

## Every service has started.
signal started
## A save point. Emitted before the services write, so observers can hand
## pending data to its owner first.
signal saving(reason: StringName)
## The last signal before the services are released. Views and listeners let
## go of the session here.
signal closing
signal role_changed(role: Role)

## Sessions alive in this process, for leak tests.
static var _live := 0

## The world's stable identity, used to key its saves.
var world_id: StringName = &""
## Whether this machine is the world's authority. Services read it; the session
## itself does nothing different by role.
var role: Role = Role.LOCAL:
	set(value):
		if role == value:
			return
		role = value
		role_changed.emit(role)
## Where the people in the world are.
var interest := WorldInterest.new()
## The world's clock. Required by services that run on time.
var time: WorldTime

var _state := State.NEW
var _services: Array[WorldService] = []
var _last_save_frame := -1


static func live_count() -> int:
	return _live


func _init() -> void:
	_live += 1


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_close_services()
		_live -= 1


func state() -> State:
	return _state


func is_running() -> bool:
	return _state == State.RUNNING


## Add a service before `start()`. Returns false, adding nothing, once started
## or if it is already added.
func add_service(service: WorldService) -> bool:
	if _state != State.NEW or service == null or _services.has(service):
		return false
	_services.append(service)
	service.session = self
	service._attach(self)
	return true


## The first service that is an instance of `type` (a service's class), or null.
func get_service(type: Script) -> WorldService:
	for service in _services:
		if is_instance_of(service, type):
			return service
	return null


## The services in the order they were added.
func services() -> Array[WorldService]:
	return _services.duplicate()


## Start every service in order. Returns false if already started or closed.
func start() -> bool:
	if _state != State.NEW:
		return false
	_state = State.RUNNING
	for service in _services:
		service._start()
	started.emit()
	return true


## Ask every service to write what it owns. Further requests in the same frame
## are dropped, so a quit that is also a level exit writes once. Returns
## whether this request saved.
func save(reason: StringName) -> bool:
	if _state != State.RUNNING:
		return false
	var frame := Engine.get_process_frames()
	if frame == _last_save_frame:
		return false
	_last_save_frame = frame
	saving.emit(reason)
	for service in _services:
		service._save(reason)
	return true


func _physics_process(delta: float) -> void:
	if _state != State.RUNNING:
		return
	for service in _services:
		service._physics_step(delta)


func _exit_tree() -> void:
	if _state == State.RUNNING:
		save(&"level_exit")
	_close_services()


func _close_services() -> void:
	if _state == State.CLOSED:
		return
	var was_running := _state == State.RUNNING
	_state = State.CLOSED
	if was_running:
		closing.emit()
	for i in range(_services.size() - 1, -1, -1):
		var service := _services[i]
		if was_running:
			service._close()
		service.session = null
	_services.clear()
	interest.clear()
	time = null
