class_name BuildCatalogue
extends VBoxContainer

## Tabs of picture cards. Each picture is taken from the item's own scene, so
## replacement art shows up here without making new icons.

signal chosen(def_id: StringName)

const FONT := preload("res://ui/menu/berry_journal_font.tres")
const TABS := [[&"furniture", "Furniture"], [&"small", "Small things"],
		[&"textiles", "Textiles"], [&"garden", "Garden"]]
const INK := Color("4a2f22")
const CARD := Vector2(126, 108)
const PICTURE := Vector2i(192, 144)

var _pages: Dictionary[StringName, Control] = {}
var _tabs: Dictionary[StringName, Button] = {}
var _pictures: Array[SubViewport] = []


func setup(defs: Array[BuildItemDef]) -> void:
	add_theme_constant_override("separation", 4)
	var tab_row := HBoxContainer.new()
	tab_row.alignment = BoxContainer.ALIGNMENT_CENTER
	tab_row.add_theme_constant_override("separation", 6)
	add_child(tab_row)
	for tab: Array in TABS:
		var items := defs.filter(func(def: BuildItemDef) -> bool: return def.category == tab[0])
		if items.is_empty():
			continue
		var button := _button(tab[1], Vector2(128, 30), 17)
		button.name = "Tab" + String(tab[0]).to_pascal_case()
		button.toggle_mode = true
		button.set_meta(&"tab", true)
		button.pressed.connect(show_tab.bind(tab[0]))
		tab_row.add_child(button)
		_tabs[tab[0]] = button
		var scroll := ScrollContainer.new()
		scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.follow_focus = true
		scroll.custom_minimum_size.y = CARD.y + 8.0
		add_child(scroll)
		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_CENTER
		row.add_theme_constant_override("separation", 8)
		scroll.add_child(row)
		for def: BuildItemDef in items:
			row.add_child(_card(def))
		_pages[tab[0]] = scroll
	if not _pages.is_empty():
		show_tab(_pages.keys()[0])


func show_tab(category: StringName) -> void:
	for key: StringName in _pages:
		_pages[key].visible = key == category
		_tabs[key].set_pressed_no_signal(key == category)


## Taller tabs for fingers.
func set_touch(on: bool) -> void:
	for key: StringName in _tabs:
		_tabs[key].custom_minimum_size.y = 42.0 if on else 30.0


## Take the pictures again; called when the catalogue first comes on screen.
func refresh_pictures() -> void:
	for picture in _pictures:
		picture.render_target_update_mode = SubViewport.UPDATE_ONCE


func _card(def: BuildItemDef) -> Button:
	var card := _button("", CARD, 15)
	card.name = String(def.id).to_pascal_case()
	card.set_meta(&"card", true)
	card.tooltip_text = def.display_name
	card.pressed.connect(func() -> void: chosen.emit(def.id))
	var picture := _picture(def)
	card.add_child(picture)
	var image := TextureRect.new()
	image.texture = picture.get_texture()
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(image)
	image.position = Vector2(8, 5)
	image.size = Vector2(CARD.x - 16.0, CARD.y - 30.0)
	var label := Label.new()
	label.text = def.noun.left(1).to_upper() + def.noun.substr(1)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.clip_text = true
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_color_override("font_color", INK)
	card.add_child(label)
	label.position = Vector2(4, CARD.y - 26.0)
	label.size = Vector2(CARD.x - 8.0, 22.0)
	return card


## A one-off render of the item in its own little world.
func _picture(def: BuildItemDef) -> SubViewport:
	var viewport := SubViewport.new()
	viewport.size = PICTURE
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	var environment := Environment.new()
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("e8dcc8")
	environment.ambient_light_energy = 0.7
	var world := WorldEnvironment.new()
	world.environment = environment
	viewport.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.5, 0.0)
	sun.light_energy = 0.8
	viewport.add_child(sun)
	var art := def.scene.instantiate()
	viewport.add_child(art)
	BuildWorld.paint(art, def, null if def.finishes.is_empty() else def.finishes[0])
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	var basis := Basis(Vector3.UP, PI * 0.2) * Basis(Vector3.RIGHT, -0.5)
	# Fit the item's box, as seen from this angle, into the frame.
	var half := Vector2.ZERO
	var centre := Vector3(0.0, def.size.y * 0.5, 0.0)
	for x: float in [-0.5, 0.5]:
		for y: float in [-0.5, 0.5]:
			for z: float in [-0.5, 0.5]:
				var seen := basis.inverse() * (def.size * Vector3(x, y, z))
				half = half.max(Vector2(absf(seen.x), absf(seen.y)))
	camera.size = maxf(half.y, half.x * PICTURE.y / PICTURE.x) * 2.1
	camera.transform = Transform3D(basis, centre + basis.z * 5.0)
	viewport.add_child(camera)
	_pictures.append(viewport)
	return viewport


func _button(caption: String, minimum: Vector2, font_size: int) -> Button:
	var button := Button.new()
	button.text = caption
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = minimum
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_override("font", FONT)
	button.add_theme_font_size_override("font_size", font_size)
	for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
		var style := StyleBoxFlat.new()
		style.bg_color = Color("fff8ea")
		if state == "hover":
			style.bg_color = Color("fdeec2")
		elif state != "normal":
			style.bg_color = Color("e9c98a")
		style.border_color = Color("7a5334")
		style.set_border_width_all(2)
		style.set_corner_radius_all(10)
		button.add_theme_stylebox_override(state, style)
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(state, INK)
	return button
