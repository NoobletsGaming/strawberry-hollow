extends Control

const LAN_ACCESS := preload("res://ui/menu/lan_ui_access.gd")

signal page_opened(page: int)
signal resume_requested
signal quit_to_main_menu_requested
signal toggle_touch_requested
signal lan_hosting_requested(open: bool)
signal lan_change_region_requested
signal lan_transfer_response_requested(follow: bool)
signal loot_mode_requested(mode: StringName)

enum Page { GEAR, MAP, JOURNAL, OPTIONS, SESSION }

const DESKTOP_SIZE := Vector2(1280.0, 720.0)
const MOBILE_SIZE := Vector2(923.0, 426.0)
const JOURNAL_FONT: Font = preload("res://ui/menu/berry_journal_font.tres")
const SAFE_AREA_SCRIPT := preload("res://ui/layout/safe_area.gd")
const BUTTON_STYLE := preload("res://ui/menu/journal/journal_button_style.gd")
const SCARF_PREVIEW_SCRIPT := preload("res://ui/menu/journal/journal_scarf_preview.gd")
const SETTINGS_SCENE := preload("res://ui/menu/options/options_content.tscn")
const SettingsStore := preload("res://settings/game_settings.gd")
const LevelProgressProvider := preload("res://ui/hud/journal_level_progress_provider.gd")
const LevelMap := preload("res://ui/menu/journal/level_map_view.gd")
const LevelMapGeometry := preload("res://ui/menu/journal/level_map_geometry.gd")
const PICNIC_BUTTON_STYLE := preload("res://ui/menu/picnic_button_style.gd")
const COLONY_LAN_ACCESS_DIALOG_PATH := "res://ui/menu/journal/colony_lan_access_dialog.gd"
const STRAWBERRY_ICON: Texture2D = preload("res://features/items/inventory/icons/strawberry.svg")

const DESKTOP_JOURNAL_ART := preload("res://ui/menu/art/pause_journal/desktop_journal.png")
const MOBILE_JOURNAL_ART := preload("res://ui/menu/art/pause_journal/mobile_journal.png")
const GEAR_NAMES := ["Scarf", "Snorkel", "Lantern"]
const GEAR_ICONS: Array[Texture2D] = [
	preload("res://ui/menu/art/pause_journal/gear_scarf.png"),
	preload("res://ui/menu/art/pause_journal/gear_snorkel.png"),
	preload("res://ui/menu/art/pause_journal/gear_lantern.png"),
]


const GEAR_TITLES := ["Peach Scarf", "Underwater Snorkel", "Lantern"]
const GEAR_IDS := [PlayerEquipment.SCARF, PlayerEquipment.SNORKEL, PlayerEquipment.LANTERN]
const GEAR_DESCRIPTIONS := [
	"Glide while falling.",
	"Breathe underwater while swimming.",
	"Bring the lantern to Pip.",
]

const INK := Color("#4f1939")

var _mobile := false
var returns_to_atlas := false
var _active_page := Page.GEAR
var _touch_enabled := false

var _design_canvas: Control
var _background: TextureRect
var _tab_buttons: Array[Button] = []
var _resume_button: Button
var _colony_lan_status_panel: PanelContainer
var _colony_lan_status_label: Label
var _colony_lan_access_button: Button
var _colony_lan_access_dialog: Control
var _colony_lan_status_message := ""

var _gear_overlay: Control
var _gear_preview: Control
var _gear_details_title: Label
var _gear_details_body: Label
var _equip_button: Button
var _selected_gear := 0
var _show_glide_preview := false
var _gear_buttons: Array[Button] = []
var _inventory_grid: Control
var _inventory_title_label: Label
var _inventory_hint: Label
var _hotbar_slot_buttons: Array[InventorySlotButton] = []
var _clear_shortcut_button: Button
var _inventory_item_buttons: Array[InventorySlotButton] = []
var _selected_inventory_id: StringName = &""
var _selected_inventory_stack_index := -1
var _assignment_target_slot := 0
var _assignment_pending := false
var _restore_focus_item_id: StringName = &""
var _inventory: PlayerInventory
var _hotbar: PlayerHotbar
var _equipment: PlayerEquipment


var _level_map: LevelMap
var _map_flyleaf: Control
## Optional story illustration. The host owns its data and interaction.
var story_map: Control
var _keyboard_pages := true
var _companion_marker_provider := Callable()
var _android_map_touch := preload("res://ui/hud/android_map_touch.gd").new()
var _application_active := true

var _journal_overlay: Control
var _field_notes: Control
var _journal_art: TextureRect
var _journal_heading_label: Label
var _journal_area_label: Label
var _pip_field_note_label: Label
var _session_overlay: Control
var _session_region_heading: Label
var _session_region_label: Label
var _session_time_label: Label
var _session_roster_panel: PanelContainer
var _session_roster: VBoxContainer
var _session_change_region_button: Button
var _loot_mode_button: Button
var _loot_mode: StringName = &"shared"
var _can_change_loot_mode := false
var _show_loot_mode := false
var _session_players_heading: Label
var _colony_lan_details: Dictionary = {}

var _settings_control: OptionsContent
var _viewport: Viewport
var _level_progress_provider: LevelProgressProvider


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_viewport = get_viewport()
	var journal_theme := Theme.new()
	journal_theme.default_font = JOURNAL_FONT
	journal_theme.default_font_size = 22
	journal_theme.set_color("font_color", "Label", INK)
	journal_theme.set_color("font_color", "Button", INK)
	theme = journal_theme
	_build_canvas()
	_build_gear_page()
	_build_journal_page()
	_build_session_page()
	_build_settings_page()
	_build_navigation()
	_update_colony_lan_summary()
	_update_artwork()
	if not _viewport.size_changed.is_connected(_fit_canvas):
		_viewport.size_changed.connect(_fit_canvas)
	SAFE_AREA_SCRIPT.watch(self, _fit_canvas)
	_update_content()
	_fit_canvas()
	call_deferred("focus_active_page")


func _exit_tree() -> void:
	_android_map_touch.set_active(false)
	if _viewport != null and _viewport.size_changed.is_connected(_fit_canvas):
		_viewport.size_changed.disconnect(_fit_canvas)


## Set the layout before first display, and refresh the data when reopening.
func configure(mobile: bool) -> void:
	_mobile = mobile
	if _map_flyleaf:
		_shortcuts()
	if not is_node_ready():
		return
	_settings_control.set_compact_layout(_mobile)
	if _level_map != null:
		_level_map.configure(_mobile)
	_update_artwork()
	_fit_canvas()
	_update_content()
	_wire_navigation()
	focus_active_page.call_deferred()


## The gameplay HUD supplies the active level's explicit progress provider.
func bind_level_progress_provider(provider: LevelProgressProvider) -> void:
	if _level_progress_provider == provider:
		return
	_level_progress_provider = provider
	if _journal_overlay != null:
		_bind_field_notes()
		_update_content()
		_wire_navigation()


## Optional illustration supplied by the level. It owns no map input.
func set_map_flyleaf(sheet: Control) -> void:
	if _map_flyleaf == sheet:
		return
	if _map_flyleaf != null:
		_map_flyleaf.free()
	_map_flyleaf = sheet
	if sheet != null:
		sheet.name = "MapFlyleaf"
		sheet.hide()
		_design_canvas.add_child(sheet)
		sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if _journal_overlay and _level_progress_provider == null:
		_bind_field_notes()
	_update_page_visibility()


