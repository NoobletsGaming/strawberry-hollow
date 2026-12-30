extends Node3D
## Portable breakfast furniture and tableware. Frames are local to this scene.
## The caller supplies the eating phases and owns all characters and timing.

const SHAPES := preload("res://features/hollow/glen/visitors/shapes.gd")
const FOOD := preload("res://features/hollow/glen/visitors/breakfast/food.gd")
const HAZEL := preload("res://features/hollow/home/hazel.gdshader")
const COUNT := 4
const TABLE_TOP := 0.70
const RADIAL := [Vector3(0, 0, 1), Vector3(-1, 0, 0), Vector3(0, 0, -1), Vector3(1, 0, 0)]

var _forms := SHAPES.new()
var _food := FOOD.new()
var _built := false
var _cups: Array[Node3D] = []
var _bites: Array[Node3D] = []
var _cup_rest: Array[Transform3D] = []
var _bite_rest: Array[Transform3D] = []
var _mouths: Dictionary = {}

func _ready() -> void:
	setup()

func setup() -> void:
	if _built:
		return
	_built = true
	_make_table()
	var centerpiece := _forms.pivot(self, Vector3(0, TABLE_TOP + 0.003, 0))
	_food.centerpiece(centerpiece)
	# A few pressed leaves and flowers live between the four place settings.
	for i in COUNT:
		var a := TAU * (float(i) + 0.5) / COUNT
		var d := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-d.z, 0, d.x)
		var base := d * 0.28 + Vector3.UP * (TABLE_TOP + 0.006)
		_food.leaf(self, base, d * 0.43 + side * 0.07 + Vector3.UP * 0.714, 0.052, Color("799d48"))
		_food.leaf(self, base, d * 0.42 - side * 0.065 + Vector3.UP * 0.712, 0.045, Color("9cab50"))
		_food.flower(self, base + d * 0.10 + Vector3.UP * 0.026, 0.032)
	for i in COUNT:
		_stool(i)
		_place(i)

func _frame(i: int, radius: float, y: float) -> Transform3D:
	if i < 0 or i >= COUNT:
		return Transform3D.IDENTITY
	var outward: Vector3 = RADIAL[i]
	var inward := -outward
	return Transform3D(Basis(Vector3.UP, atan2(inward.x, inward.z)), outward * radius + Vector3.UP * y)

## The seat-top contact. The postman sits with the base of his foot here.
func seat(i: int) -> Transform3D:
	return _frame(i, _seat_radius(i), 0.50 if i == 3 else 0.40)

## Floor contact for the humanoid actors. The postman uses seat(3) directly.
func feet(i: int) -> Transform3D:
	return _frame(i, _seat_radius(i), 0.0)

func _seat_radius(i: int) -> float:
	return 1.25 if i == 3 else 1.18 if i == 0 else 1.10

func _size(i: int) -> float:
	return 0.74 if i == 3 else 1.0 if i == 0 else 0.78

func setting(i: int) -> Transform3D:
	return _frame(i, 0.78 if i == 3 else 0.76 if i == 0 else 0.80, TABLE_TOP + 0.003)

## A default lip target. A controller may supply the actual posed mouth instead.
func mouth(i: int) -> Transform3D:
	if _mouths.has(i):
		return _mouths[i]
	var anchor := seat(i)
	var offset := Vector3(0, 0.24, 0.321) if i == 3 else Vector3(0, 0.52 if i == 0 else 0.40, 0.13)
	return anchor * Transform3D(Basis.IDENTITY, offset)

func set_mouth(i: int, local_frame: Transform3D) -> void:
	if i >= 0 and i < COUNT:
		_mouths[i] = local_frame.orthonormalized()

func clear_mouth(i: int) -> void:
	_mouths.erase(i)

func focus_point() -> Vector3:
	return Vector3(0, 0.84, 0)

func bite_frame(i: int) -> Transform3D:
	return _bites[i].transform.orthonormalized() if i >= 0 and i < _bites.size() else Transform3D.IDENTITY

func sip_frame(i: int) -> Transform3D:
	if i < 0 or i >= _cups.size():
		return Transform3D.IDENTITY
	var size := _size(i)
	return (_cups[i].transform * Transform3D(Basis.IDENTITY, Vector3(0.119, 0.077, 0) * size)).orthonormalized()

## The item is posed from its plate only after the fingers have closed.
func bite_lift(phase: float) -> float:
	return smoothstep(0.19, 0.49, phase) * (1.0 - smoothstep(0.65, 0.85, phase))

func sip_lift(phase: float) -> float:
	return smoothstep(0.0, 0.39, phase) * (1.0 - smoothstep(0.65, 1.0, phase))

## Called after pose() to close a small remaining gap between a palm and its
## prop. Each pose() resets these offsets before the next frame.
func shift_bite(i: int, world_delta: Vector3) -> void:
	if i >= 0 and i < _bites.size():
		_bites[i].global_position += world_delta

func shift_cup(i: int, world_delta: Vector3) -> void:
	if i >= 0 and i < _cups.size():
		_cups[i].global_position += world_delta

