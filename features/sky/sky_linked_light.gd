class_name SkyLinkedLight
extends Light3D

## A light that follows the shared sky in its view. A night light, such as a
## lamp, fades in as the sun sets and out at dawn. A day light, such as window
## bounce, does the opposite. The light's authored energy is its full brightness.
##
## Without a WorldSky in the same viewport (a catalogue picture, or a level
## with no time of day) a night light stays off and a day light stays full.

enum Follows { NIGHT, DAY }

@export var follows := Follows.NIGHT
## Seconds to ease between brightness levels, so a preview jump is not a snap.
@export_range(0.0, 5.0, 0.05, "suffix:s") var ease_seconds := 0.6

var _full_energy := 1.0
var _level := -1.0


func _ready() -> void:
	_full_energy = light_energy
	_level = _target()
	_show(_level)


func _process(delta: float) -> void:
	var target := _target()
	if ease_seconds <= 0.0:
		_level = target
	else:
		_level = move_toward(_level, target, delta / ease_seconds)
	_show(_level)


## Current brightness from 0 to 1.
func level() -> float:
	return _level


func _target() -> float:
	var sky := WorldSky.find_for(get_viewport())
	if sky == null:
		return 1.0 if follows == Follows.DAY else 0.0
	var daylight := sky.daylight()
	return daylight if follows == Follows.DAY else 1.0 - daylight


func _show(amount: float) -> void:
	light_energy = _full_energy * amount
	visible = amount > 0.001
