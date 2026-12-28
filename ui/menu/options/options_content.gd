extends Control
class_name OptionsContent
## Shared settings pages for the Title book, pause journal, and gallery.

signal leave_requested
signal toggle_touch_requested
signal active_index_changed(active_tab: Button)

enum Host { TITLE, PAUSE }
enum Section { AUDIO, CAMERA, CONTROLS, GRAPHICS, DEVELOPER }

const MENU_THEME: Theme = preload("res://ui/menu/berry_journal_theme.tres")
const BUTTON_STYLE := preload("res://ui/menu/journal/journal_button_style.gd")
const PICNIC_BUTTON_STYLE := preload("res://ui/menu/picnic_button_style.gd")
const SettingsStore := preload("res://settings/game_settings.gd")
const ControllerSetup := preload("res://settings/controller_setup.gd")
const ControllerSetupDialog := preload("res://ui/menu/options/controller_setup_dialog.gd")
const TouchSetupEditor := preload("res://ui/menu/options/touch_setup_editor.gd")
const THUMB: Texture2D = preload("res://ui/menu/art/mobile_options/slider_thumb.png")
const PREVIEW_SOUND := preload("res://assets/audio/SFX_Jump.wav")
const DESKTOP_BOOK := preload("res://ui/menu/art/pause_journal/desktop_book.png")
const COMPACT_BOOK := preload("res://ui/menu/art/pause_journal/mobile_book.png")
const DESKTOP_SIZE := Vector2(1280, 720)
const COMPACT_SIZE := Vector2(923, 426)
const SECTION_NAMES: Array[String] = ["Audio", "Camera", "Controls", "Graphics"]
const DESKTOP_BINDINGS := [
	["Move", "WASD / Arrow Keys  ·  Left Stick"],
	["Look", "Mouse  ·  Right Stick"],
	["Sprint", "Hold Shift  ·  Hold Left Stick Click"],
	["Grip", "Hold Left Shift  ·  Hold Right Trigger"],
	["Jump", "Space  ·  Gamepad South"],
	["Slide / Roll", "C or Left Ctrl  ·  Gamepad East"],
	["Pick Up", "E  ·  Gamepad West"],
	["Map", "M  ·  D-pad Up"],
	["Journal", "J  ·  D-pad Down"],
	["Inventory", "I  ·  Gamepad North"],
	["Pause", "Escape  ·  Gamepad Start"],
]
const TOUCH_BINDINGS := [
	["Move", "Drag the left stick"],
	["Look", "Swipe on the right side"],
	["Jump", "Tap Jump"],
	["Slide / Roll", "Tap Slide"],
	["Pick Up", "Tap when it appears"],
	["Pause", "Tap the gear"],
]

var host := Host.TITLE
var compact := false
var returns_to_atlas := false
var settings: SettingsStore
var modal_host: Control
var section := Section.AUDIO
var _values := {
	&"master_volume": 1.0, &"music_volume": 1.0, &"sfx_volume": 1.0,
	&"sensitivity": 1.0, &"invert_y": false, &"quality": 2,
}
var _index: VBoxContainer
var _index_heading: Label
var _page_region: Control
var _pages: Array[VBoxContainer] = []
var _headings: Array[Label] = []
var _page_controls: Array[Array] = [[], [], [], [], []]
var _tabs: Array[Button] = []
var _sliders: Dictionary[StringName, HSlider] = {}
var _slider_values: Dictionary[StringName, Label] = {}
var _quality_buttons: Array[Button] = []
var _quality_label: Label
var _lan_toggle: Button
var _invert: Button
var _view_controls: Button
var _footer: Button
var _outside_focus: Control
var _guide: PaperDialog
var _guide_descriptions: Array[Label] = []
var _setup_controller: Button
var _setup_touch: Button
var _touch_editor: TouchSetupEditor
var _setup: ControllerSetupDialog
var _touch_toggle: Button
var _touch_enabled := false
var _preview: AudioStreamPlayer
var _preview_timer: Timer
static var _sized_thumb: Texture2D


