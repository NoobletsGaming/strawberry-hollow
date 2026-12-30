extends "res://features/hollow/home/joinery.gd"
## Hazel ribs and woven lining beneath the acorn cap. The narrow eaves and
## corner folds stay on the walls when the central ceiling is cut away.


func eaves() -> void:
	for side: float in [-1.0, 1.0]:
		var x := 2.23 * side
		cord([Vector3(x, 2.185, -0.15), Vector3(x, 2.20, -1.36),
			Vector3(x, 2.19, -2.65), Vector3(x, 2.18, -3.79)],
			[0.058, 0.046, 0.044, 0.058], "8e5432", 11)
		# A second, finer cord follows the lower rail.
		cord([Vector3(x - side * 0.030, 2.145, -0.17),
			Vector3(x - side * 0.030, 2.15, -1.38), Vector3(x - side * 0.030, 2.145, -2.68),
			Vector3(x - side * 0.030, 2.14, -3.77)], [0.017], "c18a4f", 8)
		_corner_fold(side)
		_eave_strip(side)
	# The shallow rear valance leaves the round window and reading light clear.
	var hem: Array = []
	for i in 97:
		var u := i / 96.0
		var x := lerpf(-2.19, 2.19, u)
		var wave := sin(u * TAU * 10.0 + 0.3)
		var bottom := 2.045 + 0.017 * sin(u * TAU * 3.0 + 0.8)
		for j in 7:
			var v := j / 6.0
			var p := Vector3(x, lerpf(bottom, 2.21, v), -3.823 + 0.026 * wave * (0.55 + 0.45 * v))
			_point(p, _fabric_color(wave, v, u))
			if i and j:
				_stitch(index - 9, index - 8, 7)
			if j == 0: hem.append(p + Vector3.BACK * 0.003)
	cord(hem, [0.009], "b88145", 7)


func _fabric_color(wave: float, height: float, along: float) -> Color:
	var tone := Color("ac714b").lerp(Color("e3b97b"), 0.51 + 0.22 * wave + 0.14 * height)
	tone = tone.darkened(0.055 * (0.5 + 0.5 * sin(along * 47.0)))
	tone.a = 0.34
	return tone


func _eave_strip(side: float) -> void:
	var hem: Array = []
	for i in 89:
		var u := i / 88.0
		var z := lerpf(-0.16, -3.78, u)
		var wave := sin(TAU * 9.0 * u + side * 0.4)
		var bottom := 2.035 + 0.021 * sin(TAU * 3.0 * u + side)
		for j in 7:
			var v := j / 6.0
			var p := Vector3(side * (2.224 - 0.027 * wave * (0.55 + 0.45 * v)), lerpf(bottom, 2.21, v), z)
			_point(p, _fabric_color(wave, v, u))
			if i and j: _stitch(index - 9, index - 8, 7)
			if j == 0: hem.append(p - Vector3.RIGHT * side * 0.003)
	cord(hem, [0.009], "b88145", 7)


func _corner_fold(side: float) -> void:
	# A gathered return tucks the lining into each rear corner. Its pleats
	# turn from the side wall towards the back wall below the timber joint.
	var hem: Array = []
	for i in 25:
		var u := i / 24.0
		var a := lerpf(0.0, PI * 0.5, u)
		var wave := sin(u * TAU * 4.0 + 0.3)
		var bottom := 1.73 + 0.24 * pow(absf(2.0 * u - 1.0), 1.8)
		for j in 15:
			var v := j / 14.0
			var fold := 0.022 * wave * sin(PI * (0.12 + 0.77 * v))
			var r := 0.22 + fold + 0.08 * (1.0 - v)
			var p := Vector3(side * (2.22 - r * cos(a)), lerpf(bottom, 2.19, v), -3.78 + r * sin(a))
			_point(p, _fabric_color(wave, v, u))
			if i and j: _stitch(index - 17, index - 16, 15)
			if j == 0: hem.append(p)
	cord(hem, [0.011], "bd8748", 7)


func lining() -> void:
	# Three loose woven panels sit between the bent cross-ribs. The crown
	# rises gently above the doorway; the fabric sags a little between ribs.
	for panel in 3:
		var near := -0.14 - panel * 1.20
		var far := near - 1.20
		for i in 49:
			var u := i / 48.0
			var x := lerpf(-2.22, 2.22, u)
			var arch := sin(PI * u)
			for j in 15:
				var v := j / 14.0
				var z := lerpf(near, far, v)
				var sag := 0.053 * sin(PI * v) * arch
				var wrinkle := 0.012 * sin(u * TAU * 9.0 + panel * 1.4) * sin(PI * v)
				var p := Vector3(x, 2.205 + 0.245 * arch - sag + wrinkle, z)
				var tint := _fabric_color(0.45 * cos(u * TAU * 8.0), v, u)
				_point(p, tint)
				if i and j: _stitch(index - 17, index - 16, 15)
	for i in 4:
		var z := -0.14 - i * 1.20
		var rib: Array = []
		for j in 33:
			var u := j / 32.0
			rib.append(Vector3(lerpf(-2.24, 2.24, u), 2.17 + 0.245 * sin(PI * u), z))
		cord(rib, [0.070], "895032", 11)
		var binding: Array = []
		for j in 145:
			var u := j / 144.0
			var a := TAU * 23.0 * u
			binding.append(Vector3(lerpf(-2.24, 2.24, u), 2.17 + 0.245 * sin(PI * u) + 0.067 * cos(a), z + 0.067 * sin(a)))
		cord(binding, [0.008], "a77342", 6)
	# A central spine joins the arched ribs and supports the pendant.
	cord([Vector3(0, 2.417, -0.14), Vector3(0, 2.417, -1.34),
		Vector3(0, 2.417, -2.54), Vector3(0, 2.417, -3.74)], [0.064], "73432b", 11)
