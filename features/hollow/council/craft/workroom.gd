extends Node3D
## A workroom in the hollow of the existing trunk. One occupied window,
## a shelf for the old binding and space to pull the measuring cord taut.

const KIT := preload("res://features/hollow/council/craft/bindings.gd")
const BASKET := preload("res://assets/environment/grove_props/woven_basket.glb")
const CUP := preload("res://assets/environment/grove_props/acorn_cup_chipped.glb")
const LOOP := preload("res://assets/environment/grove_props/berry_sling_slack.glb")
var _kit: KIT

func build(kit: KIT) -> void:
	_kit = kit
	var window := Node3D.new()
	window.name = "OneWindow"
	add_child(window)
	window.position = Vector3(-0.65, 3.84, -35.96)
	# A deep outer rim overlaps the grain. The left half stays in shade.
	kit.oval(window, Vector3(0, 0, -0.59), Vector3(0.79, 0.77, 1.02), "593429")
	kit.loop(window, Vector3(0, 0, 0.29), 0.693, "81442b")
	kit.loop(window, Vector3(0, 0, 0.42), 0.552, "532d26")
	kit.oval(window, Vector3(0, 0, 0.44), Vector3(0.475, 0.47, 0.042), "ffdf80")
	for x: float in [-0.16, 0.16]:
		kit.rod(window, Vector3(x, -0.46, 0.496), Vector3(x, 0.46, 0.496), 0.022, "845034")
	kit.rod(window, Vector3(-0.478, -0.03, 0.495), Vector3(0.478, -0.03, 0.495), 0.023, "845034")
	kit.oval(window, Vector3(0, -0.455, 0.438), Vector3(0.62, 0.067, 0.21), "9b643d")
	for i in 7:
		var angle := 0.31 + i * 0.402
		var site := Vector3(cos(angle) * 0.61, sin(angle) * 0.61, 0.414)
		kit.oval(window, site, Vector3(0.205, 0.13, 0.14), "688236" if i % 2 == 0 else "89a23c", angle - 0.92)
	for i in 3:
		var x := -0.39 + i * 0.102
		var site := Vector3(x, -0.315, 0.524)
		kit.oval(window, site, Vector3(0.054, 0.096, 0.057), "ac6132" if i == 0 else "6b4b31")
		kit.oval(window, site + Vector3.UP * 0.084, Vector3(0.053, 0.020, 0.057), "c4955b")
	_glow(Vector3(-0.66, 3.68, -35.12), Color("ffbe6c"), 0.83, 2.31)
	# The gaps and empty space on the bench are deliberate. The chipped
	# bowl and the grass loop are the two pieces of unfinished work.
	_bench()
	_prop(CUP, Vector3(2.30, 2.46, -34.49), 1.07, -0.34)
	_prop(LOOP, Vector3(1.94, 2.47, -34.36), 0.47, 1.25)
	_prop(BASKET, Vector3(-1.76, 2.2, -34.16), 0.71, 0.63)
	for j in 5:
		var berry := Vector3(-1.76 + 0.071 * sin(2.3 * j), 2.424 + 0.019 * j, -34.16 + 0.077 * cos(2.3 * j))
		kit.oval(self, berry, Vector3.ONE * 0.053, "a7364b" if j % 2 else "cf5652")

func _bench() -> void:
	# A split branch with its bark left on. The cup and the loop share the
	# cut plane at local y=0.26. Splay the legs just beyond the bindings.
	var table := Node3D.new()
	table.name = "SplitHazel"
	add_child(table)
	table.position = Vector3(2.08, 2.20, -34.45)
	table.rotation.y = -0.17
	for i in 3:
		var angle := TAU * i / 3.0 + 0.71
		var seat := Vector3(0.31 * sin(angle), 0.207, 0.145 * cos(angle))
		var foot := Vector3(seat.x * 1.22, 0, seat.z * 1.24)
		_kit.rod(table, foot, seat, 0.047, "6f3c29")
		_kit.rod(table, foot.lerp(seat, 0.58), foot.lerp(seat, 0.61), 0.052, "d4984a")
	var bark := _kit.rod(table, Vector3(0, 0.197, 0), Vector3(0, 0.239, 0), 0.01, "81472a")
	bark.scale = Vector3(0.534, 0.084, 0.31)
	var cut := _kit.rod(table, Vector3(0, 0.242, 0), Vector3(0, 0.26, 0), 0.01, "c08851")
	cut.scale = Vector3(0.51, 0.018, 0.29)

func _prop(template: PackedScene, at: Vector3, size: float, yaw: float) -> void:
	var item := template.instantiate() as Node3D
	item.position = at
	item.scale = Vector3.ONE * size
	item.rotation.y = yaw
	add_child(item)

func _glow(at: Vector3, tint: Color, energy: float, reach: float) -> void:
	var lamp := OmniLight3D.new()
	lamp.position = at
	lamp.light_color = tint
	lamp.light_energy = energy
	lamp.omni_range = reach
	lamp.omni_attenuation = 1.55
	add_child(lamp)
