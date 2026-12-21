class_name AdventureInventoryRecord
extends SaveParticipant
## One host-owned record contains both backpack quantities and world pickup
## balances. A pickup is acknowledged only after this file has been replaced.

const WorldFormat := preload("res://addons/sh_world_format/world_format.gd")
const LootPolicy := preload("res://features/items/inventory/adventure_loot_policy.gd")

const DEFINITIONS: Array[ItemDefinition] = [
	preload("res://features/items/inventory/strawberry.tres"),
	preload("res://features/items/inventory/river_pebble.tres"),
]

var _data := {"revision": 0, "players": {}, "pickups": {}}
var _player_id := ""
var _inventory: PlayerInventory
var _hotbar: PlayerHotbar
var _equipment: PlayerEquipment
var _restoring := false
var _writable := true
var _confirmed_player: Dictionary = {}
var _disposable_data: Dictionary = {}
var _disposable_player: Dictionary = {}
var last_claim_error := ""


func _init() -> void:
	key = &"adventure_inventory"
	version = 1
	host_only = true
	compact = true


func _save_data() -> Dictionary:
	return _data.duplicate(true)


func _should_write() -> bool:
	return _writable and _disposable_data.is_empty()


func _load_data(data: Variant, loaded: SaveLoad) -> void:
	_writable = loaded.result != SaveLoad.Result.UNREADABLE and loaded.result != SaveLoad.Result.NO_AUTHORITY
	# A newer primary save may have an older readable backup. Do not replace
	# the newer save with a downgraded revision.
	if loaded.result == SaveLoad.Result.BACKUP:
		var primary: Variant = SaveFile.parse(loaded.path)
		if primary is Dictionary and _has_future_version(primary):
			_writable = false
	_data = _normalize_numbers(data) if data is Dictionary else {"revision": 0, "players": {}, "pickups": {}}


## A newer nested snapshot also requires an upgrade before any write.
func _has_future_version(envelope: Dictionary) -> bool:
	if _whole(envelope.get("version")) and int(envelope.version) > version:
		return true
	var data: Variant = envelope.get("data")
	if not data is Dictionary or not data.get("players") is Dictionary:
		return false
	for entry: Variant in data.players.values():
		if not entry is Dictionary:
			continue
		var versions := {"inventory": PlayerInventory.SNAPSHOT_VERSION,
			"hotbar": PlayerHotbar.SNAPSHOT_VERSION, "equipment": PlayerEquipment.SNAPSHOT_VERSION}
		for field: String in versions:
			var snapshot: Variant = entry.get(field)
			if snapshot is Dictionary and _whole(snapshot.get("version")):
				if int(snapshot.version) > int(versions[field]):
					return true
	return false


func _check(raw: Dictionary) -> String:
	var data: Dictionary = _normalize_numbers(raw)
	if not _whole(data.get("revision")) or int(data.revision) < 0:
		return "Invalid inventory revision"
	if not data.get("players") is Dictionary or not data.get("pickups") is Dictionary:
		return "Missing inventory records"
	for id: Variant in data.players:
		var entry: Variant = data.players[id]
		if not _text_id(id) or not entry is Dictionary:
			return "Invalid player record"
		var inventory: Variant = entry.get("inventory")
		if not inventory is Dictionary or inventory.get("version") != PlayerInventory.SNAPSHOT_VERSION \
				or not _whole(inventory.get("revision")) or int(inventory.revision) < 0 \
				or not inventory.get("quantities") is Dictionary:
			return "Invalid inventory"
		for item: Variant in inventory.quantities:
			var count: Variant = inventory.quantities[item]
			if not _text_id(item) or not _whole(count) or int(count) <= 0:
				return "Invalid quantity"
		# Unknown definition IDs are retained in the record. Binding that
		# player's loadout fails until a build can resolve them.
		if not PlayerHotbar.is_valid_snapshot_shape(entry.get("hotbar"), true):
			return "Invalid shortcut snapshot"
		var equipment: Variant = entry.get("equipment")
		if not equipment is Dictionary or equipment.get("version") != PlayerEquipment.SNAPSHOT_VERSION \
				or not _id_list(equipment.get("owned")) or not _id_list(equipment.get("equipped")):
			return "Invalid equipment snapshot"
		for equipped: Variant in equipment.equipped:
			if equipped not in equipment.owned:
				return "Equipment is not owned"
		if entry.has("seen_items") and not _id_list(entry.seen_items):
			return "Invalid item history"
	for destination: Variant in data.pickups:
		var placements: Variant = data.pickups[destination]
		if not _text_id(destination) or not placements is Dictionary:
			return "Invalid pickup destination"
		for placement: Variant in placements:
			var balance: Variant = placements[placement]
			if not _text_id(placement) or not balance is Dictionary:
				return "Invalid pickup placement"
			if not _text_id(balance.get("item_id")) or not _whole(balance.get("remaining")) \
					or int(balance.remaining) < 0:
				return "Invalid pickup balance"
			if balance.has("generation") and (not _whole(balance.generation) or int(balance.generation) < 0):
				return "Invalid pickup generation"
	if data.has("guest_bindings"):
		if not data.guest_bindings is Dictionary:
			return "Invalid guest bindings"
		var bound := {}
		for token: Variant in data.guest_bindings:
			var characters: Variant = data.guest_bindings[token]
			if not _guest_token(token) or not _id_list(characters):
				return "Invalid guest binding"
			for character: Variant in characters:
				if not WorldFormat.is_canonical_uuid(character) or bound.has(character):
					return "Conflicting guest identity"
				bound[character] = true
	return _policy_problem(data)