func bind_level_map(geometry: LevelMapGeometry, area_name: String, pins: Array[Dictionary], travel: Callable = Callable(), marker_provider: Callable = Callable(), use_clouds: bool = false, map_texture: Texture2D = null) -> void:
	if geometry == null and _map_flyleaf != null:
		# A replay can detach while a pin or the zoom slider still owns focus.
		if _level_map != null:
			var owner_control := get_viewport().gui_get_focus_owner()
			if owner_control != null and _level_map.is_ancestor_of(owner_control):
				_tab_buttons[Page.MAP].grab_focus()
			_level_map.hide()
			_level_map.reset_map_gestures()
			_level_map.set_companion_marker_provider(Callable())
			var empty: Array[Dictionary] = []
			_level_map.bind_level_map(null, "", empty)
		_update_page_visibility()
		return
	if _level_map == null:
		_level_map = LevelMap.new()
		_level_map.name = "LevelMapContent"
		_level_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_level_map.configure(_mobile)
		_level_map.hide()
		_design_canvas.add_child(_level_map)
		_level_map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		# The pause backdrop briefly hides the whole journal, including when M opens Map directly.
		_level_map.visibility_changed.connect(_sync_level_map_interaction)
		_level_map.travel_accepted.connect(_on_resume_pressed)
	_level_map.bind_level_map(geometry, area_name, pins, travel, marker_provider, use_clouds, map_texture)
	_level_map.set_companion_marker_provider(_companion_marker_provider)
	_level_map.set_outer_focus(_tab_buttons[Page.MAP], _resume_button)
	_update_page_visibility()


func set_companion_marker_provider(provider: Callable) -> void:
	_companion_marker_provider = provider
	if is_instance_valid(_level_map) and (_map_flyleaf == null or _level_map.get_map_geometry() != null):
		_level_map.set_companion_marker_provider(provider)


func handle_map_raw_touch(event: InputEvent) -> bool:
	return not is_instance_valid(story_map) and is_instance_valid(_level_map) and _level_map.handle_map_raw_touch(event)


func reset_map_gestures() -> void:
	if is_instance_valid(_level_map):
		_level_map.reset_map_gestures()


func _sync_level_map_interaction() -> void:
	if not is_instance_valid(_level_map):
		return
	var active := not is_instance_valid(story_map) and _level_map.is_visible_in_tree()
	_level_map.set_interaction_active(active)
	_android_map_touch.set_active(active and _application_active)


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT:
			_application_active = false
			reset_map_gestures()
			_android_map_touch.set_active(false)
		NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_APPLICATION_RESUMED, NOTIFICATION_WM_WINDOW_FOCUS_IN:
			_application_active = true
			_sync_level_map_interaction()


## Gear and the gameplay hotbar share the runner-owned inventory and shortcuts.
func bind_player_inventory(inventory: PlayerInventory, hotbar: PlayerHotbar, equipment: PlayerEquipment = null) -> void:
	if _inventory != null and _inventory.changed.is_connected(_on_inventory_changed):
		_inventory.changed.disconnect(_on_inventory_changed)
	if _hotbar != null and _hotbar.changed.is_connected(_on_hotbar_changed):
		_hotbar.changed.disconnect(_on_hotbar_changed)
	if _hotbar != null and _hotbar.selection_changed.is_connected(_on_hotbar_selected):
		_hotbar.selection_changed.disconnect(_on_hotbar_selected)
	if _equipment != null and _equipment.changed.is_connected(_on_equipment_changed):
		_equipment.changed.disconnect(_on_equipment_changed)
	_inventory = inventory
	_hotbar = hotbar
	_equipment = equipment
	if _inventory != null:
		_inventory.changed.connect(_on_inventory_changed)
	if _hotbar != null:
		_hotbar.changed.connect(_on_hotbar_changed)
		_hotbar.selection_changed.connect(_on_hotbar_selected)
	if _equipment != null:
		_equipment.changed.connect(_on_equipment_changed)
	_refresh_inventory()
	if _gear_details_title != null:
		_update_gear_details()


func _on_equipment_changed() -> void:
	if _gear_details_title != null:
		_update_gear_details()


## Present level-owned network status in the narrow space below the journal tabs.
func set_colony_lan_status(message: String) -> void:
	_colony_lan_status_message = message.strip_edges()
	_update_colony_lan_summary()


## The adventure authority supplies the confirmed setting. Guests can read it.
func set_loot_mode(mode: StringName, can_change: bool) -> void:
	_loot_mode = mode
	_can_change_loot_mode = can_change
	_show_loot_mode = true
	if _loot_mode_button != null:
		_refresh_loot_mode()
		if is_node_ready():
			_wire_navigation()


func _refresh_loot_mode() -> void:
	_loot_mode_button.visible = _show_loot_mode
	_loot_mode_button.disabled = not _can_change_loot_mode
	_loot_mode_button.text = "Loot: %s" % ("Instanced" if _loot_mode == &"instanced" else "Shared")
	_loot_mode_button.accessibility_description = "Adventure loot mode. Changes apply to future loot."


func _request_loot_mode() -> void:
	if _can_change_loot_mode:
		loot_mode_requested.emit(&"shared" if _loot_mode == &"instanced" else &"instanced")


## Keep the local host's access choice and join details visible in the Journal.
func set_colony_lan_details(details: Dictionary) -> void:
	_colony_lan_details = details.duplicate(true)
	_update_colony_lan_summary()
	_update_session_content()
	if is_instance_valid(_colony_lan_access_dialog):
		_colony_lan_access_dialog.call("set_details", _colony_lan_details)
		if _colony_lan_access_dialog.visible \
				and StringName(_colony_lan_details.get("role", &"")) != &"host":
			_close_colony_lan_access_dialog()


## Forward current HUD toggles so the Options controls guide shows live state.
func set_hud_state(touch_enabled: bool) -> void:
	_touch_enabled = touch_enabled
	if _settings_control != null:
		_settings_control.set_hud_state(touch_enabled)


## The HUD calls this before resuming, giving an open controls guide first chance to close.
func close_guide() -> bool:
	if is_instance_valid(_colony_lan_access_dialog) and _colony_lan_access_dialog.visible:
		_close_colony_lan_access_dialog()
		return true
	if _active_page != Page.OPTIONS or _settings_control == null:
		return false
	return _settings_control.close_guide()


## Select a journal destination through the same update and focus path as its tabs.
func select_page(page: int) -> void:
	if page < Page.GEAR or page > Page.SESSION:
		return
	_active_page = page
	_update_content()
	_wire_navigation()
	page_opened.emit(page)
	focus_active_page.call_deferred()


func _build_canvas() -> void:
	_design_canvas = Control.new()
	_design_canvas.name = "DesignCanvas"
	_design_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_design_canvas.position = Vector2.ZERO
	_design_canvas.size = DESKTOP_SIZE
	add_child(_design_canvas)

	_background = _add_artwork(_design_canvas, "JournalArtwork")


func _add_artwork(parent: Control, node_name: String) -> TextureRect:
	var artwork := TextureRect.new()
	artwork.name = node_name
	artwork.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	artwork.stretch_mode = TextureRect.STRETCH_SCALE
	artwork.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(artwork)
	artwork.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return artwork


func _build_gear_page() -> void:
	_gear_overlay = _new_overlay("GearContent")
	_gear_preview = SCARF_PREVIEW_SCRIPT.new() as Control
	_gear_preview.name = "ScarfPreview"
	_gear_overlay.add_child(_gear_preview)

	_inventory_title_label = _new_label(_gear_overlay, "InventoryTitleLabel", 42)
	_inventory_title_label.text = "Inventory"

	_gear_details_title = _new_label(_gear_overlay, "GearDetailsTitle", 27)
	_gear_details_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_gear_details_body = _new_label(_gear_overlay, "GearDetailsBody", 20)
	_gear_details_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_equip_button = _new_button("EquipButton", _gear_overlay, "Equip selected equipment")
	BUTTON_STYLE.apply(_equip_button, BUTTON_STYLE.Role.ACTION)
	_equip_button.pressed.connect(_toggle_equipment)

	for index in GEAR_NAMES.size():
		var equipment_button := _new_button("EquipmentSlot%d" % index, _gear_overlay, "Preview " + GEAR_TITLES[index])
		equipment_button.text = GEAR_NAMES[index]
		equipment_button.icon = GEAR_ICONS[index]
		equipment_button.expand_icon = true
		equipment_button.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
		equipment_button.pressed.connect(_select_gear.bind(index))
		_gear_buttons.append(equipment_button)

	_inventory_grid = Control.new()
	_inventory_grid.name = "InventoryGrid"
	_inventory_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gear_overlay.add_child(_inventory_grid)
	for slot_index in 24:
		var item_button := InventorySlotButton.new()
		item_button.name = "InventorySlot%02d" % (slot_index + 1)
		item_button.pressed.connect(_select_inventory_slot.bind(slot_index))
		item_button.focus_entered.connect(_remember_inventory_focus.bind(slot_index), CONNECT_DEFERRED)
		_inventory_grid.add_child(item_button)
		_inventory_item_buttons.append(item_button)

	_inventory_hint = _new_label(_gear_overlay, "InventoryHint", 17)
	_update_inventory_guidance()
	_inventory_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_inventory_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for slot in PlayerHotbar.SLOT_COUNT:
		var slot_button := InventorySlotButton.new()
		slot_button.name = "GearHotbarSlot%d" % (slot + 1)
		slot_button.slot_number = slot + 1
		slot_button.pressed.connect(_choose_assignment_slot.bind(slot))
		_gear_overlay.add_child(slot_button)
		_hotbar_slot_buttons.append(slot_button)
	_clear_shortcut_button = _new_button("ClearShortcutButton", _gear_overlay, "Clear shortcut 1")
	_clear_shortcut_button.text = "Clear shortcut 1"
	_clear_shortcut_button.pressed.connect(_clear_assignment_target)
	BUTTON_STYLE.apply(_clear_shortcut_button, BUTTON_STYLE.Role.ACTION)


