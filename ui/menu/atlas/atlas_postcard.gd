extends Control

const LAN_ACCESS := preload("res://ui/menu/lan_ui_access.gd")

signal launch_requested
signal character_picker_requested
signal join_requested
signal continue_guest_requested

class StitchOverlay extends Control:
	const STITCH_COLOR := Color("#F7CCB1")

	func _draw() -> void:
		for x in range(24, int(size.x) - 24, 15):
			draw_line(Vector2(x, 7), Vector2(x + 6, 7), STITCH_COLOR, 1.5, true)
			draw_line(Vector2(x, size.y - 7), Vector2(x + 6, size.y - 7), STITCH_COLOR, 1.5, true)
		for y in range(24, int(size.y) - 24, 15):
			draw_line(Vector2(7, y), Vector2(7, y + 6), STITCH_COLOR, 1.5, true)
			draw_line(Vector2(size.x - 7, y), Vector2(size.x - 7, y + 6), STITCH_COLOR, 1.5, true)


const AtlasCatalog := preload("res://ui/menu/atlas/atlas_catalog.gd")
const TitleControls := preload("res://ui/menu/title/title_controls.gd")
const Bedside := preload("res://features/hollow/morning/bedside_postcard.gd")
const PicnicButtonStyle := preload("res://ui/menu/picnic_button_style.gd")
const CharacterPicker := preload("res://ui/menu/atlas/atlas_character_picker.gd")
const Wardrobe := preload("res://features/runner/appearance/runner_appearance.gd")
const Thumbnail := preload("res://ui/menu/character/chibi_thumbnail.gd")
const CARD_FONT := preload("res://ui/menu/berry_journal_font.tres")

@onready var _hero_art: TextureRect = $HeroFrame/HeroArt
@onready var _title_label: Label = $TitleLabel
@onready var _lead_in_label: RichTextLabel = $LeadInLabel
@onready var _description_label: Label = $DescriptionLabel
@onready var _launch_button: TextureButton = $LaunchButton
@onready var _launch_label: Label = $LaunchButton/LaunchLabel
@onready var _focus_berry: TextureRect = $LaunchButton/FocusBerry
@onready var _character_button: Button = $CharacterPortrait
@onready var _character_art: TextureRect = $CharacterPortrait/Face
var _launch_hovered := false
var _highlight_scale := TitleControls.FOCUS_SCALE
var _launch_error_label: Label
var _transfer_countdown_label: Label
var _join_button: Button
var _join_connection_state: StringName = &"disconnected"
var _join_connection_reason: StringName = &""
var _has_guest_session := false
var _region_transfer_mode := false

var _record: Dictionary = {}
var _current_destination: StringName = &""
var _availability_text := ""
var _lead_in_text := ""
var _launch_is_available := false
var _lan_is_supported := false
var _launch_scene := ""
var _side_layout_geometry: Dictionary = {}
var _bottom_layout_active := false
var _portrait_label := ""
var story_portraits := false

var current_destination: StringName:
	get:
		return _current_destination

var availability_label: String:
	get:
		return _availability_text

var lead_in_text: String:
	get:
		return _lead_in_text

var launch_available: bool:
	get:
		return _launch_is_available


func _ready() -> void:
	if OS.has_feature("mobile") or OS.get_cmdline_user_args().has(TitleControls.MOBILE_LAYOUT_ARGUMENT):
		_highlight_scale = TitleControls.MOBILE_FOCUS_SCALE
	_launch_button.resized.connect(_center_launch_pivot)
	_center_launch_pivot()
	_launch_button.ignore_texture_size = true
	_launch_button.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	PicnicButtonStyle.attach(_launch_button, PicnicButtonStyle.FrameSize.MEDIUM)
	_launch_button.pressed.connect(_on_launch_pressed)
	_launch_button.focus_entered.connect(_update_launch_highlight)
	_launch_button.focus_exited.connect(_update_launch_highlight)
	_launch_button.mouse_entered.connect(_set_launch_hovered.bind(true))
	_launch_button.mouse_exited.connect(_set_launch_hovered.bind(false))
	_add_stitch_overlay()
	_add_launch_error_label()
	# On a return from the journal the card can be ready before SaveHub
	# commits the clock for this scene change. Read once after that save.
	get_tree().scene_changed.connect(_after_return,CONNECT_ONE_SHOT)
	_add_transfer_countdown_label()
	_add_join_button()
	var ink := Color("#95506c")
	_character_button.add_theme_stylebox_override("normal", CharacterPicker.style(Color("#f8ddbe"), ink, 38, 2))
	_character_button.add_theme_stylebox_override("disabled", CharacterPicker.style(Color("#f8ddbe"), ink, 38, 2))
	_character_button.add_theme_stylebox_override("hover", CharacterPicker.style(Color("#fff4ce"), ink, 38, 3))
	_character_button.add_theme_stylebox_override("pressed", CharacterPicker.style(Color("#f4c9b7"), ink, 38, 3))
	_character_button.add_theme_stylebox_override("focus", CharacterPicker.style(Color.TRANSPARENT, Color("#fff2a9"), 38, 4))
	_add_character_edit_badge()
	var clipping := ShaderMaterial.new()
	clipping.shader = preload("res://ui/menu/atlas/atlas_portrait_mask.gdshader")
	_character_art.material = clipping
	_character_button.pressed.connect(character_picker_requested.emit)
	refresh_character_portrait()
	_capture_side_layout()


