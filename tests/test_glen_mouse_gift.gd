extends "res://tests/sandboxed_test.gd"
## Local geometry and interaction contract for the dormouse's leaf gift.

const GIFT := preload("res://features/hollow/glen/blooms/mouse_gift.gd")
const ART := preload("res://features/hollow/glen/blooms/gift_craft.gd")
const TOKEN := preload("res://features/hollow/glen/blooms/mouse_keepsake.gd")
const BOOK := preload("res://features/hollow/glen/seed_book.gd")
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: ", message)
	else:
		failures += 1
		push_error("FAIL: " + message)


func _finite_mesh(mesh: Mesh) -> bool:
	if mesh == null or mesh.get_surface_count() == 0:
		return false
	var arrays := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	if points.is_empty() or points.size() != normals.size():
		return false
	for i in points.size():
		if not points[i].is_finite() or not normals[i].is_finite():
			return false
	return true


func _run() -> void:
	for locus in 4:
		var changed := "0000".substr(0, locus) + "1" + "0000".substr(locus + 1)
		_check(BOOK.valid(changed) and ART.tint(changed, locus) != ART.tint("0000", locus),
			"Each of the four loci changes its gift colour")
	for code in ["0000", "0100", "2024", "5555"]:
		_check(_finite_mesh(ART.seed(code)) and _finite_mesh(ART.down(code))
			and _finite_mesh(ART.parcel(code, ["0000", "2024"])), "Gift meshes are finite for " + code)
	_check(_finite_mesh(ART.cradle()) and _finite_mesh(ART.flap()) and _finite_mesh(ART.marker()),
		"Leaf and chewed acorn cup have finite geometry")
	var gift := GIFT.new()
	root.add_child(gift)
	gift.present("2024", true, true)
	gift.preview_lines(["0100", "2024", "5555", "1111", "bad"])
	gift.setup()
	var seed_at: Transform3D = gift.seed_anchor()
	_check(seed_at.origin.is_finite() and absf(seed_at.basis.determinant() - 1.0) < 0.001
		and gift._seed.transform.is_equal_approx(seed_at), "The loose seed has a stable hand anchor")
	_check(gift._lines.size() == 3 and gift._seed.visible and gift._parcel.visible and gift._marker.visible,
		"Known lines colour a visible parcel and separate loose seed")
	_check(gift._parcel.transform.is_equal_approx(gift.parcel_anchor())
		and gift._marker.transform.is_equal_approx(gift.marker_anchor()), "Parcel and marker have separate anchors")
	gift.set_open(true)
	gift.advance(0.25, 9.0)
	_check(gift._open > 0.0 and gift._flap.rotation.z > 0.0 and gift._shed.visible,
		"Opening lifts the leaf and releases a little down")
	gift.advance(2.0, 9.0)
	_check(gift._open == 1.0 and not gift._shed.visible and gift.seed_anchor().is_equal_approx(seed_at),
		"The leaf settles while the seed stays at its hand anchor")
	gift.respond("touch")
	gift.advance(0.1, 9.0)
	_check(gift._kick > 0.0, "A touch gives the leaf a brief spring")
	gift.present("bad", false, true, false)
	_check(not gift._seed.visible and gift._parcel.visible and not gift._marker.visible,
		"The seed, parcel and marker can be removed independently")
	gift.set_open(false)
	gift.advance(1.0, 9.0)
	_check(gift._open == 0.0, "The leaf closes again")
	var token := TOKEN.new()
	root.add_child(token)
	token.setup("0100")
	token.present("2024")
	_check(_finite_mesh(token._pad.mesh) and _finite_mesh(token._seed.mesh)
		and token.grip().origin.is_finite(), "A collected keepsake fits on its lined pad")
	token.free()
	gift.free()
	quit(1 if failures else 0)