func _build_journal_page() -> void:
	_journal_overlay = _new_overlay("JournalContent")
	_journal_art = _add_artwork(_journal_overlay, "JournalIllustration")
	_journal_heading_label = _new_label(_journal_overlay, "JournalHeadingLabel", 42)
	_journal_heading_label.text = "Field Notes"
	_journal_area_label = _new_label(_journal_overlay, "JournalAreaLabel", 18)
	_journal_area_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_journal_area_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_pip_field_note_label = _new_label(_journal_overlay, "PipFieldNoteLabel", 27)
	_pip_field_note_label.text = "Pip Field Note"
	_bind_field_notes()


## A level can lend the journal an illustrated entry in book coordinates.
## Ordinary providers still supply only an area name.
func _bind_field_notes() -> void:
	if is_instance_valid(_field_notes):
		_field_notes.free()
		_field_notes = null
	if _level_progress_provider != null and _level_progress_provider.has_method(&"make_field_notes"):
		_field_notes = _level_progress_provider.call(&"make_field_notes") as Control
	elif _level_progress_provider == null and _map_flyleaf and _map_flyleaf.has_method(&"make_inscription"):
		_field_notes = _map_flyleaf.call(&"make_inscription") as Control
	if _field_notes != null:
		_journal_overlay.add_child(_field_notes)
		_field_notes.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pip_field_note_label.visible = _field_notes == null


func _build_session_page() -> void:
	_session_overlay = _new_overlay("SessionContent")
	_loot_mode_button = _new_button("LootModeButton", _session_overlay, "Adventure loot mode")
	BUTTON_STYLE.apply(_loot_mode_button, BUTTON_STYLE.Role.ACTION)
	_loot_mode_button.pressed.connect(_request_loot_mode)
	_refresh_loot_mode()
	_session_region_heading = _new_label(_session_overlay, "SessionRegionHeading", 21)
	_session_region_heading.text = "Current region"
	_session_region_heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_session_region_label = _new_label(_session_overlay, "SessionRegionLabel", 37)
	_session_region_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_session_region_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_session_region_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_session_region_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_session_time_label = _new_label(_session_overlay, "SessionTimeOfDayLabel", 22)
	_session_time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT

	_session_roster_panel = PanelContainer.new()
	_session_roster_panel.name = "SessionPlayersPanel"
	_session_roster_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var roster_panel_style := _highlight_style(Color("#fff5e9ee"), Color("#d895a3"), 2, 16)
	roster_panel_style.content_margin_left = 14.0
	roster_panel_style.content_margin_top = 12.0
	roster_panel_style.content_margin_right = 14.0
	roster_panel_style.content_margin_bottom = 12.0
	_session_roster_panel.add_theme_stylebox_override("panel", roster_panel_style)
	_session_overlay.add_child(_session_roster_panel)
	var roster_content := VBoxContainer.new()
	roster_content.name = "RosterContent"
	roster_content.add_theme_constant_override("separation", 7)
	_session_roster_panel.add_child(roster_content)
	_session_players_heading = _new_label(roster_content, "SessionPlayersHeading", 24)
	_session_players_heading.text = "Players"
	_session_players_heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_session_roster = VBoxContainer.new()
	_session_roster.name = "SessionPlayerRows"
	_session_roster.add_theme_constant_override("separation", 5)
	roster_content.add_child(_session_roster)
	_session_overlay.hide()


func _update_colony_lan_summary() -> void:
	if _colony_lan_status_label == null:
		return
	if not LAN_ACCESS.enabled(self):
		_colony_lan_status_panel.hide()
		_colony_lan_access_button.hide()
		_session_change_region_button.hide()
		return
	var status := _colony_lan_status_message
	var role := StringName(_colony_lan_details.get("role", &""))
	var region_name := _session_region_name()
	var hosting_state := StringName(_colony_lan_details.get("hosting_state", &""))
	var button_text := ""
	var button_hint := ""
	var button_disabled := false
	if role == &"host":
		var addresses: Array = _colony_lan_details.get("addresses", [])
		var first_address := ""
		for value in addresses:
			first_address = str(value).strip_edges()
			if not first_address.is_empty():
				break
		if bool(_colony_lan_details.get("available", false)) and not first_address.is_empty():
			status = "Open to LAN · Join by IP: %s" % first_address
		else:
			status = "Open to LAN · no local IPv4 address is available."
		button_text = "Session access"
		button_hint = " Open session access settings and Close LAN."
	elif role == &"guest":
		status = "Connected as a guest to %s." % region_name
	elif role == &"solo":
		match hosting_state:
			&"starting":
				status = "Opening to LAN…"
				button_text = "Opening…"
				button_disabled = true
			&"failed":
				status = str(_colony_lan_details.get("hosting_failure_text", "Couldn't open to LAN."))
				button_text = "Retry"
				button_hint = " Try opening to LAN again."
			_:
				if status.is_empty():
					status = "Not open to LAN."
				button_text = "Open to LAN"
				button_hint = " Let one friend on your local network join."
	if role == &"host" and bool(_colony_lan_details.get("transfer_pending", false)):
		status = "Waiting for your guest to choose. " + status
	_colony_lan_status_label.text = status
	_colony_lan_status_label.accessibility_description = status
	_colony_lan_access_button.visible = not button_text.is_empty()
	_colony_lan_access_button.text = button_text
	_colony_lan_access_button.disabled = button_disabled
	_session_change_region_button.visible = role == &"host" \
		and bool(_colony_lan_details.get("has_alternate_lan_region", false))
	_colony_lan_status_panel.visible = role in [&"host", &"guest", &"solo"] or not status.is_empty()
	if _colony_lan_access_button.visible:
		_colony_lan_access_button.accessibility_description = status + button_hint
	_layout_colony_lan_status()
	_wire_navigation()


func _session_region_name() -> String:
	var region_name := str(_colony_lan_details.get("region_name", "")).strip_edges()
	if not region_name.is_empty():
		return region_name
	if _level_progress_provider != null:
		var area_name := _level_progress_provider.get_area_name().strip_edges()
		if not area_name.is_empty():
			return area_name
	return "Current region"


func _update_session_content() -> void:
	if not is_instance_valid(_session_region_label) or not is_instance_valid(_session_roster):
		return
	_session_region_label.text = _session_region_name()
	var time_of_day := str(_colony_lan_details.get("time_of_day", "Daytime")).strip_edges()
	if time_of_day.is_empty():
		time_of_day = "Daytime"
	_session_time_label.text = "Time of day · %s" % time_of_day
	for child in _session_roster.get_children():
		_session_roster.remove_child(child)
		child.queue_free()
	var role := StringName(_colony_lan_details.get("role", &""))
	var players: Array = _colony_lan_details.get("players", [])
	if players.is_empty():
		var empty_text := "Playing solo"
		if role == &"host":
			empty_text = "Waiting for a guest"
		elif role == &"guest":
			empty_text = "Connected · roster is updating"
		_add_session_roster_message(empty_text)
	else:
		for index in players.size():
			var player: Dictionary = players[index] if players[index] is Dictionary else {}
			var player_name := str(player.get("name", "Player")).strip_edges()
			if player_name.is_empty():
				player_name = "Player"
			var badges: PackedStringArray = []
			if bool(player.get("host", false)):
				badges.append("Host")
			if bool(player.get("local", false)):
				badges.append("You")
			_add_session_roster_player(index, player_name, " · ".join(badges))