func _capture_side_layout() -> void:
	for control_path in [
		"CardRim", "Paper", "PaperTexture", "HeroFrame", "TitleLabel", "LeadInLabel",
		"StoryDivider", "StoryDivider/CenterDiamond", "DescriptionLabel", "CharacterPortrait",
		"LaunchButton", "LaunchErrorLabel", "JoinByIPButton",
	]:
		var control := get_node_or_null(control_path) as Control
		if control == null:
			continue
		_side_layout_geometry[control_path] = {
			"anchors": PackedFloat32Array([
				control.anchor_left, control.anchor_top, control.anchor_right, control.anchor_bottom,
			]),
			"offsets": PackedFloat32Array([
				control.offset_left, control.offset_top, control.offset_right, control.offset_bottom,
			]),
		"pivot_offset": control.pivot_offset,
		"minimum_size": control.custom_minimum_size,
		}


func set_bottom_layout(bottom: bool, card_size: Vector2 = Vector2.ZERO) -> void:
	if bottom:
		_bottom_layout_active = true
		custom_minimum_size = Vector2.ZERO
		if card_size.x > 0.0 and card_size.y > 0.0:
			size = card_size
		_layout_horizontal_card()
		return
	if not _bottom_layout_active:
		return
	_bottom_layout_active = false
	custom_minimum_size = Vector2(330.0, 720.0)
	for control_path in _side_layout_geometry:
		var control := get_node_or_null(control_path) as Control
		if control == null:
			continue
		var geometry: Dictionary = _side_layout_geometry[control_path]
		var anchors: PackedFloat32Array = geometry["anchors"]
		var offsets: PackedFloat32Array = geometry["offsets"]
		control.anchor_left = anchors[0]
		control.anchor_top = anchors[1]
		control.anchor_right = anchors[2]
		control.anchor_bottom = anchors[3]
		control.offset_left = offsets[0]
		control.offset_top = offsets[1]
		control.offset_right = offsets[2]
		control.offset_bottom = offsets[3]
		control.pivot_offset = geometry["pivot_offset"]
		control.custom_minimum_size = geometry["minimum_size"]
	_title_label.remove_theme_font_size_override("font_size")
	_lead_in_label.remove_theme_font_size_override("normal_font_size")
	_lead_in_label.remove_theme_font_size_override("italics_font_size")
	_description_label.remove_theme_font_size_override("font_size")
	_layout_launch_error_label()


func _layout_horizontal_card() -> void:
	var card_size := size
	_set_card_rect($CardRim, Vector2.ZERO, card_size)
	_set_card_rect($Paper, Vector2(10.0, 10.0), card_size - Vector2(20.0, 20.0))
	_set_card_rect($PaperTexture, Vector2(18.0, 18.0), card_size - Vector2(36.0, 36.0))

	var action_column_width := 198.0
	var text_left := 274.0
	var text_right := card_size.x - action_column_width - 22.0
	var text_width := maxf(120.0, text_right - text_left)
	_set_card_rect($HeroFrame, Vector2(24.0, 27.0), Vector2(228.0, card_size.y - 54.0))
	($HeroFrame as Control).pivot_offset = ($HeroFrame as Control).size * 0.5
	_set_card_rect(_title_label, Vector2(text_left, 15.0), Vector2(text_width, 56.0))
	_set_card_rect(_lead_in_label, Vector2(text_left, 72.0), Vector2(text_width, 59.0))
	_set_card_rect($StoryDivider, Vector2(text_left + 4.0, 137.0), Vector2(maxf(80.0, text_width - 8.0), 2.0))
	_set_card_rect($StoryDivider/CenterDiamond, Vector2(text_width * 0.5 - 3.5, -2.5), Vector2(7.0, 7.0))
	_set_card_rect(_description_label, Vector2(text_left, 150.0), Vector2(text_width, 69.0))
	_set_card_rect(_character_button, Vector2(card_size.x - 90.0, 25.0), Vector2(64.0, 64.0))
	_set_card_rect(_join_button, Vector2(card_size.x - 178.0, card_size.y - 153.0), Vector2(156.0, 44.0))
	_set_card_rect(_launch_button, Vector2(card_size.x - 196.0, card_size.y - 99.0), Vector2(176.0, 78.0))
	_title_label.add_theme_font_size_override("font_size", 24)
	_lead_in_label.add_theme_font_size_override("normal_font_size", 16)
	_lead_in_label.add_theme_font_size_override("italics_font_size", 16)
	_description_label.add_theme_font_size_override("font_size", 14)
	_layout_launch_error_label()