## Each element is a gesture phase from 0 through 1. A missing phase rests.
## The bite reaches the lips halfway through and disappears into the mouth.
func pose(bites: Array, sips: Array) -> void:
	if not _built:
		setup()
	for i in COUNT:
		var b := clampf(float(bites[i]) if i < bites.size() else 0.0, 0.0, 1.0)
		var s := clampf(float(sips[i]) if i < sips.size() else 0.0, 0.0, 1.0)
		var lift := bite_lift(b)
		var size := _size(i)
		# The bread reaches the lips from in front. The palm stays below it.
		var bite_goal := mouth(i) * Transform3D(Basis.IDENTITY, Vector3(0, -0.008, 0.055) * size)
		var bite := _bite_rest[i].interpolate_with(bite_goal, lift)
		bite.origin += Vector3.UP * 0.07 * sin(PI * lift)
		var eaten := smoothstep(0.48, 0.62, b)
		# A smaller piece returns to the inside edge, leaving a visible notch.
		bite.origin += _bite_rest[i].basis * Vector3(0, -0.004, 0.020) * size * eaten * (1.0 - lift)
		_bites[i].transform = bite
		_bites[i].get_child(0).scale = Vector3.ONE * size * lerpf(1.0, 0.60, eaten)
		var sip := sip_lift(s)
		var held := mouth(i) * Transform3D(Basis.IDENTITY, Vector3(0, -0.119, 0.079) * size)
		var cup := _cup_rest[i].interpolate_with(held, sip)
		cup.origin += Vector3.UP * 0.065 * sin(PI * sip)
		_cups[i].transform = cup

func _place(i: int) -> void:
	var frame := setting(i)
	var size := _size(i)
	var plate_frame := frame * Transform3D(Basis.IDENTITY, Vector3(-0.025 if i == 0 else 0.0, 0, 0))
	var plate := _forms.pivot(self, plate_frame.origin)
	plate.basis = plate_frame.basis
	_food.plate(plate, size)
	var pastry := _forms.pivot(plate, Vector3(0, 0.024 * size, 0.026 * size))
	pastry.scale = Vector3.ONE * size
	_food.pastry(pastry, Vector3.ZERO)
	# Turn Chibi's handle toward her resting left hand.
	var cup_frame := frame * Transform3D(Basis(Vector3.UP, PI * 0.5) if i != 3 else Basis.IDENTITY,
		Vector3(0.290 if i != 3 else 0.322, 0.0, -0.008) * size)
	var saucer := _forms.pivot(self, cup_frame.origin)
	saucer.basis = cup_frame.basis
	_food.saucer(saucer, size)
	var cup := _forms.pivot(self, cup_frame.origin + Vector3.UP * (0.012 * size))
	cup.basis = cup_frame.basis
	var cup_body := _forms.pivot(cup, Vector3.ZERO)
	cup_body.scale = Vector3.ONE * size
	_food.cup(cup_body)
	_cups.append(cup)
	_cup_rest.append(cup.transform)
	var bite_frame_local := plate_frame * Transform3D(Basis.IDENTITY, (Vector3(0, 0.024, 0.026) + FOOD.BITE_CENTER) * size)
	var bite := _forms.pivot(self, bite_frame_local.origin)
	bite.basis = bite_frame_local.basis
	var bite_body := _forms.pivot(bite, Vector3.ZERO)
	_food.bite(bite_body)
	bite_body.scale = Vector3.ONE * size
	_bites.append(bite)
	_bite_rest.append(bite.transform)
	# A folded leaf napkin and its crossed twine lie on the other side.
	var napkin := _forms.pivot(self, (frame * Transform3D(Basis.IDENTITY, Vector3(-0.265, 0.009, 0.006) * size)).origin)
	napkin.basis = frame.basis
	napkin.scale = Vector3.ONE * size
	_food.leaf(napkin, Vector3(0, 0, -0.095), Vector3(0, 0.006, 0.096), 0.064, Color("94a85a"))
	_food.leaf(napkin, Vector3(-0.034, 0.007, -0.068), Vector3(0.037, 0.010, 0.071), 0.038, Color("b0b868"), false)
	var tie: Array = [[Vector3(-0.049, 0.030, -0.014), Vector3(0.047, 0.030, 0.016)],
		[Vector3(-0.045, 0.030, 0.017), Vector3(0.045, 0.030, -0.017)]]
	_forms.threads(napkin, tie, 0.004, Color("e3c674"))

