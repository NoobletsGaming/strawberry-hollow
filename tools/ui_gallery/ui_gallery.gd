extends MarginContainer

const BUTTON_STYLE := preload("res://ui/menu/journal/journal_button_style.gd")
const PICNIC_BUTTON_STYLE := preload("res://ui/menu/picnic_button_style.gd")
const AUDIO_PATCH := preload("res://ui/menu/art/mobile_options/tab_audio_inactive.png")
const OPTIONS_BOOK := preload("res://ui/menu/options/options.tscn")
const OptionsBook := preload("res://ui/menu/options/options.gd")
const JoinDialog := preload("res://ui/menu/atlas/atlas_join_dialog.gd")
const HUD_EXAMPLES := preload("res://tools/ui_gallery/hud_examples.gd")
const STATES: Array[String] = ["Resting", "Hovered", "Focused", "Selected", "Selected + focus", "Pressed", "Disabled"]
const SECTIONS := ["Audio", "Camera", "Graphics"]

class StatePreview extends StitchedBorder:
	var highlighted := false

	func is_highlighted() -> bool:
		return highlighted


class PicnicStatePreview extends PicnicButtonStyle.PicnicVisual:
	var highlighted := false

	func is_highlighted() -> bool:
		return highlighted

var _live_tabs: Array[Button] = []
var _feedback: Label
var _gallery_scroll: ScrollContainer


func _ready() -> void:
	var paper := ColorRect.new()
	paper.color = Color("#fff0da")
	paper.z_index = -1
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(paper, false, Node.INTERNAL_MODE_BACK)
	paper.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_gallery_scroll = ScrollContainer.new()
	_gallery_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_gallery_scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", theme.get_constant(&"section_gap", &"MenuSpacing"))
	_gallery_scroll.add_child(body)

	var header := VBoxContainer.new()
	body.add_child(header)
	_label(header, "Berry Journal UI Gallery", &"PageTitle")
	_label(header, "Try the live controls by keyboard, controller, mouse, or touch.", &"Caption")
	_build_live_controls(body)
	_build_interactive_previews(body)
	_build_samples(body, "Journal tabs", BUTTON_STYLE.Role.TAB)
	_build_samples(body, "Options category patches", BUTTON_STYLE.Role.CATEGORY)
	_build_samples(body, "Picnic button states", BUTTON_STYLE.Role.RESUME)
	_build_samples(body, "Paper buttons", BUTTON_STYLE.Role.ACTION)
	_live_tabs[0].grab_focus.call_deferred()


func _build_interactive_previews(parent: Control) -> void:
	var group := VBoxContainer.new()
	parent.add_child(group)
	_label(group, "Options, dialogs, and HUD", &"SectionHeading")
	var row := HFlowContainer.new()
	row.add_theme_constant_override(&"h_separation", theme.get_constant(&"control_gap", &"MenuSpacing"))
	group.add_child(row)
	for compact in [false, true]:
		var title := "Compact Options" if compact else "Desktop Options"
		var opener := _preview_button(row, title)
		opener.pressed.connect(_open_options_preview.bind(compact, opener))
	var join_button := _preview_button(row, "Join by IP")
	join_button.pressed.connect(_open_join_preview.bind(join_button))
	var hud_button := _preview_button(row, "Gear and HUD")
	hud_button.pressed.connect(_open_hud_preview.bind(hud_button))


func _preview_button(parent: Control, caption: String) -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(164, 45)
	button.text = caption
	parent.add_child(button)
	BUTTON_STYLE.apply(button, BUTTON_STYLE.Role.ACTION)
	return button


func _open_options_preview(compact: bool, opener: Button) -> void:
	var book := OPTIONS_BOOK.instantiate() as OptionsBook
	book.compact = compact
	book.z_index = 5
	book.back_requested.connect(_close_preview.bind(book, opener))
	add_child(book)


func _open_join_preview(opener: Button) -> void:
	var dialog := JoinDialog.new()
	dialog.name = "JoinPreview"
	dialog.cancel_requested.connect(_close_preview.bind(dialog, opener))
	dialog.join_requested.connect(_preview_connection.bind(dialog))
	add_child(dialog)
	dialog.present("", &"disconnected", &"")


func _open_hud_preview(opener: Button) -> void:
	var preview := HUD_EXAMPLES.new()
	preview.name = "HUDExamples"
	preview.z_index = 5
	preview.back_requested.connect(_close_preview.bind(preview, opener))
	_gallery_scroll.hide()
	add_child(preview)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel") and not event.is_echo():
		var preview := get_node_or_null("HUDExamples") as HUD_EXAMPLES
		if preview != null and preview.visible:
			get_viewport().set_input_as_handled()
			preview.back_requested.emit()
			return
		var dialog := get_node_or_null("JoinPreview") as JoinDialog
		if dialog != null and dialog.visible:
			get_viewport().set_input_as_handled()
			dialog.cancel_requested.emit()