static func book_art(is_compact: bool) -> Texture2D:
	return COMPACT_BOOK if is_compact else DESKTOP_BOOK


func _ready() -> void:
	theme = MENU_THEME
	_build_index()
	_build_pages()
	var caption := "Quit to Main Menu" if host == Host.PAUSE else "Back"
	var control_name := "QuitToMainMenuButton" if host == Host.PAUSE else "BackButton"
	if host == Host.PAUSE and returns_to_atlas:
		caption = "Return to Atlas"
		control_name = "ReturnToAtlasButton"
	var role := BUTTON_STYLE.Role.ACTION if host == Host.PAUSE else BUTTON_STYLE.Role.RESUME
	_footer = _button(self, control_name, caption, role)
	if control_name == "ReturnToAtlasButton":
		_footer.accessibility_name = "Return to Atlas"
		_footer.accessibility_description = "Return to this local world in the Atlas."
	_footer.pressed.connect(leave_requested.emit)
	if settings != null:
		settings.setting_changed.connect(_refresh_setting)
		_setup_preview()
	for key: StringName in _values:
		_refresh_setting(key, settings.get(key) if settings != null else _values[key])
	_layout()
	_select_section(Section.AUDIO)


func _exit_tree() -> void:
	for dialog: Control in [_guide, _setup, _touch_editor]:
		if is_instance_valid(dialog):
			dialog.queue_free()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		if is_instance_valid(_preview_timer):
			_preview_timer.stop()
		if is_instance_valid(_preview):
			_preview.stop()


func set_compact_layout(enabled: bool) -> void:
	if compact == enabled:
		return
	compact = enabled
	if is_node_ready():
		_layout()
		_wire_focus()
		if is_instance_valid(_touch_editor):
			_touch_editor.queue_free()
			_touch_editor = null
		if is_instance_valid(_guide):
			_guide.queue_free()
			_guide = null
		if is_instance_valid(_setup):
			_setup.queue_free()
			_setup = null


func focus_index() -> void:
	_tabs[section].grab_focus()


func set_outer_focus(control: Control) -> void:
	_outside_focus = control
	_wire_focus()
	active_index_changed.emit(_tabs[section])


func set_hud_state(touch_enabled: bool) -> void:
	_touch_enabled = touch_enabled
	_refresh_guide_actions()


## Close whichever card is open over Options.
func close_guide() -> bool:
	if is_instance_valid(_setup) and _setup.visible:
		_setup.cancel()
		return true
	if is_instance_valid(_touch_editor) and _touch_editor.visible:
		_touch_editor.cancel()
		return true
	if not is_instance_valid(_guide) or not _guide.visible:
		return false
	_guide.hide()
	_view_controls.grab_focus.call_deferred()
	return true


func _build_index() -> void:
	_index = VBoxContainer.new()
	_index.name = "CategoryTabs"
	_index.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_index)
	_index_heading = _label(_index, "Options", &"PageTitle")
	_rule(_index)
	var names := _section_names()
	for index in names.size():
		var title := names[index]
		var tab := _button(_index, title + "SectionButton", title, BUTTON_STYLE.Role.INDEX)
		tab.pressed.connect(_select_section.bind(index))
		_tabs.append(tab)


