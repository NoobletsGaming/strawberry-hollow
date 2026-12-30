extends Node3D
## The four cocoa-edged wings and silk veins from the orange butterfly study.

const SHAPES := preload("res://features/act_opening/ride_shapes.gd")
const COCOA := Color("75422b")
const AMBER := Color("ef801e")
const GOLD := Color("ffc34e")
const CREAM := Color("f8d99a")
const BODY := Color("985b32")
const FORE := [Vector2(0.0, -0.04), Vector2(0.055, -0.14),
	Vector2(0.19, -0.24), Vector2(0.27, -0.23), Vector2(0.30, -0.17),
	Vector2(0.275, -0.075), Vector2(0.18, -0.015), Vector2(0.06, 0.005)]
const HIND := [Vector2(0.0, -0.015), Vector2(0.11, -0.005),
	Vector2(0.23, 0.045), Vector2(0.255, 0.115), Vector2(0.205, 0.19),
	Vector2(0.105, 0.22), Vector2(0.045, 0.14)]
var _wings: Array[Node3D] = []

func _ready() -> void:
	SHAPES.oval(self, Vector3(0, 0.008, 0.018), Vector3(0.055, 0.060, 0.165), BODY)
	SHAPES.oval(self, Vector3(0, 0.009, 0.092), Vector3(0.037, 0.042, 0.090), COCOA)
	SHAPES.oval(self, Vector3(0, 0.018, -0.073), Vector3(0.063, 0.064, 0.061), BODY)
	for side: float in [-1.0, 1.0]:
		SHAPES.oval(self, Vector3(side * 0.026, 0.025, -0.088), Vector3(0.020, 0.022, 0.021), COCOA)
		var a := Vector3(side * 0.014, 0.025, -0.091)
		var b := Vector3(side * 0.045, 0.055, -0.145)
		var c := Vector3(side * 0.068, 0.071, -0.179)
		SHAPES.rod(self, a, b, 0.0035, BODY)
		SHAPES.rod(self, b, c, 0.0030, BODY)
		SHAPES.oval(self, c, Vector3(0.012, 0.013, 0.022), GOLD)
		var pivot := Node3D.new()
		pivot.name = "LeftWing" if side < 0 else "RightWing"
		add_child(pivot)
		pivot.position = Vector3(side * 0.013, 0.014, 0)
		_wings.append(pivot)
		_add_wing(pivot, FORE, Vector2(0.145, -0.115), side, true)
		_add_wing(pivot, HIND, Vector2(0.13, 0.095), side, false)

func pose(time: float, perched: bool) -> void:
	var angle := (1.27 + .114*sin(time*6.8)) if perched else .60 + .40*sin(time*13.0)
	if _wings.size() == 2:
		_wings[0].rotation.z = -angle
		_wings[1].rotation.z = angle

func _add_wing(host: Node3D, corners: Array, centre: Vector2, side: float, fore: bool) -> void:
	var outline: Array[Vector2] = []
	for i in corners.size():
		var a: Vector2 = corners[(i - 1 + corners.size()) % corners.size()]
		var b: Vector2 = corners[i]
		var c: Vector2 = corners[(i + 1) % corners.size()]
		var d: Vector2 = corners[(i + 2) % corners.size()]
		for j in 5:
			outline.append(b.cubic_interpolate(c, a, d, float(j) / 5.0))
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for face: float in [-1.0, 1.0]:
		# Both sides remain legible as the player circles the butterfly.
		for i in outline.size():
			var p := outline[i]
			var q := outline[(i + 1) % outline.size()]
			var pi := p.lerp(centre, 0.12)
			var qi := q.lerp(centre, 0.12)
			_triangle(surface, p, q, qi, side, face * 0.001, COCOA, COCOA, COCOA)
			_triangle(surface, p, qi, pi, side, face * 0.001, COCOA, COCOA, COCOA)
			_triangle(surface, centre, pi, qi, side, face * 0.001, GOLD, AMBER, AMBER)
		# Cream marks sit inside the scalloped cocoa binding.
		for i in range(10, outline.size() - 7, 5):
			var dot := outline[i].lerp(centre, 0.045)
			_disc(surface, dot, Vector2(0.005, 0.005), side, face * 0.005, CREAM)
		# Branching gold threads run out from the thorax.
		var root := Vector2(0.018, -0.040) if fore else Vector2(0.018, 0.006)
		for i in [13, 19, 25, 30]:
			var tip := outline[mini(i, outline.size() - 1)].lerp(centre, 0.18)
			var bend := root.lerp(tip, 0.57) + Vector2(0.0, -0.008 if fore else 0.008)
			_line(surface, root, bend, 0.0020, side, face * 0.006, GOLD)
			_line(surface, bend, tip, 0.0017, side, face * 0.006, GOLD)
		if fore:
			for petal in 4:
				var turn := .314 + petal * PI * .5
				for signum: float in [-1.,1.]:
					var last := centre + Vector2(-.16,0.).rotated(turn)*.064
					for j in 10:
						var u := (j+1)/10.0
						var at := Vector2(1.16*u-.16,signum*(sqrt(.5213-pow((u-.5)*1.16,2.))-.43))
						var next := centre + at.rotated(turn)*.064
						_line(surface,last,next,.00141,side,face*.0066,CREAM)
						last = next
	var wing := MeshInstance3D.new()
	wing.mesh = surface.commit()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.roughness = 0.68
	wing.material_override = material
	host.add_child(wing)

func _point(p: Vector2, side: float, lift: float) -> Vector3:
	var curve := 0.003 * sin(PI * clampf(p.x / 0.30, 0.0, 1.0))
	return Vector3(p.x * side, curve + lift, p.y)

func _vertex(surface: SurfaceTool, p: Vector2, side: float, lift: float, color: Color) -> void:
	surface.set_normal(Vector3.UP if lift >= 0.0 else Vector3.DOWN)
	surface.set_color(color)
	surface.add_vertex(_point(p, side, lift))

func _triangle(surface: SurfaceTool, a: Vector2, b: Vector2, c: Vector2,
		side: float, lift: float, ca: Color, cb: Color, cc: Color) -> void:
	_vertex(surface, a, side, lift, ca)
	_vertex(surface, b, side, lift, cb)
	_vertex(surface, c, side, lift, cc)

func _disc(surface: SurfaceTool, p: Vector2, radius: Vector2, side: float, lift: float, color: Color) -> void:
	for i in 8:
		var a := p + Vector2(cos(TAU * i / 8), sin(TAU * i / 8)) * radius
		var b := p + Vector2(cos(TAU * (i + 1) / 8), sin(TAU * (i + 1) / 8)) * radius
		_triangle(surface, p, a, b, side, lift, color, color, color)

func _line(surface: SurfaceTool, a: Vector2, b: Vector2, width: float, side: float, lift: float, color: Color) -> void:
	var normal := (b - a).orthogonal().normalized() * width
	_triangle(surface, a - normal, a + normal, b + normal, side, lift, color, color, color)
	_triangle(surface, a - normal, b + normal, b - normal, side, lift, color, color, color)