## Optional v1 policy fields are absent in earlier records.
func _policy_problem(record: Dictionary) -> String:
	if record.has("loot_mode") and (not _text_id(record.loot_mode)
			or not LootPolicy.valid_mode(StringName(record.loot_mode))):
		return "Invalid loot mode"
	for field in ["loot_claims", "rewards", "growth"]:
		if record.has(field) and not record[field] is Dictionary:
			return "Invalid policy records"
	var claims: Dictionary = record.get("loot_claims", {})
	for source: Variant in claims:
		var claim: Variant = claims[source]
		if not _text_id(source) or not claim is Dictionary or not _text_id(claim.get("item_id")) \
				or not _text_id(claim.get("mode")) or not LootPolicy.valid_mode(StringName(claim.mode)) \
				or not _whole(claim.get("count")) or int(claim.count) <= 0 \
				or not _id_list(claim.get("eligible")) or not claim.get("taken") is Dictionary:
			return "Invalid loot allocation"
		for id: Variant in claim.taken:
			if (claim.mode == "shared" and str(id) != "shared") \
					or (claim.mode == "instanced" and id not in claim.eligible) \
					or not _whole(claim.taken[id]) or int(claim.taken[id]) <= 0 \
					or int(claim.taken[id]) > int(claim.count):
				return "Invalid loot claim"
	for reward_id: Variant in record.get("rewards", {}):
		var reward: Variant = record.rewards[reward_id]
		if not _text_id(reward_id) or not reward is Dictionary:
			return "Invalid reward"
		for field in ["eligible", "essential", "optional", "introductions", "applied"]:
			if not _id_list(reward.get(field)):
				return "Invalid reward list"
		if reward.has("include_future_entrants") and typeof(reward.include_future_entrants) != TYPE_BOOL:
			return "Invalid future eligibility"
		for id: Variant in reward.applied:
			if not bool(reward.get("include_future_entrants", false)) and id not in reward.eligible:
				return "Invalid reward recipient"
		for id: Variant in reward.introductions:
			if id not in reward.essential and id not in reward.optional:
				return "Invalid introduction"
	for destination: Variant in record.get("growth", {}):
		var placements: Variant = record.growth[destination]
		if not _text_id(destination) or not placements is Dictionary:
			return "Invalid growth destination"
		for placement: Variant in placements:
			var growth: Variant = placements[placement]
			if not _text_id(placement) or not growth is Dictionary:
				return "Invalid growth placement"
			for field in ["harvested_at", "regrow_minutes"]:
				var value: Variant = growth.get(field)
				if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(value)) or float(value) < 0:
					return "Invalid growth time"
			if float(growth.regrow_minutes) <= 0:
				return "Invalid growth duration"
	for player: Variant in record.players:
		for field in ["equipment_access", "pending_introductions", "completed_introductions"]:
			if record.players[player].has(field) and not _id_list(record.players[player][field]):
				return "Invalid player entitlement"
	return ""