func _build_pages() -> void:
	_page_region = Control.new()
	_page_region.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_page_region)
	for title: String in _section_names():
		var page := VBoxContainer.new()
		page.name = title + "Page"
		page.mouse_filter = MOUSE_FILTER_IGNORE
		page.add_theme_constant_override(&"separation", 9)
		_page_region.add_child(page)
		page.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		_pages.append(page)
		_headings.append(_label(page, title, &"PageTitle"))
		_rule(page)

	_add_slider(Section.AUDIO, &"master_volume", "Master Volume", 0.0, 1.0)
	_add_slider(Section.AUDIO, &"music_volume", "Music", 0.0, 1.0)
	_add_slider(Section.AUDIO, &"sfx_volume", "Sound Effects", 0.0, 1.0)
	_add_slider(Section.CAMERA, &"sensitivity", "Sensitivity", 0.5, 2.0)
	var controls := _pages[Section.CONTROLS]
	var invert_row := _row(controls)
	_label(invert_row, "Invert Y").size_flags_horizontal = SIZE_EXPAND_FILL
	_invert = _button(invert_row, "InvertYToggle", "Off", BUTTON_STYLE.Role.ACTION)
	_invert.custom_minimum_size.x = 106.0
	_invert.accessibility_name = "Invert Y"
	_invert.toggle_mode = true
	_invert.toggled.connect(_set_setting.bind(&"invert_y"))
	var controls_row := _row(controls)
	_view_controls = _button(controls_row, "ViewControlsButton", "View Controls", BUTTON_STYLE.Role.ACTION)
	_view_controls.size_flags_horizontal = SIZE_EXPAND_FILL
	_page_controls[Section.CONTROLS].append_array([_invert, _view_controls])
	_view_controls.pressed.connect(_open_controls)
	if settings != null and settings.can_set_up_controllers():
		_setup_controller = _button(controls_row, "SetUpControllerButton", "Set Up Controller", BUTTON_STYLE.Role.ACTION)
		_setup_controller.size_flags_horizontal = SIZE_EXPAND_FILL
		_setup_controller.pressed.connect(_open_controller_setup)
		_page_controls[Section.CONTROLS].append(_setup_controller)
	if settings != null:
		_setup_touch = _button(controls, "SetUpTouchButton", "Set Up Touch Controls", BUTTON_STYLE.Role.ACTION)
		_setup_touch.pressed.connect(_open_touch_setup)

	var graphics := _pages[Section.GRAPHICS]
	_quality_label = _label(graphics, "", &"SectionHeading")
	_quality_label.name = "QualityCurrentLabel"
	var presets := GridContainer.new()
	presets.columns = 2
	presets.add_theme_constant_override(&"h_separation", 10)
	presets.add_theme_constant_override(&"v_separation", 10)
	graphics.add_child(presets)
	for index in SettingsStore.QUALITY_LABELS.size():
		var title: String = SettingsStore.QUALITY_LABELS[index]
		var button := _button(presets, "Quality%sButton" % title, title, BUTTON_STYLE.Role.ACTION)
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.pressed.connect(_set_setting.bind(index, &"quality"))
		_quality_buttons.append(button)
		_page_controls[Section.GRAPHICS].append(button)

	if _pages.size() > Section.DEVELOPER:
		var developer := _pages[Section.DEVELOPER]
		var row := _row(developer)
		_label(row, "Enable LAN").size_flags_horizontal = SIZE_EXPAND_FILL
		_lan_toggle = _button(row, "LanEnabledToggle", "Off", BUTTON_STYLE.Role.ACTION)
		_lan_toggle.toggle_mode = true
		_lan_toggle.custom_minimum_size.x = 106.0
		_lan_toggle.accessibility_name = "Enable LAN"
		_lan_toggle.toggled.connect(_on_lan_toggled)
		_page_controls[Section.DEVELOPER].append(_lan_toggle)
		var policy := get_node_or_null("/root/DeveloperConsolePolicy")
		if policy != null:
			policy.connect("lan_enabled_changed", _on_lan_enabled_changed)
		_refresh_lan_toggle()


func _on_lan_enabled_changed(_enabled: bool) -> void:
	_refresh_lan_toggle()


func _section_names() -> Array[String]:
	var names: Array[String] = SECTION_NAMES.duplicate()
	var policy := get_node_or_null("/root/DeveloperConsolePolicy")
	if host == Host.TITLE and policy != null and bool(policy.call("is_developer_mode_enabled")):
		names.append("Developer")
	return names


func _refresh_lan_toggle() -> void:
	if not is_instance_valid(_lan_toggle):
		return
	var policy := get_node_or_null("/root/DeveloperConsolePolicy")
	var enabled := policy != null and bool(policy.call("is_lan_enabled"))
	_lan_toggle.set_pressed_no_signal(enabled)
	_lan_toggle.text = "On" if enabled else "Off"
	_lan_toggle.accessibility_description = "Enable local network play for this session."


