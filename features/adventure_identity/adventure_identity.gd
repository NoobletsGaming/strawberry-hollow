extends Node

## The wardrobe selector is a local appearance lookup. Durable ownership uses
## independent IDs, so editing a look never changes its home adventure.

const WorldFormat := preload("res://addons/sh_world_format/world_format.gd")

class IdentitySave extends SaveParticipant:
	var owner: Node

	func _init(identity_owner: Node) -> void:
		owner = identity_owner
		key = &"adventure_identities"

	func _save_data() -> Dictionary:
		return {"characters": owner._characters}

	func _load_data(data: Variant, loaded: SaveLoad) -> void:
		owner._blocked = loaded.result == SaveLoad.Result.UNREADABLE
		if loaded.result == SaveLoad.Result.BACKUP:
			var primary: Variant = SaveFile.parse(loaded.path)
			if primary is Dictionary and typeof(primary.get("version")) in [TYPE_INT, TYPE_FLOAT] \
					and int(primary.version) > version:
				owner._blocked = true
		owner._characters = data.characters.duplicate(true) if data is Dictionary and not owner._blocked else {}

	func _should_write() -> bool:
		return not owner._blocked

	func _check(data: Dictionary) -> String:
		if not data.get("characters") is Dictionary:
			return "characters must be a dictionary"
		var ids := {}
		for selector: Variant in data.characters:
			if not selector is String or selector.is_empty() or selector.length() > 128 \
					or not data.characters[selector] is Dictionary:
				return "invalid character selector"
			var record: Dictionary = data.characters[selector]
			for field: String in ["chibi_id", "home_adventure_id"]:
				var id: Variant = record.get(field)
				if not WorldFormat.is_canonical_uuid(id) or ids.has(id):
					return "invalid or conflicting identity"
				ids[id] = true
		return ""


var _characters: Dictionary = {}
var _participant := IdentitySave.new(self)
var _selector := ""
var _guest_adventure := ""
var _practice := false
var _blocked := false


func _ready() -> void:
	var hub := get_node_or_null(^"/root/SaveHub")
	if hub != null:
		hub.app.register(_participant)
	var settings := get_node_or_null(^"/root/GameSettings")
	if settings != null:
		select_character(String(settings.get_selected_chibi()))


func _exit_tree() -> void:
	if _participant.scope() != null:
		_participant.scope().unregister(_participant, false)


## Select a wardrobe entry. A new selector receives a distinct home once.
func select_character(selector: String) -> bool:
	if _blocked or selector.is_empty() or selector.length() > 128:
		return false
	if not _characters.has(selector):
		# Never replace a record that could not be recovered.
		if _participant.load_result == SaveLoad.Result.UNREADABLE or _participant.scope() == null:
			return false
		var record := {"chibi_id": _new_id(), "home_adventure_id": _new_id()}
		if record.chibi_id.is_empty() or record.home_adventure_id.is_empty() \
				or record.chibi_id == record.home_adventure_id:
			return false
		_characters[selector] = record
		if not _participant.save_now():
			_characters.erase(selector)
			return false
	_selector = selector
	_guest_adventure = ""
	_practice = false
	return true


## The Atlas can offer an existing home without selecting or creating one.
func has_character(selector: String) -> bool:
	return _characters.has(selector)


func is_selected(selector: String) -> bool:
	return _selector == selector and not chibi_id().is_empty()


func chibi_id() -> String:
	return String(_characters.get(_selector, {}).get("chibi_id", ""))


func home_adventure_id() -> String:
	return String(_characters.get(_selector, {}).get("home_adventure_id", ""))


func adventure_id() -> String:
	return _guest_adventure if not _guest_adventure.is_empty() else home_adventure_id()


## The host's adventure is session-only and never replaces the home reference.
func set_guest_adventure(id: String) -> bool:
	if not WorldFormat.is_canonical_uuid(id):
		return false
	_guest_adventure = id
	return true


func clear_guest_adventure() -> void:
	_guest_adventure = ""


func set_practice(value: bool) -> void:
	_practice = value


func is_practice() -> bool:
	return _practice


static func _new_id() -> String:
	var bytes := Crypto.new().generate_random_bytes(16)
	if bytes.size() != 16:
		return ""
	bytes[6] = (bytes[6] & 15) | 64
	bytes[8] = (bytes[8] & 63) | 128
	var hex := bytes.hex_encode()
	return "%s-%s-%s-%s-%s" % [hex.substr(0, 8), hex.substr(8, 4), hex.substr(12, 4), hex.substr(16, 4), hex.substr(20, 12)]