static func _text_id(value: Variant) -> bool:
	return typeof(value) in [TYPE_STRING, TYPE_STRING_NAME] and not str(value).is_empty()


static func _id_list(value: Variant) -> bool:
	if not value is Array:
		return false
	var seen := {}
	for id: Variant in value:
		if not _text_id(id) or seen.has(str(id)):
			return false
		seen[str(id)] = true
	return true


static func _guest_token(value: Variant) -> bool:
	if not value is String or not value.begins_with("guest:") or value.length() != 70:
		return false
	for code in value.substr(6).to_utf8_buffer():
		if not ((code >= 48 and code <= 57) or (code >= 97 and code <= 102)):
			return false
	return true


## Bind the host-derived device token hash to a Chibi on first admission.
## One device may select several Chibis. A Chibi cannot move between tokens.
func bind_remote_identity(token_hash: String, chibi_id: String, local_chibi_id: String) -> bool:
	if not _writable or not _guest_token(token_hash) or not WorldFormat.is_canonical_uuid(chibi_id) \
			or chibi_id == local_chibi_id or chibi_id == _player_id:
		return false
	var bindings: Dictionary = _data.get("guest_bindings", {})
	for token: Variant in bindings:
		if chibi_id in bindings[token]:
			return token == token_hash
	# An existing unbound player belongs to an earlier local or unknown owner.
	if _data.players.has(chibi_id):
		return false
	var previous := _data
	_data = _data.duplicate(true)
	if not _data.has("guest_bindings"):
		_data.guest_bindings = {}
	if not _data.guest_bindings.has(token_hash):
		_data.guest_bindings[token_hash] = []
	_data.guest_bindings[token_hash].append(chibi_id)
	_data.revision = int(_data.revision) + 1
	if not save_now():
		_data = previous
		return false
	return true


## Restore inventory before shortcuts and equipment. Unknown definitions leave
## the stored record untouched and prevent binding this player.
func bind_player(chibi_id: String, inventory: PlayerInventory, hotbar: PlayerHotbar,
		equipment: PlayerEquipment) -> bool:
	unbind_player()
	if not _writable or chibi_id.is_empty() or inventory == null or hotbar == null or equipment == null:
		return false
	for definition in DEFINITIONS:
		inventory.register_definition(definition)
	var entry: Dictionary = _data.players.get(chibi_id, {})
	# Validate all three snapshots on temporary objects first. An unknown
	# definition or incompatible equipment must not partially change the actor.
	if not entry.is_empty():
		var staged_inventory := PlayerInventory.new()
		staged_inventory.max_slots = inventory.max_slots
		var staged_hotbar := PlayerHotbar.new()
		var staged_equipment := PlayerEquipment.new()
		if not staged_inventory.restore_snapshot(entry.inventory, DEFINITIONS, false) \
				or not staged_hotbar.restore_snapshot(entry.hotbar, staged_inventory, false) \
				or not staged_equipment.restore_snapshot(entry.equipment, false):
			# Keep an incompatible player's record unchanged even on scope close.
			_writable = false
			return false
	_restoring = true
	if not entry.is_empty():
		inventory.restore_snapshot(entry.inventory, DEFINITIONS, false)
		hotbar.restore_snapshot(entry.hotbar, inventory, false)
		equipment.restore_snapshot(entry.equipment, false)
	else:
		hotbar.bind_inventory(inventory)
	_restoring = false
	_player_id = chibi_id
	_inventory = inventory
	_hotbar = hotbar
	_equipment = equipment
	_confirmed_player = _player_entry(inventory.snapshot()).duplicate(true)
	inventory.changed.connect(_on_loadout_changed)
	hotbar.shortcut_user_changed.connect(_on_shortcut_changed)
	hotbar.selection_user_changed.connect(_on_selection_changed)
	equipment.changed.connect(_on_loadout_changed)
	# Host restoration must apply earned story entitlements before exposing
	# this loadout. A failed save leaves the prior revision intact.
	if not apply_catch_up(chibi_id):
		unbind_player()
		return false
	return true