func _on_lan_toggled(enabled: bool) -> void:
	var policy := get_node_or_null("/root/DeveloperConsolePolicy")
	if policy != null:
		policy.call("set_lan_enabled", enabled)
	_refresh_lan_toggle()


func _add_slider(page: Section, key: StringName, title: String, minimum: float, maximum: float) -> void:
	var row := _row(_pages[page])
	var caption := _label(row, title)
	caption.custom_minimum_size.x = 123.0
	var slider := HSlider.new()
	slider.name = String(key).to_pascal_case() + "Slider"
	slider.accessibility_name = title
	slider.min_value = minimum
	slider.max_value = maximum
	slider.step = 0.01
	slider.custom_minimum_size = Vector2(104, 39)
	slider.size_flags_horizontal = SIZE_EXPAND_FILL
	slider.focus_mode = FOCUS_ALL
	slider.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	if _sized_thumb == null:
		var image := THUMB.get_image()
		image.resize(24, 24, Image.INTERPOLATE_LANCZOS)
		_sized_thumb = ImageTexture.create_from_image(image)
	for icon in [&"grabber", &"grabber_highlight", &"grabber_disabled"]:
		slider.add_theme_icon_override(icon, _sized_thumb)
	row.add_child(slider)
	var outline := Panel.new()
	outline.mouse_filter = MOUSE_FILTER_IGNORE
	outline.add_theme_stylebox_override(&"panel", MENU_THEME.get_stylebox(&"focus", &"PaperInput"))
	outline.hide()
	slider.add_child(outline)
	outline.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	slider.focus_entered.connect(outline.show)
	slider.focus_exited.connect(outline.hide)
	var value := _label(row, "", &"Caption")
	value.custom_minimum_size.x = 49.0
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_slider_values[key] = value
	_sliders[key] = slider
	_page_controls[page].append(slider)
	slider.value_changed.connect(_set_setting.bind(key))


func _layout() -> void:
	if is_instance_valid(_setup_touch):
		_setup_touch.visible = compact
		_page_controls[Section.CONTROLS].erase(_setup_touch)
		if compact:
			_page_controls[Section.CONTROLS].append(_setup_touch)
	_index.position = Vector2(164, 84) if compact else Vector2(217, 177)
	_index.size = Vector2(250, 248) if compact else Vector2(290, 340)
	# Developer mode adds a fifth section, which needs shorter tabs to stay on the page.
	var crowded := _tabs.size() > 4
	var gap := 10 if compact else 15
	var tab_height := 47.0 if compact else 64.0
	if crowded:
		gap = 6 if compact else 12
		tab_height = 39.0 if compact else 52.0
	_index.add_theme_constant_override(&"separation", gap)
	_index_heading.add_theme_font_size_override(&"font_size", 29 if compact else 38)
	_page_region.position = Vector2(483, 82) if compact else Vector2(676, 175)
	_page_region.size = Vector2(334, 232) if compact else Vector2(389, 353)
	for title in _headings:
		title.add_theme_font_size_override(&"font_size", 28 if compact else 37)
	for tab in _tabs:
		tab.custom_minimum_size.y = tab_height
		tab.add_theme_font_size_override(&"font_size", 21 if compact else 27)
	if host == Host.PAUSE:
		_footer.add_theme_font_size_override(&"font_size", 17 if compact else 19)
		_footer.position = Vector2(607, 290) if compact else Vector2(792, 527)
		_footer.size = Vector2(205, 44) if compact else Vector2(273, 52)
	else:
		_footer.add_theme_font_size_override(&"font_size", 22 if compact else 26)
		_footer.position = Vector2(739, 344) if compact else Vector2(950, 610)
		_footer.size = Vector2(174, 63) if compact else Vector2(283, 83)
		BUTTON_STYLE.apply(_footer, BUTTON_STYLE.Role.RESUME, false,
			PICNIC_BUTTON_STYLE.FrameSize.SMALL if compact else PICNIC_BUTTON_STYLE.FrameSize.LARGE)


