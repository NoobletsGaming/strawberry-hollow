extends Node3D
## Positional, optional sound for the garden. All points and the listener are
## local to this node. The caller owns plant state and visible responses.

const VOICE := preload("res://features/hollow/glen/blooms/garden_voice.gd")
const FOLEY := ["tickle", "water", "plant", "gather", "pollen", "cross", "brush", "rustle"]
const MUSIC_BUS := &"Music"
const FOLEY_BUS := &"Foley"

var _players: Array[AudioStreamPlayer3D] = []
var _priorities: Array[int] = []
var _random := RandomNumberGenerator.new()
var _wait := 4.2
var _last_seed := -1
var _enabled := true


func _ready() -> void:
	_random.seed = 19314
	if DisplayServer.get_name() == "headless":
		return
	# Reserve separate pools so a shower of soil cannot cut off a note.
	for i in 5:
		var player := AudioStreamPlayer3D.new()
		player.bus = MUSIC_BUS if i >= 3 else FOLEY_BUS
		player.unit_size = 1.65
		player.max_distance = 7.0
		player.max_db = 0.0
		add_child(player)
		_players.append(player)
		_priorities.append(-1)


func set_enabled(enabled: bool) -> void:
	_enabled = enabled
	if not enabled:
		for player in _players:
			player.stop()
		_wait = 4.2


func cue(action: String, species: String, seed: int, point: Vector3) -> bool:
	if not _enabled or not point.is_finite():
		return false
	var kind := VOICE.species_index(species)
	if action == "open":
		var played := _play("note", kind, seed, point, MUSIC_BUS, -16.5, 3)
		_play("rustle", kind, seed, point, FOLEY_BUS, -21.0, 2)
		return played
	if action == "note":
		return _play("note", kind, seed, point, MUSIC_BUS, -16.5, 3)
	if action not in FOLEY:
		return false
	var level := -17.5
	if action in ["tickle", "brush", "rustle"]:
		level = -19.0
	elif action == "water":
		level = -16.0
	return _play(action, kind, seed, point, FOLEY_BUS, level, 2)


func advance(delta: float, flowers: Array, listener_local: Vector3) -> void:
	# Sparse notes leave space for the creek, insects and the player's touch.
	if not _enabled or delta <= 0.0 or not listener_local.is_finite() or _players.is_empty():
		return
	_wait -= delta
	if _wait > 0.0:
		return
	var choices: Array[int] = []
	for i in flowers.size():
		if flowers[i] is Dictionary and eligible(flowers[i], listener_local):
			choices.append(i)
	if choices.is_empty():
		_wait = 2.0
		return
	var alternatives: Array[int] = []
	for i in choices:
		if int(flowers[i].get("seed", 0)) != _last_seed:
			alternatives.append(i)
	if not alternatives.is_empty():
		choices = alternatives
	var chosen: Dictionary = flowers[choices[_random.randi_range(0, choices.size() - 1)]]
	var seed := int(chosen.get("seed", 0))
	var species := VOICE.species_index(String(chosen.get("species", "bell")))
	var point: Vector3 = chosen["point"]
	if _random.randf() < 0.68:
		_play("note", species, seed, point, MUSIC_BUS, -23.0, 0)
	else:
		_play("rustle", species, seed, point, FOLEY_BUS, -25.0, 0)
	_last_seed = seed
	_wait = _random.randf_range(5.0, 10.5)


static func eligible(flower: Dictionary, listener_local: Vector3) -> bool:
	var point: Variant = flower.get("point")
	return point is Vector3 and (point as Vector3).is_finite() and listener_local.is_finite() \
		and (point as Vector3).distance_to(listener_local) < 5.5 \
		and float(flower.get("growth", 0.0)) >= 0.80 \
		and float(flower.get("open", 1.0)) >= 0.60


func _play(kind: String, species: int, seed: int, point: Vector3, bus: StringName, db: float, priority: int) -> bool:
	var slot := -1
	var weakest := priority
	for i in _players.size():
		var player := _players[i]
		if player.bus != bus:
			continue
		if not player.playing:
			slot = i
			break
		if _priorities[i] < weakest:
			weakest = _priorities[i]
			slot = i
	if slot < 0:
		return false
	var player := _players[slot]
	player.stop()
	player.position = point
	player.stream = VOICE.stream(kind, species, posmod(seed, 2))
	player.pitch_scale = 0.99 + 0.01 * float(posmod(seed, 3))
	player.volume_db = db
	_priorities[slot] = priority
	player.play()
	return true
