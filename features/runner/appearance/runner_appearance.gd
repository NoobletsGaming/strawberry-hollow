extends RefCounted
## Builds the same visual parts for a preview or the production runner skeleton.

const CATALOG_PATH := "res://config/wardrobe.json"
## Custom wardrobe parts are bound to this fitting skeleton, not the playable rig.
const FITTING_MODEL := "res://assets/hollow/wardrobe/portrait_rig.glb"
const SLOTS := ["face", "hair", "top", "bottoms", "shoes", "eyewear", "scarf"]

static var session_preset := ""


static func selected_preset() -> String:
	if not session_preset.is_empty():
		return session_preset
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--character="):
			return argument.get_slice("=", 1)
	var settings := _game_settings()
	if settings != null and settings.has_method("get_selected_chibi"):
		var selected := str(settings.call("get_selected_chibi"))
		if not selected.is_empty():
			return selected
	return "chibi"


static func saved_character(id: String) -> Dictionary:
	var settings := _game_settings()
	if settings == null or not settings.has_method("get_custom_chibi"):
		return {}
	var record: Variant = settings.call("get_custom_chibi", id)
	return record if record is Dictionary else {}


static func _game_settings() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null("GameSettings")


static func load_catalog() -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(CATALOG_PATH))
	return parsed if parsed is Dictionary else {}


static func resolve_look(catalog: Dictionary, preset: String, styles: Dictionary) -> Dictionary:
	var presets: Dictionary = catalog.get("presets", {})
	var look: Dictionary = presets.get(preset, presets.get("chibi", {})).duplicate()
	var allowed: Dictionary = catalog.get("styles", {})
	for slot in SLOTS:
		if styles.has(slot) and styles[slot] in allowed.get(slot, []):
			look[slot] = styles[slot]
	return look


static func apply(
	model: Node3D,
	skeleton: Skeleton3D,
	preset: String,
	styles: Dictionary,
	colors: Dictionary
) -> Node3D:
	var catalog := load_catalog()
	var look := resolve_look(catalog, preset, styles)
	if look.is_empty():
		push_error("The wardrobe catalog could not be loaded.")
		return null
	var bundles: Dictionary = catalog["bundles"]
	var channels: Dictionary = catalog["color_channels"]
	var assembly := Node3D.new()
	assembly.name = "WardrobeAppearance"
	var sources: Dictionary = {}
	for slot in SLOTS:
		var style: String = look[slot]
		if style == "none":
			continue
		var bundle := "chibi" if style == "hidden" else style
		if not sources.has(bundle):
			var packed := load(bundles[bundle]) as PackedScene
			sources[bundle] = packed.instantiate() if packed else null
		var source: Node3D = sources[bundle]
		if source == null or not _copy_slot(source, assembly, skeleton, slot, style, channels, colors):
			push_error("Could not fit wardrobe slot %s (%s)." % [slot, style])
			assembly.free()
			for loaded: Node in sources.values():
				if loaded != null:
					loaded.free()
			return null
	for loaded: Node in sources.values():
		loaded.free()
	var previous := model.get_node_or_null("WardrobeAppearance")
	if previous != null:
		model.remove_child(previous)
		previous.queue_free()
	for original in model.find_children("*", "MeshInstance3D", true, false):
		original.hide()
	model.add_child(assembly)
	for part: MeshInstance3D in assembly.get_children():
		part.skeleton = part.get_path_to(skeleton)
	return assembly


static func _copy_slot(
	source: Node3D, assembly: Node3D, skeleton: Skeleton3D,
	slot: String, style: String, channels: Dictionary, colors: Dictionary
) -> bool:
	var parts := source.find_children(slot + " | *", "MeshInstance3D", true, false)
	for item: MeshInstance3D in parts:
		var source_rig := item.get_node_or_null(item.skeleton) as Skeleton3D
		if source_rig == null or item.skin == null:
			return false
		var skin := item.skin.duplicate() as Skin
		for bind_index in skin.get_bind_count():
			var bone_name := skin.get_bind_name(bind_index)
			if bone_name.is_empty():
				var index := skin.get_bind_bone(bind_index)
				if index < 0 or index >= source_rig.get_bone_count():
					return false
				bone_name = source_rig.get_bone_name(index)
			var target := skeleton.find_bone(bone_name)
			var original := source_rig.find_bone(bone_name)
			if target < 0 or original < 0 or not skeleton.get_bone_global_rest(target).is_equal_approx(
				source_rig.get_bone_global_rest(original)
			):
				return false
			skin.set_bind_name(bind_index, bone_name)
			skin.set_bind_bone(bind_index, target)
		var part := MeshInstance3D.new()
		part.name = item.name
		part.mesh = item.mesh
		part.skin = skin
		part.transform = _relative_transform(source, item)
		part.visible = style != "hidden"
		part.set_meta("wardrobe_slot", slot)
		part.set_meta("wardrobe_style", style)
		assembly.add_child(part, true)
		_apply_colors(part, channels, colors, slot)
	return not parts.is_empty()


static func _relative_transform(root: Node3D, part: Node3D) -> Transform3D:
	var result := part.transform
	var ancestor := part.get_parent() as Node3D
	while ancestor != null and ancestor != root:
		result = ancestor.transform * result
		ancestor = ancestor.get_parent() as Node3D
	return result


static func _apply_colors(part: MeshInstance3D, channels: Dictionary, colors: Dictionary, slot: String) -> void:
	for surface in part.mesh.get_surface_count():
		var original := part.mesh.surface_get_material(surface) as StandardMaterial3D
		if original == null:
			continue
		var channel := _surface_channel(original.resource_name, channels, slot)
		var setting: Variant = colors.get(channel)
		if not setting is Color and not setting is String:
			continue
		var tint := setting as Color if setting is Color else Color.from_string(setting, Color.WHITE)
		var material := original.duplicate() as StandardMaterial3D
		var alpha := original.albedo_color.a
		material.albedo_color = Color(tint.r, tint.g, tint.b, alpha)
		part.set_surface_override_material(surface, material)


static func _surface_channel(material: String, channels: Dictionary, slot: String) -> String:
	for channel in ["skin", "eyes", slot + ".accent", slot]:
		for pattern: String in channels.get(channel, []):
			if pattern == "@" + slot or material.to_lower().contains(pattern.to_lower()):
				return channel
	return ""
