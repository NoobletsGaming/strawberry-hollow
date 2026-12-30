extends "res://tests/sandboxed_test.gd"
## World-space soil contact, pot support, reversal and cancellation.

const TRANSFER := preload("res://features/hollow/glen/blooms/root_transfer.gd")
const LOOK := {"species": "bell", "form": 1, "color": 2, "pattern": 1, "seed": 72}
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + message)

func _near(a: Vector3, b: Vector3) -> bool:
	return a.distance_to(b) < 0.0002

func _run() -> void:
	var host := Node3D.new()
	host.position = Vector3(4.0, 2.0, -3.0)
	host.rotation.y = 0.7
	root.add_child(host)
	var transfer := TRANSFER.new()
	host.add_child(transfer)
	transfer.setup()
	var pot := transfer.get_node("TwigPot") as MeshInstance3D
	var cutting := transfer.get_node("Cutting") as Node3D
	_check(pot != null and pot.mesh != null and cutting != null, "Matching pot and cutting are built")
	_check(not transfer.visible and not transfer.start({}, 0.5, 0), "Empty transfers stay hidden")
	var first := Transform3D(Basis(Vector3.UP, 0.5) * Basis.from_scale(Vector3.ONE * 0.26), Vector3(10, 3, -6))
	var last := Transform3D(Basis(Vector3.UP, -0.4) * Basis.from_scale(Vector3.ONE * 0.50), Vector3(11, 3.2, -5))
	var look := LOOK.duplicate(true)
	transfer.pot_scales(0.30, 1.0)
	_check(transfer.start(look, 0.42, 2), "A real cutting starts")
	_check(not transfer.visible, "No origin flash before the first pose")
	transfer.pose(0.0, 12.0, first, last, 0.0, true, true)
	_check(_near(transfer.point(), first.origin) and _near(cutting.global_position, first.origin), "Start roots meet the world soil")
	_check(_near(transfer.pot_frame() * (Vector3.UP * TRANSFER.SOIL), first.origin), "Start pot soil meets the cutting")
	_check(_near(pot.global_position, transfer.pot_frame().origin), "Pot follows the world frame under a transformed parent")
	transfer.pose(0.1, 12.0, first, last, 0.5, true, true)
	_check(transfer.point().y > lerpf(first.origin.y, last.origin.y, 0.5) + 0.2, "Travel has a lifted arc")
	_check(_near(transfer.pot_frame() * (Vector3.UP * TRANSFER.SOIL), transfer.point()), "Tilted pot keeps its soil joined to the cutting")
	_check(transfer.pot_frame().basis.y.normalized().dot(Vector3.UP) < 0.99, "The moving pot tips gently")
	transfer.pose(0.1, 12.0, first, last, 1.0, true, true)
	_check(_near(transfer.point(), last.origin), "Finish roots meet the destination soil")
	_check(_near(transfer.pot_frame() * (Vector3.UP * TRANSFER.SOIL), last.origin), "Finish pot soil meets the cutting")
	_check(absf(transfer.pot_frame().basis.get_scale().x - 1.0) < 0.0001, "Destination pot matches its configured scale")
	transfer.pose(0.1, 12.0, first, last, 0.20, true, false)
	_check(transfer.pot_visible() and pot.visible, "The source pot remains visible while extracting")
	var source_base := TRANSFER.pot_at_soil(first, 0.30).origin
	_check(transfer.pot_frame().origin.y >= source_base.y, "The tipping source pot clears its support")
	transfer.pose(0.1, 12.0, first, last, 0.8, false, true)
	_check(transfer.pot_visible() and transfer.pot_frame().origin.distance_to(last.origin) < 0.25, "The destination pot stays by its soil")
	transfer.pose(0.1, 12.0, first, last, 1.0, false, true)
	_check(_near(transfer.pot_frame() * (Vector3.UP * TRANSFER.SOIL), last.origin), "The cutting settles into the destination pot")
	transfer.pose(0.1, 12.0, first, last, 0.5, false, false)
	_check(not transfer.pot_visible() and not pot.visible, "Bare-soil transfer has no pot")
	var forward := transfer.point()
	transfer.pose(0.1, 12.0, first, last, 0.7, false, false)
	transfer.pose(0.1, 12.0, first, last, 0.5, false, false)
	_check(_near(forward, transfer.point()), "Reversing time retraces the same path")
	_check(look == LOOK, "The source plant dictionary is never changed")
	transfer.end()
	transfer.end()
	_check(not transfer.visible and not transfer.pot_visible() and not transfer.point().is_finite(), "Cancel hides and clears the helper")
	host.free()
	if failures == 0:
		print("PASS: Glen root transfer contacts")
	quit(1 if failures else 0)