func unbind_player() -> void:
	if _inventory != null and _inventory.changed.is_connected(_on_loadout_changed):
		_inventory.changed.disconnect(_on_loadout_changed)
	if _hotbar != null:
		if _hotbar.shortcut_user_changed.is_connected(_on_shortcut_changed):
			_hotbar.shortcut_user_changed.disconnect(_on_shortcut_changed)
		if _hotbar.selection_user_changed.is_connected(_on_selection_changed):
			_hotbar.selection_user_changed.disconnect(_on_selection_changed)
	if _equipment != null and _equipment.changed.is_connected(_on_loadout_changed):
		_equipment.changed.disconnect(_on_loadout_changed)
	_player_id = ""
	_inventory = null
	_hotbar = null
	_equipment = null
	_confirmed_player = {}


## Developer playtests use a disposable copy and restore the live adventure
## loadout when the playtest ends. Nothing from the copy is written.
func set_disposable(enabled: bool) -> void:
	if enabled == (not _disposable_data.is_empty()):
		return
	if enabled:
		if _inventory == null:
			return
		_disposable_data = _data.duplicate(true)
		_disposable_player = _player_entry(_inventory.snapshot()).duplicate(true)
		return
	_data = _disposable_data
	_disposable_data = {}
	if _inventory != null:
		_restoring = true
		_inventory.restore_snapshot(_disposable_player.inventory, DEFINITIONS)
		_hotbar.restore_snapshot(_disposable_player.hotbar, _inventory)
		_equipment.restore_snapshot(_disposable_player.equipment)
		_restoring = false
	_disposable_player = {}


## Shared natural resources use world time. A zero duration leaves a source
## exhausted until its authored world is reset.
func pickup_remaining(destination: String, placement: String, definition: ItemDefinition,
		initial_count: int, regrow_minutes: float = 0.0) -> int:
	if destination.is_empty() or placement.is_empty() or definition == null:
		return 0
	var placements: Dictionary = _data.pickups.get(destination, {})
	var balance: Dictionary = placements.get(placement, {})
	if balance.is_empty():
		return maxi(initial_count, 0)
	if str(balance.item_id) != String(definition.id):
		return 0
	var growth: Dictionary = _data.get("growth", {}).get(destination, {}).get(placement, {})
	if not growth.is_empty() and regrow_minutes > 0.0 and LootPolicy.growth_stage(
			float(growth.harvested_at), float(growth.regrow_minutes), _world_minutes()) == &"mature":
		return maxi(initial_count, 0)
	return int(balance.remaining)


func pickup_growth_stage(destination: String, placement: String) -> StringName:
	var growth: Dictionary = _data.get("growth", {}).get(destination, {}).get(placement, {})
	if growth.is_empty():
		return &"mature"
	return LootPolicy.growth_stage(float(growth.harvested_at),
		float(growth.regrow_minutes), _world_minutes())


## Distinguish a new growth cycle from a delayed request for an earlier one.
func pickup_token(destination: String, placement: String) -> String:
	var balance: Dictionary = _data.pickups.get(destination, {}).get(placement, {})
	var growth: Dictionary = _data.get("growth", {}).get(destination, {}).get(placement, {})
	var regrown := not growth.is_empty() and pickup_growth_stage(destination, placement) == &"mature"
	return "%d:%d" % [int(balance.get("generation", 0)), int(regrown)]


func claim(destination: String, placement: String, definition: ItemDefinition,
		initial_count: int, observed: int, requested: int, regrow_minutes: float = 0.0) -> int:
	return claim_for_player(_player_id, destination, placement, definition, initial_count,
		observed, requested, regrow_minutes)


