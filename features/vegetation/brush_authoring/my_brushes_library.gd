class_name MyBrushesLibrary
extends SaveParticipant
## App-scoped recipes used by the Chibi foliage brush studio.

const MAX_RECIPES := 48
const MAX_SPECIES := 32
const DEFAULT_ID := "forest_floor"

var _recipes: Array[Dictionary] = []


func _init() -> void:
	key = &"my_brushes"
	version = 1
	_recipes = [_default_recipe()]


func recipes() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for recipe: Dictionary in _recipes:
		result.append(recipe.duplicate(true))
	return result


func recipe(recipe_id: String) -> Dictionary:
	for value: Dictionary in _recipes:
		if str(value.get("id", "")) == recipe_id:
			return value.duplicate(true)
	return {}


func default_recipe() -> Dictionary:
	return _default_recipe()


func save_recipe(value: Dictionary) -> bool:
	var normalized := _normalize_recipe(value)
	if normalized.is_empty():
		return false
	for index in _recipes.size():
		if str(_recipes[index].get("id", "")) == str(normalized.id):
			_recipes[index] = normalized
			request_save()
			return true
	if _recipes.size() >= MAX_RECIPES:
		return false
	_recipes.append(normalized)
	request_save()
	return true


func save_as_new(value: Dictionary, new_id: String = "") -> Dictionary:
	if _recipes.size() >= MAX_RECIPES:
		return {}
	var copy := value.duplicate(true)
	copy["id"] = new_id if not new_id.is_empty() else _new_id()
	if not recipe(str(copy["id"])).is_empty():
		return {}
	var normalized := _normalize_recipe(copy)
	if normalized.is_empty() or not save_recipe(normalized):
		return {}
	return normalized.duplicate(true)


func toggle_favorite(recipe_id: String) -> bool:
	for index in _recipes.size():
		if str(_recipes[index].get("id", "")) != recipe_id:
			continue
		var changed := _recipes[index].duplicate(true)
		changed["favorite"] = not bool(changed.get("favorite", false))
		_recipes[index] = changed
		request_save()
		return true
	return false


func _save_data() -> Dictionary:
	return {"recipes": recipes()}


func _load_data(data: Variant, loaded: SaveLoad) -> void:
	_recipes = [_default_recipe()]
	if not loaded.has_data() or not data is Dictionary:
		return
	var seen: Dictionary = {}
	for value: Variant in data.get("recipes", []):
		if not value is Dictionary:
			loaded.set_aside(value, "recipe is not a dictionary")
			continue
		var normalized := _normalize_recipe(value)
		if normalized.is_empty() or seen.has(str(normalized.get("id", ""))):
			loaded.set_aside(value, "recipe is invalid or duplicated")
			continue
		seen[str(normalized.id)] = true
		if str(normalized.id) == DEFAULT_ID:
			_recipes[0] = normalized
			continue
		if _recipes.size() >= MAX_RECIPES:
			loaded.set_aside(value, "recipe limit exceeded")
			continue
		_recipes.append(normalized)


func _check(data: Dictionary) -> String:
	var values: Variant = data.get("recipes")
	if not values is Array or values.size() > MAX_RECIPES:
		return "recipes must be an array within the library limit"
	var seen: Dictionary = {}
	for value: Variant in values:
		if not value is Dictionary:
			return "recipe entries must be dictionaries"
		var normalized := _normalize_recipe(value)
		if normalized.is_empty() or seen.has(str(normalized.get("id", ""))):
			return "recipe entries must have unique valid IDs and ingredients"
		seen[str(normalized.id)] = true
	return ""


func _normalize_recipe(value: Dictionary) -> Dictionary:
	var id := str(value.get("id", "")).strip_edges()
	var name := str(value.get("name", "")).strip_edges()
	var species_value: Variant = value.get("species", null)
	if id.is_empty() or id.length() > 64 or name.is_empty() or name.length() > 40 \
			or not species_value is Array or species_value.is_empty() \
			or species_value.size() > MAX_SPECIES:
		return {}
	var species: Array[Dictionary] = []
	var seen: Dictionary = {}
	var total := 0
	for entry: Variant in species_value:
		if not entry is Dictionary:
			return {}
		var asset_id := str(entry.get("asset_id", ""))
		var share_value: Variant = entry.get("share", null)
		if asset_id.is_empty() or typeof(share_value) not in [TYPE_INT, TYPE_FLOAT] \
				or not is_finite(float(share_value)) or floorf(float(share_value)) != float(share_value) \
				or int(share_value) < 0 or int(share_value) > 100 or seen.has(asset_id):
			return {}
		seen[asset_id] = true
		total += int(share_value)
		species.append({"asset_id": asset_id, "share": int(share_value)})
	if total > 100:
		return {}
	species.sort_custom(func(left: Dictionary, right: Dictionary) -> bool:
		return str(left.asset_id) < str(right.asset_id)
	)
	return {"id": id, "name": name, "favorite": bool(value.get("favorite", false)),
		"species": species}


static func validate_recipe_data(value: Dictionary) -> bool:
	var id := str(value.get("id", "")).strip_edges()
	var name := str(value.get("name", "")).strip_edges()
	var species_value: Variant = value.get("species", null)
	if id.is_empty() or id.length() > 64 or name.is_empty() or name.length() > 40 \
			or not species_value is Array or species_value.is_empty() \
			or species_value.size() > MAX_SPECIES:
		return false
	var seen: Dictionary = {}
	var total := 0
	for entry: Variant in species_value:
		if not entry is Dictionary:
			return false
		var asset_id := str(entry.get("asset_id", ""))
		var share_value: Variant = entry.get("share", null)
		if asset_id.is_empty() or typeof(share_value) not in [TYPE_INT, TYPE_FLOAT] \
				or not is_finite(float(share_value)) or floorf(float(share_value)) != float(share_value) \
				or int(share_value) < 0 or int(share_value) > 100 or seen.has(asset_id):
			return false
		seen[asset_id] = true
		total += int(share_value)
	return total <= 100


func _default_recipe() -> Dictionary:
	return {
		"id": DEFAULT_ID,
		"name": "Forest Floor",
		"favorite": true,
		"species": [
			{"asset_id": "nature.plant.moss_tuft", "share": 26},
			{"asset_id": "nature.plant.clover_patch", "share": 24},
			{"asset_id": "nature.flower.wildflower_sprout", "share": 20},
			{"asset_id": "nature.flower.violet_tussock", "share": 16},
			{"asset_id": "nature.plant.satin_grass", "share": 14},
		],
	}


func _new_id() -> String:
	var bytes := Crypto.new().generate_random_bytes(16)
	if bytes.size() != 16:
		return "brush-%d" % Time.get_unix_time_from_system()
	bytes[6] = (bytes[6] & 0x0f) | 0x40
	bytes[8] = (bytes[8] & 0x3f) | 0x80
	var hex := bytes.hex_encode()
	return "%s-%s-%s-%s-%s" % [hex.substr(0, 8), hex.substr(8, 4),
		hex.substr(12, 4), hex.substr(16, 4), hex.substr(20, 12)]
