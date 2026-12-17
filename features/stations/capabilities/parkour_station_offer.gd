class_name ParkourStationOffer
extends RefCounted

## Typed, immutable-by-convention intent from one station capability.

enum Mode {
	TRAMPOLINE,
	PERCH,
	BALANCE_BEAM,
	BALANCE_ROPE,
	SLOTH_LINE,
	ZIP_LINE,
	ROPE_SWING,
	CLIMB_TOWER,
}

var mode: Mode = Mode.PERCH
var source: ParkourStationCapability
var support: ParkourStationSupport
var contact: ParkourStationContact
var target: Vector3 = Vector3.ZERO
var priority: int = 0
var score: float = 0.0
var stable_key: String = ""


func _init(
	mode_value: Mode = Mode.PERCH,
	source_value: ParkourStationCapability = null,
	support_value: ParkourStationSupport = null,
	contact_value: ParkourStationContact = null,
	target_value: Vector3 = Vector3.ZERO,
	priority_value: int = 0,
	score_value: float = 0.0,
	stable_key_value: String = ""
) -> void:
	mode = mode_value
	source = source_value
	support = support_value
	contact = contact_value
	target = target_value
	priority = priority_value
	score = score_value
	stable_key = stable_key_value