## The caller authenticates the Chibi and validates reach. This method checks
## the current shared balance and commits the private grant with the debit.
func claim_for_player(chibi_id: String, destination: String, placement: String,
		definition: ItemDefinition, initial_count: int, observed: int, requested: int,
		regrow_minutes: float = 0.0) -> int:
	last_claim_error = "Pickup is unavailable"
	if not _writable or chibi_id.is_empty() or definition == null or not DEFINITIONS.has(definition) \
			or requested <= 0 or destination.is_empty() or placement.is_empty():
		return 0
	var available := pickup_remaining(destination, placement, definition, initial_count, regrow_minutes)
	if available <= 0 or available != observed or requested > available:
		return 0
	var staged_entry := _stage_add(chibi_id, definition, mini(requested, available))
	var accepted := int(staged_entry.get("accepted", 0))
	if accepted <= 0:
		last_claim_error = "Pack full"
		return 0
	var staged := _data.duplicate(true)
	if not staged.pickups.has(destination):
		staged.pickups[destination] = {}
	var prior: Dictionary = staged.pickups[destination].get(placement, {})
	staged.pickups[destination][placement] = {"item_id": String(definition.id),
		"remaining": available - accepted, "generation": int(prior.get("generation", 0)) + 1}
	var growth: Dictionary = staged.get("growth", {})
	if not growth.has(destination):
		growth[destination] = {}
	growth[destination].erase(placement)
	if available == accepted and is_finite(regrow_minutes) and regrow_minutes > 0.0:
		growth[destination][placement] = {"harvested_at": _world_minutes(), "regrow_minutes": regrow_minutes}
	staged["growth"] = growth
	staged.players[chibi_id] = staged_entry.entry
	if not _commit_policy(staged):
		last_claim_error = "Pickup could not be saved"
		return 0
	_apply_bound_entry(chibi_id, definition.id, accepted)
	last_claim_error = ""
	return accepted


## Return only this Chibi's state. Transport must authenticate the requested ID.
func private_snapshot(chibi_id: String) -> Dictionary:
	if chibi_id.is_empty():
		return {}
	return _entry_for(chibi_id).duplicate(true)


func revision() -> int:
	return int(_data.revision)


func loot_mode() -> StringName:
	return StringName(str(_data.get("loot_mode", "shared")))


func set_loot_mode(mode: StringName) -> bool:
	if not _writable or not LootPolicy.valid_mode(mode):
		return false
	if mode == loot_mode():
		return true
	var staged := _data.duplicate(true)
	staged["loot_mode"] = String(mode)
	return _commit_policy(staged)


## An unopened chest freezes its mode and eligible players on first claim.
## Story rewards can be frozen earlier with create_reward_loot.
func claim_loot(chibi_id: String, source_id: String, definition: ItemDefinition,
		count: int, eligible: Array[String]) -> int:
	if not _writable or source_id.is_empty() or definition == null or not DEFINITIONS.has(definition):
		return 0
	var staged := _data.duplicate(true)
	var claims: Dictionary = staged.get("loot_claims", {})
	var allocation: Dictionary = claims.get(source_id, {})
	if allocation.is_empty():
		allocation = LootPolicy.allocation(loot_mode(), definition.id, count, eligible)
	if allocation.is_empty() or allocation.get("item_id") != String(definition.id):
		return 0
	var available := LootPolicy.remaining(allocation, chibi_id)
	var added := _stage_add(chibi_id, definition, available)
	var accepted := int(added.get("accepted", 0))
	if accepted <= 0 or LootPolicy.take(allocation, chibi_id, accepted) != accepted:
		return 0
	claims[source_id] = allocation
	staged["loot_claims"] = claims
	staged.players[chibi_id] = added.entry
	if not _commit_policy(staged):
		return 0
	_apply_bound_entry(chibi_id, definition.id, accepted)
	return accepted


func create_reward_loot(source_id: String, definition: ItemDefinition, count: int,
		eligible: Array[String]) -> bool:
	if not _writable or source_id.is_empty() or definition == null or not DEFINITIONS.has(definition):
		return false
	var staged := _data.duplicate(true)
	var claims: Dictionary = staged.get("loot_claims", {})
	if claims.has(source_id):
		return true
	var allocation := LootPolicy.allocation(loot_mode(), definition.id, count, eligible)
	if allocation.is_empty():
		return false
	claims[source_id] = allocation
	staged["loot_claims"] = claims
	return _commit_policy(staged)