func _select_section(next: Section) -> void:
	section = next
	for index in _tabs.size():
		var selected := index == section
		_pages[index].visible = selected
		BUTTON_STYLE.apply(_tabs[index], BUTTON_STYLE.Role.INDEX, selected)
		_tabs[index].accessibility_description = "Current section" if selected else ""
	_wire_focus()
	active_index_changed.emit(_tabs[section])


func _wire_focus() -> void:
	var page: Array = _page_controls[section]
	var current := _tabs[section]
	var outside := _outside_focus if is_instance_valid(_outside_focus) else _footer
	for index in _tabs.size():
		var tab := _tabs[index]
		tab.focus_neighbor_left = tab.get_path_to(outside)
		tab.focus_neighbor_right = tab.get_path_to(page[0])
		tab.focus_neighbor_top = tab.get_path_to(_tabs[posmod(index - 1, _tabs.size())])
		tab.focus_neighbor_bottom = tab.get_path_to(_tabs[(index + 1) % _tabs.size()])
		tab.focus_next = tab.get_path_to(page[0])
		tab.focus_previous = tab.get_path_to(outside)
	for index in page.size():
		var field: Control = page[index]
		var previous: Control = current if index == 0 else page[index - 1]
		var next: Control = _footer if index == page.size() - 1 else page[index + 1]
		field.focus_previous = field.get_path_to(previous)
		field.focus_next = field.get_path_to(next)
		field.focus_neighbor_top = field.get_path_to(previous)
		field.focus_neighbor_bottom = field.get_path_to(next)
		field.focus_neighbor_left = field.get_path_to(current)
		field.focus_neighbor_right = field.get_path_to(next)
	_footer.focus_previous = _footer.get_path_to(page.back())
	_footer.focus_next = _footer.get_path_to(_outside_focus if is_instance_valid(_outside_focus) else current)
	_footer.focus_neighbor_top = _footer.get_path_to(page.back())
	_footer.focus_neighbor_bottom = _footer.focus_next
	if section == Section.GRAPHICS:
		_wire_quality_grid(current)


func _wire_quality_grid(active_tab: Button) -> void:
	for index in _quality_buttons.size():
		var button := _quality_buttons[index]
		var left := _quality_buttons[index - 1] if index % 2 == 1 else active_tab
		var right := _quality_buttons[index + 1] if index % 2 == 0 else button
		var above := _quality_buttons[index - 2] if index >= 2 else active_tab
		var below := _quality_buttons[index + 2] if index < 2 else _footer
		button.focus_neighbor_left = button.get_path_to(left)
		button.focus_neighbor_right = button.get_path_to(right)
		button.focus_neighbor_top = button.get_path_to(above)
		button.focus_neighbor_bottom = button.get_path_to(below)


func _set_setting(value: Variant, key: StringName) -> void:
	if settings != null:
		settings.set_setting(key, value)
		if key == &"sfx_volume":
			_preview_timer.start()
	else:
		_refresh_setting(key, value)


func _refresh_setting(key: StringName, value: Variant) -> void:
	_values[key] = value
	if _sliders.has(key):
		var slider := _sliders[key]
		slider.set_value_no_signal(float(value))
		var text := "%.2f×" % float(value) if key == &"sensitivity" else "%d%%" % roundi(float(value) * 100.0)
		_slider_values[key].text = text
		slider.accessibility_description = text
	elif key == &"invert_y":
		_invert.set_pressed_no_signal(bool(value))
		_invert.text = "On" if value else "Off"
		_invert.accessibility_description = _invert.text
		BUTTON_STYLE.apply(_invert, BUTTON_STYLE.Role.ACTION, bool(value))
	elif key == &"quality":
		var selected_index := int(value)
		_quality_label.text = "Current quality · %s" % SettingsStore.QUALITY_LABELS[selected_index]
		for index in _quality_buttons.size():
			var selected := index == selected_index
			BUTTON_STYLE.apply(_quality_buttons[index], BUTTON_STYLE.Role.ACTION, selected)
			_quality_buttons[index].accessibility_description = "Current quality" if selected else ""


