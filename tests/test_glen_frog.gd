extends "res://tests/sandboxed_test.gd"
## Geometry, timing and local-space contract for the bank frog.

const FROG := preload("res://features/hollow/glen/visitors/pond/frog.gd")
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, detail: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + detail)


func _run() -> void:
	var frog := FROG.new()
	root.add_child(frog)
	var water := Vector3(0.0, -0.05, 1.85)
	frog.setup(water)
	var body := frog.get_node("Frog") as Node3D
	var blade := frog.get_node("Leaf/CuppedBlade") as MeshInstance3D
	var veil := frog.get_node("Leaf/ContactVeil") as MeshInstance3D
	var beads := frog.get_node("Frog/WaterBeads") as Node3D
	_check(body != null and blade != null and blade.mesh != null, "Frog and cupped leaf are built")
	var bounds := blade.mesh.get_aabb()
	_check(bounds.size.x > 0.65 and bounds.size.z > 0.95, "The perch is broad enough for four feet")
	_check(bounds.size.y > 0.04, "Leaf edges cup upward")
	_check(veil != null and veil.visible and not beads.visible, "Dry frog rests on a soft contact veil")
	_check(frog.get_node("Leaf/BladeUnderside") is MeshInstance3D, "Leaf has a thick underside")
	_check(frog.phase() == FROG.Phase.REST and not frog.busy(), "Frog starts at rest")
	_check(frog.head().is_finite() and frog.head().z > 0.15, "Head is a local point facing water")
	frog.watch(Vector3(0.7, 0.6, 0.8))
	frog.advance(0.3, 19.0, true)
	_check(frog.head().x > 0.0, "The frog can look toward a visitor")
	_check(frog.jump() and not frog.jump(), "A leap cannot be started twice")
	_check(frog.phase() == FROG.Phase.COIL and frog.busy(), "Leap begins with a crouch")
	frog.advance(0.48, 19.0, true)
	_check(frog.phase() == FROG.Phase.OUTBOUND and not frog.take_splash(), "No splash before takeoff")
	frog.advance(0.36, 19.0, true)
	_check(body.position.y > maxf(FROG.HOME.y, water.y) + 0.30, "Leap follows a raised arc")
	_check(body.position.z > 0.75 and body.position.z < 1.10, "Leap crosses the water toward its landing")
	_check(not veil.visible, "Contact fades while the frog is airborne")
	_check(not frog.take_splash(), "No splash at the apex")
	frog.advance(0.36, 19.0, true)
	_check(frog.phase() == FROG.Phase.SPLASH and body.position.distance_to(water) < 0.001, "Water contact is at the requested surface")
	_check(frog.take_splash() and not frog.take_splash(), "A water contact emits one splash")
	_check(beads.visible, "Water clings to the frog after impact")
	frog.advance(1.8, 19.0, true)
	_check(frog.phase() == FROG.Phase.REST and body.position.distance_to(FROG.HOME) < 0.001, "Frog returns to its perch")
	_check(frog.jump(), "Frog can leap again")
	frog.advance(10.0, 19.0, false)
	_check(not frog.busy() and frog.take_splash() and not frog.take_splash(), "A long frame preserves the single water hit")
	frog.watch(Vector3.INF)
	frog.setup(water)
	_check(not frog.busy() and not frog.take_splash(), "Setup resets the presentation")
	frog.free()
	if failures == 0:
		print("PASS: Glen frog geometry and motion")
	quit(1 if failures else 0)
