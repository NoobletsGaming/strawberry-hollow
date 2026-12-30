extends "res://tests/sandboxed_test.gd"
## The bath, continuous limbs and shore helpers share real contact marks.

const FROG := preload("res://features/hollow/glen/visitors/rain/acorn_frog.gd")
const BEETLES := preload("res://features/hollow/glen/visitors/rain/rain_beetles.gd")
## The dummy MultiMesh server does not keep a readable transform buffer.
## Inspect each submitted joint, and check GPU readback in a rendered pass.
class PairProbe extends BEETLES:
	var tips := {}
	func _set_multi_world(node: MultiMeshInstance3D, index: int, frame: Transform3D) -> void:
		if node==_joints:
			tips[index] = _world_to_local * frame
		super(node,index,frame)

var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("FAIL: " + label)

func _run() -> void:
	var frog := FROG.new()
	root.add_child(frog)
	frog.setup(Vector3(0.3, 0, 1.2), Vector3(0.7, 0, 1.8))
	_check(absf(FROG.HOME.y + 0.017 - FROG.WATER_Y) < 0.0001, "Body settles below the waterline")
	_check(FROG.WATER_Y < FROG.CUP_RIM - 0.020 and FROG.WATER_Y > FROG.CUP_RIM - 0.035,
		"The bath has a visible inner rim")
	_check(frog.water_mark().distance_to(Vector3.UP * FROG.WATER_Y) < 0.0001, "Water follows the cup")
	_check(FROG._face_front(0.0, 0.0) > FROG._face_front(0.045, 0.0), "The muzzle rounds into the cheek")
	_check(frog._sockets.size() == 2 and frog._pupils.size() == 2, "Both eyes have seated sockets")
	for amount: float in [0.0, 0.25, 0.5, 0.75, 1.0]:
		frog.pose(0.7, amount, 0.0, 0.0, -1.0, Vector3(0.3, 0.3, 0.8))
		for limb: Dictionary in frog._limbs:
			for key: String in ["ha", "fa"]:
				var mesh: MeshInstance3D = limb[key]
				var hip: Vector3 = mesh.get_instance_shader_parameter(&"hip")
				var knee: Vector3 = mesh.get_instance_shader_parameter(&"knee")
				var ankle: Vector3 = mesh.get_instance_shader_parameter(&"ankle")
				var control := 2.0 * knee - 0.5 * (hip + ankle)
				var mid := hip.lerp(control, 0.5).lerp(control.lerp(ankle, 0.5), 0.5)
				_check(mid.distance_to(knee) < 0.0001 and hip.is_finite() and ankle.is_finite(),
					"The continuous limb passes through its actual joint")
				_check(mesh.custom_aabb.has_point(hip) and mesh.custom_aabb.has_point(knee),
					"The bent limb remains inside its render bounds")
	if failures == 0:
		print("Frog geometry and waterline checked")
	frog.free()
	var host := Node3D.new()
	host.transform = Transform3D(Basis(Vector3.UP, 0.7), Vector3(8, 3, -4))
	root.add_child(host)
	var pair := PairProbe.new()
	host.add_child(pair)
	pair.setup()
	# Allocate the multimeshes before testing the first pose, as at the
	# clearing entrance. The first frame creates the render-thread buffers.
	if DisplayServer.get_name()!="headless":
		await process_frame
		await RenderingServer.frame_post_draw
	var frames: Array[Transform3D] = [Transform3D(Basis(Vector3.UP, 0.4), Vector3(2, 4, -1)),
		Transform3D(Basis(Vector3.UP, -0.5), Vector3(2.3, 4.02, -1.1))]
	for tick in 24:
		var time := float(tick) * 0.17
		pair.helper_pose(time, frames, 1.0, Vector3(2, 4.1, -0.6))
		if DisplayServer.get_name()!="headless":
			await RenderingServer.frame_post_draw
		_check(pair.visible and not pair._cords.visible and not pair._rings.visible, "Shore work has no ropes or splash")
		for i in 2:
			for leg in 6:
				var id := i * 12 + leg * 2 + 1
				var tip: Transform3D = pair.global_transform * pair.tips[id]
				var readback := pair._multi_frame(pair._joints,id)
				if tick==0 and i==0 and leg==0:
					print("Foot, submitted ",tip.origin," read back ",readback.origin," display ",DisplayServer.get_name())
				if DisplayServer.get_name()!="headless":
					_check(readback.origin.distance_to(tip.origin)<.0001,"Graphics and submitted foot transforms match")
				var local := frames[i].affine_inverse() * tip.origin
				_check(local.y >= 0.0029 and local.y <= 0.0151, "Feet touch or lift just above the bank")
			_check(pair.mark(i, "ground").distance_to(frames[i].origin) < 0.0001, "Ground marks are world-space")
	var first: Vector3 = pair.mark(0, "harness")
	pair.helper_pose(23.0 * 0.17, frames, 1.0, Vector3(2, 4.1, -0.6))
	_check(pair.mark(0, "harness").distance_to(first) < 0.0001, "Shore pose is reversible")
	var boat := Transform3D(Basis.IDENTITY, Vector3(2, 4, -2))
	pair.pose(1.0, boat, [Vector3(1.98, 4, -1.7), Vector3(2.02, 4, -1.7)], 1.0, 1.0)
	_check(pair._rings.visible and pair._cords.visible, "Returning to water restores effects")
	pair.helper_pose(0.0, [frames[0]], 1.0, Vector3.INF)
	_check(not pair.visible, "Invalid helper frames safely release the pair")
	host.free()
	print("Rain visitor art checks ", checks, " failures ", failures)
	quit(1 if failures else 0)