func _set_card_rect(control: Control, rect_position: Vector2, rect_size: Vector2) -> void:
	control.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	control.position = rect_position
	control.size = rect_size


func refresh_character_portrait() -> void:
	var presets: Dictionary = Wardrobe.load_catalog().get("presets", {})
	var id := Wardrobe.selected_preset()
	var saved := Wardrobe.saved_character(id)
	var base: String = saved.get("base", id if presets.has(id) else "chibi")
	var label: String = saved.get("name", presets.get(base, {}).get("label", "Chibi"))
	_character_art.texture = CharacterPicker.portrait(base)
	if not saved.is_empty():
		Thumbnail.load_into(_character_art, saved, true)
	else:
		_character_art.remove_meta(Thumbnail.REQUEST)
	_portrait_label = label
	_refresh_bedside()


func _after_return() -> void:
	if is_inside_tree() and _current_destination == &"intro" and not _launch_button.disabled \
			and not _launch_error_label.visible:
		_refresh_bedside()


# Keep the single launch button and the ordinary load path. Recheck on a
# destination, owner or launch-state change, never on focus, hover or draw.
func _refresh_bedside() -> void:
	var intro: bool = _current_destination == &"intro" and _launch_scene == Bedside.INTRO \
		and _record.get("solo") == true and not _record.has("world")
	# The selected portrait owns a home, while this preview tells Chibi’s story.
	# Also refresh when the player changes pins without changing portraits.
	story_portraits = intro and ProjectSettings.get_setting("hollow/story_preview", false) == true \
		and not _region_transfer_mode and not _has_guest_session and _join_connection_state == &"disconnected"
	_character_button.accessibility_name = ("%s, choose a portrait" if story_portraits else "%s, choose a Chibi") % _portrait_label
	_character_button.accessibility_description = "Choose a portrait and its adventure." if story_portraits else "Choose a different Chibi to play as."
	_character_button.tooltip_text = "Choose a portrait and its adventure" if story_portraits else "Choose a Chibi"
	var normal: bool = intro and _launch_is_available and not _launch_button.disabled and not _launch_error_label.visible
	var returning: bool = normal and not _region_transfer_mode and not _has_guest_session \
		and _join_connection_state == &"disconnected" and Bedside.available(self)
	var curtain := get_node_or_null("HeroFrame/KnottedCurtain") as Control
	if curtain:
		curtain.visible = returning
	# Preserve the 22 px text and the hit area. A little breathing room
	# before the focus berry on the narrower horizontal postcard.
	_focus_berry.set_anchor(SIDE_LEFT,0.83 if returning else 0.79,true)
	_focus_berry.set_anchor(SIDE_RIGHT,0.96 if returning else 0.92,true)
	if not intro:
		return
	_description_label.text = "Return to your cottage in Strawberry Hollow." if returning else str(_record.get("description",""))
	if not normal:
		return
	_launch_label.text = "Continue" if returning else _launch_action_label()
	_launch_button.accessibility_name = "%s %s" % [_launch_label.text, _title_label.text]
	_launch_button.accessibility_description = _description_label.text if returning else _launch_action_description(_title_label.text)
	_launch_button.tooltip_text = _launch_button.accessibility_description


