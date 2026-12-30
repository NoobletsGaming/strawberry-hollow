extends Node3D
## A small terrier. +Z points along its nose, and the lead clips to its harness.

const SHAPES := preload("res://features/act_opening/moving_crew.gd")
const FUR := Color("ba7845")
const LIGHT := Color("e1b783")
const CREAM := Color("eed2a4")
const DARK := Color("925633")
const RED := Color("b84935")
const EDGE := Color("e16c4e")
const NOSE := Color("4b3025")

var skull: Node3D
var tail: Node3D
var legs: Array[Node3D] = []

func _ready() -> void:
	var body := SHAPES._tool()
	SHAPES._oval(body, Vector3(0, 0.275, -0.015), Vector3(0.132, 0.140, 0.245), FUR, 14, 8)
	SHAPES._oval(body, Vector3(0, 0.242, 0.088), Vector3(0.113, 0.125, 0.158), LIGHT)
	# Small tufts interrupt the smooth outline of the coat.
	for s: float in [-1.0, 1.0]:
		for i in 5:
			SHAPES._oval(body, Vector3(s * (0.098 + 0.014 * sin(i * 2.0)), 0.275 + 0.026 * cos(i * 2.0),
				-0.19 + i * 0.073), Vector3(0.044, 0.074, 0.058), FUR if i < 3 else LIGHT, 8, 5)
	# Two strips of webbing wrap the chest, with a bridge over the back.
	_band(body, 0.105, 0.144, 0.151)
	_band(body, 0.185, 0.124, 0.139)
	SHAPES._box(body, Vector3(0, 0.420, 0.145), Vector3(0.063, 0.018, 0.105), RED)
	SHAPES._box(body, Vector3(0, 0.435, 0.139), Vector3(0.032, 0.018, 0.040), Color("bcac89"))
	SHAPES._part(self, body)
	skull = _joint(self, Vector3(0, 0.320, 0.166))
	var face := SHAPES._tool()
	SHAPES._oval(face, Vector3(0, 0.045, 0.044), Vector3(0.139, 0.148, 0.141), FUR, 14, 8)
	SHAPES._oval(face, Vector3(0, -0.009, 0.151), Vector3(0.104, 0.088, 0.110), CREAM, 12, 7)
	SHAPES._oval(face, Vector3(0, 0.010, 0.236), Vector3(0.054, 0.039, 0.040), NOSE)
	SHAPES._oval(face, Vector3(0, -0.065, 0.178), Vector3(0.040, 0.018, 0.050), Color("bb6754"))
	for s: float in [-1.0, 1.0]:
		SHAPES._oval(face, Vector3(s * 0.067, 0.055, 0.156), Vector3(0.041, 0.048, 0.031), CREAM)
		SHAPES._oval(face, Vector3(s * 0.065, 0.055, 0.177), Vector3(0.028, 0.035, 0.023), NOSE)
		SHAPES._oval(face, Vector3(s * 0.062 - 0.006, 0.069, 0.193), Vector3(0.008, 0.009, 0.006), CREAM, 8, 4)
		SHAPES._oval(face, Vector3(s * 0.069, 0.108, 0.139), Vector3(0.051, 0.023, 0.035), LIGHT)
		# The ears fold at different heights.
		SHAPES._oval(face, Vector3(s * 0.119, 0.085 + 0.014 * s, 0.009),
			Vector3(0.050, 0.110 if s < 0 else 0.087, 0.061), DARK, 10, 7)
		for i in 3:
			SHAPES._oval(face, Vector3(s * (0.079 + i * 0.019), -0.010 - i * 0.010, 0.156 - i * 0.012),
				Vector3(0.034, 0.047, 0.042), CREAM if i < 2 else LIGHT, 8, 5)
	SHAPES._oval(face, Vector3(0, 0.161, 0.029), Vector3(0.065, 0.053, 0.067), LIGHT)
	SHAPES._part(skull, face)
	tail = _joint(self, Vector3(0, 0.311, -0.216))
	tail.quaternion = Quaternion(Vector3.UP, Vector3(0, 0.83, -0.55).normalized())
	var plume := SHAPES._tool()
	SHAPES._oval(plume, Vector3(0, 0.080, 0), Vector3(0.054, 0.115, 0.055), FUR)
	SHAPES._oval(plume, Vector3(0, 0.171, 0), Vector3(0.042, 0.067, 0.044), CREAM)
	SHAPES._part(tail, plume)
	for z: float in [-0.155, 0.135]:
		for s: float in [-1.0, 1.0]:
			var leg := _joint(self, Vector3(s * 0.083, 0.245, z))
			legs.append(leg)
			var paw := SHAPES._tool()
			SHAPES._oval(paw, Vector3(0, -0.092, 0), Vector3(0.051, 0.130, 0.051), FUR)
			SHAPES._oval(paw, Vector3(0, -0.205, 0.025), Vector3(0.052, 0.040, 0.079), CREAM)
			SHAPES._part(leg, paw)

func _joint(parent: Node3D, at: Vector3) -> Node3D:
	var n := Node3D.new()
	parent.add_child(n)
	n.position = at
	return n

func _band(tool: SurfaceTool, z: float, x_radius: float, y_radius: float) -> void:
	const N := 20
	for i in N:
		var a := TAU * float(i) / N
		var b := TAU * float(i + 1) / N
		for v: Vector2 in [Vector2(a,-1), Vector2(b,-1), Vector2(b,1),
				Vector2(a,-1), Vector2(b,1), Vector2(a,1)]:
			var normal := Vector3(cos(v.x), sin(v.x), 0)
			var p := Vector3(x_radius * normal.x, 0.275 + y_radius * normal.y, z + v.y * 0.023)
			SHAPES._vertex(tool, p, normal, RED)
	for i in N:
		var a := TAU * float(i) / N
		var p := Vector3(x_radius * cos(a), 0.275 + y_radius * sin(a), z)
		SHAPES._oval(tool, p, Vector3(0.004, 0.004, 0.025), EDGE, 6, 4)

func pose_walk(at: Vector3, direction: Vector3, step: float, look_up: float) -> void:
	position = at
	rotation.y = atan2(direction.x, direction.z)
	for i in legs.size():
		var diagonal := 1.0 if i == 0 or i == 3 else -1.0
		legs[i].rotation.x = sin(step) * diagonal * 0.38
	skull.rotation.x = -0.04 - 0.65 * look_up
	skull.rotation.y = 0.07 * sin(step * 0.5)
	tail.rotation.z = 0.34 * sin(step * 0.8)

func collar_point() -> Vector3:
	return to_global(Vector3(0, 0.447, 0.139))