## Record equipment entitlements once when a shared story milestone is earned.
## Introductions list equipment IDs whose new mechanics require a personal lesson.
## Shared story milestones may explicitly include future adventure entrants.
func record_reward(reward_id: String, eligible: Array[String], essential: Array[StringName],
		optional: Array[StringName], introductions: Array[StringName],
		include_future_entrants: bool = false) -> bool:
	if not _writable or reward_id.is_empty() or (eligible.is_empty() and not include_future_entrants):
		return false
	if not _id_list(eligible) or not _id_list(essential) or not _id_list(optional) or not _id_list(introductions):
		return false
	for id in essential + optional + introductions:
		if not PlayerEquipment.IDS.has(id):
			return false
	for id in essential:
		if optional.has(id):
			return false
	for id in introductions:
		if not essential.has(id) and not optional.has(id):
			return false
	for id in eligible:
		if id.is_empty():
			return false
	var staged := _data.duplicate(true)
	var rewards: Dictionary = staged.get("rewards", {})
	if rewards.has(reward_id):
		return true
	var reward := {"eligible": eligible.duplicate(), "essential": _strings(essential),
		"optional": _strings(optional), "introductions": _strings(introductions), "applied": [],
		"include_future_entrants": include_future_entrants}
	# Award the currently eligible players in the same durable revision as the
	# milestone. Future entrants are handled when the host binds them.
	for chibi_id in eligible:
		var entry := _entry_for(chibi_id).duplicate(true)
		_apply_reward(reward, chibi_id, entry)
		staged.players[chibi_id] = entry
	rewards[reward_id] = reward
	staged["rewards"] = rewards
	if not _commit_policy(staged):
		return false
	if eligible.has(_player_id):
		_apply_bound_entry(_player_id)
	return true


## Apply simple entitlements on joining and queue any new mechanics once.
func apply_catch_up(chibi_id: String) -> bool:
	if not _writable or chibi_id.is_empty():
		return false
	var staged := _data.duplicate(true)
	var rewards: Dictionary = staged.get("rewards", {})
	var entry := _entry_for(chibi_id).duplicate(true)
	var changed_any := false
	for reward_id: Variant in rewards:
		var reward: Dictionary = rewards[reward_id]
		if not _reward_allows(reward, chibi_id) or (reward.applied as Array).has(chibi_id):
			continue
		_apply_reward(reward, chibi_id, entry)
		changed_any = true
	if not changed_any:
		return true
	staged["rewards"] = rewards
	staged.players[chibi_id] = entry
	if not _commit_policy(staged):
		return false
	_apply_bound_entry(chibi_id)
	return true


func complete_introduction(chibi_id: String, equipment_id: StringName) -> bool:
	if not _writable or chibi_id.is_empty() or not PlayerEquipment.IDS.has(equipment_id):
		return false
	var entry := _entry_for(chibi_id).duplicate(true)
	var id := String(equipment_id)
	if _intro_complete(entry, id):
		return true
	if not (entry.get("pending_introductions", []) as Array).has(id):
		return false
	var essential := false
	var optional := false
	for reward: Dictionary in (_data.get("rewards", {}) as Dictionary).values():
		if (reward.get("applied", []) as Array).has(chibi_id):
			essential = essential or (reward.get("essential", []) as Array).has(id)
			optional = optional or (reward.get("optional", []) as Array).has(id)
	if not essential and not optional:
		return false
	entry.pending_introductions.erase(id)
	_add_unique(entry, "completed_introductions", id)
	if essential:
		_grant_equipment(entry, id)
	else:
		_add_unique(entry, "equipment_access", id)
	var staged := _data.duplicate(true)
	staged.players[chibi_id] = entry
	if not _commit_policy(staged):
		return false
	_apply_bound_entry(chibi_id)
	return true


func _reward_allows(reward: Dictionary, chibi_id: String) -> bool:
	return bool(reward.get("include_future_entrants", false)) or (reward.eligible as Array).has(chibi_id)


func _apply_reward(reward: Dictionary, chibi_id: String, entry: Dictionary) -> void:
	for id: String in reward.essential + reward.optional:
		if (reward.introductions as Array).has(id) and not _intro_complete(entry, id):
			_add_unique(entry, "pending_introductions", id)
		elif (reward.essential as Array).has(id):
			_grant_equipment(entry, id)
		else:
			_add_unique(entry, "equipment_access", id)
	(reward.applied as Array).append(chibi_id)


func has_equipment_access(chibi_id: String, equipment_id: StringName) -> bool:
	return (_entry_for(chibi_id).get("equipment_access", []) as Array).has(String(equipment_id))