func present(record: Dictionary) -> void:
	if record.is_empty():
		push_warning("Cannot present an empty atlas destination record.")
		return

	_record = record
	_current_destination = StringName(record.get("id", ""))
	var title := str(record.get("title", ""))
	_title_label.text = title
	_lead_in_text = str(record.get("tagline", ""))
	_lead_in_label.text = "[i]%s[/i]" % _lead_in_text if not _lead_in_text.is_empty() else ""
	_description_label.text = str(record.get("description", ""))
	var sticker_path := str(record.get("sticker", ""))
	_hero_art.texture = load(sticker_path) as Texture2D if not sticker_path.is_empty() else null

	_launch_scene = str(AtlasCatalog.launch_scene(record))
	_lan_is_supported = AtlasCatalog.supports_lan(record)
	var has_launch_target := AtlasCatalog.can_launch(record)
	var solo_only := _region_transfer_mode and has_launch_target and not _lan_is_supported
	_launch_is_available = has_launch_target and not solo_only
	_launch_error_label.hide()
	_transfer_countdown_label.hide()
	var unavailable_text := "Solo only" if solo_only else "Coming soon"
	_availability_text = "Available" if _launch_is_available else unavailable_text
	_launch_button.disabled = not _launch_is_available
	_launch_button.focus_mode = Control.FOCUS_ALL if _launch_is_available else Control.FOCUS_NONE
	_launch_label.text = _launch_action_label() if _launch_is_available else unavailable_text
	_launch_button.accessibility_name = "%s %s" % [_launch_label.text, title]
	_launch_button.accessibility_description = _launch_action_description(title) if _launch_is_available else "%s: %s." % [title, unavailable_text.to_lower()]
	_launch_button.tooltip_text = _launch_button.accessibility_description
	_launch_label.add_theme_color_override("font_color", Color("#642044") if _launch_is_available else PicnicButtonStyle.DISABLED_LABEL_COLOR)
	_join_button.visible = not _region_transfer_mode and _launch_is_available and _lan_is_supported \
		and LAN_ACCESS.enabled(self)
	_update_join_button()
	_update_launch_highlight()
	_layout_launch_error_label()
	_refresh_bedside()


func set_join_connection_state(state: StringName, reason: StringName = &"", has_guest_session: bool = false) -> void:
	_join_connection_state = state
	_join_connection_reason = reason
	_has_guest_session = has_guest_session
	_update_join_button()
	_refresh_bedside()


func set_region_transfer_mode(active: bool) -> void:
	_region_transfer_mode = active
	_character_button.visible = not active
	_update_join_button()
	if _launch_is_available and not _launch_error_label.visible:
		_launch_label.text = _launch_action_label()
		_launch_button.accessibility_name = "%s %s" % [_launch_label.text, _title_label.text]
		_launch_button.accessibility_description = _launch_action_description(_title_label.text)
		_launch_button.tooltip_text = _launch_button.accessibility_description
	_refresh_bedside()


func set_launch_pending(pending: bool) -> void:
	if not _launch_is_available:
		return
	_transfer_countdown_label.hide()
	if pending:
		_launch_error_label.hide()
		_launch_button.disabled = true
		_update_launch_highlight()
		_launch_label.text = "Loading…"
		_launch_label.add_theme_color_override("font_color", PicnicButtonStyle.DISABLED_LABEL_COLOR)
		_launch_button.accessibility_name = "Loading %s" % _title_label.text
		_launch_button.accessibility_description = "Loading %s." % _title_label.text
		_launch_button.tooltip_text = _launch_button.accessibility_description
		# Keep the selected postcard while it loads. Refresh on retry or selection.
		return
	_launch_button.disabled = false
	_update_launch_highlight()
	_launch_label.text = "Retry" if _launch_error_label.visible else _launch_action_label()
	_launch_label.add_theme_color_override("font_color", Color("#642044"))
	_launch_button.accessibility_name = "%s %s" % [_launch_label.text, _title_label.text]
	_launch_button.accessibility_description = (
		"%s Activate to try again." % _launch_error_label.text
		if _launch_error_label.visible
		else _launch_action_description(_title_label.text)
	)
	_launch_button.tooltip_text = _launch_button.accessibility_description
	_refresh_bedside()


func show_launch_error(message: String) -> void:
	if not _launch_is_available:
		return
	_transfer_countdown_label.hide()
	_launch_error_label.text = message
	_launch_error_label.show()
	_launch_button.disabled = false
	_update_launch_highlight()
	_launch_label.text = "Retry"
	_launch_label.add_theme_color_override("font_color", Color("#642044"))
	_launch_button.accessibility_name = "Retry %s" % _title_label.text
	_launch_button.accessibility_description = "%s Activate to try again." % message
	_launch_button.tooltip_text = _launch_button.accessibility_description
	_layout_launch_error_label()
	_refresh_bedside()