func _add_session_roster_message(message: String) -> void:
	var label := _new_label(_session_roster, "SessionPlayerMessage", 17)
	label.text = message
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.custom_minimum_size.y = 30.0
	label.accessibility_name = message


func _add_session_roster_player(index: int, player_name: String, badge_text: String) -> void:
	var row := HBoxContainer.new()
	row.name = "SessionPlayerRow%d" % index
	row.add_theme_constant_override("separation", 8)
	_session_roster.add_child(row)
	var name_label := _new_label(row, "PlayerName", 18)
	name_label.text = player_name
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.accessibility_name = player_name
	if badge_text.is_empty():
		return
	var badge := _new_label(row, "PlayerRole", 15)
	badge.text = badge_text
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	badge.add_theme_color_override("font_color", Color("#795c9f"))
	badge.accessibility_name = badge_text


func _show_colony_lan_access_dialog() -> void:
	if not LAN_ACCESS.enabled(self):
		return
	if not is_instance_valid(_colony_lan_access_dialog):
		var dialog_script := load(COLONY_LAN_ACCESS_DIALOG_PATH) as GDScript
		if dialog_script == null:
			push_error("Could not load session access settings.")
			return
		_colony_lan_access_dialog = dialog_script.new() as Control
		_colony_lan_access_dialog.name = "LanAccessDialog"
		add_child(_colony_lan_access_dialog)
		_colony_lan_access_dialog.connect(
			"close_lan_requested", lan_hosting_requested.emit.bind(false)
		)
		_colony_lan_access_dialog.connect("close_requested", _close_colony_lan_access_dialog)
	_colony_lan_access_dialog.call("present", _colony_lan_details)


func _on_lan_access_button_pressed() -> void:
	if not LAN_ACCESS.enabled(self):
		return
	if StringName(_colony_lan_details.get("role", &"")) == &"host":
		_show_colony_lan_access_dialog()
	else:
		lan_hosting_requested.emit(true)


func _close_colony_lan_access_dialog() -> void:
	if is_instance_valid(_colony_lan_access_dialog):
		_colony_lan_access_dialog.hide()
	call_deferred("restore_session_access_focus")


func restore_session_access_focus() -> void:
	if not is_inside_tree() or not is_visible_in_tree():
		return
	if is_instance_valid(_colony_lan_access_button) \
			and _colony_lan_access_button.is_inside_tree() and _colony_lan_access_button.is_visible_in_tree():
		_colony_lan_access_button.grab_focus()


func _build_settings_page() -> void:
	_settings_control = SETTINGS_SCENE.instantiate() as OptionsContent
	_settings_control.host = OptionsContent.Host.PAUSE
	_settings_control.compact = _mobile
	_settings_control.modal_host = self
	_settings_control.settings = get_node("/root/GameSettings") as SettingsStore
	_settings_control.returns_to_atlas = returns_to_atlas
	_settings_control.leave_requested.connect(quit_to_main_menu_requested.emit)
	_settings_control.toggle_touch_requested.connect(_forward_touch_toggle)
	_design_canvas.add_child(_settings_control)
	_settings_control.set_hud_state(_touch_enabled)


func _build_navigation() -> void:
	for label in ["Gear", "Map", "Journal", "Options"]:
		var index := _tab_buttons.size()
		var tab := _new_button(label + "TabButton", _design_canvas, label)
		tab.text = label
		tab.pressed.connect(select_page.bind(index))
		_design_canvas.move_child(tab, _background.get_index())
		_tab_buttons.append(tab)
	var session_tab := _new_button("SessionTabButton", _design_canvas, "Session")
	session_tab.text = ""
	session_tab.icon = STRAWBERRY_ICON
	session_tab.expand_icon = true
	session_tab.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	session_tab.tooltip_text = "Session"
	session_tab.accessibility_description = "Current region, players, and host session controls."
	session_tab.pressed.connect(select_page.bind(Page.SESSION))
	_design_canvas.move_child(session_tab, _background.get_index())
	_tab_buttons.append(session_tab)
	_resume_button = _new_button("ResumeButton", _design_canvas, "Resume game")
	_resume_button.text = "Resume"
	_resume_button.pressed.connect(_on_resume_pressed)
	_colony_lan_status_panel = PanelContainer.new()
	_colony_lan_status_panel.name = "ColonyLanJournalStatus"
	_colony_lan_status_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var lan_status_style := _highlight_style(Color("#fff0db"), Color("#d895a3"), 1, 8)
	lan_status_style.content_margin_left = 8.0
	lan_status_style.content_margin_top = 4.0
	lan_status_style.content_margin_right = 8.0
	lan_status_style.content_margin_bottom = 4.0
	_colony_lan_status_panel.add_theme_stylebox_override("panel", lan_status_style)
	_colony_lan_status_panel.hide()
	_set_accessibility_name(_colony_lan_status_panel, "Session access status")
	_session_overlay.add_child(_colony_lan_status_panel)
	var lan_status_row := HBoxContainer.new()
	lan_status_row.name = "Content"
	lan_status_row.add_theme_constant_override("separation", 8)
	_colony_lan_status_panel.add_child(lan_status_row)
	_colony_lan_status_label = _new_label(lan_status_row, "ColonyLanJournalStatusText", 16)
	_colony_lan_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_colony_lan_status_label.clip_text = true
	_colony_lan_status_label.add_theme_color_override("font_color", INK)
	_colony_lan_access_button = _new_button("LanAccessButton", lan_status_row, "Open to LAN")
	_colony_lan_access_button.text = "Open to LAN"
	_colony_lan_access_button.custom_minimum_size = Vector2(136.0, 32.0)
	_colony_lan_access_button.add_theme_font_size_override("font_size", 15)
	_colony_lan_access_button.hide()
	BUTTON_STYLE.apply(_colony_lan_access_button, BUTTON_STYLE.Role.ACTION)
	_colony_lan_access_button.pressed.connect(_on_lan_access_button_pressed)
	_session_change_region_button = _new_button("ChangeRegionButton", _session_overlay, "Change region")
	_session_change_region_button.text = "Change Region"
	_session_change_region_button.add_theme_font_size_override("font_size", 18)
	_session_change_region_button.pressed.connect(lan_change_region_requested.emit)
	BUTTON_STYLE.apply(_session_change_region_button, BUTTON_STYLE.Role.ACTION)

	var options_tab: Button = _tab_buttons[Page.OPTIONS]
	_settings_control.active_index_changed.connect(_wire_options_focus)
	_settings_control.set_outer_focus(options_tab)
	_wire_navigation()
	_connect_gear_focus_routes()


func _wire_navigation() -> void:
	if _tab_buttons.is_empty() or not is_instance_valid(_resume_button):
		return
	var navigation: Array[Button] = [_tab_buttons[Page.SESSION]]
	for page in Page.SESSION:
		navigation.append(_tab_buttons[page])
	if is_instance_valid(_colony_lan_access_button) and _colony_lan_access_button.is_visible_in_tree():
		navigation.append(_colony_lan_access_button)
	if is_instance_valid(_session_change_region_button) and _session_change_region_button.is_visible_in_tree():
		navigation.append(_session_change_region_button)
	if is_instance_valid(_loot_mode_button) and _loot_mode_button.is_visible_in_tree() and not _loot_mode_button.disabled:
		navigation.append(_loot_mode_button)
	navigation.append(_resume_button)
	for index in navigation.size():
		var button := navigation[index]
		var previous := navigation[posmod(index - 1, navigation.size())]
		var next := navigation[(index + 1) % navigation.size()]
		button.focus_neighbor_left = button.get_path_to(previous)
		button.focus_neighbor_right = button.get_path_to(next)
		button.focus_previous = button.get_path_to(previous)
		button.focus_next = button.get_path_to(next)
	var above_resume: Button = _loot_mode_button if _loot_mode_button.is_visible_in_tree() and not _loot_mode_button.disabled else (
		_session_change_region_button if _session_change_region_button.is_visible_in_tree() else _tab_buttons[Page.OPTIONS])
	_resume_button.focus_neighbor_top = _resume_button.get_path_to(above_resume)
	_wire_session_focus()
	_wire_level_map_focus()
	var journal_tab := _tab_buttons[Page.JOURNAL]
	journal_tab.focus_neighbor_bottom = NodePath()
	if _active_page == Page.JOURNAL and is_instance_valid(_field_notes) and _field_notes.has_method(&"wire_bookmarks"):
		_field_notes.call(&"wire_bookmarks",journal_tab,_tab_buttons[Page.OPTIONS],_resume_button)