func _preview_connection(_address: String, dialog: PaperDialog) -> void:
	dialog.call("set_connection_state", &"connecting")
	await get_tree().create_timer(1.0).timeout
	if is_instance_valid(dialog):
		dialog.call("set_connection_state", &"failed", &"timeout")


func _close_preview(preview: Control, opener: Button) -> void:
	preview.hide()
	preview.queue_free()
	_gallery_scroll.show()
	opener.grab_focus.call_deferred()


func _build_live_controls(parent: Control) -> void:
	var group := VBoxContainer.new()
	parent.add_child(group)
	_label(group, "Try the controls", &"SectionHeading")
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", theme.get_constant(&"control_gap", &"MenuSpacing"))
	group.add_child(row)
	for section in SECTIONS:
		var tab := Button.new()
		tab.custom_minimum_size = Vector2(146, 56)
		tab.text = section
		tab.pressed.connect(_select_section.bind(_live_tabs.size()))
		row.add_child(tab)
		_live_tabs.append(tab)
	var resume := Button.new()
	resume.text = "Resume"
	resume.custom_minimum_size = Vector2(165, 61)
	row.add_child(resume)
	BUTTON_STYLE.apply(resume, BUTTON_STYLE.Role.RESUME)
	resume.pressed.connect(func() -> void: _feedback.text = "Resume pressed")
	_feedback = _label(group, "", &"Caption")
	_select_section(0)


func _select_section(selected: int) -> void:
	for index in _live_tabs.size():
		BUTTON_STYLE.apply(_live_tabs[index], BUTTON_STYLE.Role.TAB, index == selected)
		_live_tabs[index].accessibility_description = "Current section" if index == selected else ""
	_feedback.text = "%s selected" % SECTIONS[selected]


func _build_samples(parent: Control, title: String, role: BUTTON_STYLE.Role) -> void:
	var group := VBoxContainer.new()
	parent.add_child(group)
	_label(group, title, &"SectionHeading")
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", theme.get_constant(&"control_gap", &"MenuSpacing"))
	row.add_theme_constant_override("v_separation", theme.get_constant(&"control_gap", &"MenuSpacing"))
	group.add_child(row)
	for state in STATES:
		var selected := state.begins_with("Selected")
		if role == BUTTON_STYLE.Role.RESUME and selected:
			continue
		var specimen := VBoxContainer.new()
		row.add_child(specimen)
		_label(specimen, state, &"Caption").horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var frame := Control.new()
		frame.custom_minimum_size = Vector2(158, 58)
		frame.mouse_filter = MOUSE_FILTER_IGNORE
		specimen.add_child(frame)
		var sample := Button.new()
		sample.focus_mode = FOCUS_NONE
		sample.mouse_filter = MOUSE_FILTER_IGNORE
		sample.disabled = state == "Disabled"
		match role:
			BUTTON_STYLE.Role.TAB:
				sample.text = "Journal"
				_preview_seam(sample, StitchedBorder.Profile.BOOK_TAB, state)
			BUTTON_STYLE.Role.CATEGORY:
				var art := TextureRect.new()
				art.texture = AUDIO_PATCH
				art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				art.mouse_filter = MOUSE_FILTER_IGNORE
				frame.add_child(art)
				art.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
				_preview_seam(sample, StitchedBorder.Profile.AUDIO_PATCH, state, AUDIO_PATCH)
			BUTTON_STYLE.Role.RESUME:
				sample.text = "Resume"
				var state_visual := PicnicStatePreview.new()
				state_visual.name = "PicnicVisual"
				state_visual.highlighted = state in ["Hovered", "Focused", "Selected + focus"]
				sample.add_child(state_visual)
			_:
				sample.text = "View Controls"
				_preview_seam(sample, StitchedBorder.Profile.PLAIN, state)
		if state == "Pressed":
			sample.toggle_mode = true
			sample.set_pressed_no_signal(true)
		frame.add_child(sample)
		sample.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		if role == BUTTON_STYLE.Role.RESUME:
			BUTTON_STYLE.apply(sample, role, selected, PICNIC_BUTTON_STYLE.FrameSize.SMALL)
		else:
			BUTTON_STYLE.apply(sample, role, selected)


func _preview_seam(button: Button, profile: StitchedBorder.Profile, state: String,
		source: Texture2D = null) -> void:
	var seam := StatePreview.new()
	seam.name = "StitchedBorder"
	seam.highlighted = state in ["Hovered", "Focused", "Selected + focus"]
	seam._configure(button, profile, source, Rect2())
	button.add_child(seam)
	seam.set_anchors_and_offsets_preset(PRESET_FULL_RECT)


func _label(parent: Control, value: String, variant: StringName) -> Label:
	var label := Label.new()
	label.text = value
	label.theme_type_variation = variant
	parent.add_child(label)
	return label