## Called only after the game has validated the optional equipment's source
## and any cost. An access entitlement alone never equips the item.
func obtain_equipment(chibi_id: String, equipment_id: StringName) -> bool:
	if not _writable or chibi_id.is_empty() or not PlayerEquipment.IDS.has(equipment_id) \
			or not has_equipment_access(chibi_id, equipment_id):
		return false
	var entry := _entry_for(chibi_id).duplicate(true)
	if (entry.equipment.owned as Array).has(String(equipment_id)):
		return true
	_grant_equipment(entry, String(equipment_id))
	var staged := _data.duplicate(true)
	staged.players[chibi_id] = entry
	if not _commit_policy(staged):
		return false
	_apply_bound_entry(chibi_id)
	return true


func pending_introductions(chibi_id: String) -> Array:
	return (_entry_for(chibi_id).get("pending_introductions", []) as Array).duplicate()


## A client may change selection and equipped flags, never ownership.
func update_private_loadout(chibi_id: String, hotbar_data: Dictionary, equipment_data: Dictionary) -> bool:
	if not _writable or chibi_id.is_empty():
		return false
	var entry := _entry_for(chibi_id).duplicate(true)
	var inventory := PlayerInventory.new()
	if chibi_id == _player_id and _inventory != null:
		inventory.max_slots = _inventory.max_slots
	if not inventory.restore_snapshot(entry.inventory, DEFINITIONS, false):
		return false
	var hotbar := PlayerHotbar.new()
	var equipment := PlayerEquipment.new()
	if not hotbar.restore_snapshot(hotbar_data, inventory, false) \
			or not equipment.restore_snapshot(equipment_data, false):
		return false
	var old_owned: Array = entry.equipment.get("owned", [])
	var new_owned: Array = equipment.snapshot().owned
	if old_owned.size() != new_owned.size():
		return false
	for id in new_owned:
		if not old_owned.has(id):
			return false
	entry.hotbar = hotbar.snapshot()
	entry.equipment = equipment.snapshot()
	if entry == _entry_for(chibi_id):
		return true
	var staged := _data.duplicate(true)
	staged.players[chibi_id] = entry
	if not _commit_policy(staged):
		return false
	_apply_bound_entry(chibi_id)
	return true


func _entry_for(chibi_id: String) -> Dictionary:
	if _data.players.has(chibi_id):
		return _data.players[chibi_id]
	var inventory := PlayerInventory.new()
	for definition in DEFINITIONS:
		inventory.register_definition(definition)
	var hotbar := PlayerHotbar.new()
	var equipment := PlayerEquipment.new()
	return {"inventory": inventory.snapshot(), "hotbar": hotbar.snapshot(), "equipment": equipment.snapshot(),
		"seen_items": [], "equipment_access": [], "pending_introductions": [], "completed_introductions": []}


func _stage_add(chibi_id: String, definition: ItemDefinition, count: int) -> Dictionary:
	if chibi_id.is_empty() or count <= 0:
		return {}
	var entry := _entry_for(chibi_id).duplicate(true)
	var inventory := PlayerInventory.new()
	if chibi_id == _player_id and _inventory != null:
		inventory.max_slots = _inventory.max_slots
	if not inventory.restore_snapshot(entry.inventory, DEFINITIONS, false):
		return {}
	var accepted := inventory.try_add(definition, count)
	if accepted <= 0:
		return {}
	var hotbar := PlayerHotbar.new()
	if not hotbar.restore_snapshot(entry.hotbar, inventory, false):
		return {}
	var seen: Array = entry.get("seen_items", [])
	if not seen.has(String(definition.id)):
		seen.append(String(definition.id))
		if not hotbar.slots.has(definition.id):
			for slot in PlayerHotbar.SLOT_COUNT:
				if hotbar.slots[slot].is_empty():
					hotbar.assign(slot, definition.id)
					break
	entry.inventory = inventory.snapshot()
	entry.hotbar = hotbar.snapshot()
	entry["seen_items"] = seen
	return {"entry": entry, "accepted": accepted}


