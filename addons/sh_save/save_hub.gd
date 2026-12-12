extends Node

## The one place that says when the game saves, and the owner of the app's
## records. Register this script as an autoload named `SaveHub`, first in the
## list so other autoloads can register in their `_ready`. It has no
## `class_name` because an autoload's name may not also be a class; type it as
## `preload("res://addons/sh_save/save_hub.gd")`.
##
## Save moments (`moment(reason)`):
## - `scene_changed`: a new scene became current.
## - `interval`: every `interval_sec` real seconds, in case of a crash.
## - `close`: the window is closing.
## - `background`: the app was sent to the background (Android).
## - `exit`: the hub is leaving the tree as the game quits.
##
## At every moment the app scope saves. World scopes are opened and closed by
## their world's owner (`open_world`, `close_world`), which also decides how
## moments reach them; player scopes the same way (`open_player`), reserved
## for inventory, XP and unlocks.

signal moment(reason: StringName)

## Real seconds between `interval` moments. 0 or less turns them off.
var interval_sec := 60.0
## Folders for each scope. Set before the hub enters the tree.
var app_dir := "user://app"
var worlds_dir := "user://worlds"
var players_dir := "user://players"
## Records that live as long as the game: settings, the clock.
var app: SaveScope

var _elapsed := 0.0
var _worlds: Array[SaveScope] = []
var _players: Array[SaveScope] = []


func _enter_tree() -> void:
	if app == null:
		app = SaveScope.new(app_dir)


func _ready() -> void:
	get_tree().scene_changed.connect(request_moment.bind(&"scene_changed"))


func _process(delta: float) -> void:
	if interval_sec <= 0.0:
		return
	_elapsed += delta
	if _elapsed >= interval_sec:
		_elapsed = 0.0
		request_moment(&"interval")


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_CLOSE_REQUEST:
			request_moment(&"close")
		NOTIFICATION_APPLICATION_PAUSED:
			request_moment(&"background")


## `get_tree().quit()` sends no close request, so save as the hub exits too.
func _exit_tree() -> void:
	request_moment(&"exit")


## Announce a save moment: listeners hear it first, then the app scope saves.
func request_moment(reason: StringName) -> void:
	moment.emit(reason)
	if app != null:
		app.save(reason)


# --- World and player scopes ----------------------------------------------------

## A scope for one world's records, at `<worlds_dir>/<world_id>/`. Its owner
## closes it with `close_world` when the world unloads. `authority` false (a
## LAN guest) keeps host-only records from being read or written.
func open_world(world_id: StringName, authority := true) -> SaveScope:
	var scope := SaveScope.new(worlds_dir.path_join(String(world_id)), authority)
	_worlds.append(scope)
	return scope


## Save a last time, release its participants and forget it.
func close_world(scope: SaveScope, reason: StringName = &"level_exit") -> void:
	if scope == null:
		return
	scope.close(reason)
	_worlds.erase(scope)


## World scopes open now.
func world_scopes() -> Array[SaveScope]:
	return _worlds.duplicate()


## Reserved: a scope for one player's records, at `<players_dir>/<player_id>/`,
## keyed by a stable player ID. Nothing uses it yet.
func open_player(player_id: StringName, authority := true) -> SaveScope:
	var scope := SaveScope.new(players_dir.path_join(String(player_id)), authority)
	_players.append(scope)
	return scope


func close_player(scope: SaveScope, reason: StringName = &"close") -> void:
	if scope == null:
		return
	scope.close(reason)
	_players.erase(scope)
