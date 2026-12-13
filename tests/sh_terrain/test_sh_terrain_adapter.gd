extends SceneTree

const Adapter := preload("res://addons/sh_terrain/terrain3d_adapter.gd")

var _failed := false
var _checks := 0


func _initialize() -> void:
	var samples: Array[int] = []
	samples.resize(4096)
	samples.fill(0)
	samples[0] = 0xF8000001
	samples[1] = 0x07C00000
	samples[2] = 0xAB123456
	var image := Adapter.control_image_from_samples(samples)
	_check(image != null and image.get_format() == Image.FORMAT_RF,
		"control words produce a Terrain3D RF map")
	if image != null:
		var bytes := image.get_data()
		_check(bytes.size() == 4096 * 4 and bytes.decode_u32(0) == 0xF8000001
			and bytes.decode_u32(4) == 0x07C00000 and bytes.decode_u32(8) == 0xAB123456,
			"raw image bytes preserve uint32 texture and blend bits exactly")
		var decoded := Adapter.control_samples_from_image(image)
		_check(decoded == samples, "RF image round trips all packed control words")
	var wrong_count := Adapter.control_image_from_samples([1, 2, 3])
	_check(wrong_count == null, "adapter rejects incomplete 64 by 64 control maps")
	var invalid: Array = []
	invalid.resize(4096)
	invalid.fill(0)
	invalid[2] = 1.5
	_check(Adapter.control_image_from_samples(invalid) == null,
		"adapter rejects fractional control words")
	print("=== SH_TERRAIN_ADAPTER: %d checks, %s ===" % [_checks, "FAILED" if _failed else "passed"])
	quit(1 if _failed else 0)


func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failed = true
		printerr("FAIL: " + message)