func _commit_policy(staged: Dictionary) -> bool:
	if not _writable:
		return false
	var previous := _data
	staged.revision = int(previous.revision) + 1
	_data = staged
	if _disposable_data.is_empty() and not save_now():
		_data = previous
		return false
	if _disposable_data.is_empty() and not _player_id.is_empty() and _data.players.has(_player_id):
		_confirmed_player = _data.players[_player_id].duplicate(true)
	return true


func _apply_bound_entry(chibi_id: String, item_id: StringName = &"", count: int = 0) -> void:
	if chibi_id != _player_id or _inventory == null:
		return
	var entry := _entry_for(chibi_id)
	_restoring = true
	_inventory.restore_snapshot(entry.inventory, DEFINITIONS)
	_hotbar.restore_snapshot(entry.hotbar, _inventory)
	_equipment.restore_snapshot(entry.equipment)
	if count > 0:
		_inventory.item_accepted.emit(item_id, count)
	_restoring = false


func _world_minutes() -> float:
	var tree := Engine.get_main_loop() as SceneTree
	var clock := tree.root.get_node_or_null(^"/root/WorldClock") if tree != null else null
	return float(clock.get("world_minutes")) if clock != null else 0.0


func _strings(ids: Array[StringName]) -> Array:
	var result: Array = []
	for id in ids:
		result.append(String(id))
	return result


func _add_unique(entry: Dictionary, field: String, id: String) -> void:
	if not entry.has(field):
		entry[field] = []
	if not (entry[field] as Array).has(id):
		(entry[field] as Array).append(id)


func _intro_complete(entry: Dictionary, id: String) -> bool:
	return (entry.get("completed_introductions", []) as Array).has(id)


func _grant_equipment(entry: Dictionary, id: String) -> void:
	var equipment := PlayerEquipment.new()
	if equipment.restore_snapshot(entry.equipment, false):
		equipment.grant(StringName(id), false)
		entry.equipment = equipment.snapshot()


func _player_entry(inventory_snapshot: Dictionary) -> Dictionary:
	var entry := _entry_for(_player_id).duplicate(true)
	entry["inventory"] = inventory_snapshot
	entry["hotbar"] = _hotbar.snapshot()
	entry["equipment"] = _equipment.snapshot()
	entry["seen_items"] = _seen_items()
	return entry


func _seen_items() -> Array:
	var entry: Dictionary = _data.players.get(_player_id, {})
	if entry.has("seen_items") and entry.seen_items is Array:
		return (entry.seen_items as Array).duplicate()
	var seen: Array = []
	if entry.has("inventory"):
		for item: Variant in entry.inventory.get("quantities", {}):
			seen.append(str(item))
	return seen


func _on_shortcut_changed(_operation: StringName, _slot: int, _item_id: StringName) -> void:
	_on_loadout_changed()


func _on_selection_changed(_slot: int) -> void:
	_on_loadout_changed()


func _on_loadout_changed() -> void:
	if _restoring or not _writable or _inventory == null or not _disposable_data.is_empty():
		return
	var entry := _player_entry(_inventory.snapshot())
	if entry == _confirmed_player:
		return
	var previous := _data
	_data = _data.duplicate(true)
	_data.players[_player_id] = entry
	_data.revision = int(_data.revision) + 1
	if not save_now():
		_data = previous
		# Restore the last confirmed state without sending player commands.
		if not _confirmed_player.is_empty():
			_restoring = true
			_inventory.restore_snapshot(_confirmed_player.inventory, DEFINITIONS)
			_hotbar.restore_snapshot(_confirmed_player.hotbar, _inventory, false)
			_equipment.restore_snapshot(_confirmed_player.equipment, false)
			_restoring = false
	else:
		_confirmed_player = _data.players[_player_id].duplicate(true)


static func _whole(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value)) \
		and float(value) == floorf(float(value)) and absf(float(value)) <= 9007199254740991.0


## Godot's JSON parser reads numbers as floats. Runtime snapshots use integers.
static func _normalize_numbers(value: Variant) -> Variant:
	if value is Dictionary:
		var result := {}
		for key_value: Variant in value:
			result[key_value] = _normalize_numbers(value[key_value])
		return result
	if value is Array:
		var result: Array = []
		for entry: Variant in value:
			result.append(_normalize_numbers(entry))
		return result
	if typeof(value) == TYPE_FLOAT and _whole(value):
		return int(value)
	return value
