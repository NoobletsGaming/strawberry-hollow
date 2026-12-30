extends "res://tests/sandboxed_test.gd"
## The vector studies draw at both ends of the seed-page size range.

const ART := preload("res://features/hollow/glen/blooms/pressed.gd")
const BOOK := preload("res://features/hollow/glen/seed_book.gd")
var failures := 0

class Proof:
	extends Node2D
	const PLATE := preload("res://features/hollow/glen/blooms/pressed.gd")
	var draws := 0

	func _draw() -> void:
		draws += 1
		for shape in 6:
			var code := str(shape) + str((shape + 2) % 6) + str((shape + 4) % 6) + str(shape)
			PLATE.draw(self, Rect2(70 * shape, 0, 64, 88), code)
			PLATE.draw(self, Rect2(180 * shape, 95, 180, 220), code, 0.65)

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error("FAIL: " + message)

func _run() -> void:
	for bounds: Rect2 in [Rect2(0, 0, 64, 88), Rect2(20, 40, 180, 220)]:
		var fitted: Rect2 = ART.fit(bounds)
		_check(fitted.has_area() and bounds.encloses(fitted), "The specimen fits within its rectangle")
		_check(fitted.get_center().distance_to(bounds.get_center()) < 0.001, "The specimen is centered")
		_check(absf(fitted.size.x / fitted.size.y - 100.0 / 132.0) < 0.001, "The specimen keeps its proportions")
	_check(not ART.fit(Rect2(0, 0, 0, 88)).has_area(), "An empty rectangle has no study")
	_check(not ART.fit(Rect2(0, 0, -4, 88)).has_area(), "A negative rectangle has no study")
	for shape in 6:
		_check(BOOK.valid(BOOK.ROOTS[shape]) and BOOK.gene(BOOK.ROOTS[shape], BOOK.SHAPE) == shape,
			"Every botanical shape has a valid seed line")
	var proof := Proof.new()
	root.add_child(proof)
	# Invalid and invisible studies return before issuing any drawing commands.
	ART.draw(proof, Rect2(0, 0, 64, 88), "invalid")
	ART.draw(proof, Rect2(0, 0, 64, 88), "0000", 0.0)
	await process_frame
	await process_frame
	await process_frame
	_check(proof.draws > 0, "The six studies draw on a CanvasItem")
	proof.free()
	if failures == 0:
		print("PASS: Pressed botanical studies")
	quit(1 if failures else 0)