func _wire_session_focus() -> void:
	if not is_instance_valid(_session_overlay):
		return
	var session_tab := _tab_buttons[Page.SESSION]
	var entry: Control = _colony_lan_access_button if _colony_lan_access_button.is_visible_in_tree() else _session_change_region_button
	if entry == null or not entry.is_visible_in_tree():
		entry = _loot_mode_button if _loot_mode_button.is_visible_in_tree() and not _loot_mode_button.disabled else _resume_button
		session_tab.focus_neighbor_bottom = session_tab.get_path_to(entry)
		entry.focus_neighbor_top = entry.get_path_to(session_tab)
		return
	session_tab.focus_neighbor_bottom = session_tab.get_path_to(entry)
	entry.focus_neighbor_top = entry.get_path_to(session_tab)
	if _loot_mode_button.is_visible_in_tree() and not _loot_mode_button.disabled:
		entry.focus_neighbor_bottom = entry.get_path_to(_loot_mode_button)
		_loot_mode_button.focus_neighbor_top = _loot_mode_button.get_path_to(entry)
		_loot_mode_button.focus_neighbor_bottom = _loot_mode_button.get_path_to(_resume_button)


func _wire_level_map_focus() -> void:
	if is_instance_valid(story_map):
		if _active_page == Page.MAP and story_map.has_method(&"wire_bookmarks"):
			story_map.call(&"wire_bookmarks", _tab_buttons[Page.MAP], _tab_buttons[Page.JOURNAL], _resume_button)
		return
	if _level_map == null:
		return
	var map_tab := _tab_buttons[Page.MAP]
	var entry := _level_map.get_entry_focus() if _active_page == Page.MAP and _level_map.visible else null
	map_tab.focus_neighbor_bottom = map_tab.get_path_to(entry) if entry != null else NodePath()
	map_tab.focus_next = map_tab.get_path_to(entry if entry != null else _tab_buttons[Page.JOURNAL])


func _wire_options_focus(active_tab: Button) -> void:
	var options_tab := _tab_buttons[Page.OPTIONS]
	options_tab.focus_neighbor_bottom = options_tab.get_path_to(active_tab)
	options_tab.focus_next = options_tab.get_path_to(active_tab)


func _new_overlay(overlay_name: String) -> Control:
	var overlay := Control.new()
	overlay.name = overlay_name
	overlay.position = Vector2.ZERO
	overlay.size = DESKTOP_SIZE
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_design_canvas.add_child(overlay)
	return overlay


func _new_label(parent: Control, label_name: String, font_size: int) -> Label:
	var label := Label.new()
	label.name = label_name
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_color", INK)
	label.add_theme_font_size_override("font_size", font_size)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	parent.add_child(label)
	return label


func _new_button(button_name: String, parent: Control, accessible_name: String) -> Button:
	var button := Button.new()
	button.name = button_name
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_set_accessibility_name(button, accessible_name)
	parent.add_child(button)
	return button


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if _map_flyleaf:
		var on_keys := _keyboard_pages
		if event is InputEventJoypadButton or event is InputEventScreenTouch:
			on_keys = false
		elif event is InputEventKey or (event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION):
			on_keys = true
		if on_keys != _keyboard_pages:
			_keyboard_pages = on_keys
			_shortcuts()
	# Match the title's local bindings. The east button belongs to
	# gameplay again when the book closes. Keep custom mappings intact.
	if event is InputEventJoypadButton and event.button_index in [JOY_BUTTON_A,JOY_BUTTON_B]:
		var action := &"ui_accept" if event.button_index == JOY_BUTTON_A else &"ui_cancel"
		if not event.is_action(action):
			var command := InputEventAction.new()
			command.action = action
			command.pressed = event.pressed
			get_viewport().set_input_as_handled()
			get_viewport().push_input(command, true)


