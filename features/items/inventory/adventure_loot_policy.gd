class_name AdventureLootPolicy
extends RefCounted
## Allocation rules used by the adventure authority. Records are plain data so
## grants and their claim history can be committed in the same save.

const SHARED := &"shared"
const INSTANCED := &"instanced"


static func valid_mode(mode: StringName) -> bool:
	return mode in [SHARED, INSTANCED]


static func allocation(mode: StringName, item_id: StringName, count: int, eligible: Array[String]) -> Dictionary:
	if not valid_mode(mode) or item_id.is_empty() or count <= 0 or eligible.is_empty():
		return {}
	var players: Array[String] = []
	for id in eligible:
		if id.is_empty() or players.has(id):
			return {}
		players.append(id)
	players.sort()
	return {"mode": String(mode), "item_id": String(item_id), "count": count,
		"eligible": players, "taken": {}}


static func remaining(allocation_data: Dictionary, chibi_id: String) -> int:
	if allocation_data.is_empty() or not (allocation_data.get("eligible", []) as Array).has(chibi_id):
		return 0
	var key := "shared" if allocation_data.get("mode") == "shared" else chibi_id
	return maxi(int(allocation_data.get("count", 0)) - int(allocation_data.get("taken", {}).get(key, 0)), 0)


## Mutates a staged allocation only. Partial capacity leaves the rest available.
static func take(allocation_data: Dictionary, chibi_id: String, count: int) -> int:
	var accepted := mini(maxi(count, 0), remaining(allocation_data, chibi_id))
	if accepted <= 0:
		return 0
	var key := "shared" if allocation_data.get("mode") == "shared" else chibi_id
	var taken: Dictionary = allocation_data.taken
	taken[key] = int(taken.get(key, 0)) + accepted
	return accepted


static func growth_stage(harvested_at: float, duration: float, now: float) -> StringName:
	if duration <= 0.0 or now >= harvested_at + duration:
		return &"mature"
	if now <= harvested_at:
		return &"harvested"
	return &"growing"