func show_region_transfer_countdown(seconds: int) -> void:
	if not _region_transfer_mode or seconds <= 0:
		return
	_launch_label.text = _launch_action_label()
	_transfer_countdown_label.text = "Waiting for your friend · %ds" % seconds
	_transfer_countdown_label.accessibility_description = "%d seconds for your friend to follow or disconnect." % seconds
	_transfer_countdown_label.show()


func _add_transfer_countdown_label() -> void:
	_transfer_countdown_label = Label.new()
	_transfer_countdown_label.name = "RegionTransferCountdown"
	_transfer_countdown_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_transfer_countdown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_transfer_countdown_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_transfer_countdown_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_transfer_countdown_label.add_theme_font_override("font", CARD_FONT)
	_transfer_countdown_label.add_theme_font_size_override("font_size", 16)
	_transfer_countdown_label.add_theme_color_override("font_color", Color("#642044"))
	_transfer_countdown_label.hide()
	add_child(_transfer_countdown_label)


func _add_launch_error_label() -> void:
	_launch_error_label = Label.new()
	_launch_error_label.name = "LaunchErrorLabel"
	_launch_error_label.position = Vector2(27.0, 520.0)
	_launch_error_label.size = Vector2(276.0, 58.0)
	_launch_error_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_launch_error_label.focus_mode = Control.FOCUS_NONE
	_launch_error_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_launch_error_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_launch_error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_launch_error_label.add_theme_font_override("font", CARD_FONT)
	_launch_error_label.add_theme_font_size_override("font_size", 14)
	_launch_error_label.add_theme_color_override("font_color", PaperStatusCard.status_color(true))
	_launch_error_label.hide()
	add_child(_launch_error_label)


func _add_join_button() -> void:
	_join_button = Button.new()
	_join_button.name = "JoinByIPButton"
	_join_button.text = "Join by IP"
	_join_button.position = Vector2(160.0, 554.0)
	_join_button.size = Vector2(148.0, 44.0)
	_join_button.focus_mode = Control.FOCUS_ALL
	_join_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_join_button.accessibility_name = "Join by IP"
	_join_button.accessibility_description = "Connect to a friend using their local IP address. You will join their current region."
	_join_button.tooltip_text = _join_button.accessibility_description
	_join_button.add_theme_font_override("font", CARD_FONT)
	_join_button.add_theme_font_size_override("font_size", 16)
	_join_button.add_theme_color_override("font_color", Color("#765466"))
	_join_button.add_theme_color_override("font_hover_color", Color("#642044"))
	_join_button.add_theme_color_override("font_pressed_color", Color("#642044"))
	_join_button.add_theme_stylebox_override("normal", CharacterPicker.style(Color("#faf0e6"), Color("#cfb5bc"), 16, 1))
	_join_button.add_theme_stylebox_override("hover", CharacterPicker.style(Color("#fff4df"), Color("#a25b71"), 18, 3))
	_join_button.add_theme_stylebox_override("pressed", CharacterPicker.style(Color("#f0c7b9"), Color("#8e4161"), 18, 3))
	_join_button.add_theme_stylebox_override("focus", CharacterPicker.style(Color("#fff4df"), Color("#d58a3e"), 18, 4))
	_join_button.add_theme_stylebox_override("disabled", CharacterPicker.style(Color("#eaded4"), Color("#d4c4bd"), 16, 1))
	_join_button.pressed.connect(_on_join_pressed)
	_join_button.hide()
	add_child(_join_button)


func _add_character_edit_badge() -> void:
	var badge := Panel.new()
	badge.name = "EditAffordance"
	badge.anchor_left = 1.0
	badge.anchor_top = 1.0
	badge.anchor_right = 1.0
	badge.anchor_bottom = 1.0
	badge.offset_left = -23.0
	badge.offset_top = -23.0
	badge.offset_right = -2.0
	badge.offset_bottom = -2.0
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_theme_stylebox_override("panel", CharacterPicker.style(Color("#fff4df"), Color("#95506c"), 10, 1))
	_character_button.add_child(badge)

	var icon := TextureRect.new()
	icon.name = "EditIcon"
	icon.texture = preload("res://ui/menu/art/atlas/edit-crayon.svg")
	icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	icon.offset_left = 3.0
	icon.offset_top = 3.0
	icon.offset_right = -3.0
	icon.offset_bottom = -3.0
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_child(icon)