func _highlight_style(fill: Color, border: Color, width: int, radius: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(width)
	style.set_corner_radius_all(radius)
	return style


func _set_accessibility_name(control: Control, accessible_name: String) -> void:
	for property in control.get_property_list():
		if StringName(property.get("name", "")) == &"accessibility_name":
			control.set("accessibility_name", accessible_name)
			return


func _layout_controls() -> void:
	if _design_canvas == null:
		return
	var design_size := MOBILE_SIZE if _mobile else DESKTOP_SIZE
	_design_canvas.size = design_size
	for overlay in [_gear_overlay, _journal_overlay, _session_overlay]:
		overlay.size = design_size
	if _mobile:
		_gear_preview.position = Vector2(516, 66)
		_gear_preview.size = Vector2(270, 195)
		_layout_label(_journal_heading_label, Rect2(137, 73, 310, 49), 29)
		_layout_label(_journal_area_label, Rect2(137, 126, 310, 29), 16)
		_layout_label(_pip_field_note_label, Rect2(505, 297, 326, 34), 19)
	else:
		_gear_preview.position = Vector2(665, 116)
		_gear_preview.size = Vector2(402, 325)
		_layout_label(_journal_heading_label, Rect2(224, 127, 369, 77), 42)
		_layout_label(_journal_area_label, Rect2(192, 258, 425, 46), 20)
		_layout_label(_pip_field_note_label, Rect2(654, 479, 431, 48), 27)
	var equipment_size := Vector2(105, 45) if _mobile else Vector2(124, 53)
	var equipment_origin := Vector2(489, 264) if _mobile else Vector2(671, 447)
	for index in _gear_buttons.size():
		var button := _gear_buttons[index]
		button.add_theme_font_size_override("font_size", 13 if _mobile else 15)
		button.add_theme_constant_override("icon_max_width", 30 if _mobile else 36)
		button.add_theme_constant_override("h_separation", 4)
		button.position = equipment_origin + Vector2(index * (equipment_size.x + 7.0), 0)
		button.size = equipment_size

	_layout_label(_inventory_title_label, Rect2(138, 62, 313, 49) if _mobile else Rect2(224, 130, 369, 65), 27 if _mobile else 42)
	_inventory_grid.position = Vector2(142, 112) if _mobile else Vector2(180, 226)
	_inventory_grid.size = Vector2(310, 178) if _mobile else Vector2(420, 250)
	var cell := _inventory_grid.size / Vector2(6.0, 4.0)
	for slot_index in _inventory_item_buttons.size():
		_inventory_item_buttons[slot_index].position = Vector2(slot_index % 6, slot_index / 6) * cell
		_inventory_item_buttons[slot_index].size = cell - Vector2(3, 3)
	_layout_label(_inventory_hint, Rect2(142, 291, 310, 28) if _mobile else Rect2(180, 477, 420, 29), 13 if _mobile else 16)
	var hotbar_button_width := 46.0 if _mobile else 64.0
	var hotbar_button_height := 43.0 if _mobile else 49.0
	var hotbar_gap := 4.0
	var hotbar_width := PlayerHotbar.SLOT_COUNT * hotbar_button_width + (PlayerHotbar.SLOT_COUNT - 1) * hotbar_gap
	var hotbar_start_x := _inventory_grid.position.x + (_inventory_grid.size.x - hotbar_width) * 0.5
	for slot in _hotbar_slot_buttons.size():
		var button := _hotbar_slot_buttons[slot]
		button.position = Vector2(hotbar_start_x + slot * (hotbar_button_width + hotbar_gap), 319 if _mobile else 510)
		button.size = Vector2(hotbar_button_width, hotbar_button_height)
	_clear_shortcut_button.position = Vector2(207, 364) if _mobile else Vector2(180, 564)
	_clear_shortcut_button.size = Vector2(180, 42) if _mobile else Vector2(190, 42)
	_clear_shortcut_button.add_theme_font_size_override("font_size", 14 if _mobile else 17)

	var tab_start := Vector2(137, 5) if _mobile else Vector2(272, 43)
	var tab_size := Vector2(132, 53) if _mobile else Vector2(148, 67)
	for index in Page.SESSION:
		var tab := _tab_buttons[index]
		tab.add_theme_font_size_override("font_size", 25 if _mobile else 29)
		tab.position = tab_start + Vector2((tab_size.x + (7 if _mobile else 6)) * index, 0)
		tab.size = tab_size
		tab.queue_redraw()
	var session_tab := _tab_buttons[Page.SESSION]
	session_tab.position = Vector2(82, 5) if _mobile else Vector2(208, 43)
	session_tab.size = Vector2(48, 53) if _mobile else Vector2(56, 67)
	session_tab.add_theme_constant_override("icon_max_width", 36 if _mobile else 44)
	session_tab.add_theme_constant_override("h_separation", 0)
	session_tab.queue_redraw()
	_layout_label(_session_region_heading, Rect2(143, 112, 313, 34) if _mobile else Rect2(174, 160, 430, 42), 19 if _mobile else 25)
	_layout_label(_session_region_label, Rect2(143, 153, 313, 72) if _mobile else Rect2(174, 207, 430, 112), 29 if _mobile else 42)
	_layout_label(_session_time_label, Rect2(143, 226, 313, 38) if _mobile else Rect2(174, 322, 430, 48), 16 if _mobile else 22)
	_session_roster_panel.position = Vector2(486, 77) if _mobile else Vector2(666, 143)
	_session_roster_panel.size = Vector2(374, 142) if _mobile else Vector2(433, 158)
	_session_change_region_button.add_theme_font_size_override("font_size", 15 if _mobile else 19)
	_session_change_region_button.position = Vector2(492, 335) if _mobile else Vector2(862, 416)
	_session_change_region_button.size = Vector2(218, 48) if _mobile else Vector2(237, 57)
	_loot_mode_button.position = Vector2(143, 266) if _mobile else Vector2(174, 388)
	_loot_mode_button.size = Vector2(190, 39) if _mobile else Vector2(240, 51)
	_loot_mode_button.add_theme_font_size_override("font_size", 15 if _mobile else 19)
	_resume_button.add_theme_font_size_override("font_size", 23 if _mobile else 28)
	_resume_button.position = Vector2(739, 345) if _mobile else Vector2(950, 610)
	_resume_button.size = Vector2(174, 65) if _mobile else Vector2(292, 83)
	BUTTON_STYLE.apply(_resume_button, BUTTON_STYLE.Role.RESUME, false,
		PICNIC_BUTTON_STYLE.FrameSize.SMALL if _mobile else PICNIC_BUTTON_STYLE.FrameSize.LARGE)
	_settings_control.size = design_size
	_layout_colony_lan_status()
	_update_hotbar_slot_buttons()
	_update_gear_details()


func _layout_colony_lan_status() -> void:
	if _colony_lan_status_panel == null or _colony_lan_status_label == null or _colony_lan_access_button == null:
		return
	var font_size := 12 if _mobile else 16
	var minimum_font_size := 9 if _mobile else 12
	var maximum_text_width := 250.0 if _mobile else 300.0
	var text_width := JOURNAL_FONT.get_string_size(
		_colony_lan_status_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size
	).x
	while text_width > maximum_text_width and font_size > minimum_font_size:
		font_size -= 1
		text_width = JOURNAL_FONT.get_string_size(
			_colony_lan_status_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size
		).x
	_colony_lan_status_label.add_theme_font_size_override("font_size", font_size)
	var bounds := Rect2(486, 246, 374, 58) if _mobile else Rect2(666, 339, 433, 61)
	_colony_lan_status_panel.position = bounds.position
	_colony_lan_status_panel.size = bounds.size
	_colony_lan_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_colony_lan_access_button.custom_minimum_size = Vector2(116.0 if _mobile else 144.0, 36.0)
	_colony_lan_access_button.add_theme_font_size_override("font_size", 12 if _mobile else 15)


func _layout_label(label: Label, bounds: Rect2, font_size: int) -> void:
	label.add_theme_font_size_override("font_size", font_size)
	label.position = bounds.position
	label.size = bounds.size


func _layout_gear_details() -> void:
	var center_x := _gear_preview.get_rect().get_center().x
	var title_width := 223.0 if _mobile else 360.0
	var body_width := 180.0 if _mobile else 360.0
	var top := 314.0 if _mobile else 508.0
	_layout_label(_gear_details_title, Rect2(center_x - title_width * 0.5, top, title_width, 28), 19 if _mobile else 27)
	_layout_label(_gear_details_body, Rect2(center_x - body_width * 0.5, top + (29 if _mobile else 38), body_width, 35), 14 if _mobile else 19)
	if _equip_button != null:
		_equip_button.position = Vector2(center_x - (63 if _mobile else 78), 370 if _mobile else 582)
		_equip_button.size = Vector2(126, 32) if _mobile else Vector2(156, 31)
		_equip_button.add_theme_font_size_override("font_size", 14 if _mobile else 17)


func _fit_canvas() -> void:
	if _design_canvas == null or _viewport == null:
		return
	var safe_bounds: Rect2 = SAFE_AREA_SCRIPT.view_bounds(_viewport)
	var design_size := MOBILE_SIZE if _mobile else DESKTOP_SIZE
	var fit_scale := minf(safe_bounds.size.x / design_size.x, safe_bounds.size.y / design_size.y)
	_design_canvas.scale = Vector2.ONE * fit_scale
	_design_canvas.position = safe_bounds.position + (safe_bounds.size - design_size * fit_scale) * 0.5
	_layout_controls()


func _update_artwork() -> void:
	_background.texture = OptionsContent.book_art(_mobile)
	_journal_art.texture = MOBILE_JOURNAL_ART if _mobile else DESKTOP_JOURNAL_ART


func _update_content() -> void:
	_update_page_visibility()
	_update_session_content()
	if _active_page == Page.JOURNAL:
		_update_journal_content()
	_update_gear_details()


func _update_page_visibility() -> void:
	_gear_overlay.visible = _active_page == Page.GEAR
	var custom_map := is_instance_valid(story_map)
	if custom_map:
		story_map.visible = _active_page == Page.MAP
	var unbound := _map_flyleaf != null and (_level_map == null or _level_map.get_map_geometry() == null)
	if _map_flyleaf != null:
		_map_flyleaf.visible = not custom_map and _active_page == Page.MAP and unbound
	if _level_map != null:
		_level_map.visible = not custom_map and _active_page == Page.MAP and not unbound
		_sync_level_map_interaction()
		_wire_level_map_focus()
	_journal_overlay.visible = _active_page == Page.JOURNAL
	_session_overlay.visible = _active_page == Page.SESSION
	for index in _tab_buttons.size():
		var selected := index == _active_page
		BUTTON_STYLE.apply(_tab_buttons[index], BUTTON_STYLE.Role.TAB, selected)
		_tab_buttons[index].accessibility_description = "Current page" if selected else ""
	_settings_control.visible = _active_page == Page.OPTIONS
	# Story only. These small book tabs identify the player's bindings.
	# They have no hit targets and never affect page order or focus.
	_shortcuts()


func _shortcuts() -> void:
	if _tab_buttons.size()<=Page.JOURNAL:
		return
	for page: int in [Page.MAP,Page.JOURNAL]:
		var tab := _tab_buttons[page]
		var key := tab.get_node_or_null("BookmarkKey") as Label
		var text := ""
		if _map_flyleaf!=null and not _mobile and _keyboard_pages:
			var action := &"open_map" if page==Page.MAP else &"open_journal"
			for binding in InputMap.action_get_events(action):
				if binding is InputEventKey and not binding.is_alt_pressed() and not binding.is_shift_pressed() \
						and not binding.is_ctrl_pressed() and not binding.is_meta_pressed():
					var glyph := OS.get_keycode_string(binding.keycode)
					if glyph.length()==1:
						text = glyph
						break
		if text.is_empty():
			if key:
				key.hide()
			continue
		if not key:
			key = Label.new()
			key.name = "BookmarkKey"
			key.mouse_filter = Control.MOUSE_FILTER_IGNORE
			key.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			key.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			key.focus_mode = Control.FOCUS_NONE
			key.add_theme_font_override("font",JOURNAL_FONT)
			key.add_theme_font_size_override("font_size",24)
			key.add_theme_color_override("font_color",Color("fff9dc"))
			var edge := StyleBoxFlat.new()
			edge.bg_color = INK
			edge.border_color = Color("ffdfb8")
			edge.set_border_width_all(2)
			edge.set_corner_radius_all(10)
			key.add_theme_stylebox_override("normal",edge)
			tab.add_child(key)
		key.text = text
		key.size = Vector2(43,34)
		key.position = Vector2((148-key.size.x)/2.0,-key.size.y+7.0)
		key.show()


func _update_journal_content() -> void:
	var area_name := LevelProgressProvider.EMPTY_AREA_NAME
	if _level_progress_provider != null:
		area_name = _level_progress_provider.get_area_name()
		if _level_progress_provider.has_method(&"read_field_notes"):
			_level_progress_provider.call(&"read_field_notes")
	elif _map_flyleaf and is_instance_valid(_field_notes):
		area_name = "This book belongs to"
	_journal_area_label.text = area_name


func _refresh_inventory() -> void:
	if _inventory_grid == null:
		return
	var stacks: Array[Dictionary] = []
	if _inventory != null:
		stacks = _inventory.get_stacks()
	for slot_index in _inventory_item_buttons.size():
		var button := _inventory_item_buttons[slot_index]
		button.display_item("", null, 0)
		button.tooltip_text = "Empty inventory slot %d" % (slot_index + 1)
		button.set_meta("item_id", &"")
		button.set_meta("stack_index", -1)
		button.disabled = true
		button.focus_mode = Control.FOCUS_NONE
		button.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_set_accessibility_name(button, "Empty inventory slot %d" % (slot_index + 1))
		button.set_selected_marker(false)
	if stacks.is_empty():
		_inventory_hint.text = "No supplies yet. Pick up items as you explore."
		_connect_gear_focus_routes()
		_update_hotbar_slot_buttons()
		return
	_update_inventory_guidance()
	for index in mini(stacks.size(), _inventory_item_buttons.size()):
		var stack: Dictionary = stacks[index]
		var item_id := StringName(stack.get("item_id", &""))
		var definition: ItemDefinition = _inventory.get_definition(item_id)
		var quantity := int(stack.get("count", 0))
		var title := definition.display_name if definition != null else String(item_id)
		var button := _inventory_item_buttons[index]
		button.disabled = false
		button.focus_mode = Control.FOCUS_ALL
		button.mouse_filter = Control.MOUSE_FILTER_STOP
		var icon := definition.icon if definition != null else null
		button.display_item(title, icon, quantity)
		button.tooltip_text = "%s · %d in this stack" % [title, quantity]
		_set_accessibility_name(button, "%s, stack %d, quantity %d" % [title, int(stack.get("stack_index", 0)) + 1, quantity])
		button.set_meta("item_id", item_id)
		button.set_meta("stack_index", int(stack.get("stack_index", 0)))
		button.set_meta("quantity", quantity)
		button.set_selected_marker(
			item_id == _selected_inventory_id
			and int(stack.get("stack_index", 0)) == _selected_inventory_stack_index
		)
	for index in _inventory_item_buttons.size():
		var button := _inventory_item_buttons[index]
		button.focus_neighbor_left = _focus_neighbor_for_slot(index, Vector2i.LEFT)
		button.focus_neighbor_right = _focus_neighbor_for_slot(index, Vector2i.RIGHT)
		button.focus_neighbor_top = _focus_neighbor_for_slot(index, Vector2i.UP)
		button.focus_neighbor_bottom = _focus_neighbor_for_slot(index, Vector2i.DOWN)
	_connect_gear_focus_routes()
	_update_hotbar_slot_buttons()
	if _restore_focus_item_id != &"":
		call_deferred("_restore_inventory_focus", _restore_focus_item_id)
		_restore_focus_item_id = &""


func _on_inventory_changed() -> void:
	var focus_owner := get_viewport().gui_get_focus_owner()
	if focus_owner != null and focus_owner.has_meta("item_id"):
		_restore_focus_item_id = StringName(focus_owner.get_meta("item_id"))
	if _inventory != null and not _selected_inventory_id.is_empty() \
			and _inventory.get_quantity(_selected_inventory_id) <= 0:
		_selected_inventory_id = &""
		_selected_inventory_stack_index = -1
		_assignment_pending = false
	_refresh_inventory()


func _on_hotbar_changed() -> void:
	if not is_inside_tree():
		return
	var restore_clear_focus := _clear_shortcut_button != null and _clear_shortcut_button.has_focus()
	_update_hotbar_slot_buttons()
	if restore_clear_focus and _clear_shortcut_button.disabled \
			and is_instance_valid(_hotbar_slot_buttons[_assignment_target_slot]) \
			and _hotbar_slot_buttons[_assignment_target_slot].is_inside_tree():
		_hotbar_slot_buttons[_assignment_target_slot].grab_focus()


func _on_hotbar_selected(_slot: int, _item: StringName) -> void:
	_update_hotbar_slot_buttons()


func _remember_inventory_focus(slot_index: int) -> void:
	if slot_index >= 0 and slot_index < _inventory_item_buttons.size():
		_restore_focus_item_id = StringName(_inventory_item_buttons[slot_index].get_meta("item_id", &""))


func _restore_inventory_focus(item_id: StringName) -> void:
	if not is_inside_tree() or not is_visible_in_tree():
		return
	for button in _inventory_item_buttons:
		if button.is_inside_tree() and button.is_visible_in_tree() and not button.disabled \
				and StringName(button.get_meta("item_id", &"")) == item_id:
			button.grab_focus()
			return
	if not _inventory_item_buttons.is_empty() and _inventory_item_buttons[0].is_inside_tree() \
			and _inventory_item_buttons[0].is_visible_in_tree() and not _inventory_item_buttons[0].disabled:
		_inventory_item_buttons[0].grab_focus()


func _select_inventory_slot(slot_index: int) -> void:
	if slot_index < 0 or slot_index >= _inventory_item_buttons.size():
		return
	var item_id := StringName(_inventory_item_buttons[slot_index].get_meta("item_id", &""))
	if item_id.is_empty():
		return
	_selected_inventory_id = item_id
	_selected_inventory_stack_index = int(_inventory_item_buttons[slot_index].get_meta("stack_index", 0))
	_assignment_pending = true
	var definition: ItemDefinition = _inventory.get_definition(item_id) if _inventory != null else null
	var item_name := definition.display_name if definition != null else String(item_id)
	var quantity := int(_inventory_item_buttons[slot_index].get_meta("quantity", 0))
	_inventory_hint.text = "%s ×%d · assign to shortcut %d." % [item_name, quantity, _assignment_target_slot + 1]
	for button in _inventory_item_buttons:
		button.set_selected_marker(
			button.get_meta("item_id", &"") == item_id
			and int(button.get_meta("stack_index", -1)) == _selected_inventory_stack_index
		)


func _focus_neighbor_for_slot(slot_index: int, direction: Vector2i) -> NodePath:
	var col := slot_index % 6
	var row := slot_index / 6
	var next_col := col + direction.x
	var next_row := row + direction.y
	while next_col >= 0 and next_col < 6 and next_row >= 0 and next_row < 4:
		var candidate := next_row * 6 + next_col
		if not _inventory_item_buttons[candidate].disabled:
			return _inventory_item_buttons[slot_index].get_path_to(_inventory_item_buttons[candidate])
		next_col += direction.x
		next_row += direction.y
	return _inventory_item_buttons[slot_index].get_path_to(_inventory_item_buttons[slot_index])


func _connect_gear_focus_routes() -> void:
	var gear_tab := _tab_buttons[Page.GEAR]
	var occupied_slots: Array[int] = []
	for index in _inventory_item_buttons.size():
		if not _inventory_item_buttons[index].disabled:
			occupied_slots.append(index)
	if occupied_slots.is_empty():
		gear_tab.focus_neighbor_bottom = gear_tab.get_path_to(_gear_buttons[0])
		_hotbar_slot_buttons[0].focus_neighbor_top = _hotbar_slot_buttons[0].get_path_to(gear_tab)
	else:
		var first := _inventory_item_buttons[occupied_slots[0]]
		var last := _inventory_item_buttons[occupied_slots.back()]
		var bottom_row := occupied_slots[-1] / 6
		for index in occupied_slots:
			var button := _inventory_item_buttons[index]
			if index / 6 == bottom_row:
				button.focus_neighbor_bottom = button.get_path_to(_hotbar_slot_buttons[0])
		gear_tab.focus_neighbor_bottom = gear_tab.get_path_to(first)
		first.focus_neighbor_top = first.get_path_to(gear_tab)
		_hotbar_slot_buttons[0].focus_neighbor_top = _hotbar_slot_buttons[0].get_path_to(last)

	var actions: Array[Button] = []
	actions.append_array(_hotbar_slot_buttons)
	actions.append_array(_gear_buttons)
	actions.append(_resume_button)
	for index in actions.size() - 1:
		var button := actions[index]
		button.focus_neighbor_left = button.get_path_to(actions[maxi(0, index - 1)])
		button.focus_neighbor_right = button.get_path_to(actions[index + 1])
	for button in _hotbar_slot_buttons:
		button.focus_neighbor_bottom = button.get_path_to(
			_gear_buttons[0] if _clear_shortcut_button.disabled else _clear_shortcut_button
		)
	_clear_shortcut_button.focus_neighbor_top = _clear_shortcut_button.get_path_to(
		_hotbar_slot_buttons[_assignment_target_slot]
	)
	_clear_shortcut_button.focus_neighbor_left = _clear_shortcut_button.get_path_to(_clear_shortcut_button)
	_clear_shortcut_button.focus_neighbor_right = _clear_shortcut_button.get_path_to(_clear_shortcut_button)
	_clear_shortcut_button.focus_neighbor_bottom = _clear_shortcut_button.get_path_to(_gear_buttons[0])
	for button in _gear_buttons:
		button.focus_neighbor_top = button.get_path_to(gear_tab)
		button.focus_neighbor_bottom = button.get_path_to(_equip_button if not _equip_button.disabled else _resume_button)
	_equip_button.focus_neighbor_top = _equip_button.get_path_to(_gear_buttons[_selected_gear])
	_equip_button.focus_neighbor_bottom = _equip_button.get_path_to(_resume_button)


func _choose_assignment_slot(slot: int) -> void:
	if slot < 0 or slot >= _hotbar_slot_buttons.size():
		return
	_assignment_target_slot = slot
	if _assignment_pending and _hotbar != null and _inventory != null and not _selected_inventory_id.is_empty():
		var definition := _inventory.get_definition(_selected_inventory_id)
		var title := definition.display_name if definition != null else String(_selected_inventory_id)
		if _hotbar.slots[slot] == _selected_inventory_id:
			_inventory_hint.text = "%s already in shortcut %d." % [title, slot + 1]
			_assignment_pending = false
		else:
			if _hotbar.assign(slot, _selected_inventory_id, _inventory):
				_inventory_hint.text = "Assigned %s to shortcut %d." % [title, slot + 1]
				_assignment_pending = false
	else:
		_inventory_hint.text = "Target shortcut %d · Clear removes its item." % (slot + 1)
	_update_hotbar_slot_buttons()


func _clear_assignment_target() -> void:
	if _hotbar == null or _assignment_target_slot < 0 or _assignment_target_slot >= _hotbar.slots.size():
		return
	var item_id := _hotbar.slots[_assignment_target_slot]
	if item_id.is_empty():
		return
	var restore_focus := _clear_shortcut_button.has_focus()
	_hotbar.clear(_assignment_target_slot)
	_inventory_hint.text = "Shortcut %d cleared · inventory kept." % (_assignment_target_slot + 1)
	_update_hotbar_slot_buttons()
	if restore_focus and is_inside_tree() and _hotbar_slot_buttons[_assignment_target_slot].is_inside_tree():
		_hotbar_slot_buttons[_assignment_target_slot].grab_focus()


func _update_inventory_guidance() -> void:
	if _selected_inventory_id.is_empty():
		_inventory_hint.text = "Select an item · choose shortcut."
		return
	var definition: ItemDefinition = _inventory.get_definition(_selected_inventory_id) if _inventory != null else null
	var title := definition.display_name if definition != null else String(_selected_inventory_id)
	_inventory_hint.text = "%s · %s shortcut %d." % [
		title,
		"assign to" if _assignment_pending else "target",
		_assignment_target_slot + 1,
	]


func _update_hotbar_slot_buttons() -> void:
	for slot in _hotbar_slot_buttons.size():
		var button := _hotbar_slot_buttons[slot]
		button.display_shortcut(_inventory, _hotbar, slot)
		button.set_assignment_target_marker(slot == _assignment_target_slot)
		button.tooltip_text = "%s. Assignment target%s. Choose an inventory item to assign. Use Clear shortcut to remove it." % [
			button.accessibility_name,
			" and active shortcut" if _hotbar != null and _hotbar.selected_slot == slot else "",
		]
	_update_clear_shortcut_button()
	_connect_gear_focus_routes()


func _update_clear_shortcut_button() -> void:
	if _clear_shortcut_button == null:
		return
	var slot_number := _assignment_target_slot + 1
	_clear_shortcut_button.text = "Clear shortcut %d" % slot_number
	_clear_shortcut_button.accessibility_name = "Clear shortcut %d" % slot_number
	var item_id := _hotbar.slots[_assignment_target_slot] if _hotbar != null else &""
	var definition := _inventory.get_definition(item_id) if _inventory != null and not item_id.is_empty() else null
	var item_name := definition.display_name if definition != null else "empty"
	_clear_shortcut_button.tooltip_text = "Clear shortcut %d containing %s. Inventory quantity stays unchanged." % [slot_number, item_name]
	_clear_shortcut_button.accessibility_description = "Removes %s from shortcut %d without changing inventory quantity." % [item_name, slot_number]
	_clear_shortcut_button.disabled = item_id.is_empty()


func _update_gear_details() -> void:
	for index in _gear_buttons.size():
		var selected := index == _selected_gear
		BUTTON_STYLE.apply(_gear_buttons[index], BUTTON_STYLE.Role.ACTION, selected)
		_gear_buttons[index].accessibility_description = "Selected preview" if selected else ""
	_gear_details_title.text = GEAR_TITLES[_selected_gear]
	var id: StringName = GEAR_IDS[_selected_gear]
	var owned := _equipment != null and _equipment.owns(id)
	var equipped := owned and _equipment.is_equipped(id)
	_gear_details_body.text = GEAR_DESCRIPTIONS[_selected_gear] + (" · Equipped" if equipped else (" · Owned" if owned else " · Preview"))
	if _equip_button != null:
		_equip_button.text = "Unequip" if equipped else ("Equip" if owned else "Not owned")
		_equip_button.disabled = not owned
		_equip_button.accessibility_name = "%s %s" % [_equip_button.text, GEAR_TITLES[_selected_gear]]
		if _resume_button != null and _clear_shortcut_button != null:
			_connect_gear_focus_routes()
	_layout_gear_details()
	if _gear_preview != null and _gear_preview.has_method("set_selected_item"):
		_gear_preview.call("set_selected_item", _selected_gear, _show_glide_preview)


func _toggle_equipment() -> void:
	if _equipment == null:
		return
	var id: StringName = GEAR_IDS[_selected_gear]
	_equipment.set_equipped(id, not _equipment.is_equipped(id))


func _select_gear(index: int) -> void:
	_selected_gear = clampi(index, 0, 2)
	_show_glide_preview = _selected_gear == 0
	_update_gear_details()


func focus_active_page() -> void:
	if not is_inside_tree() or not is_visible_in_tree():
		return
	if _active_page >= 0 and _active_page < _tab_buttons.size():
		var tab := _tab_buttons[_active_page]
		if is_instance_valid(tab) and tab.is_inside_tree() and tab.is_visible_in_tree():
			tab.grab_focus()


func _on_resume_pressed() -> void:
	resume_requested.emit()


func _forward_touch_toggle() -> void:
	toggle_touch_requested.emit()
