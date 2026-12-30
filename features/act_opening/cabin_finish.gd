extends RefCounted
## Small finishes for the travelling cabin. The source car and the parked
## handoff keep their own materials and lighting.

const PASSENGER_LIGHT_LAYER := 1 << 19
const SEAT_TOP := 0.86
static var _contact: StandardMaterial3D
static var _grain: Texture2D

static func upholstery(source: Material) -> Material:
	var leather := source as StandardMaterial3D
	if not leather:
		return source
	var finish := leather.duplicate() as StandardMaterial3D
	finish.albedo_color = leather.albedo_color.lerp(Color("#9e7153"), 0.32)
	finish.roughness = maxf(leather.roughness, 0.82)
	finish.metallic_specular = 0.24
	# The seat uses a broad, shallow grain. Triplanar mapping also covers the
	# edges of the original upholstery without relying on its UV seams.
	finish.uv1_triplanar = true
	finish.uv1_scale = Vector3.ONE * 15.0
	finish.normal_enabled = true
	finish.normal_texture = _leather_grain()
	finish.normal_scale = 0.19
	return finish

static func _leather_grain() -> Texture2D:
	if _grain:
		return _grain
	var image := Image.create_empty(64, 64, false, Image.FORMAT_RGB8)
	for y in 64:
		for x in 64:
			var u := TAU * float(x) / 64.0
			var v := TAU * float(y) / 64.0
			var a := sin(13.0 * u + 0.7 * sin(7.0 * v)) * cos(11.0 * v)
			var b := cos(17.0 * v + 0.7 * sin(5.0 * u)) * sin(9.0 * u)
			image.set_pixel(x, y, Color(0.5 + a * 0.10, 0.5 + b * 0.10, 1.0))
	image.generate_mipmaps()
	_grain = ImageTexture.create_from_image(image)
	return _grain

static func _contact_material() -> StandardMaterial3D:
	if _contact:
		return _contact
	var image := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var p := (Vector2(x, y) + Vector2.ONE * 0.5) / 32.0 - Vector2.ONE
			var alpha := (1.0 - smoothstep(0.20, 1.0, p.length())) * 0.31
			image.set_pixel(x, y, Color(1.0, 1.0, 1.0, alpha))
	_contact = StandardMaterial3D.new()
	_contact.albedo_color = Color("#3e281d")
	_contact.albedo_texture = ImageTexture.create_from_image(image)
	_contact.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_contact.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_contact.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_contact.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _contact

static func _shade(host: Node3D, size: Vector2) -> MeshInstance3D:
	var shape := PlaneMesh.new()
	shape.size = size
	var item := MeshInstance3D.new()
	item.name = "SeatContact"
	item.mesh = shape
	item.material_override = _contact_material()
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(item)
	return item

static func install(host: Node3D, passenger: Node3D) -> Array[MeshInstance3D]:
	# The window-side bounce belongs to the passenger only. The world sun still
	# lights the normal layer, and this light cannot spill onto the street.
	for node in passenger.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		part.layers |= PASSENGER_LIGHT_LAYER
	var bounce := OmniLight3D.new()
	bounce.name = "WindowBounce"
	bounce.position = Vector3(0.13, 1.50, 0.43)
	bounce.light_color = Color("#fff0d7")
	bounce.light_energy = 0.045
	bounce.light_specular = 0.18
	bounce.light_cull_mask = PASSENGER_LIGHT_LAYER
	bounce.omni_range = 1.8
	bounce.omni_attenuation = 1.0
	host.add_child(bounce)
	var shades: Array[MeshInstance3D] = []
	var hips := _shade(host, Vector2(0.50, 0.42))
	hips.position = Vector3(0.48, SEAT_TOP + 0.006, 1.08)
	shades.append(hips)
	for side: String in ["_l", "_r"]:
		var sole := _shade(host, Vector2(0.15, 0.24))
		sole.name = "SockContact" + side
		sole.hide()
		shades.append(sole)
	return shades

static func pose_contacts(host: Node3D, rig: Skeleton3D, shades: Array[MeshInstance3D]) -> void:
	if not rig or shades.size() != 3:
		return
	var to_cabin := host.global_transform.affine_inverse() * rig.global_transform
	for i in 2:
		var side: String = ["_l", "_r"][i]
		var foot := rig.find_bone("foot" + side)
		if foot < 0:
			continue
		var rest := rig.get_bone_global_rest(foot)
		var deform := rig.get_bone_global_pose(foot) * rest.affine_inverse()
		var center := to_cabin * (deform * (rest.origin + Vector3(0, -0.057, 0.038)))
		var forward := to_cabin.basis * deform.basis * Vector3.BACK
		shades[i + 1].position = Vector3(center.x, SEAT_TOP + 0.006, center.z)
		shades[i + 1].rotation.y = atan2(forward.x, forward.z)
		shades[i + 1].show()