func _update_join_button() -> void:
	if not is_instance_valid(_join_button):
		return
	_join_button.visible = not _region_transfer_mode and _launch_is_available and _lan_is_supported \
		and LAN_ACCESS.enabled(self)
	var description := "Connect to a friend using their local IP address. You will join their current region."
	var busy := _join_connection_state in [&"connecting", &"authenticating", &"synchronizing", &"reconnecting"]
	if _has_guest_session and _join_connection_state == &"connected":
		_join_button.text = "Continue"
		description = "Return to your connected region session."
	elif _join_connection_state == &"connecting":
		_join_button.text = "Connecting…"
		description = "Connecting to the host."
	elif _join_connection_state == &"authenticating":
		_join_button.text = "Checking host…"
		description = "Checking the host's current region."
	elif _join_connection_state == &"synchronizing":
		_join_button.text = "Syncing region…"
		description = "Syncing the host's current region."
	elif _join_connection_state == &"reconnecting":
		_join_button.text = "Reconnecting…"
		description = "The connection was interrupted. Reconnecting to the host."
	elif _join_connection_state == &"failed":
		_join_button.text = "Try Join by IP"
		description = _join_failure_description(_join_connection_reason)
	elif _has_guest_session and _join_connection_state == &"disconnected":
		_join_button.text = "Reconnect by IP"
		description = "Disconnected from the host. Enter its local IP address to reconnect."
	else:
		_join_button.text = "Join by IP"
	_join_button.disabled = not _join_button.visible or busy \
		or (_join_connection_state == &"connected" and not _has_guest_session)
	_join_button.accessibility_description = description
	_join_button.tooltip_text = description
	_join_button.accessibility_name = _join_button.text


func _launch_action_label() -> String:
	return "Travel" if _region_transfer_mode else "Play"


func _launch_action_description(destination_name: String) -> String:
	return "Travel to %s." % destination_name if _region_transfer_mode else "Launch %s." % destination_name


func _join_failure_description(reason: StringName) -> String:
	match reason:
		&"invalid_address":
			return "Enter a valid IPv4 address."
		&"host_unavailable", &"timeout":
			return "Could not reach the host. Check the IP and local network."
		&"host_private":
			return "The host's region is Private. Ask them to allow guest joins before connecting."
		&"valley_full":
			return "The host's region already has a guest. Wait until they leave, then try again."
		&"authentication_failed":
			return "The host could not verify the connection."
		&"host_closed":
			return "The host closed the session. You can enter its IP to reconnect."
		&"version_mismatch":
			return "Your game version does not match the host."
		&"snapshot_invalid":
			return "The host's region snapshot is not compatible with this game version."
	return "The connection failed. Check the address and try again."


func _layout_launch_error_label() -> void:
	if not is_instance_valid(_launch_error_label):
		return
	var feedback_rect := Rect2(27.0, 512.0, 276.0, 34.0)
	var font_size := 12
	if _bottom_layout_active:
		var text_left := 274.0
		var text_right := size.x - 198.0 - 22.0
		feedback_rect = Rect2(text_left, size.y - 62.0, maxf(120.0, text_right - text_left), 44.0)
		font_size = 14
	for label: Label in [_launch_error_label, _transfer_countdown_label]:
		_set_card_rect(label, feedback_rect.position, feedback_rect.size)
	_launch_error_label.add_theme_font_size_override("font_size", font_size)


func _add_stitch_overlay() -> void:
	var stitches := StitchOverlay.new()
	stitches.name = "StitchOverlay"
	stitches.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stitches.focus_mode = Control.FOCUS_NONE
	stitches.z_index = 10
	add_child(stitches)
	stitches.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _set_launch_hovered(hovered: bool) -> void:
	_launch_hovered = hovered
	_update_launch_highlight()


func _center_launch_pivot() -> void:
	_launch_button.pivot_offset = _launch_button.size * 0.5


func _update_launch_highlight() -> void:
	var highlighted := not _launch_button.disabled and (_launch_hovered or _launch_button.has_focus())
	_launch_button.scale = _highlight_scale if highlighted else Vector2.ONE
	_focus_berry.visible = highlighted


func _on_launch_pressed() -> void:
	if not _launch_is_available:
		return
	launch_requested.emit()


func _on_join_pressed() -> void:
	if _join_button.disabled or not _join_button.visible:
		return
	if _has_guest_session and _join_connection_state == &"connected":
		continue_guest_requested.emit()
	else:
		join_requested.emit()
