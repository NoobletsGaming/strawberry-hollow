extends "res://tests/sandboxed_test.gd"
## Each note moves the same rooted corolla that supplies the contact mark.

const SPRAY := preload("res://features/hollow/glen/rain/spray.gd")
const RINGS := preload("res://features/hollow/glen/visitors/rain/skipper.gd").MARKS
const ROOT := Vector3(-0.30, 0.0, -6.64)
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + message)

func _new_flower(side: int, code: String) -> SPRAY:
	var plant := SPRAY.new()
	root.add_child(plant)
	plant.position = ROOT
	plant.setup(side)
	plant.present(code, 1.0, 1.0, 0, false)
	return plant

func _run() -> void:
	var plant := SPRAY.new()
	root.add_child(plant)
	plant.position = ROOT
	plant.answer(0)
	_check(plant._velocity == Vector2.ZERO, "An unbuilt flower cannot answer")
	plant.setup(0)
	for stage: Array in [["", 1.0, 1.0, false], ["0000", 0.99, 1.0, false],
			["0000", 1.0, 0.99, false], ["0000", 1.0, 1.0, true]]:
		plant.present(stage[0], stage[1], stage[2], 0, stage[3])
		plant.answer(1)
		_check(plant._velocity == Vector2.ZERO, "No answer from a missing, young, closed or preview flower")
	plant.present("0000", 1.0, 1.0, 0, false)
	plant.hide()
	plant.answer(1)
	plant.show()
	plant._flower.hide()
	plant.answer(1)
	plant._flower.show()
	plant.answer(-1)
	plant.answer(3)
	_check(plant._velocity == Vector2.ZERO, "Hidden flowers and invalid notes cannot answer")
	plant.touch()
	_check(plant._velocity.length() > 1.0, "Ordinary touches still work")
	plant.advance(4.0)
	_check(plant._tilt.length() < 0.001, "Ordinary touch settles")
	plant.free()

	for side in 2:
		for species in 6:
			var code := "%d%d%d%d" % [species, (species+2)%6, (species+4)%6, 5-species]
			var directions: Array[Vector2] = []
			for index in 3:
				var flower := _new_flower(side, code)
				var rest: Vector3 = flower.crown()
				flower.answer(index)
				flower.advance(0.045)
				var tilt: Vector2 = flower._tilt
				var basis: Basis = flower._flower.basis.orthonormalized()
				var lean := basis * Vector3(tilt.x, 0.0, tilt.y)
				var target: Vector2 = RINGS[index] - Vector2(ROOT.x, ROOT.z)
				var towards := Vector2(lean.x, lean.z).normalized()
				_check(towards.dot(target.normalized()) > 0.90, "The nod faces its selected ring")
				_check(rest.distance_to(flower.crown()) > 0.001, "The real crown moves on a note")
				directions.append(towards)
				var posed: Vector3 = flower._flower.transform * SPRAY._turn_point(flower._crown, flower._bend)
				var bend: Vector4 = flower._surface.get_shader_parameter(&"bend")
				_check(posed.distance_to(flower.crown()) < 0.00001 and
					Vector2(bend.x, bend.y).distance_to(flower._bend) < 0.00001,
					"The rendered bend and contact crown use the same rooted turn")
				_check(SPRAY._turn_point(Vector3.ZERO, flower._bend) == Vector3.ZERO,
					"The base remains fixed")
				flower.free()
			for a in 3:
				for b in range(a+1, 3):
					_check(directions[a].dot(directions[b]) < 0.97, "Each ring has a distinct nod")

	var repeated := _new_flower(0, "0000")
	for i in 1200:
		repeated.answer(i%3)
		repeated.advance(0.015)
		_check(repeated._tilt.length() <= 0.1201 and repeated.crown().is_finite(),
			"Long repeats remain within the rooted motion envelope")
	repeated.advance(4.0)
	_check(repeated._tilt.length() < 0.001 and repeated._velocity.length() < 0.001,
		"The spring settles after a long tune")
	repeated.free()
	if failures == 0:
		print("PASS: Glen rain nod")
	quit(1 if failures else 0)
