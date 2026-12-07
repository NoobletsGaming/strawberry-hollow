class_name GroveSession
extends Node

## Authoritative visit state for First Steps Grove encounters.
## Keeps local camera/opening perception separate from shared world facts
## so reloading or late arrival reconstructs settled state cleanly.

signal shared_state_changed

enum PorterPhase {
	WORKING,
	STRAIN_SLIP,
	HOIST_SETTLE,
	SETTLED,
}

const SQUARE_PHASES: Array[StringName] = [
	&"working_morning",
	&"noticed",
	&"gathering",
	&"invitation_available",
	&"bud_opening",
	&"welcomed",
]

# Shared world facts for the active grove session
var porter_phase: int = PorterPhase.WORKING
var berry_on_shelf: bool = false
var spider_cycle_count: int = 0
var bee_pollen_cycle_count: int = 0
var square_phase: StringName = &"working_morning"
var square_phase_elapsed: float = 0.0
var witness_settled: bool = false
var return_greet_count: int = 0
var cup_nudged_aside: bool = false
var host_authoritative: bool = true
var revision: int = 0

# Local-only visit state (never forced onto remote avatars)
var opening_reveal_completed: bool = false


func square_phase_index(phase: StringName = square_phase) -> int:
	return SQUARE_PHASES.find(phase)


func set_porter_phase(next_phase: int) -> bool:
	if next_phase < porter_phase:
		return false
	if next_phase == porter_phase:
		return true
	porter_phase = next_phase
	if porter_phase >= PorterPhase.SETTLED:
		berry_on_shelf = true
	revision += 1
	shared_state_changed.emit()
	return true


func advance_square_phase(next_phase: StringName) -> bool:
	var cur_idx := square_phase_index(square_phase)
	var next_idx := square_phase_index(next_phase)
	if next_idx < 0 or next_idx <= cur_idx:
		return false
	square_phase = next_phase
	square_phase_elapsed = 0.0
	if next_phase in [&"bud_opening", &"welcomed"]:
		witness_settled = true
	revision += 1
	shared_state_changed.emit()
	return true


func record_return_greet() -> void:
	return_greet_count += 1
	cup_nudged_aside = true
	revision += 1
	shared_state_changed.emit()


func mark_opening_reveal_completed() -> void:
	opening_reveal_completed = true


func record_spider_cycle() -> void:
	spider_cycle_count += 1


func record_bee_pollen_cycle() -> void:
	bee_pollen_cycle_count += 1


func get_snapshot() -> Dictionary:
	return {
		"porter_phase": porter_phase,
		"berry_on_shelf": berry_on_shelf,
		"spider_cycle_count": spider_cycle_count,
		"bee_pollen_cycle_count": bee_pollen_cycle_count,
		"square_phase": String(square_phase),
		"square_phase_elapsed": snappedf(square_phase_elapsed, 0.01),
		"witness_settled": witness_settled,
		"return_greet_count": return_greet_count,
		"cup_nudged_aside": cup_nudged_aside,
		"revision": revision,
	}


func apply_snapshot(snap: Dictionary) -> void:
	porter_phase = clampi(int(snap.get("porter_phase", PorterPhase.WORKING)), PorterPhase.WORKING, PorterPhase.SETTLED)
	berry_on_shelf = bool(snap.get("berry_on_shelf", porter_phase >= PorterPhase.SETTLED))
	spider_cycle_count = maxi(0, int(snap.get("spider_cycle_count", 0)))
	bee_pollen_cycle_count = maxi(0, int(snap.get("bee_pollen_cycle_count", 0)))
	var next_sq := StringName(str(snap.get("square_phase", "working_morning")))
	if square_phase_index(next_sq) >= 0:
		square_phase = next_sq
	square_phase_elapsed = maxf(0.0, float(snap.get("square_phase_elapsed", 0.0)))
	witness_settled = bool(snap.get("witness_settled", square_phase in [&"bud_opening", &"welcomed"]))
	return_greet_count = maxi(0, int(snap.get("return_greet_count", 0)))
	cup_nudged_aside = bool(snap.get("cup_nudged_aside", return_greet_count > 0))
	revision = maxi(revision, int(snap.get("revision", 0)))
