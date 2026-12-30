extends Node3D
## Chibi's small field notebook. The photo is mounted on the right leaf,
## opposite the same pressed sprig that decorates her inside cover.
const KIT := preload("res://features/hollow/council/craft/bindings.gd")
const FORM := preload("res://features/hollow/art/forms.gd")
const TYPE := preload("res://ui/menu/berry_journal_font.tres")
const PAPER := preload("res://features/hollow/home/paper.gdshader")
var grip_l: Marker3D
var grip_r: Marker3D
var _kit := KIT.new()

func _print(parent: Node3D, words: String, at: Vector3, size: int, tint: String) -> void:
	var label := Label3D.new()
	label.text = words
	label.font = TYPE
	label.font_size = size
	label.pixel_size = 0.0009
	label.modulate = Color(tint)
	label.outline_size = 0
	label.position = at
	parent.add_child(label)

func _margins(leaf: Node3D, photo: bool) -> void:
	# Flat ink sits just above the paper. The folded photo corners and the
	# pressed sprig are separate strokes in a single little surface.
	var ink := FORM.new()
	if photo:
		for sx: float in [-1.0, 1.0]:
			for sy: float in [-1.0, 1.0]:
				var p := Vector3(0.123 + sx * 0.098, 0.015 + sy * 0.077, 0.0185)
				ink.path(p - Vector3(sx * 0.018, 0, 0), p - Vector3(sx * 0.009, sy * 0.005, 0),
					p - Vector3(0, sy * 0.018, 0), 0.0021, 0.0021, Color("b68a52"), 5, 7)
		_print(leaf, "First day", Vector3(0.123, -0.108, 0.011), 25, "885347")
	else:
		_print(leaf, "Field notes", Vector3(-0.123, 0.109, 0.011), 29, "88483c")
		_print(leaf, "Chibi", Vector3(-0.123, -0.112, 0.011), 22, "915847")
		var rule := Color("b89168")
		ink.path(Vector3(-0.211, 0.082, 0.011), Vector3(-0.124, 0.079, 0.011),
			Vector3(-0.035, 0.082, 0.011), 0.0011, 0.0005, rule)
		var stem := Color("6c7440")
		ink.path(Vector3(-0.179, -0.078, 0.012), Vector3(-0.113, -0.017, 0.012),
			Vector3(-0.105, 0.066, 0.012), 0.0022, 0.0008, stem, 13, 7)
		for i in 7:
			var y := -0.057 + 0.017 * i
			var start := Vector3(-0.153 + i * 0.0061, y, 0.012)
			var sign_x := -1.0 if i % 2 == 0 else 1.0
			var d := Vector3(sign_x * (0.030 - 0.0018 * i), 0.024, 0)
			var angle := atan2(-d.x, d.y)
			var tint := Color("829448") if i % 2 else Color("697c38")
			ink.oval(start + d * 0.52, Vector3(0.008, d.length() * 0.51, 0.0016), tint,
				Basis(Vector3.BACK, angle), 10, 7, 0.48, 0.12)
			ink.path(start + Vector3.BACK * 0.0019, start + d * 0.55 + Vector3.BACK * 0.0019,
				start + d * 0.90 + Vector3.BACK * 0.0019, 0.0008, 0.0003, Color("b1ad67"), 5, 5)
		for i in 3:
			var p := Vector3(-0.075 + 0.012 * (i % 2), -0.025 + i * 0.013, 0.013)
			ink.path(Vector3(-0.112, -0.032, 0.012), p.lerp(Vector3(-0.112, -0.032, 0.012), 0.35), p,
				0.0012, 0.0007, stem, 5, 5)
			ink.oval(p, Vector3(0.0042, 0.0055, 0.0021), Color("bd5342"), Basis.IDENTITY, 9, 6)
		# A fine printed rule frames the pressed sample on the field leaf.
		var fade := Color("b98d62")
		for sx: float in [-1.0, 1.0]:
			for sy: float in [-1.0, 1.0]:
				var corner := Vector3(-0.123 + sx * 0.105, sy * 0.145, 0.011)
				ink.path(corner - Vector3(sx * 0.014, 0, 0), corner - Vector3(sx * 0.004, sy * 0.004, 0),
					corner - Vector3(0, sy * 0.014, 0), 0.00085, 0.00065, fade, 5, 5)
	ink.finish(leaf, "PressedInkAndCorners", null, false)

func _slab(parent: Node3D, at: Vector3, size: Vector3, tint: String, finish: Material = null) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.material_override = finish if finish else _kit.paint(tint)
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.position = at
	parent.add_child(part)

func build(picture: Texture2D) -> void:
	var paper := ShaderMaterial.new()
	paper.shader = PAPER
	paper.set_shader_parameter(&"tint", Color("ecd9b2"))
	for side: float in [-1.0, 1.0]:
		var leaf := Node3D.new()
		leaf.name = "LeftLeaf" if side < 0.0 else "PhotoLeaf"
		leaf.rotation.y = side * -0.105
		add_child(leaf)
		_slab(leaf, Vector3(side * 0.124, 0, -0.014), Vector3(0.248, 0.331, 0.018), "784438")
		_slab(leaf, Vector3(side * 0.123, 0, -0.003), Vector3(0.235, 0.316, 0.012), "dcb98a")
		_slab(leaf, Vector3(side * 0.123, 0, 0.001), Vector3(0.233, 0.314, 0.002), "c69f6f")
		_slab(leaf, Vector3(side * 0.123, 0, 0.003), Vector3(0.233, 0.314, 0.002), "e1bc85")
		_slab(leaf, Vector3(side * 0.123, 0, 0.005), Vector3(0.232, 0.313, 0.006), "ecd9b2", paper)
		for i in 3:
			var y := -0.150 + i * 0.150
			_kit.rod(leaf, Vector3(side * 0.233, y, -0.010), Vector3(side * 0.234, y + 0.009, -0.010),
				0.002, "e5ae65")
		if side > 0.0:
			# The pale paper border is part of the mounted print.
			_slab(leaf, Vector3(0.123, 0.008, 0.012), Vector3(0.206, 0.171, 0.006), "fff9e8")
			var face := MeshInstance3D.new()
			var quad := QuadMesh.new()
			quad.size = Vector2(0.187, 0.141)
			face.mesh = quad
			var ink := StandardMaterial3D.new()
			ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			ink.albedo_texture = picture
			ink.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			face.material_override = ink
			face.position = Vector3(0.123, 0.015, 0.016)
			leaf.add_child(face)
		_margins(leaf, side > 0.0)
	for y: float in [-0.12, 0.0, 0.12]:
		_kit.rod(self, Vector3(-0.013, y, 0.007), Vector3(0.013, y, 0.007), 0.003, "bc8455")
	grip_l = Marker3D.new()
	grip_l.position = Vector3(-0.214, -0.073, -0.022)
	add_child(grip_l)
	grip_r = Marker3D.new()
	grip_r.position = Vector3(0.214, -0.073, -0.022)
	add_child(grip_r)