func _make_table() -> void:
	var slab := SurfaceTool.new()
	slab.begin(Mesh.PRIMITIVE_TRIANGLES)
	var finish := ShaderMaterial.new()
	finish.shader = HAZEL
	finish.set_shader_parameter(&"grain", 1.0)
	slab.set_material(finish)
	slab.set_smooth_group(0)
	const SIDES := 96
	# Rings travel from the centre to the rim and down the rounded bark edge.
	for row in 17:
		var t := float(row) / 16.0
		for col in SIDES:
			var a := TAU * float(col) / SIDES
			var radius := 0.925 * maxf(0.0001, t) * (1.0 + 0.025 * cos(8 * a) + 0.010 * cos(4 * a + 0.8))
			var y := TABLE_TOP - 0.020 * smoothstep(0.90, 1.0, t)
			var tint := Color("bc763d").lerp(Color("dc9851"), 0.42 + 0.18 * sin(13.0 * t + 2.0 * a))
			slab.set_color(tint.srgb_to_linear())
			slab.add_vertex(Vector3(radius * cos(a), y, radius * sin(a)))
		if row:
			_join_ring(slab, row, SIDES)
	for row in 3:
		for col in SIDES:
			var a := TAU * float(col) / SIDES
			var radius := 0.925 * (1.0 + 0.025 * cos(8 * a) + 0.010 * cos(4 * a + 0.8))
			radius *= 1.004 if row == 0 else 0.995 if row == 1 else 0.966
			var y := float([0.660, 0.620, 0.604][row])
			slab.set_color(Color("a65e33").darkened(0.09 * row).srgb_to_linear())
			slab.add_vertex(Vector3(radius * cos(a), y, radius * sin(a)))
		_join_ring(slab, 17 + row, SIDES)
	slab.generate_normals()
	var top := MeshInstance3D.new()
	top.name = "HazelTop"
	top.mesh = slab.commit()
	add_child(top)
	var roots: Array = []
	for i in 6:
		var a := TAU * float(i) / 6.0 + 0.13
		var dir := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-dir.z, 0, dir.x)
		var foot := _forms.bezier(Vector3.UP * 0.24, dir * 0.15 + Vector3.UP * 0.18,
			dir * 0.43 + side * 0.07 + Vector3.UP * 0.038, dir * 0.56 + Vector3.UP * 0.026)
		_forms.tube(self, foot, 0.043, Color("97532f"), 10)
		roots.append(_forms.bezier(Vector3.UP * 0.40, dir * 0.06 + Vector3.UP * 0.53,
			dir * 0.27 + Vector3.UP * 0.56, dir * 0.39 + Vector3.UP * 0.61))
	_forms.oval(self, Vector3.UP * 0.35, Vector3(0.15, 0.27, 0.15), Color("a56236"))
	_forms.threads(self, roots, 0.034, Color("b56d36"))
	# Thin, broken rings follow the grain. Their gaps keep the surface quiet.
	var rings: Array = []
	for j in 3:
		for segment in 3:
			var path: Array[Vector3] = []
			for k in 23:
				var a := TAU * (float(segment) / 3.0 + 0.29 * float(k) / 22.0) + 0.4 * j
				var r := 0.39 + 0.22 * j + 0.010 * sin(3.0 * a + j)
				path.append(Vector3(r * cos(a), TABLE_TOP + 0.001, r * sin(a)))
			rings.append(path)
	_forms.threads(self, rings, 0.0024, Color("c88947"))

func _join_ring(surface: SurfaceTool, row: int, sides: int) -> void:
	for col in sides:
		var a := (row - 1) * sides + col
		var b := (row - 1) * sides + (col + 1) % sides
		for index: int in [a, a + sides, b, b, a + sides, b + sides]:
			surface.add_index(index)

func _stool(i: int) -> void:
	var height := 0.50 if i == 3 else 0.40
	var base := _forms.pivot(self, feet(i).origin)
	base.basis = feet(i).basis
	var radius := 0.29 if i == 3 else 0.26 if i == 0 else 0.22
	for j in 3:
		var a := TAU * float(j) / 3.0 + 0.32
		var dir := Vector3(cos(a), 0, sin(a))
		var leg := _forms.bezier(dir * (radius * 0.69) + Vector3.UP * (height - 0.085),
			dir * (radius * 0.54) + Vector3.UP * (height * 0.58),
			dir * (radius * 0.91) + Vector3.UP * 0.12, dir * (radius * 0.92) + Vector3.UP * 0.026)
		_forms.tube(base, leg, 0.031, Color("965332"), 9)
		_forms.oval(base, dir * (radius * 0.92) + Vector3.UP * 0.026, Vector3(0.045, 0.026, 0.045), Color("88502e"))
	_forms.oval(base, Vector3.UP * (height - 0.084), Vector3(radius, 0.069, radius), Color("a86236"))
	_forms.oval(base, Vector3.UP * (height - 0.043), Vector3(radius * 0.94, 0.043, radius * 0.94), Color("729a68"))
	var piping: Array[Vector3] = []
	var stitches: Array = []
	for j in 49:
		var a := TAU * float(j) / 48.0
		piping.append(Vector3(radius * 0.90 * cos(a), height - 0.041, radius * 0.90 * sin(a)))
	_forms.tube(base, piping, 0.006, Color("dfbc68"))
	for j in 18:
		var a := TAU * float(j) / 18.0
		stitches.append([Vector3(radius * 0.91 * cos(a), height - 0.036, radius * 0.91 * sin(a)),
			Vector3(radius * 0.96 * cos(a + 0.055), height - 0.057, radius * 0.96 * sin(a + 0.055))])
	_forms.threads(base, stitches, 0.003, Color("e3cc81"))
