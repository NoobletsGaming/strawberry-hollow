extends Node

## Adapter between the debug sky preview panel and RooftopSkyCycle. The panel
## previews a chosen hour and moon phase; Default hands control back to the clock.

const PRESETS: Array[Dictionary] = [
	{"label": "Dawn", "hour": 6.0},
	{"label": "Day", "hour": 10.0},
	{"label": "Golden", "hour": 17.5},
	{"label": "Dusk", "hour": 19.5},
	{"label": "Night", "hour": 23.0},
]

var _cycle: RooftopSkyCycle


func setup(cycle: RooftopSkyCycle) -> void:
	_cycle = cycle


static func moon_fraction(phase: float) -> float:
	return RooftopSkyCycle.moon_fraction(phase)


func apply_preview(hour: float, phase: float) -> void:
	_cycle.begin_preview(hour, phase)


func restore_authored() -> void:
	_cycle.end_preview()