func _setup_preview() -> void:
	_preview = AudioStreamPlayer.new()
	_preview.stream = PREVIEW_SOUND
	_preview.volume_db = -4.0
	_preview.bus = &"SFX" if AudioServer.get_bus_index(&"SFX") >= 0 else &"Master"
	add_child(_preview)
	_preview_timer = Timer.new()
	_preview_timer.one_shot = true
	_preview_timer.wait_time = 0.18
	_preview_timer.timeout.connect(_preview.play.bind(0.0))
	add_child(_preview_timer)


func _open_controls() -> void:
	if not is_instance_valid(_guide):
		_build_guide()
	_refresh_guide_descriptions()
	_guide.show()
	var back := _guide.find_child("CloseControlsGuideButton", true, false) as Button
	back.grab_focus.call_deferred()


func _open_controller_setup() -> void:
	if not is_instance_valid(_setup):
		_setup = ControllerSetupDialog.new()
		_setup.settings = settings
		(modal_host if is_instance_valid(modal_host) else self as Control).add_child(_setup)
		_setup.closed.connect(func() -> void: _setup_controller.grab_focus.call_deferred())
	_setup.open()


func _open_touch_setup() -> void:
	if not is_instance_valid(_touch_editor):
		_touch_editor = TouchSetupEditor.new()
		_touch_editor.settings = settings
		(modal_host if is_instance_valid(modal_host) else self as Control).add_child(_touch_editor)
		_touch_editor.closed.connect(func() -> void: _setup_touch.grab_focus.call_deferred())
	_touch_editor.open()


func _build_guide() -> void:
	_guide_descriptions.clear()
	_guide = PaperDialog.new()
	_guide.name = "ControlsGuide"
	_guide.dialog_title = "View Controls"
	_guide.preferred_width = 660.0
	var surface := modal_host if is_instance_valid(modal_host) else self
	surface.add_child(_guide)
	var bindings := TOUCH_BINDINGS if compact else DESKTOP_BINDINGS
	for binding in bindings:
		var row := _row(_guide.body)
		_label(row, binding[0]).custom_minimum_size.x = 130.0
		var description := _label(row, binding[1], &"Caption")
		description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		description.size_flags_horizontal = SIZE_EXPAND_FILL
		_guide_descriptions.append(description)
	var focus: Array[Control] = []
	if host == Host.PAUSE:
		_touch_toggle = _guide.add_action("TouchControlsToggle", "")
		_touch_toggle.pressed.connect(toggle_touch_requested.emit)
		focus.append(_touch_toggle)
	var back := _guide.add_action("CloseControlsGuideButton", "Back to Options")
	back.pressed.connect(close_guide)
	focus.append(back)
	_guide.trap_focus(focus)
	_refresh_guide_actions()


## Name the buttons of the player's own controller setup.
func _refresh_guide_descriptions() -> void:
	var bindings := TOUCH_BINDINGS if compact else DESKTOP_BINDINGS
	var buttons := settings.current_controller_setup() if settings != null else {}
	for index in _guide_descriptions.size():
		_guide_descriptions[index].text = ControllerSetup.relabel(bindings[index][1], buttons)


func _refresh_guide_actions() -> void:
	if is_instance_valid(_touch_toggle):
		_touch_toggle.text = "Touch Controls · %s" % ("On" if _touch_enabled else "Off")


func _button(parent: Control, control_name: String, caption: String, role: BUTTON_STYLE.Role) -> Button:
	var button := Button.new()
	button.name = control_name
	button.text = caption
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	button.custom_minimum_size.y = 41.0
	button.add_theme_font_size_override(&"font_size", 17)
	parent.add_child(button)
	if role != BUTTON_STYLE.Role.RESUME:
		BUTTON_STYLE.apply(button, role)
	return button


func _label(parent: Control, caption: String, variant: StringName = &"") -> Label:
	var label := Label.new()
	label.text = caption
	label.theme_type_variation = variant
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if variant.is_empty():
		label.add_theme_font_size_override(&"font_size", 17)
	parent.add_child(label)
	return label


func _row(parent: Control) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override(&"separation", 9)
	parent.add_child(row)
	return row


func _rule(parent: Control) -> void:
	parent.add_child(HSeparator.new())
